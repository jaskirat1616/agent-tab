#!/bin/zsh
set -euo pipefail

root=${0:A:h:h}
build_dir="$root/.build/ios"
app="$build_dir/Codex Island Demo.app"
mkdir -p "$app"
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
xcrun --sdk iphonesimulator swiftc \
    -sdk "$sdk" -target "$(uname -m)-apple-ios17.0-simulator" \
    -module-cache-path "$build_dir/ModuleCache" -module-name CodexIslandDemo -O \
    "$root"/Sources/AgentIslandUI/*.swift "$root/AppleDemo/CodexIslandDemo.swift" \
    -o "$app/CodexIslandDemo"
/bin/cp "$root/AppleDemo/Info.plist" "$app/Info.plist"
/usr/bin/codesign --force --sign - "$app"
print -r -- "$app"
