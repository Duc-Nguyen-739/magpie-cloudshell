#!/usr/bin/env node
// patch-freepi-models.mjs — đồng bộ các bản vá FreePi cho cả 7 provider:
//   freepi (magpie-freepi-hybrid cài từ GitHub) + FreePi2…FreePi7
//   (~/.local/src/FreePiLogin2..7).
//
// Các bản vá (idempotent, chạy lại nhiều lần không hỏng gì):
//   1. Alias model `deepseek-v4.1-flash-1214` → gửi upstream id free
//      `deepseek-v4.1-flash` (FreePi từ chối literal -1214 là premium), đồng thời
//      cập nhật tên fallback thành "DeepSeek V4.1 Flash 1214".
//   2. Tăng tốc local: báo cáo quảng cáo /ads/next không còn chặn chat tối đa
//      5s nữa (chỉ chờ tối đa 250ms, phần còn lại chạy nền), timeout refresh
//      catalog khi request còn 2s.
//   3. Fetch models: provider.models() gọi loadCatalog(..., { force: true })
//      để luôn lấy danh sách/tên mới từ provider, không trả cache cũ.
//
//   node scripts/patch-freepi-models.mjs                  # vá bản đang cài
//   node scripts/patch-freepi-models.mjs --check          # chỉ kiểm tra
//   node scripts/patch-freepi-models.mjs <dir> [dir...]   # vá thư mục chỉ định
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";

const argv = process.argv.slice(2);
const checkOnly = argv.includes("--check");
const explicitDirs = argv.filter((arg) => !arg.startsWith("--"));

const defaultDirs = [
  process.env.MAGPIE_FREEPI_HYBRID_DIR
    || join(homedir(), ".config", "magpie", "plugins", "node_modules", "magpie-freepi-hybrid"),
  ...[2, 3, 4, 5, 6, 7].map((n) => process.env[`FREEPI${n}_DIR`] || join(homedir(), ".local", "src", `FreePiLogin${n}`)),
];
const targets = explicitDirs.length > 0 ? explicitDirs : defaultDirs;

const ALIAS_BLOCK = `export const MAX_CONCURRENCY = 1;
// FreePi free tier exposes DeepSeek V4.1 Flash 1214 under the stable model id
// \`deepseek-v4.1-flash\` (catalog stats_id deepseek/deepseek-v4.1-flash-1214).
// Sending the literal \`-1214\` id upstream is rejected as premium, so expose an
// explicit 1214 alias locally and map it back to the free id on the wire.
export const MODEL_ALIASES = Object.freeze({
  "deepseek-v4.1-flash-1214": "deepseek-v4.1-flash",
});
export function upstreamModelId(model) {
  return typeof model === "string" && Object.prototype.hasOwnProperty.call(MODEL_ALIASES, model)
    ? MODEL_ALIASES[model]
    : model;
}`;

const CONFIG_MODELS_OLD = `export function configModels(entries) {
  return Object.fromEntries(entries.map((model) => [model.id, {
    name: model.name,
    limit: { context: model.context, output: model.output },
    reasoning: true,
    tool_call: true,
    modalities: { input: model.image ? ["text", "image"] : ["text"], output: ["text"] },
    cost: { input: 0, output: 0 },
    ...(model.free ? { free: true } : {}),
    ...(model.rate ? { rate: model.rate } : {}),
  }]));
}`;
const CONFIG_MODELS_NEW = `export function configModels(entries) {
  const models = Object.fromEntries(entries.map((model) => [model.id, {
    name: model.name,
    limit: { context: model.context, output: model.output },
    reasoning: true,
    tool_call: true,
    modalities: { input: model.image ? ["text", "image"] : ["text"], output: ["text"] },
    cost: { input: 0, output: 0 },
    ...(model.free ? { free: true } : {}),
    ...(model.rate ? { rate: model.rate } : {}),
  }]));
  if (models["deepseek-v4.1-flash"]) {
    models["deepseek-v4.1-flash-1214"] = {
      ...cloneValue(models["deepseek-v4.1-flash"]),
      name: "DeepSeek V4.1 Flash 1214",
    };
  }
  return models;
}`;

const PROVIDER_MODELS_OLD = `export function providerModels(entries, api) {
  return Object.fromEntries(entries.map((model) => [model.id, toProviderModel(model, api)]));
}`;
const PROVIDER_MODELS_NEW = `export function providerModels(entries, api) {
  const models = Object.fromEntries(entries.map((model) => [model.id, toProviderModel(model, api)]));
  if (models["deepseek-v4.1-flash"]) {
    const alias = cloneValue(models["deepseek-v4.1-flash"]);
    alias.id = "deepseek-v4.1-flash-1214";
    alias.name = "DeepSeek V4.1 Flash 1214";
    alias.api = { ...alias.api, id: "deepseek-v4.1-flash-1214" };
    models["deepseek-v4.1-flash-1214"] = alias;
  }
  return models;
}`;

