#!/bin/zsh
set -euo pipefail

root=${0:A:h:h}
cd "$root"
swift build --disable-sandbox -c release --product AgentTab
binary_dir=$(swift build --disable-sandbox -c release --show-bin-path)
staged="$root/.build/macos/Agent Tab.app"
iconset="$root/.build/macos/AgentTab.iconset"
app="$HOME/Applications/Agent Tab.app"
hook_dir="$HOME/.local/share/agent-tab"
rc="${ZDOTDIR:-$HOME}/.zshrc"
launcher="$HOME/.local/bin/agent-tab"

if [[ -e "$launcher" ]] && ! /usr/bin/grep -Fqs "# Agent Tab's terminal integration." "$launcher"; then
    print -u2 -r -- "Already in use: $launcher"
    exit 1
fi

mkdir -p "$staged/Contents/MacOS" "$staged/Contents/Resources" "$iconset" "$HOME/Applications" "$hook_dir" "$HOME/.local/bin"
install -m 755 "$binary_dir/AgentTab" "$staged/Contents/MacOS/AgentTab"
install -m 644 "$root/Assets/MenuIcon.png" "$staged/Contents/Resources/MenuIcon.png"
for size in 16 32 128 256 512; do
    doubled=$((size * 2))
    /usr/bin/sips -z "$size" "$size" "$root/Assets/AppIcon.png" --out "$iconset/icon_${size}x${size}.png" >/dev/null
    /usr/bin/sips -z "$doubled" "$doubled" "$root/Assets/AppIcon.png" --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
/usr/bin/iconutil -c icns "$iconset" -o "$staged/Contents/Resources/AgentTab.icns"
cat > "$staged/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>AgentTab</string>
    <key>CFBundleIdentifier</key><string>local.agent-tab</string>
    <key>CFBundleName</key><string>Agent Tab</string>
    <key>CFBundleDisplayName</key><string>Agent Tab</string>
    <key>CFBundleIconFile</key><string>AgentTab</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1.1</string>
    <key>CFBundleVersion</key><string>2</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
/usr/bin/codesign --force --sign - "$staged"
/usr/bin/codesign --verify --strict "$staged"
/usr/bin/ditto "$staged" "$app"
install -m 755 "$root/Scripts/agent-tab" "$launcher"
install -m 644 "$root/Scripts/codex.zsh" "$hook_dir/codex.zsh"

if ! /usr/bin/grep -Fqs '# >>> Agent Tab >>>' "$rc"; then
    new_rc=$(mktemp "${rc}.agent-tab.XXXXXX")
    cat > "$new_rc" <<'ZSH'
# >>> Agent Tab >>>
[[ -r "$HOME/.local/share/agent-tab/codex.zsh" ]] && source "$HOME/.local/share/agent-tab/codex.zsh"
# <<< Agent Tab <<<

ZSH
    if [[ -f "$rc" ]]; then
        /usr/bin/sed '/^# >>> Codex Status Island >>>$/,/^# <<< Codex Status Island <<</d' "$rc" >> "$new_rc"
        /bin/cat "$new_rc" > "$rc"
        /bin/unlink "$new_rc"
    else
        /bin/mv "$new_rc" "$rc"
    fi
fi

print -r -- "Installed $app and $launcher"
