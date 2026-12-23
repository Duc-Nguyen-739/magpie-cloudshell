// Model catalog for Sybil. GET /v1/models is public and returns OpenAI-like
// entries with context_length and (for non-chat models) a modality field.
// The provider exposes the two DeepSeek V4.1 Flash checkpoints requested for
// this integration; the live list is used to confirm availability and to pick
// up the server-reported context window.

export const MODEL_ID_1214 = "deepseek-ai/DeepSeek-V4.1-Flash-1214"
export const MODEL_ID_1017 = "deepseek-ai/DeepSeek-V4.1-Flash-1017"

// Backwards-compatible alias for the first model added to this provider.
export const MODEL_ID = MODEL_ID_1214

export const TARGET_MODEL_IDS = [MODEL_ID_1214, MODEL_ID_1017]

export const FALLBACK_MODEL_IDS = [...TARGET_MODEL_IDS]

// https://sybil.com/models/deepseek-ai/DeepSeek-V4.1-Flash-1214 and
// .../DeepSeek-V4.1-Flash-1017 both report context 262,144 tokens. Sybil adds
// no output cap, but magpie wants a conservative max output; 32,768 is the
// value used by the other DeepSeek V4.1 Flash providers in this repo.
export const DEFAULT_LIMIT = { context: 262_144, output: 32_768 }

// Both model cards list Reasoning, Coding and Tools (no Vision). Sybil's chat
// docs document reasoning_effort as low/medium/high.
export const MODEL_CAPS = {
  [MODEL_ID_1214]: { reasoning: true, effort: true, image: false },
  [MODEL_ID_1017]: { reasoning: true, effort: true, image: false },
}

export const MODEL_NAMES = {
  [MODEL_ID_1214]: "DeepSeek V4.1 Flash 1214",
  [MODEL_ID_1017]: "DeepSeek V4.1 Flash 1017",
}

export const MODEL_EFFORTS = ["low", "medium", "high"]

export function parseModelsList(body) {
  const list = Array.isArray(body?.data) ? body.data : []
  const out = []
  for (const m of list) {
    if (!m || typeof m.id !== "string" || !m.id) continue
    const context = Number.isFinite(m.context_length) && m.context_length > 0 ? m.context_length : undefined
    out.push({
      id: m.id,
      name: MODEL_NAMES[m.id] || m.id,
      ...(context ? { context } : {}),
    })
  }
  return out
}
