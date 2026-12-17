#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
# The build is independent of Xcode projects or third-party packages.
sdk_ver="$(xcrun --sdk macosx --show-sdk-version)"
target_triple="arm64-apple-macosx${sdk_ver}"
base="$PWD"
out="${OUTPUT_DIR:-$base/build}"
cache="${BUILD_CACHE:-$base/.build}"
mkdir -p "$out" "$cache/modules"
stage="$(mktemp -d "$cache/PPFoldBar.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/PP FoldBar.app"
swift_cache="$cache/modules"
opts=(-swift-version 5 -target "$target_triple" -module-cache-path "${swift_cache:A}")
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
plutil -lint Info.plist
cp Info.plist "$app/Contents"
xcrun swiftc "${opts[@]}" Sources/Artwork.swift Tools/Icon.swift -o "$stage/icon"
"$stage/icon" "$app/Contents/Resources/FoldBar.icns"
xcrun clang -fobjc-arc -fblocks -target "$target_triple" -c Bridge/Visibility.m -o "$stage/router.o"
xcrun swiftc "${opts[@]}" -import-objc-header Bridge/Visibility.h "$stage/router.o" -framework ApplicationServices -O -whole-module-optimization -module-name PPFoldBar Sources/*.swift -o "$app/Contents/MacOS/PPFoldBar"
sign_id="$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Apple Development|Developer ID Application/{print $2; exit}')"
if [[ -z "$sign_id" ]]; then sign_id="-"; fi
codesign --force --sign "$sign_id" --options runtime --timestamp=none "$app"
codesign --verify --deep --strict --verbose=2 "$app"
candidate="$(mktemp -d "$out/temp.XXXXXXXX")"
ditto "$app" "$candidate/PP FoldBar.app"
codesign --verify --deep --strict "$candidate/PP FoldBar.app"
if [[ -e "$out/PP FoldBar.app" ]]; then
    if [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$out/PP FoldBar.app/Contents/Info.plist")" != local.pp.FoldBar ]]; then
        echo "同名文件已存在，未覆盖。"
        exit 2
    fi
    mv "$out/PP FoldBar.app" "$candidate/previous.app"
fi
if ! mv "$candidate/PP FoldBar.app" "$out/PP FoldBar.app"; then
    [[ ! -d "$candidate/previous.app" ]] || mv "$candidate/previous.app" "$out/PP FoldBar.app"
    exit 1
fi
rm -rf "$candidate"
codesign --verify --deep --strict "$out/PP FoldBar.app"
echo "已构建 $out/PP FoldBar.app"