const AD_HELPERS = `const MAX_PIXEL_REDIRECTS = 5;
// An ad report is best-effort before a user turn: never hold the chat request
// hostage to a slow /ads/next (which can take its full 5s timeout). Give it a
// short head start, let it finish in the background, and keep the ads_required
// retry path below for when upstream actually demands an impression.
const AD_WAIT_MS = 250;

function waitAtMost(promise, ms) {
  let timer;
  const timeout = new Promise((resolve) => {
    timer = setTimeout(() => resolve({ ok: false, empty: true, timedOut: true }), ms);
  });
  const settled = Promise.resolve(promise)
    .catch(() => ({ ok: false, empty: true }))
    .finally(() => clearTimeout(timer));
  return Promise.race([settled, timeout]);
}`;

const VERSION_OLD = `  async function version(force = false) {
    const catalog = await loadCatalog(doFetch, normalizedBaseUrl, { force, now });
    return catalog.version || CLIENT_VERSION;
  }`;
const VERSION_NEW = `  async function version(force = false) {
    const catalog = await loadCatalog(doFetch, normalizedBaseUrl, {
      force,
      now,
      timeoutMs: force ? 8000 : 2000,
    });
    return catalog.version || CLIENT_VERSION;
  }`;

const AD_BLOCK_OLD = `    const json = isChat ? parseJson(materialized.text) : undefined;
    const userTurn = isChat && isUserTurn(json);
    const duplicate = userTurn && remember(state, bodyFingerprint(materialized.text), now());
    const turnId = randomUUID();
    let clientVersion = await version(false);
    if (signal?.aborted) throw abortError(signal);

    if (isChat && userTurn && !duplicate) {
      state.userTurns += 1;
      const banner = await reportAd(doFetch, normalizedBaseUrl, token, state.sessionId, clientVersion, turnId, "banner", signal);
      if (banner.ok) impressions += 1;
      if (state.userTurns % INLINE_EVERY === 0 && banner.source !== "gravity") {
        const inline = await reportAd(doFetch, normalizedBaseUrl, token, state.sessionId, clientVersion, turnId, "inline", signal);
        if (inline.ok) impressions += 1;
      }
    }`;
const AD_BLOCK_NEW = `    const json = isChat ? parseJson(materialized.text) : undefined;
    if (isChat && json && typeof json === "object" && !Array.isArray(json)) {
      const upstream = upstreamModelId(json.model);
      if (upstream !== json.model) {
        json.model = upstream;
        const rewritten = JSON.stringify(json);
        materialized.text = rewritten;
        materialized.payload = rewritten;
      }
    }
    const userTurn = isChat && isUserTurn(json);
    const duplicate = userTurn && remember(state, bodyFingerprint(materialized.text), now());
    const turnId = randomUUID();
    let clientVersion = await version(false);
    if (signal?.aborted) throw abortError(signal);

    if (isChat && userTurn && !duplicate) {
      state.userTurns += 1;
      const turnNo = state.userTurns;
      const report = (slot) => reportAd(
        doFetch, normalizedBaseUrl, token, state.sessionId, clientVersion, turnId, slot, undefined,
      ).then((result) => {
        if (result.ok) impressions += 1;
        return result;
      });
      const banner = await waitAtMost(report("banner"), AD_WAIT_MS);
      if (turnNo % INLINE_EVERY === 0 && banner.source !== "gravity") {
        void report("inline");
      }
    }`;

const HOOK_OLD = `        async models(provider) {
          const catalog = await loadCatalog(doFetch, origin);`;
const HOOK_NEW = `        async models(provider) {
          // Fetch models must ask the vendor now, not replay a cached listing.
          const catalog = await loadCatalog(doFetch, origin, { force: true });`;

function replaceOnce(text, needle, replacement, label) {
  const hits = text.split(needle).length - 1;
  if (hits === 0) throw new Error(`không tìm thấy đoạn để vá: ${label}`);
  if (hits > 1) throw new Error(`đoạn cần vá xuất hiện ${hits} lần: ${label}`);
  return text.replace(needle, replacement);
}

function patchFile(path, steps) {
  if (!existsSync(path)) return { path, changed: false, missing: true, unpatched: [] };
  const src = readFileSync(path, "utf8");
  let out = src;
  const unpatched = [];
  for (const step of steps) {
    if (out.includes(step.marker)) continue;
    if (checkOnly) {
      unpatched.push(step.label);
      continue;
    }
    if (!out.includes(step.needle) && step.needle !== step.replacement) {
      throw new Error(`${path}: không tìm thấy đoạn ${step.label} (plugin đã đổi cấu trúc?)`);
    }
    out = replaceOnce(out, step.needle, step.replacement, `${path} · ${step.label}`);
  }
  if (!checkOnly && out !== src) writeFileSync(path, out);
  return { path, changed: out !== src, missing: false, unpatched };
}

