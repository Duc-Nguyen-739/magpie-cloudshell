#!/usr/bin/env node
// patch-freepi-hybrid.mjs — thêm sanitize ảnh inline vào relay của plugin
// magpie-freepi-hybrid (FreePi chính, cài từ github:van90bg/magpie-freepi-hybrid).
//
// Vì sao: FreePi từ chối ảnh inline (HTTP 400 image_unscreenable) khi client
// gửi image part/data URI. OpenCode có plugin sanitize riêng, nhưng client gọi
// thẳng gateway vẫn có thể lọt ảnh. FreePi2..7 đã có sẵn fix này trong repo
// riêng; FreePi chính cài từ GitHub nên vá bản đã cài sau mỗi lần cài/cập nhật.
//
// Idempotent: chạy lại nhiều lần không hỏng gì.
//
//   node scripts/patch-freepi-hybrid.mjs           # vá bản đang cài
//   node scripts/patch-freepi-hybrid.mjs --check   # chỉ kiểm tra, exit 1 nếu chưa vá
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";

const PKG = "magpie-freepi-hybrid";
const dir = process.env.MAGPIE_PLUGIN_DIR || join(homedir(), ".config", "magpie", "plugins", "node_modules", PKG);
const relayPath = join(dir, "lib", "relay.mjs");
const MARK = "sanitizeChatText";
const argv = new Set(process.argv.slice(2));
const checkOnly = argv.has("--check");

function fail(msg) {
  console.error(`  ! ${msg}`);
  process.exit(1);
}

if (!existsSync(relayPath)) {
  fail(`không thấy ${relayPath} — cài trước: magpie plugin add github:van90bg/magpie-freepi-hybrid`);
}

const src = readFileSync(relayPath, "utf8");

if (checkOnly) {
  if (src.includes(MARK)) {
    console.log(`  ✓ ${PKG} đã vá (sanitize ảnh inline)`);
    process.exit(0);
  }
  console.error(`  ! ${PKG} chưa vá sanitize ảnh inline — chạy: node scripts/patch-freepi-hybrid.mjs`);
  process.exit(1);
}

if (src.includes(MARK)) {
  console.log(`  ✓ ${PKG} đã vá từ trước`);
  process.exit(0);
}

const sanitizeBlock = String.raw`// FreePi từ chối ảnh inline (image_unscreenable/400). Bỏ image part và data
// URI trước khi gửi upstream; chỉ đổi khi thật sự có ảnh.
export function sanitizeChatText(text) {
  if (typeof text !== "string" || (!text.includes('"image') && !text.includes("data:image/"))) {
    return text;
  }
  let doc;
  try {
    doc = JSON.parse(text);
  } catch {
    return text;
  }
  let changed = false;
  const dataUri = /data:image\/[a-z0-9.+-]+;base64,[A-Za-z0-9+/=\s]{64,}/gi;
  const walk = (value) => {
    if (Array.isArray(value)) return value.map(walk);
    if (value && typeof value === "object") {
      if (value.type === "image_url" || value.type === "image" || value.type === "input_image") {
        changed = true;
        return { type: "text", text: "[image omitted before FreePi]" };
      }
      if (value.type === "file" && typeof value.file_data === "string" && value.file_data.startsWith("data:image/")) {
        changed = true;
        return { type: "text", text: "[image omitted before FreePi]" };
      }
      for (const key of Object.keys(value)) value[key] = walk(value[key]);
      return value;
    }
    if (typeof value === "string" && value.includes("data:image/")) {
      const next = value.replace(dataUri, "[inline image omitted]");
      if (next !== value) changed = true;
      return next;
    }
    return value;
  };
  const out = walk(doc);
  return changed ? JSON.stringify(out) : text;
}

`;

function replaceOnce(text, needle, replacement, label) {
  const hits = text.split(needle).length - 1;
  if (hits === 0) fail(`không tìm thấy đoạn để vá: ${label} (plugin đã đổi cấu trúc?)`);
  if (hits > 1) fail(`đoạn cần vá xuất hiện ${hits} lần: ${label}`);
  return text.replace(needle, replacement);
}

let out = src;
out = replaceOnce(out, "function chatHeaders(", `${sanitizeBlock}function chatHeaders(`, "function chatHeaders");
out = replaceOnce(
  out,
  "    const isChat = isChatCompletionsPath(target.pathname);\n    const json = isChat ? parseJson(materialized.text) : undefined;",
  [
    "    const isChat = isChatCompletionsPath(target.pathname);",
    "    if (isChat) {",
    "      const cleaned = sanitizeChatText(materialized.text);",
    "      if (cleaned !== materialized.text) {",
    "        materialized.text = cleaned;",
    "        materialized.payload = cleaned;",
    "      }",
    "    }",
    "    const json = isChat ? parseJson(materialized.text) : undefined;",
  ].join("\n"),
  "createRelay materialize/isChat",
);

writeFileSync(relayPath, out);
console.log(`  ✓ đã vá ${PKG}: sanitize ảnh inline trong lib/relay.mjs`);
