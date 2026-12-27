#!/usr/bin/env node
// xingchi-login.mjs — trang đăng nhập 星驰 Xingchi chạy trên máy headless
// (Cloud Shell / VPS), mở bằng trình duyệt ở laptop/điện thoại.
//
// Vì sao cần: plugin magpie-plugin-xingchi có 3 cách đăng nhập — Chrome trên
// máy chạy magpie (không dùng được trên máy headless), API key (chỉ 1 model,
// không điểm danh được), và "Xingchi 网页令牌" (access_token/refresh_token của
// panel, mở đủ model + điểm danh + hạn mức). Trang này nhận access_token /
// refresh_token từ trình duyệt đã đăng nhập xingchiapi.com rồi tự chạy
// `magpie plugin login xingchi 3` để lưu tài khoản.
//
// Cách gửi token:
//   - iPhone: Chrome iOS không chạy được tiện ích/Console và CSP của
//     xingchiapi.com chặn bookmarklet javascript:. Dùng Safari một lần với tiện
//     ích Userscripts (nếu đã cài) hoặc app Phím tắt Shortcuts.
//   - Máy tính: dán đoạn mã vào Console của DevTools trên tab xingchiapi.com.
//   - Hoặc dán JSON token thủ công.
//
// Biến môi trường:
//   XINGCHI_PAGE_KEY    token bắt buộc trong URL (?k=…) — xingchi-link.sh tự sinh
//   XINGCHI_PAGE_PORT   cổng (mặc định 3456)
//   XINGCHI_PAGE_BIND   địa chỉ bind (mặc định 0.0.0.0, để Cloud Shell chuyển tiếp)
//   XINGCHI_PAGE_TTL    phút tự tắt nếu không ai dùng (mặc định 30)
//   XINGCHI_STATE_DIR   thư mục trạng thái
//   MAGPIE_BIN          đường dẫn magpie (mặc định "magpie")
import { createServer } from "node:http"
import { spawn } from "node:child_process"
import { mkdirSync, readFileSync, writeFileSync } from "node:fs"
import { join } from "node:path"

const PORT = Number(process.env.XINGCHI_PAGE_PORT || 3456)
const BIND = process.env.XINGCHI_PAGE_BIND || "0.0.0.0"
const TOKEN = process.env.XINGCHI_PAGE_KEY || ""
const TTL_MIN = Number(process.env.XINGCHI_PAGE_TTL || 30)
const STATE = process.env.XINGCHI_STATE_DIR || join(process.env.HOME || ".", ".local/state/magpie/xingchi-signin")
const MAGPIE = process.env.MAGPIE_BIN || "magpie"
const PLUGIN_AUTH = join(process.env.HOME || ".", ".config/magpie/plugin-auth.json")

mkdirSync(STATE, { recursive: true, mode: 0o700 })

let state = {
  state: "waiting", // waiting | signing-in | done | failed
  error: "",
  account: "",
  startedAt: new Date().toISOString(),
}
const sseClients = new Set()
let lastTokens = null
let loginRunning = false
let idleTimer = null

function writeState(patch) {
  state = { ...state, ...patch }
  try {
    writeFileSync(join(STATE, "state.json"), JSON.stringify(state, null, 2), { mode: 0o600 })
  } catch {}
  broadcast({ type: "state", ...state })
}

function broadcast(message) {
  const line = `data: ${JSON.stringify(message)}\n\n`
  for (const res of sseClients) {
    try {
      res.write(line)
    } catch {}
  }
}

function send(res, code, body, type = "application/json; charset=utf-8") {
  res.writeHead(code, { "content-type": type, "cache-control": "no-store" })
  res.end(body)
}

function tokenOk(url) {
  if (!TOKEN) return true
  const given = url.searchParams.get("k") || ""
  if (given.length !== TOKEN.length) return false
  let diff = 0
  for (let i = 0; i < TOKEN.length; i++) diff |= given.charCodeAt(i) ^ TOKEN.charCodeAt(i)
  return diff === 0
}

