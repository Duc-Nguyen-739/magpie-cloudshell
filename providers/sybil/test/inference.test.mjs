import test from "node:test"
import assert from "node:assert/strict"

import { SybilPlugin, _internal } from "../index.mjs"
import { BASE, authHeaders, isValidKeyShape } from "../lib/upstream.mjs"
import {
  DEFAULT_LIMIT,
  FALLBACK_MODEL_IDS,
  MODEL_ID,
  MODEL_ID_1017,
  MODEL_ID_1214,
  MODEL_NAMES,
  TARGET_MODEL_IDS,
  parseModelsList,
} from "../lib/catalog.mjs"
import { withUpstreamRetries } from "../lib/retry.mjs"

const json = (body, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json" } })

function mockFetch(routes = []) {
  const calls = []
  const fn = async (url, init = {}) => {
    const u = String(url)
    calls.push({ url: u, init, headers: Object.fromEntries(new Headers(init?.headers ?? {})) })
    for (const [needle, handler] of routes) if (u.includes(needle)) return handler(u, init)
    return json({ error: { message: "no route" } }, 404)
  }
  fn.calls = calls
  return fn
}

async function withFetch(routes, run) {
  const f = mockFetch(routes)
  const saved = globalThis.fetch
  globalThis.fetch = f
  try {
    return await run(f)
  } finally {
    globalThis.fetch = saved
  }
}

const MODELS_BODY = {
  object: "list",
  data: [
    { id: MODEL_ID_1214, object: "model", owned_by: "DeepSeek", context_length: 262144 },
    { id: MODEL_ID_1017, object: "model", owned_by: "DeepSeek", context_length: 262144 },
    { id: "zai-org/GLM-5.3-Flash", object: "model", owned_by: "Z.ai", context_length: 262144 },
    { nope: true },
  ],
}

test("authHeaders: bearer, omits authorization when keyless", () => {
  const anon = authHeaders(null)
  assert.ok(!("authorization" in anon))
  assert.equal(anon["content-type"], "application/json")
  const authed = authHeaders("sk_sybil_123")
  assert.equal(authed.authorization, "Bearer sk_sybil_123")
})

test("isValidKeyShape: rejects empty strings, accepts the rest (format unknown)", () => {
  assert.equal(isValidKeyShape(null), false)
  assert.equal(isValidKeyShape(""), false)
  assert.equal(isValidKeyShape("   "), false)
  assert.equal(isValidKeyShape("short"), true)
})

test("parseModelsList: OpenAI shape to {id,name,context}, malformed yields empty", () => {
  const list = parseModelsList(MODELS_BODY)
  assert.equal(list.length, 3)
  assert.deepEqual(list[0], {
    id: MODEL_ID_1214,
    name: "DeepSeek V4.1 Flash 1214",
    context: 262144,
  })
  assert.deepEqual(list[1], {
    id: MODEL_ID_1017,
    name: "DeepSeek V4.1 Flash 1017",
    context: 262144,
  })
  assert.deepEqual(list[2], { id: "zai-org/GLM-5.3-Flash", name: "zai-org/GLM-5.3-Flash", context: 262144 })
  assert.deepEqual(parseModelsList(null), [])
  assert.deepEqual(parseModelsList({}), [])
  assert.deepEqual(parseModelsList({ data: "nope" }), [])
})

test("staticModels: two requested models, 256K context, low/medium/high efforts", () => {
  const models = _internal.staticModels()
  assert.deepEqual(Object.keys(models), FALLBACK_MODEL_IDS)
  assert.deepEqual(TARGET_MODEL_IDS, [MODEL_ID_1214, MODEL_ID_1017])
  assert.equal(MODEL_ID, MODEL_ID_1214)
  for (const [id, label] of [
    [MODEL_ID_1214, "DeepSeek V4.1 Flash 1214"],
    [MODEL_ID_1017, "DeepSeek V4.1 Flash 1017"],
  ]) {
    const m = models[id]
    assert.deepEqual(m.limit, DEFAULT_LIMIT)
    assert.equal(m.limit.context, 262_144)
    assert.equal(m.limit.output, 32_768)
    assert.equal(m.name, label)
    assert.equal(m.name, MODEL_NAMES[id])
    assert.equal(m.tool_call, true)
    assert.equal(m.reasoning, true)
    assert.equal(m.attachment, false)
    assert.deepEqual(m.modalities, { input: ["text"], output: ["text"] })
    assert.deepEqual(m.variants, {
      low: { reasoningEffort: "low" },
      medium: { reasoningEffort: "medium" },
      high: { reasoningEffort: "high" },
    })
    assert.equal(m.cost.input, 0)
    assert.equal(m.cost.output, 0)
  }
})

test("config hook declares sybil without clobbering user config", async () => {
  const hooks = await SybilPlugin({})
  const cfg = { provider: { existing: { name: "Keep" } } }
  await hooks.config(cfg)
  assert.equal(cfg.provider.existing.name, "Keep")
  const p = cfg.provider["sybil"]
  assert.equal(p.name, "Sybil")
  assert.equal(p.npm, "@ai-sdk/openai-compatible")
  assert.equal(p.api, `${BASE}/v1`)
  assert.equal(Object.keys(p.models).length, FALLBACK_MODEL_IDS.length)
})

test("api method: instructions point at sybil.com/keys", async () => {
  const hooks = await SybilPlugin({})
  const m = hooks.auth.methods[0]
  assert.equal(m.type, "api")
  assert.match(m.instructions, /sybil\.com\/keys/)
  assert.match(m.instructions, /api\.hub\.sybil\.com\/v1/)
  assert.match(m.instructions, /Flash-1214/)
  assert.match(m.instructions, /Flash-1017/)
})

test("loader.fetch (api): injects bearer, keeps caller's content-type", async () => {
  await withFetch([["/v1/chat/completions", () => json({ ok: true })]], async (f) => {
    const hooks = await SybilPlugin({})
    const { fetch: wrapped } = await hooks.auth.loader(async () => ({ type: "api", key: "sk_k" }))
    const res = await wrapped(`${BASE}/v1/chat/completions`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ model: MODEL_ID, messages: [] }),
    })
    assert.equal(res.status, 200)
    const chat = f.calls.find((c) => c.url.includes("/v1/chat/completions"))
    assert.equal(chat.headers.authorization, "Bearer sk_k")
    assert.equal(chat.headers["content-type"], "application/json")
    assert.equal(chat.init.body, JSON.stringify({ model: MODEL_ID, messages: [] }))
  })
})

