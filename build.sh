#!/bin/bash
# 构建并安装 DeepSeekMenuBar.app（DeepSeek MenuBar 菜单栏应用，自包含）
set -euo pipefail

SRC="$(cd "$(dirname "$0")" && pwd)"
APP="/Applications/DeepSeek MenuBar.app"
LABEL="cn.handyplus.deepseek-menubar"
UID_NUM="$(id -u)"

WORK="$(mktemp -d /var/folders/*/T/dsmb-build.XXXXXX 2>/dev/null || mktemp -d)"
case "$WORK" in
  /var/folders/*|/tmp/*) ;;
  *) echo "临时目录异常: $WORK" >&2; exit 1 ;;
esac
trap 'rm -rf "$WORK"' EXIT

BUNDLE="$WORK/DeepSeek MenuBar.app"
mkdir -p "$BUNDLE/Contents/MacOS" "$BUNDLE/Contents/Resources"

echo "==> 编译"
swiftc -O -o "$BUNDLE/Contents/MacOS/DeepSeekMenuBar" "$SRC/Sources/main.swift"

echo "==> 组装 bundle"
cp "$SRC/Info.plist" "$BUNDLE/Contents/Info.plist"
cp "$SRC/Resources/AppIcon.icns" "$BUNDLE/Contents/Resources/AppIcon.icns"
cp "$SRC/Resources/menu-on.png" "$BUNDLE/Contents/Resources/menu-on.png"
cp "$SRC/Resources/menu-off.png" "$BUNDLE/Contents/Resources/menu-off.png"
plutil -lint "$BUNDLE/Contents/Info.plist" >/dev/null

echo "==> 签名"
codesign --force --deep --sign - "$BUNDLE"
codesign --verify --strict "$BUNDLE"

echo "==> 替换 $APP"
launchctl bootout "gui/$UID_NUM/$LABEL" 2>/dev/null || true
pkill -x DeepSeekMenuBar 2>/dev/null || true
# 等旧进程完全退出再覆盖 bundle
for i in 1 2 3 4 5; do
  pgrep -x DeepSeekMenuBar > /dev/null 2>&1 || break
  sleep 0.5
done
rm -rf "$APP"
cp -R "$BUNDLE" "$APP"

echo "==> 注册登录自启"
mkdir -p "$HOME/Library/LaunchAgents"
cat > "$HOME/Library/LaunchAgents/$LABEL.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>$LABEL</string>
	<key>ProgramArguments</key>
	<array>
		<string>$APP/Contents/MacOS/DeepSeekMenuBar</string>
	</array>
	<key>RunAtLoad</key>
	<true/>
	<key>KeepAlive</key>
	<false/>
</dict>
</plist>
PLIST
plutil -lint "$HOME/Library/LaunchAgents/$LABEL.plist" >/dev/null
launchctl enable "gui/$UID_NUM/$LABEL"
launchctl bootstrap "gui/$UID_NUM" "$HOME/Library/LaunchAgents/$LABEL.plist"

echo "==> 完成: $APP"
