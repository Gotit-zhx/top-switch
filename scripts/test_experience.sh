#!/bin/bash
# 在独立的 SwiftPM 包中运行，不启动 TopSwitch 主程序或全局监听。
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/macos_sdk.sh
package=$(mktemp -d "${TMPDIR:-/tmp}/topswitch-qa.XXXXXXXX")
trap 'rm -rf "$package"' EXIT
cp Package.swift "$package/"
cp -R Sources "$package/"
app="$package/Sources/TopSwitch"
tests=Tests/Experience
# 同文件扩展仅用于测试私有回调。产品的源代码、可见性和构建目标均不变。
cat "$tests/EventProbe.swift" >> "$package/Sources/TopSwitchCore/EventTapService.swift"
cat "$tests/RecorderProbe.swift" >> "$app/ShortcutRecorderComponents.swift"
cat "$tests/ContextMenuProbe.swift" >> "$app/AppDelegate.swift"
# 同时隔离授权窗的显示、系统信任查询和退出，验证真实的未授权入口。
sed -i "" -e 's/EventTapService/RecoveryTap/g' \
    -e 's/NSApp.terminate(nil)/RecoveryTap.didQuit = true/g' \
    -e '/NSApp.activate(ignoringOtherApps: true)/d' \
    -e 's/window.makeKeyAndOrderFront(nil)/window.layoutIfNeeded()/g' \
    -e 's/window.orderFront(nil)/window.layoutIfNeeded()/g' \
    "$app/AppDelegate.swift" "$app/PermissionOnboardingController.swift"
echo 'extension PermissionOnboardingController { var qaWindow: NSWindow? { permissionWindow } }' >> "$app/PermissionOnboardingController.swift"
cat "$tests/RecoveryProbe.swift" >> "$app/AppDelegate.swift"
echo 'extension SettingsWindowView { var qaSensitivitySection: some View { sensitivitySection } }' >> "$app/SettingsWindowView.swift"
cp "$tests/"*Scenarios.swift "$tests/main.swift" "$app/"
args=(--package-path "$package" "${sdk_args[@]}")
if [[ "${TOPSWITCH_QA_UNIVERSAL:-0}" == "1" ]]; then
    args+=(-c release --arch arm64 --arch x86_64)
fi
# 让离屏测试的通用页也包含真实版本行，不复用正式应用的标识或偏好。
info="$package/Preview.plist"
plutil -create xml1 "$info"
plutil -insert CFBundleShortVersionString -string "$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)" "$info"
swift build "${args[@]}" --product TopSwitch \
    -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker "$info"
bin="$(swift build "${args[@]}" --show-bin-path)"
verify_linked_sdk "$bin/TopSwitch"
swift scripts/generate_icon.swift "$bin/AppIcon.icns" --variants
if [[ "${TOPSWITCH_QA_UNIVERSAL:-0}" == "1" ]]; then
    for cpu in arm64 x86_64; do
        echo "==> $cpu"
        TOPSWITCH_QA_SCREENSHOTS="$PWD/.build/experience/screenshots-$cpu" arch "-$cpu" "$bin/TopSwitch"
    done
else
    TOPSWITCH_QA_SCREENSHOTS="$PWD/.build/experience/screenshots" "$bin/TopSwitch"
fi
