// Xingchi Session Cache Key — gateway middleware của magpie (chạy trong moejs).
//
// Vấn đề: OpenCode gán prompt_cache_key = parentID (ID session cha gốc) cho mọi
// subagent. Nhiều subagent chạy song song dưới cùng một Leader vì thế dùng chung
// một prompt_cache_key dù lịch sử hội thoại khác nhau. Bộ chống "history
// regression / prefix rewrite" của Xingchi có thể chặn nhầm bằng HTTP 400
// (session_turn_limit_exceeded) khi các hội thoại đụng khóa trên upstream.
//
// Giải pháp: với request đi tới provider mục tiêu (mặc định `xingchi` và 3 provider
// vai `xingchi-reviewer`, `xingchi-reviewer-plan`, `xingchi-coder`), gắn
// thêm hậu tố băm của phần mở đầu hội thoại (instructions + các lượt user mở đầu)
// vào prompt_cache_key. Hậu tố này:
//   - khác nhau giữa các subagent có brief/prompt khác nhau;
//   - giữ nguyên suốt các lượt tool call của cùng một hội thoại (cache vẫn nóng);
//   - đổi hậu tố khi lịch sử mở đầu bị nén/gấp (đuôi `-epN` có sẵn trong khóa
//     cũ thì vẫn được giữ nguyên);
//   - luôn ≤ 64 ký tự, idempotent (chạy lại nhiều lần không nối đuôi chồng nhau).
//
// Không đụng body.input, instructions, model, API key hay provider khác. Lỗi bất
// kỳ thì fail-open (trả undefined để magpie gửi nguyên body như cũ).

const MOD1 = 2147483647 // 2^31 - 1 (nguyên tố)
const MOD2 = 2147483629 // nguyên tố kề dưới
const TAG_RE = /-k[0-9a-f]{16}/g
const MAX_KEY_LEN = 64
const DEFAULT_PROVIDERS = ["xingchi", "xingchi-reviewer", "xingchi-reviewer-plan", "xingchi-coder"]

function hex8(n) {
  const s = n.toString(16)
  return "00000000".slice(0, 8 - s.length) + s
}

// Băm 64 bit bằng hai phép modulo nguyên tố. Mọi tích trung gian đều < 2,8e11
// (nhỏ hơn nhiều 2^53 ≈ 9,007e15) nên số thực float64 giữ chính xác tuyệt đối,
// không cần BigInt hay Math.imul (chạy an toàn trong moejs).
export function hashOpening(text) {
  let h1 = 18658614
  let h2 = 5381
  for (let i = 0; i < text.length; i++) {
    const c = text.charCodeAt(i)
    h1 = (h1 * 131 + c) % MOD1
    h2 = (h2 * 65599 + c) % MOD2
  }
  return hex8(h1) + hex8(h2)
}

// Trích phần mở đầu hội thoại — phần không đổi qua các bước gọi tool của cùng
// một phiên (cho tới khi bị nén/cắt prefix hoặc sang epoch mới).
export function openingMaterial(body) {
  let material = ""
  if (body && typeof body.instructions === "string") {
    material = body.instructions.slice(0, 16384)
  }
  material += "\n\u0000\n"
  if (!body) return material

  const input = body.input
  if (typeof input === "string") {
    material += input.slice(0, 32768)
    return material
  }
  if (Array.isArray(input) && input.length > 0) {
    const head = []
    for (let i = 0; i < input.length && head.length < 16; i++) {
      const it = input[i]
      if (it && typeof it === "object" && (it.role === "assistant" || it.type === "function_call")) {
        break
      }
      head.push(it)
    }
    const slice = head.length > 0 ? head : input.slice(0, 4)
    const s = JSON.stringify(slice) || ""
    material += s.slice(0, 32768)
  }
  return material
}

// Ghép khóa mới, giữ nguyên đuôi epoch `-epN` nếu khóa cũ có, cắt gọn ≤ 64 ký tự.
export function composeCacheKey(orig, fp) {
  let base = typeof orig === "string" ? orig : ""
  base = base.replace(TAG_RE, "")
  if (!base) base = "xk"
  const tail = "-k" + fp
  if (base.length + tail.length <= MAX_KEY_LEN) {
    return base + tail
  }
  let epoch = ""
  const m = /-ep[^-]*$/.exec(base)
  if (m) epoch = m[0]
  const suffix = epoch + tail
  const keep = Math.max(0, Math.min(base.length, MAX_KEY_LEN - suffix.length))
  return (base.slice(0, keep) + suffix).slice(0, MAX_KEY_LEN)
}

function matchesTarget(ctx) {
  const prov = ctx && ctx.provider && typeof ctx.provider.id === "string"
    ? ctx.provider.id.trim().toLowerCase()
    : ""
  if (!prov) return false
  const opts = ctx && ctx.options && typeof ctx.options === "object" ? ctx.options : {}
  if (opts.enabled === false) return false
  const list = Array.isArray(opts.providers) ? opts.providers : DEFAULT_PROVIDERS
  for (let i = 0; i < list.length; i++) {
    if (String(list[i]).trim().toLowerCase() === prov) return true
  }
  return false
}

export function onProvider(body, ctx) {
  try {
    if (!body || typeof body !== "object") return undefined
    if (!matchesTarget(ctx)) return undefined
    if (ctx && typeof ctx.path === "string" && /\/compact\/?$/i.test(ctx.path)) return undefined
    if (!Array.isArray(body.input) && typeof body.input !== "string") return undefined

    const fp = hashOpening(openingMaterial(body))
    const next = { ...body }
    next.prompt_cache_key = composeCacheKey(body.prompt_cache_key, fp)
    return next
  } catch (e) {
    // fail-open: magpie gửi body nguyên trạng khi middleware trả undefined
    return undefined
  }
}
