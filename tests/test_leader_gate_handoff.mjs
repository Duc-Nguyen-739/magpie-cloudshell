import assert from "node:assert/strict"
import { handoffPathError, shouldResetWorkdir } from "../config/plugins/leader-gate.js"

const bad = [
  "Project root: /home/duc_nguyenvan05/spx-exception-handling\nDùng workdir này.",
  "Mở đầu\n  Project root: /home/alice/repo\n",
]
for (const prompt of bad) {
  assert.equal(typeof handoffPathError(prompt), "string", prompt)
}

const good = [
  "Project root: shell đã đứng ở đây; dùng workdir: \".\"; không dán path vào lệnh.",
  "Project root: .",
  "",
  "Không có dòng Project root.",
]
for (const prompt of good) {
  assert.equal(handoffPathError(prompt), null, prompt)
}

assert.equal(shouldResetWorkdir("/home/ubuntu"), true)
assert.equal(shouldResetWorkdir("/home/ubuntu/spx-exception-handling"), true)
assert.equal(shouldResetWorkdir("/Users/duc.a1/Desktop/agent-harness"), true)
assert.equal(shouldResetWorkdir("."), false)
assert.equal(shouldResetWorkdir("src"), false)
assert.equal(shouldResetWorkdir("/tmp"), false)
assert.equal(shouldResetWorkdir(undefined), false)
assert.equal(shouldResetWorkdir("/home/duc_nguyenvan05", "/home/duc_nguyenvan05/spx-exception-handling"), true)
assert.equal(shouldResetWorkdir("/home/duc_nguyenvan05/spx-exception-handling", "/home/duc_nguyenvan05/spx-exception-handling"), false)
assert.equal(shouldResetWorkdir("/home/duc_nguyenvan05/spx-exception-handling/.opencode", "/home/duc_nguyenvan05/spx-exception-handling"), false)
assert.equal(shouldResetWorkdir("/tmp/opencode", "/home/duc_nguyenvan05/spx-exception-handling"), false)

console.log("leader-gate handoff/cwd guard: ok")