test("loader.fetch (oauth-shaped auth): falls back to access for the bearer", async () => {
  await withFetch([["/v1/chat/completions", () => json({ ok: true })]], async (f) => {
    const hooks = await SybilPlugin({})
    const { fetch: wrapped } = await hooks.auth.loader(async () => ({ type: "oauth", access: "tok" }))
    await wrapped(`${BASE}/v1/chat/completions`, { method: "POST", body: "{}" })
    const chat = f.calls.find((c) => c.url.includes("/v1/chat/completions"))
    assert.equal(chat.headers.authorization, "Bearer tok")
  })
})

test("loader.fetch (options.direct): requests bypass the proxy chain", async () => {
  await withFetch([["/v1/chat/completions", () => json({ ok: true })]], async (f) => {
    const hooks = await SybilPlugin({ magpie: { options: { direct: true } } })
    const { fetch: wrapped } = await hooks.auth.loader(async () => ({ type: "api", key: "k" }))
    await wrapped(`${BASE}/v1/chat/completions`, { method: "POST", body: "{}" })
    const chat = f.calls.find((c) => c.url.includes("/v1/chat/completions"))
    assert.equal(chat.init.proxy, false)
  })
})

test("usage (api): 200 shows both target models; 401 flags re-login; bad shape errors early", async () => {
  await withFetch([["/v1/models", () => json(MODELS_BODY)]], async () => {
    const hooks = await SybilPlugin({})
    const u = await hooks.auth.usage(async () => ({ type: "api", key: "sk_k" }))
    assert.equal(u.plan, "Free preview")
    assert.equal(u.error, undefined)
    assert.equal(u.windows.length, 1)
    assert.equal(u.windows[0].aside, true)
    assert.match(u.windows[0].display, /DeepSeek V4\.1 Flash 1214/)
    assert.match(u.windows[0].display, /DeepSeek V4\.1 Flash 1017/)
  })
  await withFetch([["/v1/models", () => json({ error: { code: 401 } }, 401)]], async () => {
    const hooks = await SybilPlugin({})
    const u = await hooks.auth.usage(async () => ({ type: "api", key: "sk_dead" }))
    assert.match(u.error, /không hợp lệ hoặc đã bị thu hồi/)
    assert.equal(u.windows.length, 0)
  })
  await withFetch([], async () => {
    const hooks = await SybilPlugin({})
    const u = await hooks.auth.usage(async () => ({ type: "api", key: "sk_k" }))
    assert.equal(u.plan, "Free preview")
    assert.equal(u.windows.length, 0)
  })
  await withFetch([], async () => {
    const hooks = await SybilPlugin({})
    const u = await hooks.auth.usage(async () => ({ type: "api", key: "" }))
    assert.match(u.error, /Chưa cấu hình API key/)
  })
})

