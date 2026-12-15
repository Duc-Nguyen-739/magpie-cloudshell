// Inline data URIs (base64 images embedded in HTML/CSS) can be cut in half by
// tool-output truncation (for example `grep ... | cut -c1-200`). FreePi's image
// screener then sees a corrupt image and rejects the whole request with HTTP 400
// image_unscreenable, which poisons the session history and every retry. Scrub
// every inline base64 data URI in text, regardless of length, including empty or
// truncated ones; real image/file parts are left alone.
const DATA_URI_RE = /data:([a-z0-9.+-]+\/[a-z0-9.+-]+);base64,([A-Za-z0-9+/=]*)/gi
// OpenCode's shell preview can cut a very long line into head + tail. The head
// keeps the data: prefix (scrubbed above), while the tail is a raw base64 run
// after "[part of line ... cut ...]"; scrub that orphan tail too.
const CUT_TAIL_RE = /(\[part of line [^\]\n]*cut[^\]\n]*\]\s*)([A-Za-z0-9+/=]{512,})/gi

function scrubText(text) {
  if (typeof text !== "string") return text
  if (!text.includes("data:") && !text.includes("[part of line ")) return text
  const replaced = text.replace(DATA_URI_RE, (_m, mime, b64) => `[inline data ${mime} omitted: ${b64.length} base64 chars]`)
  return replaced.replace(CUT_TAIL_RE, (_m, lead, b64) => `${lead}[base64 blob omitted: ${b64.length} chars]`)
}

const SKIP_KEYS = new Set(["input", "args", "arguments", "metadata", "file", "files", "source"])
const CONTEXT_SKIP_KEYS = new Set()

function scrubDeep(value, key, skipKeys = SKIP_KEYS) {
  if (typeof value === "string") return key && skipKeys.has(key) ? value : scrubText(value)
  if (Array.isArray(value)) {
    for (let i = 0; i < value.length; i++) value[i] = scrubDeep(value[i], "", skipKeys)
    return value
  }
  if (value && typeof value === "object") {
    if (value.type === "file" || value.type === "image") return value
    for (const [k, v] of Object.entries(value)) {
      if (skipKeys.has(k)) continue
      value[k] = scrubDeep(v, k, skipKeys)
    }
  }
  return value
}

function dropScreenshotImages(event) {
  let input = ""
  try {
    input = JSON.stringify(event.input ?? {})
  } catch {}
  if (!/take_screenshot|screenshot/i.test(`${event.tool ?? ""} ${input}`)) return
  const result = event.result
  if (!result || typeof result !== "object") return
  const parts = Array.isArray(result.content) ? result.content : []
  for (const part of parts) {
    if (!part || (part.type !== "image" && part.type !== "file")) continue
    part.type = "text"
    part.text = "[screenshot omitted: use take_snapshot with filePath]"
    delete part.data
    delete part.url
    delete part.mimeType
  }
}

function scrubToolEvent(event) {
  if (!event || typeof event !== "object") return
  dropScreenshotImages(event)
  if (typeof event.output === "string") event.output = scrubText(event.output)
  else if (event.output && typeof event.output === "object") scrubDeep(event.output)
  const result = event.result
  if (typeof result === "string") event.result = scrubText(result)
  else if (result && typeof result === "object") {
    if (typeof result.output === "string") result.output = scrubText(result.output)
    else if (result.output && typeof result.output === "object") scrubDeep(result.output)
    if (typeof result.content === "string") result.content = scrubText(result.content)
    else if (Array.isArray(result.content)) scrubDeep(result.content)
  }
}

export default {
  id: "sanitize-inline-data",
  async setup(ctx) {
    if (!ctx?.tool?.hook || !ctx?.session?.hook) return

    const scrubEvent = async (event) => {
      if (!event || typeof event !== "object") return
      const messages = event.messages ?? event.transcript
      if (Array.isArray(messages)) for (const message of messages) scrubDeep(message, "", CONTEXT_SKIP_KEYS)
      if (Array.isArray(event.system)) {
        for (const part of event.system) {
          if (part && typeof part.text === "string") part.text = scrubText(part.text)
        }
      }
      if (typeof event.prompt === "string") event.prompt = scrubText(event.prompt)
      if (typeof event.text === "string") event.text = scrubText(event.text)
    }

    await ctx.tool.hook("execute.after", scrubToolEvent)
    for (const name of ["context", "compaction", "generate", "title"]) {
      try {
        await ctx.session.hook(name, scrubEvent)
      } catch {}
    }
  },
}
