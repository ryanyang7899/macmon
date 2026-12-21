#!/bin/bash
# 打包 macmon 菜单栏 App 为可分发 .app (ad-hoc 签名)
# 用法: ./build-app.sh
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="Macmon"
BUNDLE_ID="com.macmon.app"
VERSION="0.1.8"
ICON_PATH="$(pwd)/Resources/AppIcon.icns"

# ---- 链接器 SDK 版本戳 ----
# Xcode 27 起 SwiftPM 默认的 Swift Build 引擎链接时, 会把部署目标写进
# LC_BUILD_VERSION 的 sdk 字段 (例如 sdk 13.0), 而不是真正编译时用的 SDK 版本。
# macOS 用这个字段做 linked-on-or-after 判断: 记录成旧 SDK 的 App 会被当作
# macOS 13 时代的老 App —— 拿不到 macOS 27 的新外观 (菜单栏弹窗仍是旧的
# 5pt 圆角、旧控件样式, 而 macOS 27 的窗口圆角是 17pt, 内容会贴到圆角上)。
# 这里把真实 SDK 版本显式交给链接器, 构建后再校验一遍。
SDK_VERSION="$(xcrun --sdk macosx --show-sdk-version)"
MIN_OS="$(sed -En 's/.*\.macOS\(\.v([0-9]+).*/\1.0/p' Package.swift | head -1)"
: "${MIN_OS:=13.0}"
SWIFT_LINK_FLAGS=(
    -Xswiftc -Xlinker -Xswiftc -platform_version
    -Xswiftc -Xlinker -Xswiftc macos
    -Xswiftc -Xlinker -Xswiftc "$MIN_OS"
    -Xswiftc -Xlinker -Xswiftc "$SDK_VERSION"
)

echo "==> 构建 release (含 macmonapp, SDK $SDK_VERSION, 最低系统 $MIN_OS)"
swift build -c release "${SWIFT_LINK_FLAGS[@]}"

echo "==> 校验二进制记录的 SDK 版本"
for bin in .build/release/macmonapp .build/release/macmon .build/release/macmonhelper; do
    recorded="$(vtool -show-build "$bin" | awk '/^ *sdk /{print $2; exit}')"
    if [[ "$recorded" != "$SDK_VERSION" ]]; then
        echo "❌ $bin 记录的 SDK 版本是 $recorded (期望 $SDK_VERSION): macOS 会把它当旧 SDK App, 无法应用 macOS 27 外观" >&2
        exit 1
    fi
done

# CLI agent 统一签名标识: root 的风扇控制 helper 只接受标识 com.macmon.app 的
# 对端, SwiftPM 默认的 macmon-<hash> 会被系统在建立 XPC 连接时拒绝。
# (install-agent.sh 也会再签一次, 这里签是为了让 release 产物直接可用)
echo "==> 重签名 CLI agent"
codesign --force --sign - --identifier com.macmon.app .build/release/macmon

echo "==> 组装 .app bundle"
APP_DIR="dist/$APP_NAME.app"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS"

cp .build/release/macmonapp "$APP_DIR/Contents/MacOS/$APP_NAME"

if [[ -f "$ICON_PATH" ]]; then
    mkdir -p "$APP_DIR/Contents/Resources"
    cp "$ICON_PATH" "$APP_DIR/Contents/Resources/AppIcon.icns"
fi

# 风扇控制 helper: root LaunchDaemon 二进制 + 安装/卸载脚本
# (二进制放 Contents/Library/PrivilegedHelperTools, 与 SMJobBless 约定一致)
echo "==> 打包风扇控制 helper"
HELPER_LABEL="com.macmon.app.helper"
mkdir -p "$APP_DIR/Contents/Library/PrivilegedHelperTools"
cp .build/release/macmonhelper "$APP_DIR/Contents/Library/PrivilegedHelperTools/$HELPER_LABEL"
cp Resources/helper/"$HELPER_LABEL".plist "$APP_DIR/Contents/Resources/"
cp Resources/helper/install-helper.sh Resources/helper/uninstall-helper.sh "$APP_DIR/Contents/Resources/"
chmod +x "$APP_DIR/Contents/Resources/install-helper.sh" "$APP_DIR/Contents/Resources/uninstall-helper.sh"

cat > "$APP_DIR/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundleDisplayName</key>
    <string>$APP_NAME</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundleExecutable</key>
    <string>$APP_NAME</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleVersion</key>
    <string>$VERSION</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticTermination</key>
    <false/>
    <!-- 内网服务器走 http 明文 (Tailscale), 必须豁免 ATS 否则 URLSession 拒绝连接 -->
    <key>NSAppTransportSecurity</key>
    <dict>
        <key>NSAllowsArbitraryLoads</key>
        <true/>
    </dict>
</dict>
</plist>
PLIST

echo "==> ad-hoc 签名"
codesign --force --deep --sign - "$APP_DIR"

echo "==> 制作 DMG (含 Applications 快捷方式 + 挂载盘图标)"
DMG_DIR="dist/dmg-staging"
DMG_PATH="dist/$APP_NAME-$VERSION.dmg"
rm -rf "$DMG_DIR"
mkdir -p "$DMG_DIR"
cp -R "$APP_DIR" "$DMG_DIR/"
ln -sf /Applications "$DMG_DIR/Applications"
# 挂载盘图标: .VolumeIcon.icns; custom icon 标志位需在挂载的卷根上设置
cp Resources/AppIcon.icns "$DMG_DIR/.VolumeIcon.icns"
rm -f "$DMG_PATH" dist/dmg-tmp.dmg
hdiutil create -volname "$APP_NAME" -srcfolder "$DMG_DIR" -ov -format UDRW dist/dmg-tmp.dmg > /dev/null
MNT=$(mktemp -d)
hdiutil attach dist/dmg-tmp.dmg -mountpoint "$MNT" -nobrowse -quiet
SetFile -a C "$MNT"
hdiutil detach "$MNT" -quiet
hdiutil convert dist/dmg-tmp.dmg -format UDZO -o "$DMG_PATH" > /dev/null
rm -rf "$DMG_DIR" dist/dmg-tmp.dmg "$MNT"

echo ""
echo "✅ 打包完成: $APP_DIR"
echo "   DMG:        $DMG_PATH"
echo "   本机运行:   open $APP_DIR"
echo "   分发给他人: 上传 DMG; 对方首次需右键->打开 (或先执行 xattr -dr com.apple.quarantine)"