function patchDir(dir) {
  const results = [];
  results.push(patchFile(join(dir, "lib", "protocol.mjs"), [
    {
      marker: "export const MODEL_ALIASES",
      needle: "export const MAX_CONCURRENCY = 1;",
      replacement: ALIAS_BLOCK,
      label: "alias 1214",
    },
    {
      marker: 'display_name: "DeepSeek V4.1 Flash 1214"',
      needle: '{ id: "deepseek-v4.1-flash", display_name: "DeepSeek V4.1 Flash", access: "free_unlimited" },',
      replacement: '{ id: "deepseek-v4.1-flash", display_name: "DeepSeek V4.1 Flash 1214", access: "free_unlimited" },',
      label: "tên fallback 1214",
    },
    {
      marker: "models[\"deepseek-v4.1-flash-1214\"] = {\n      ...cloneValue",
      needle: CONFIG_MODELS_OLD,
      replacement: CONFIG_MODELS_NEW,
      label: "configModels alias",
    },
    {
      marker: "alias.api = { ...alias.api, id: \"deepseek-v4.1-flash-1214\" }",
      needle: PROVIDER_MODELS_OLD,
      replacement: PROVIDER_MODELS_NEW,
      label: "providerModels alias",
    },
  ]));
  results.push(patchFile(join(dir, "lib", "relay.mjs"), [
    {
      marker: "  upstreamModelId,\n} from \"./protocol.mjs\";",
      needle: "  tokenHash,\n} from \"./protocol.mjs\";",
      replacement: "  tokenHash,\n  upstreamModelId,\n} from \"./protocol.mjs\";",
      label: "import upstreamModelId",
    },
    {
      marker: "const AD_WAIT_MS = 250;",
      needle: "const MAX_PIXEL_REDIRECTS = 5;",
      replacement: AD_HELPERS,
      label: "ad report không chặn chat",
    },
    {
      marker: "timeoutMs: force ? 8000 : 2000,",
      needle: VERSION_OLD,
      replacement: VERSION_NEW,
      label: "timeout catalog 2s",
    },
    {
      marker: "const upstream = upstreamModelId(json.model);",
      needle: AD_BLOCK_OLD,
      replacement: AD_BLOCK_NEW,
      label: "rewrite alias + ad report nền",
    },
  ]));
  results.push(patchFile(join(dir, "lib", "plugin.mjs"), [
    {
      marker: "// Fetch models must ask the vendor now",
      needle: HOOK_OLD,
      replacement: HOOK_NEW,
      label: "Fetch models force refresh",
    },
  ]));
  return results;
}

let hadError = false;
let patchedDirs = 0;
for (const dir of targets) {
  if (!existsSync(join(dir, "lib", "protocol.mjs"))) {
    console.error(`  ! bỏ qua ${dir}: không thấy lib/protocol.mjs`);
    if (explicitDirs.length > 0) hadError = true;
    continue;
  }
  let results;
  try {
    results = patchDir(dir);
  } catch (err) {
    console.error(`  ! ${dir}: ${err.message}`);
    hadError = true;
    continue;
  }
  patchedDirs += 1;
  if (checkOnly) {
    const unpatched = results.flatMap((r) => r.unpatched.map((label) => `${r.path}: ${label}`));
    if (unpatched.length > 0) {
      hadError = true;
      for (const line of unpatched) console.error(`  ! chưa vá ${line}`);
    } else {
      console.log(`  ✓ ${dir}`);
    }
  } else {
    const changed = results.filter((r) => r.changed).length;
    console.log(`  ${changed > 0 ? "✓ vá" : "✓ đã vá sẵn"} ${dir}${changed > 0 ? ` (${changed} file)` : ""}`);
  }
}

if (patchedDirs === 0) {
  console.error("  ! không tìm thấy plugin FreePi nào để vá");
  process.exit(1);
}
if (checkOnly && hadError) {
  console.error("  ! có plugin FreePi chưa vá — chạy: node scripts/patch-freepi-models.mjs");
  process.exit(1);
}
if (hadError) process.exit(1);
if (checkOnly) console.log(`  ✓ ${patchedDirs} plugin FreePi đã vá đủ (alias 1214, Fetch models, tốc độ)`);
else console.log(`  ✓ xong ${patchedDirs} plugin FreePi — restart magpie/OpenCode để nạp thay đổi`);
