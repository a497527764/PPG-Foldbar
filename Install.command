#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
if [[ "$(/usr/bin/uname -s)" != Darwin || "$(/usr/bin/sw_vers -productVersion)" != 27.* ]]; then
    echo "此应用仅适用于运行 macOS 27 的 Apple 芯片 Mac。"
    exit 2
fi
sdk_ver="$(xcrun --sdk macosx --show-sdk-version)"
target_triple="arm64-apple-macosx${sdk_ver}"
# macOS 27 MenuBarAgent only resolves third-party bundle IDs for VisibilityRestriction
# when the app resides in /Applications (not ~/Applications or Documents).
folder="/Applications"
target="$folder/PP FoldBar.app"
if [[ -L "$target" ]] || { [[ -e "$target" ]] && [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$target/Contents/Info.plist")" != local.pp.FoldBar ]]; }; then
    echo "目标是链接或其他同名应用，未改动。"
    exit 2
fi
work="$(mktemp -d "${TMPDIR:-/tmp}/PPFoldBar-install.XXXXXXXX")"
trap 'if [[ ! -e "$work/previous" ]]; then rm -rf "$work"; else echo "已保留旧版 $work/previous"; fi' EXIT
export BUILD_CACHE="$PWD/.build" OUTPUT_DIR="$PWD/build"
echo "1/3  正在检查收纳规则、浮栏位置和系统接口（SDK ${sdk_ver}）…"
/bin/zsh ./test.command
echo "2/3  正在本机编译并验证签名…"
/bin/zsh ./build.command
xcrun swiftc -swift-version 5 -target "$target_triple" -module-cache-path "$BUILD_CACHE/modules" Tools/Instance.swift -o "$work/instance"
echo "3/3  正在安装到 /Applications/PP FoldBar.app …"
if [[ -d "$target" ]]; then
    backups="$HOME/Library/Application Support/PPFoldBar/Backups"
    mkdir -p "$backups"
    backup="$backups/PPFoldBar-$(date +%Y%m%d-%H%M%S)-$$.zip"
    ditto -c -k --keepParent "$target" "$backup"
    unzip -tq "$backup"
    echo "原应用备份在 $backup"
fi
"$work/instance" quit "$target" || true
pkill -x PPFoldBar 2>/dev/null || true
sleep 0.5
if [[ -d "$target" ]]; then mv "$target" "$work/previous"; fi
if ditto "$OUTPUT_DIR/PP FoldBar.app" "$target" && codesign --verify --strict "$target" &&
   /usr/bin/open "$target" && sleep 3 && "$work/instance" running "$target"; then
    if [[ -d "$work/previous" ]]; then rm -rf "$work/previous"; fi
    echo "PP FoldBar 1.4 已安装并启动在 $target"
else
    echo "启动检查未通过，正在还原。"
    "$work/instance" quit "$target" || true
    if [[ -d "$target" ]]; then mv "$target" "$work/failed"; fi
    if [[ -d "$work/previous" ]]; then
        mv "$work/previous" "$target"
        /usr/bin/open "$target"
    fi
    exit 1
fi