test("provider.models: keeps both target models with live context; failure keeps magpie's list", async () => {
  const withApi = Object.fromEntries(
    Object.entries(_internal.staticModels()).map(([id, m]) => [
      id,
      { ...m, api: { id, url: `${BASE}/v1`, npm: "@ai-sdk/openai-compatible" } },
    ]),
  )
  await withFetch([["/v1/models", () => json(MODELS_BODY)]], async () => {
    const hooks = await SybilPlugin({})
    const out = await hooks.provider.models({ models: withApi }, { auth: { type: "api", key: "sk_k" } })
    assert.deepEqual(Object.keys(out), [MODEL_ID_1214, MODEL_ID_1017])
    assert.equal(out[MODEL_ID_1214].name, "DeepSeek V4.1 Flash 1214")
    assert.equal(out[MODEL_ID_1017].name, "DeepSeek V4.1 Flash 1017")
    assert.equal(out[MODEL_ID_1214].api.id, MODEL_ID_1214)
    assert.equal(out[MODEL_ID_1017].api.id, MODEL_ID_1017)
    for (const id of TARGET_MODEL_IDS) {
      assert.equal(out[id].limit.context, 262_144)
      assert.equal(out[id].tool_call, true)
      assert.equal(out[id].reasoning, true)
    }
  })
  await withFetch([], async () => {
    const hooks = await SybilPlugin({})
    const keep = { models: { a: { id: "a" } } }
    const out = await hooks.provider.models(keep, { auth: { type: "api", key: "sk_k" } })
    assert.equal(out, keep.models)
  })
  await withFetch([["/v1/models", () => json({ data: [{ id: "other/model", context_length: 4096 }] })]], async () => {
    const hooks = await SybilPlugin({})
    const keep = { models: { a: { id: "a" } } }
    const out = await hooks.provider.models(keep, { auth: { type: "api", key: "sk_k" } })
    assert.equal(out, keep.models)
  })
})

test("withUpstreamRetries: passes success and account-state errors through untouched", async () => {
  const ok = new Response("{}", { status: 200 })
  assert.equal(await withUpstreamRetries(async () => ok), ok)
  const auth = json({ error: { code: 401 } }, 401)
  assert.equal(await withUpstreamRetries(async () => auth), auth)
  const forbidden = json({ error: { code: 403 } }, 403)
  assert.equal(await withUpstreamRetries(async () => forbidden), forbidden)
  let throws = 0
  await assert.rejects(
    withUpstreamRetries(async () => {
      throws++
      throw new Error("down")
    }),
    /down/,
  )
  assert.equal(throws, 2)
})

test("withUpstreamRetries: 429 and 5xx retry in place, bounded", async () => {
  let n = 0
  const ok = await withUpstreamRetries(
    async () => (++n < 3 ? json({ error: { code: 429 } }, 429) : json({ ok: true })),
    { sleepImpl: () => {} },
  )
  assert.equal(ok.status, 200)
  assert.equal(n, 3)
  let calls = 0
  const exhausted = await withUpstreamRetries(
    async () => (++calls, json({ error: { code: 500 } }, 500)),
    { sleepImpl: () => {} },
  )
  assert.equal(exhausted.status, 500)
  assert.equal(calls, 3)
})
