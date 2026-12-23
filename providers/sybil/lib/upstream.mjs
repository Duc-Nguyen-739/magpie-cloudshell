// Sybil upstream contract: constants, headers, key auth.
// Sybil (https://sybil.com) is an OpenAI-compatible API at
// https://api.hub.sybil.com/v1. Authentication is a Bearer API key created at
// https://sybil.com/keys. GET /v1/models is public; chat endpoints return 401
// with an OpenRouter-shaped error body when the key is missing or invalid.
// Probed 2026-12-23.

export const BASE = "https://api.hub.sybil.com"

// The key format Sybil issues is not documented; accept anything non-empty
// and let the server be the judge (its 401 body says invalid_api_key).
export function isValidKeyShape(key) {
  return typeof key === "string" && key.trim().length > 0
}

export function authHeaders(key) {
  const h = {
    "content-type": "application/json",
  }
  if (key) h.authorization = `Bearer ${key}`
  return h
}

async function readJson(res) {
  const text = await res.text()
  try {
    return text ? JSON.parse(text) : null
  } catch {
    return null
  }
}

export async function getJson(url, headers, { fetchImpl = fetch, signal } = {}) {
  const res = await fetchImpl(url, { headers, signal })
  return { status: res.status, body: await readJson(res) }
}

export async function postJson(url, body, { fetchImpl = fetch, signal, headers } = {}) {
  const res = await fetchImpl(url, {
    method: "POST",
    headers: { ...headers },
    body: JSON.stringify(body),
    signal,
  })
  return { status: res.status, body: await readJson(res) }
}
