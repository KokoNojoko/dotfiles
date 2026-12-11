#!/usr/bin/env bash
# Shows a red alert icon while syswatch has unread alerts; hidden otherwise.
# Event-driven: syswatch.sh triggers `syswatch_alert` when it raises or clears
# an alert, and SketchyBar runs this once at startup. No timer.

UNREAD="$HOME/.local/state/syswatch/unread"

count=0
[ -s "$UNREAD" ] && count=$(grep -c . "$UNREAD")

if [ "$count" -gt 0 ]; then
    sketchybar --set "$NAME" drawing=on label="$count"
else
    sketchybar --set "$NAME" drawing=off
fi