function readBody(req, limit = 64 * 1024) {
  return new Promise((resolve, reject) => {
    let size = 0
    const chunks = []
    req.on("data", (chunk) => {
      size += chunk.length
      if (size > limit) {
        reject(new Error("body quá lớn"))
        req.destroy()
        return
      }
      chunks.push(chunk)
    })
    req.on("end", () => resolve(Buffer.concat(chunks).toString("utf8")))
    req.on("error", reject)
  })
}

// ---------------------------------------------------------------- magpie login
function runMagpie(args, stdin, timeoutMs = 120000) {
  return new Promise((resolve) => {
    const proc = spawn(MAGPIE, args, {
      stdio: ["pipe", "pipe", "pipe"],
      env: { ...process.env, NO_COLOR: "1", PATH: `${join(process.env.HOME || "", ".local/bin")}:${process.env.PATH || ""}` },
    })
    let out = ""
    const timer = setTimeout(() => {
      try { proc.kill("SIGKILL") } catch {}
      resolve({ ok: false, out: `${out}\nmagpie không trả lời sau ${Math.round(timeoutMs / 1000)} giây` })
    }, timeoutMs)
    proc.stdout.on("data", (c) => { out += c })
    proc.stderr.on("data", (c) => { out += c })
    proc.on("error", (error) => {
      clearTimeout(timer)
      resolve({ ok: false, out: `${out}\nkhông chạy được magpie: ${error.message}` })
    })
    proc.on("close", (code) => {
      clearTimeout(timer)
      resolve({ ok: code === 0, out })
    })
    proc.stdin.end(stdin)
  })
}

