#!/bin/bash
LABEL=io.github.heyitsr1.capslight
launchctl bootout "gui/$UID/$LABEL" 2>/dev/null
rm -f "$HOME/Library/LaunchAgents/$LABEL.plist" "$HOME/.local/bin/capslight" "$HOME/Library/Logs/capslight.log"
echo "capslight removed."
