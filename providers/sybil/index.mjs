// Sybil — provider OpenAI-compatible (https://api.hub.sybil.com/v1) cho magpie,
// xác thực bằng API key tạo tại https://sybil.com/keys. Chỉ export plugin và
// _internal (cho test); magpie gọi mọi hàm export như một plugin, nên helper
// phải nằm trong lib/.

import { BASE, authHeaders, getJson, isValidKeyShape } from "./lib/upstream.mjs"
import {
  DEFAULT_LIMIT,
  FALLBACK_MODEL_IDS,
  MODEL_CAPS,
  MODEL_EFFORTS,
  MODEL_NAMES,
  TARGET_MODEL_IDS,
  parseModelsList,
} from "./lib/catalog.mjs"
import { withUpstreamRetries } from "./lib/retry.mjs"

const PROVIDER = "sybil"

// magpie đọc các trường reasoning/attachment/modalities/variants ở cấp cao nhất
// của entry model, nên xuất cả hai dạng.
const capsFields = (id) => {
  const caps = MODEL_CAPS[id] ?? { reasoning: false, effort: false, image: false }
  return {
    cost: { input: 0, output: 0, cache: { read: 0, write: 0 } },
    reasoning: caps.reasoning,
    attachment: caps.image,
    modalities: { input: caps.image ? ["text", "image"] : ["text"], output: ["text"] },
    capabilities: {
      reasoning: caps.reasoning,
      toolcall: true,
      attachment: caps.image,
      input: { text: true, ...(caps.image ? { image: true } : {}) },
    },
    ...(caps.effort
      ? {
          variants: Object.fromEntries(
            MODEL_EFFORTS.map((effort) => [effort, { reasoningEffort: effort }]),
          ),
        }
      : {}),
  }
}

function modelMeta(id) {
  return {
    id,
    name: MODEL_NAMES[id] || id,
    limit: DEFAULT_LIMIT,
    tool_call: true,
    ...capsFields(id),
  }
}

function staticModels() {
  return Object.fromEntries(FALLBACK_MODEL_IDS.map((id) => [id, modelMeta(id)]))
}

// GET /v1/models công khai (không cần key); 401 ở đây nghĩa là key bị từ chối
// ở tương lai — báo một lần trong usage.
async function fetchModels(key, { fetchImpl = fetch, signal } = {}) {
  return getJson(`${BASE}/v1/models`, authHeaders(key), { fetchImpl, signal })
}

export const SybilPlugin = async (input) => {
  const opts = () => input?.magpie?.options ?? input?.magpie?.option ?? {}
  // options.direct: bỏ qua chuỗi proxy của magpie (mặc định đi qua nó).
  const doFetch = opts().direct ? (url, init) => fetch(url, { ...init, proxy: false }) : fetch

  return {
    config: async (cfg) => {
      cfg.provider ??= {}
      cfg.provider[PROVIDER] ??= {
        name: "Sybil",
        npm: "@ai-sdk/openai-compatible",
        api: `${BASE}/v1`,
        models: staticModels(),
      }
    },

    auth: {
      provider: PROVIDER,
      methods: [
        {
          type: "api",
          label: "Sybil API Key",
          labels: {
            vi: "API key Sybil",
          },
          placeholder: "Dán API key từ sybil.com/keys",
          instructions:
            "Tạo API key tại https://sybil.com/keys, sau đó dán key vào đây. Base URL: https://api.hub.sybil.com/v1 · model: deepseek-ai/DeepSeek-V4.1-Flash-1214 và deepseek-ai/DeepSeek-V4.1-Flash-1017 (miễn phí đến 1/1/2027).",
        },
      ],

      async loader(getAuth) {
        const auth = await getAuth()
        const key = auth?.type === "api" ? auth.key : auth?.access ?? null
        return {
          baseURL: `${BASE}/v1`,
          async fetch(req, init) {
            const headers = new Headers(init?.headers)
            for (const [k, v] of Object.entries(authHeaders(key))) {
              if (k === "content-type" && headers.has(k)) continue
              headers.set(k, v)
            }
            return withUpstreamRetries(() => doFetch(req, { ...init, headers }))
          },
        }
      },

      async usage(getAuth) {
        const auth = await getAuth()
        const key = auth?.type === "api" ? auth.key : auth?.access ?? null
        const windows = []
        if (!isValidKeyShape(key)) {
          return { plan: "Free preview", error: "Chưa cấu hình API key, hãy đăng nhập lại", windows }
        }
        try {
          // Chưa có endpoint usage công khai; /v1/models xác nhận các model còn
          // được phục vụ (và báo 401 nếu sau này endpoint đòi key hợp lệ).
          const r = await fetchModels(key, { fetchImpl: doFetch })
          if (r.status === 401) {
            return { plan: "Free preview", error: "API key không hợp lệ hoặc đã bị thu hồi, hãy đăng nhập lại", windows }
          }
          if (r.status === 200) {
            const list = parseModelsList(r.body)
            const targets = TARGET_MODEL_IDS.map((id) => list.find((m) => m.id === id)).filter(Boolean)
            if (targets.length) {
              windows.push({
                name: "Mô hình khả dụng",
                display: targets
                  .map((m) => `${m.name}${m.context ? ` · ${m.context.toLocaleString("vi-VN")} token` : ""}`)
                  .join(" · "),
                aside: true,
              })
            } else {
              windows.push({
                name: "Mô hình khả dụng",
                display: `${list.length} mô hình (không thấy ${TARGET_MODEL_IDS.join(" / ")})`,
                aside: true,
              })
            }
          }
        } catch {}
        return { plan: "Free preview", windows }
      },
    },

    provider: {
      id: PROVIDER,
      async models(provider, { auth } = {}) {
        const key = auth?.type === "api" ? auth.key : auth?.access ?? null
        let r
        try {
          r = await fetchModels(key)
        } catch {
          return provider.models
        }
        if (r.status !== 200 || !r.body) return provider.models
        const list = parseModelsList(r.body)
        const live = TARGET_MODEL_IDS.map((id) => list.find((m) => m.id === id)).filter(Boolean)
        if (!live.length) return provider.models
        const fallbackBase = Object.values(provider.models ?? {})[0]
        const out = {}
        for (const m of live) {
          const base = provider.models?.[m.id] ?? fallbackBase
          const limit = { ...DEFAULT_LIMIT, ...(m.context ? { context: m.context } : {}) }
          out[m.id] = base
            ? {
                ...base,
                id: m.id,
                name: MODEL_NAMES[m.id] || m.name,
                limit,
                ...capsFields(m.id),
                ...(base.api ? { api: { ...base.api, id: m.id } } : {}),
              }
            : { ...modelMeta(m.id), limit }
        }
        return out
      },
    },
  }
}

export const _internal = { staticModels, modelMeta, capsFields, fetchModels }
