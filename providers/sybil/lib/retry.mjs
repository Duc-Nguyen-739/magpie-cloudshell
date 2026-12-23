// Error-recovery policy around api.hub.sybil.com /v1 calls. Sybil documents
// OpenRouter-shaped error bodies ({ error: { code, message, metadata } }) and
// 429/502/503/504 as transient. magpie does its own account-level failover, so
// this layer only retries what a retry can fix (transport hiccups, transient
// 429/5xx) and surfaces everything else untouched.

const sleep = (ms) => new Promise((r) => setTimeout(r, ms))

const DEFAULT_ATTEMPTS = 3

export async function withUpstreamRetries(run, { sleepImpl = sleep, attempts = DEFAULT_ATTEMPTS } = {}) {
  for (let attempt = 1; ; attempt++) {
    let res
    try {
      res = await run()
    } catch (e) {
      // Transport errors: one quick retry, then surface.
      if (attempt < 2) {
        await sleepImpl(500)
        continue
      }
      throw e
    }
    // 401/402/403 are account states (bad key, no credits, billing hold) —
    // never retried here, magpie must see them. Retry transient 429 and 5xx.
    if (res.status !== 429 && res.status < 500) return res
    if (attempt >= attempts) return res
    await sleepImpl(Math.min(2_000, 400 * attempt))
  }
}
