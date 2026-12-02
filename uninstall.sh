#!/bin/bash
# 卸载 DeepSeek MenuBar：停止服务、移除两个 LaunchAgent 与应用本体
set -euo pipefail

APP="/Applications/DeepSeek MenuBar.app"
APP_LABEL="cn.handyplus.deepseek-menubar"
SERVICE_LABEL="cn.handyplus.dsh-web"
UID_NUM="$(id -u)"

echo "==> 停止 dsh web"
launchctl bootout "gui/$UID_NUM/$SERVICE_LABEL" 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/$SERVICE_LABEL.plist"

echo "==> 停止并移除应用自启"
launchctl bootout "gui/$UID_NUM/$APP_LABEL" 2>/dev/null || true
launchctl disable "gui/$UID_NUM/$APP_LABEL" 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/$APP_LABEL.plist"

echo "==> 移除应用"
pkill -x DeepSeekMenuBar 2>/dev/null || true
sleep 0.3
rm -rf "$APP"

echo "==> 完成（日志保留在 ~/.dsh/logs）"
