#!/usr/bin/env bash
# finish.sh — bước cuối sau khi đã đăng nhập provider:
# cấu hình magpie, giá/context/output/efforts theo model, tạo group còn thiếu,
# trỏ agent vào group/leader, đặt settings giao diện OpenChamber, rồi kiểm tra.
# MCP do scripts/setup-opencode.sh gọi scripts/setup-mcp.sh khi cài.
#
#   bash scripts/finish.sh
#
# Chạy lại bất cứ lúc nào: setup-groups.sh không --force nên chỉ tạo group còn thiếu;
# các bước đồng bộ provider của finish.sh không ghi đè key hay ladder group đã sửa.
set -uo pipefail

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"

printf '\n\033[1m1/6 · cấu hình magpie (settings, trạng thái provider)\033[0m\n'
bash "$REPO_DIR/scripts/setup-settings.sh"

if [ -f "$REPO_DIR/scripts/setup-xingchi-role-providers.sh" ]; then
  bash "$REPO_DIR/scripts/setup-xingchi-role-providers.sh" || true
fi
if [ -f "$REPO_DIR/scripts/setup-xingchi-cache-key.sh" ]; then
  bash "$REPO_DIR/scripts/setup-xingchi-cache-key.sh" || true
fi

printf '\n\033[1m2/6 · cài đặt theo model + provider FreePi (giá, context/output, queue)\033[0m\n'
bash "$REPO_DIR/scripts/setup-model-settings.sh"

printf '\n\033[1m3/6 · routing group (chỉ tạo group còn thiếu)\033[0m\n'
# Không dùng --force: model trong group do người dùng tự chọn; finish.sh chỉ
# tạo group còn thiếu, không reset ladder đã sửa.
bash "$REPO_DIR/scripts/setup-groups.sh"

printf '\n\033[1m4/6 · agent\033[0m\n'
bash "$REPO_DIR/scripts/setup-agents.sh"
if [ -x "$REPO_DIR/scripts/disable-rtk.sh" ]; then
  bash "$REPO_DIR/scripts/disable-rtk.sh" || true
fi

printf '\n\033[1m5/6 · settings giao diện OpenChamber\033[0m\n'
bash "$REPO_DIR/scripts/setup-openchamber.sh"

printf '\n\033[1m6/6 · kiểm tra\033[0m\n'
bash "$REPO_DIR/scripts/doctor.sh"
