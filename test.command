#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
sdk_ver="$(xcrun --sdk macosx --show-sdk-version)"
target_triple="arm64-apple-macosx${sdk_ver}"
cache="${BUILD_CACHE:-$PWD/.build}/modules"
mkdir -p "$cache"
temporary="$(mktemp -d)"
trap 'rm -rf "$temporary"' EXIT
[[ $(grep -h 'statusItem(withLength:' Sources/*.swift | wc -l | tr -d ' ') == 1 ]] || { echo "菜单栏项数量不符"; exit 1; }
xcrun clang -fobjc-arc -fblocks -target "$target_triple" -c Bridge/Visibility.m -o "$temporary/router.o"
xcrun swiftc -swift-version 5 -target "$target_triple" -module-cache-path "${cache:A}" \
    -import-objc-header Bridge/Visibility.h "$temporary/router.o" -framework ApplicationServices \
    Sources/{Artwork,Logic,Model,MenuBar,Shortcut,Drawer}.swift Tests/Checks.swift -o "$temporary/checks"
"$temporary/checks"