function cleanError(out) {
  const lines = String(out || "")
    .split("\n")
    .map((l) => l.replace(/\x1b\[[0-9;]*m/g, "").replace(/^[!\s]+/, "").trim())
    .filter(Boolean)
  for (const l of lines) {
    const m = l.match(/the sign-in failed:\s*(.+)$/i)
    if (m) return m[1].trim()
  }
  const filtered = lines.filter(
    (l) =>
      l !== ">" &&
      !/^plugin: host starts/.test(l) &&
      !/^Xingchi's own notice/.test(l) &&
      !/^Sign in anyway\?/.test(l) &&
      !/^网页 access_token/.test(l) &&
      !/^refresh_token/.test(l) &&
      !/^API key/.test(l),
  )
  return (filtered.pop() || "magpie không xác nhận đăng nhập").replace(/^magpie:\s*/, "")
}

// Chỉ coi là xong khi có phiên web (panel token / email), không phải chỉ API key.
async function signedInAccount() {
  let email = ""
  try {
    const data = JSON.parse(readFileSync(PLUGIN_AUTH, "utf8"))
    for (const [k, v] of Object.entries(data || {})) {
      if (!String(k).startsWith("xingchi")) continue
      if (!v || typeof v !== "object") continue
      const meta = v.metadata || {}
      const panel = meta.accessToken || meta.panelToken || v.panelToken || v.accessToken
      const acct = meta.email || v.accountId || ""
      if (panel || acct) {
        email = acct || email
      }
    }
  } catch {}
  const r = await runMagpie(["plugin", "list", "--json"], "", 20000)
  if (!r.ok) return email || null
  try {
    const data = JSON.parse(r.out.slice(r.out.indexOf("{")))
    for (const p of data.providers || []) {
      if ((p.spec || "").includes("magpie-plugin-xingchi") || String(p.id || "").startsWith("xingchi")) {
        if (p.signedIn === true && p.accountId) return p.accountId
      }
    }
  } catch {}
  return email || null
}

function parseTokens(body) {
  let data
  try {
    data = JSON.parse(body)
  } catch {
    data = { access_token: String(body || "").trim() }
  }
  const access = String(data.access_token || data.accessToken || data.auth_token || data.token || "").trim()
  const refresh = String(data.refresh_token || data.refreshToken || "").trim()
  let email = ""
  try {
    const user = typeof data.user === "string" ? JSON.parse(data.user) : data.user
    email = user?.email || ""
  } catch {}
  return { access, refresh, email }
}

async function doMagpieLogin(tokens) {
  if (loginRunning) return
  if (!tokens.access) {
    writeState({ state: "failed", error: "Thiếu access_token — hãy đăng nhập xingchiapi.com rồi gửi lại token." })
    return
  }
  loginRunning = true
  lastTokens = tokens
  writeState({ state: "signing-in", error: "" })
  try {
    // Phương thức 3 = "Xingchi 网页令牌": access_token, refresh_token, API key (trống = tự chọn key đã gắn nhóm).
    const stdin = `y\n${tokens.access}\n${tokens.refresh || ""}\n\n`
    const r = await runMagpie(["plugin", "login", "xingchi", "3"], stdin)
    const account = await signedInAccount()
    if (account) {
      writeState({ state: "done", account: account || tokens.email || "", error: "" })
      return
    }
    const err = cleanError(r.out)
    writeState({
      state: "failed",
      error: err.includes("API key") || err.includes("分组")
        ? `${err} — vào xingchiapi.com → API Keys, tạo key và gắn nhóm, rồi gửi lại token.`
        : err,
    })
  } catch (error) {
    writeState({ state: "failed", error: String(error?.message ?? error) })
  } finally {
    loginRunning = false
  }
}

// ------------------------------------------------------------------ HTTP + UI
const PAGE = `<!doctype html>
<html lang="vi">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Đăng nhập 星驰 Xingchi</title>
<style>
:root { color-scheme: dark; --bg:#0d1117; --panel:#161b22; --line:#30363d; --fg:#e6edf3; --muted:#8b949e; --accent:#2f81f7; --ok:#3fb950; --bad:#f85149; --warn:#d29922; }
* { box-sizing: border-box; }
body { margin:0; background:var(--bg); color:var(--fg); font-family: system-ui, -apple-system, "Segoe UI", Roboto, sans-serif; line-height:1.55; }
header { padding: 14px 18px; border-bottom: 1px solid var(--line); display:flex; align-items:center; gap:12px; flex-wrap:wrap; background: var(--panel); }
header h1 { font-size: 17px; margin:0; font-weight: 650; }
.pill { margin-left:auto; font-size: 13px; padding: 5px 11px; border-radius: 999px; border:1px solid var(--line); background:#0d1117; color:var(--muted); }
.pill.waiting { color: var(--warn); border-color: #5a4a1a; }
.pill.signing-in { color: var(--accent); border-color:#1f4f8f; }
.pill.done { color: var(--ok); border-color:#1f5c2b; }
.pill.failed { color: var(--bad); border-color:#6b2320; }
main { max-width: 860px; margin: 0 auto; padding: 18px 16px 48px; }
.banner { border:1px solid var(--line); border-radius: 10px; padding: 11px 14px; margin-bottom: 14px; font-size: 14px; background: var(--panel); }
.banner.done { border-color:#1f5c2b; background:#0d2814; }
.banner.failed { border-color:#6b2320; background:#2a1210; }
.card { border:1px solid var(--line); border-radius: 12px; padding: 14px 16px; margin-bottom: 12px; background: var(--panel); }
.card h2 { font-size: 15px; margin: 0 0 8px; }
.card p { margin: 6px 0; font-size: 14px; }
.card ol { margin: 8px 0 0; padding-left: 20px; font-size: 14px; }
.card li { margin: 4px 0; }
.small { color: var(--muted); font-size: 13px; }
.row { display:flex; gap:10px; flex-wrap:wrap; align-items:center; margin-top: 10px; }
a.btn, button { display:inline-block; padding: 9px 14px; border-radius: 8px; border:1px solid var(--line); background:#0d1117; color:var(--fg); font-size:14px; text-decoration:none; cursor:pointer; }
a.btn:hover, button:hover { border-color:#4b5563; }
a.btn.primary, button.primary { background: var(--accent); border-color: var(--accent); color:#fff; }
button:disabled { opacity:.5; cursor: default; }
code, pre { font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace; font-size: 12.5px; }
code { background:#0d1117; border:1px solid var(--line); border-radius: 4px; padding: 0 4px; }
pre { background:#0d1117; border:1px solid var(--line); border-radius: 8px; padding: 10px 12px; overflow:auto; white-space: pre-wrap; word-break: break-all; margin: 8px 0 0; }
details { margin-top: 12px; }
summary { cursor:pointer; color: var(--accent); font-size: 14px; }
textarea { width:100%; min-height: 74px; margin-top:8px; padding: 9px 10px; border-radius: 8px; border:1px solid var(--line); background:#0d1117; color:var(--fg); font-family: ui-monospace, monospace; font-size: 12.5px; }
.tag { font-size: 12px; border:1px solid var(--line); border-radius: 999px; padding: 1px 8px; color: var(--muted); }
</style>
</head>
<body>
<header>
  <h1>Đăng nhập 星驰 Xingchi</h1>
  <span id="pill" class="pill waiting">Chờ đăng nhập</span>
</header>
<main>
  <div id="banner" class="banner">Chọn cách phù hợp với thiết bị. Token chỉ đi từ trình duyệt của bạn về máy này.</div>

  <div class="card">
    <h2>iPhone — dùng Safari + tiện ích Userscripts (đang bật sẵn)</h2>
    <p class="small">Chrome trên iPhone không chạy được tiện ích hay Console, và xingchiapi.com chặn bookmarklet, nên cần mở <b>Safari một lần</b> để gửi token. Máy bạn đã bật sẵn tiện ích <b>Userscripts</b> trong Cài đặt → Safari → Phần mở rộng:</p>
    <ol>
      <li>Bấm <b>Copy userscript</b> bên dưới.</li>
      <li>Mở app <b>Userscripts</b> → bấm <b>+</b> (New Script) → dán toàn bộ mã → đặt tên <b>Xingchi magpie</b> → Save.</li>
      <li>Mở <b>Safari</b> → vào <code>https://xingchiapi.com</code> → đăng nhập tài khoản Xingchi (email/mật khẩu hoặc Continue with Linux.do). Nếu Safari hỏi quyền tiện ích cho xingchiapi.com thì chọn <b>Allow</b>.</li>
      <li>Vào dashboard (hoặc tải lại trang) — userscript tự gửi token về trang này. Quay lại trang local sẽ thấy <b>✓ Đã đăng nhập</b>; sau đó dùng Chrome bình thường.</li>
    </ol>
    <pre id="userscriptCode"></pre>
    <div class="row"><button id="copyUserscript" type="button">Copy userscript</button></div>
  </div>

  <div class="card">
    <details open>
      <summary>Máy tính (Chrome / Edge / Firefox) — dán mã vào Console</summary>
      <p class="small">Trên tab <code>xingchiapi.com/dashboard</code> đang đăng nhập: mở DevTools (<code>F12</code>) → tab <b>Console</b> → dán đoạn mã dưới đây → Enter. (Nếu Console cảnh báo, gõ <code>allow pasting</code> rồi Enter trước.)</p>
      <pre id="snippet"></pre>
      <div class="row"><button id="copySnippet" type="button">Copy đoạn mã</button></div>
    </details>
    <details>
      <summary>Dán JSON token thủ công</summary>
      <p class="small">Trên tab <code>xingchiapi.com</code>, Console chạy: <code>copy(JSON.stringify({access_token: localStorage.getItem("auth_token"), refresh_token: localStorage.getItem("refresh_token")}))</code> rồi dán kết quả vào đây.</p>
      <textarea id="manual" placeholder='{"access_token":"…","refresh_token":"…"}' spellcheck="false"></textarea>
      <div class="row"><button id="sendManual" type="button">Gửi token</button></div>
    </details>
  </div>
</main>
<script>
const K = new URLSearchParams(location.search).get('k') || '';
const tokenUrl = location.origin + '/token?k=' + encodeURIComponent(K);
const userscriptCode = [
  '// ==UserScript==',
  '// @name         Xingchi -> magpie',
  '// @namespace    magpie.xingchi.login',
  '// @version      1.0',
  '// @description  Gửi phiên đăng nhập xingchiapi.com cho magpie',
  '// @match        https://xingchiapi.com/*',
  '// @match        https://api.xingchiapi.com/*',
  '// @run-at       document-idle',
  '// @grant        none',
  '// ==/UserScript==',
  '(function () {',
  '  var g = function (k) { return localStorage.getItem(k); };',
  '  var access = g("auth_token");',
  '  if (!access) return;',
  '  if (sessionStorage.getItem("__magpie_xingchi_sent") === access) return;',
  '  var d = { access_token: access, refresh_token: g("refresh_token") || "", user: g("auth_user") || "", expiresAt: g("token_expires_at") || "" };',
  '  fetch(' + JSON.stringify(tokenUrl) + ', { method: "POST", mode: "no-cors", headers: { "Content-Type": "text/plain" }, body: JSON.stringify(d) })',
  '    .then(function () { sessionStorage.setItem("__magpie_xingchi_sent", access); })',
  '    .catch(function () {});',
  '})();',
].join('\\n');
const consoleCode = [
  '(function(){',
  '  var g = function(k){ return localStorage.getItem(k); };',
  '  var d = { access_token: g("auth_token"), refresh_token: g("refresh_token"), user: g("auth_user"), expiresAt: g("token_expires_at") };',
  '  if (!d.access_token) { alert("Chưa đăng nhập xingchiapi.com hoặc chưa có auth_token"); return; }',
  '  fetch(' + JSON.stringify(tokenUrl) + ', { method: "POST", mode: "no-cors", headers: { "Content-Type": "text/plain" }, body: JSON.stringify(d) })',
  '    .then(function(){ alert("Đã gửi phiên đăng nhập cho magpie! Quay lại trang magpie để xem kết quả."); },',
  '          function(e){ alert("Lỗi gửi: " + e); });',
  '})();',
].join('\\n');
document.getElementById('userscriptCode').textContent = userscriptCode;
document.getElementById('snippet').textContent = consoleCode;
const pill = document.getElementById('pill');
const banner = document.getElementById('banner');
const STATUS = {
  waiting: ['Chờ đăng nhập', 'Chọn cách phù hợp với thiết bị. Token chỉ đi từ trình duyệt của bạn về máy này.'],
  'signing-in': ['Đang lưu tài khoản…', 'Đã nhận phiên đăng nhập — đang lưu vào magpie…'],
  done: ['Đã đăng nhập', '✓ Đăng nhập thành công! Tài khoản đã được lưu vào magpie. Có thể đóng trang này.'],
  failed: ['Lỗi đăng nhập', 'Đăng nhập chưa xong.'],
};
let lastKey = '';
function render(s) {
  const key = s.state + '|' + (s.error || '') + '|' + (s.account || '');
  if (key === lastKey) return;
  lastKey = key;
  const [p, b] = STATUS[s.state] || ['', ''];
  pill.className = 'pill ' + s.state;
  pill.textContent = p;
  banner.className = 'banner ' + (s.state === 'done' ? 'done' : s.state === 'failed' ? 'failed' : '');
  banner.textContent = s.state === 'done' && s.account
    ? '✓ Đăng nhập thành công — tài khoản ' + s.account + ' đã được lưu vào magpie. Có thể đóng trang này.'
    : s.error ? (b + ' ' + s.error) : b;
}
async function copyText(text, btn) {
  try { await navigator.clipboard.writeText(text); btn.textContent = 'Đã copy ✓'; setTimeout(() => { btn.textContent = btn.dataset.label; }, 1500); }
  catch { alert('Không copy tự động được — chọn và copy thủ công.'); }
}
for (const id of ['copyUserscript', 'copySnippet']) {
  const btn = document.getElementById(id);
  btn.dataset.label = btn.textContent;
  btn.onclick = () => copyText(id === 'copyUserscript' ? userscriptCode : consoleCode, btn);
}
async function post(path, body, raw) {
  try {
    const res = await fetch(path + '?k=' + encodeURIComponent(K), {
      method: 'POST',
      headers: { 'content-type': raw ? 'text/plain' : 'application/json' },
      body: raw ? body : JSON.stringify(body || {}),
    });
    return await res.json().catch(() => ({}));
  } catch (e) { return { ok: false, error: String(e) }; }
}
document.getElementById('sendManual').onclick = async () => {
  const v = document.getElementById('manual').value.trim();
  if (!v) return;
  const r = await post('/token', v, true);
  if (r && r.ok === false && r.error) alert(r.error);
};
const es = new EventSource('/events?k=' + encodeURIComponent(K));
es.onmessage = (ev) => {
  let m; try { m = JSON.parse(ev.data); } catch { return; }
  if (m.type === 'state') render(m);
};
es.onerror = () => {};
fetch('/status?k=' + encodeURIComponent(K)).then(r => r.json()).then(render).catch(() => {});
</script>
</body>
</html>`

const server = createServer(async (req, res) => {
  try {
    const url = new URL(req.url || "/", `http://127.0.0.1:${PORT}`)
    if (url.pathname === "/healthz") return send(res, 200, "ok", "text/plain; charset=utf-8")
    if (!tokenOk(url)) return send(res, 403, JSON.stringify({ error: "forbidden" }))
    if (req.method === "GET" && url.pathname === "/") {
      return send(res, 200, PAGE, "text/html; charset=utf-8")
    }
    if (req.method === "GET" && url.pathname === "/events") {
      res.writeHead(200, {
        "content-type": "text/event-stream; charset=utf-8",
        "cache-control": "no-store",
        connection: "keep-alive",
      })
      res.write(": connected\n\n")
      sseClients.add(res)
      res.write(`data: ${JSON.stringify({ type: "state", ...state })}\n\n`)
      req.on("close", () => sseClients.delete(res))
      return
    }
    if (req.method === "GET" && url.pathname === "/status") {
      return send(res, 200, JSON.stringify(state))
    }
    if (req.method === "POST" && url.pathname === "/token") {
      const body = await readBody(req)
      const tokens = parseTokens(body)
      if (!tokens.access) {
        return send(res, 400, JSON.stringify({ ok: false, error: "Thiếu access_token" }))
      }
      if (loginRunning) return send(res, 200, JSON.stringify({ ok: true, busy: true }))
      // trả lời ngay cho bookmarklet/Shortcuts (no-cors); login chạy nền
      res.writeHead(200, { "content-type": "text/plain; charset=utf-8", "cache-control": "no-store" })
      res.end("ok")
      doMagpieLogin(tokens).catch(() => {})
      return
    }
    if (req.method === "POST" && url.pathname === "/retry") {
      if (!loginRunning && lastTokens) {
        doMagpieLogin(lastTokens).catch(() => {})
        return send(res, 200, JSON.stringify({ ok: true }))
      }
      return send(res, 200, JSON.stringify({ ok: false }))
    }
    return send(res, 404, JSON.stringify({ error: "not found" }))
  } catch (error) {
    return send(res, 500, JSON.stringify({ error: String(error?.message ?? error) }))
  }
})

function resetIdle() {
  if (idleTimer) clearTimeout(idleTimer)
  idleTimer = setTimeout(() => {
    if (state.state !== "done") {
      writeState({ state: "failed", error: `Hết ${TTL_MIN} phút chưa đăng nhập — chạy lại script để mở phiên mới.` })
    }
    try { server.close() } catch {}
    process.exit(0)
  }, TTL_MIN * 60 * 1000)
  idleTimer.unref?.()
}

process.on("SIGTERM", () => process.exit(0))
process.on("SIGINT", () => process.exit(0))

server.listen(PORT, BIND, () => {
  resetIdle()
  writeState({ state: "waiting", error: "", account: "" })
})
