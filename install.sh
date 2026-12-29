#!/bin/bash
# Builds capslight and starts it now and at every login.
set -euo pipefail
cd "$(dirname "$0")"
LABEL=io.github.heyitsr1.capslight
BIN="$HOME/.local/bin/capslight"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LOG="$HOME/Library/Logs/capslight.log"

command -v swiftc >/dev/null || { echo "Swift is missing. Run: xcode-select --install"; exit 1; }
[ -f "$HOME/.t3/userdata/statev2.sqlite" ] || echo "Warning: no T3 Code database at ~/.t3/userdata/statev2.sqlite. The light will stay off until there is one."

mkdir -p "$HOME/.local/bin" "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
BUILD="$(mktemp -d)"; trap 'rm -rf "$BUILD"' EXIT
swiftc -O main.swift -o "$BUILD/capslight"
launchctl bootout "gui/$UID/$LABEL" 2>/dev/null || true
mv -f "$BUILD/capslight" "$BIN"
cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>$LABEL</string>
<key>ProgramArguments</key><array><string>$BIN</string></array>
<key>RunAtLoad</key><true/>
<key>KeepAlive</key><true/>
<key>LimitLoadToSessionType</key><string>Aqua</string>
<key>StandardOutPath</key><string>$LOG</string>
<key>StandardErrorPath</key><string>$LOG</string>
</dict></plist>
EOF
# bootout finishes in the background, so the first try can be too early
for _ in 1 2 3 4 5; do launchctl bootstrap "gui/$UID" "$PLIST" 2>/dev/null && break; sleep 1; done
sleep 1
"$BIN" test || { echo "capslight did not start. See $LOG"; exit 1; }
echo "Installed. Look at your Caps Lock key: 3 blinks, a few seconds on, then off."
echo "See it again with: $BIN test"
