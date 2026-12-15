// Pi - Reviewer Plan — provider Inference API chính thức của FreePi
// (https://inference.freepi.ai/v1) cho magpie, xác thực bằng API key tạo tại
// https://freepi.ai/dashboard/api. Chỉ export plugin và _internal (cho test);
// magpie gọi mọi hàm export như một plugin, nên helper phải nằm trong lib/.

import { BASE, authHeaders, getJson, isValidKeyShape } from "./lib/upstream.mjs"
import { DEFAULT_LIMIT, FALLBACK_MODEL_IDS, MODEL_CAPS, MODEL_NAMES, parseModelsList } from "./lib/catalog.mjs"
import { withUpstreamRetries } from "./lib/retry.mjs"

const PROVIDER = "pi-reviewer-plan"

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
          variants: {
            low: { reasoningEffort: "low" },
            medium: { reasoningEffort: "medium" },
            high: { reasoningEffort: "high" },
            max: { reasoningEffort: "max" },
          },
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

// GET /v1/models công khai; 401 ở đây nghĩa là key sai — báo một lần trong usage.
async function fetchModels(key, { fetchImpl = fetch, signal } = {}) {
  return getJson(`${BASE}/v1/models`, authHeaders(key), { fetchImpl, signal })
}

export const PiReviewerPlanPlugin = async (input) => {
  const opts = () => input?.magpie?.options ?? input?.magpie?.option ?? {}
  // options.direct: bỏ qua chuỗi proxy của magpie (mặc định đi qua nó).
  const doFetch = opts().direct ? (url, init) => fetch(url, { ...init, proxy: false }) : fetch

  return {
    config: async (cfg) => {
      cfg.provider ??= {}
      cfg.provider[PROVIDER] ??= {
        name: "Pi - Reviewer Plan",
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
          label: "Pi - Reviewer Plan API Key",
          labels: {
            vi: "API key Pi - Reviewer Plan",
          },
          placeholder: "Dán API key từ freepi.ai/dashboard/api",
          instructions:
            "Tạo API key miễn phí tại https://freepi.ai/dashboard/api (đăng nhập GitHub), sau đó dán key vào đây. Base URL: https://inference.freepi.ai/v1 · model: deepseek-v4.1-flash.",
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
        if (!isValidKeyShape(key)) return { plan: "Free", error: "Chưa cấu hình API key, hãy đăng nhập lại", windows }
        try {
          // Chưa có endpoint usage; /v1/models vừa là danh sách model vừa là
          // phép kiểm tra key còn sống (200 = ok, 401 = key bị từ chối).
          const r = await fetchModels(key, { fetchImpl: doFetch })
          if (r.status === 401) return { plan: "Free", error: "API key không hợp lệ hoặc đã bị thu hồi, hãy đăng nhập lại", windows }
          if (r.status === 200) {
            const list = parseModelsList(r.body)
            windows.push({
              name: "Mô hình khả dụng",
              display: `${list.length} mô hình (${list.map((m) => m.name).join(", ")})`,
              aside: true,
            })
          }
        } catch {}
        return { plan: "Free", windows }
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
        if (!list.length) return provider.models
        const base = provider.models?.[FALLBACK_MODEL_IDS[0]] ?? Object.values(provider.models ?? {})[0]
        const out = {}
        for (const m of list) {
          out[m.id] = base
            ? {
                ...base,
                id: m.id,
                name: m.name,
                limit: DEFAULT_LIMIT,
                ...capsFields(m.id),
                ...(base.api ? { api: { ...base.api, id: m.id } } : {}),
              }
            : modelMeta(m.id)
        }
        return out
      },
    },
  }
}

export const _internal = { staticModels, modelMeta, capsFields, fetchModels }
