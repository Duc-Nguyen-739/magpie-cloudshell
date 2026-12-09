#!/usr/bin/env bash
# test-jev.sh — self-test plugin Jev bằng mock decisions; không gọi mạng.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
command -v node >/dev/null 2>&1 || { printf 'cần node\n' >&2; exit 1; }

cd "$REPO_DIR"
node tests/jev-phase3.test.mjs
