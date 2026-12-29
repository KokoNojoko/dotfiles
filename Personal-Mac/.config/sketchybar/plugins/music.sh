#!/bin/bash

source "$HOME/.config/colors.sh"
source "$HOME/.config/icons.sh"

if [ -n "$INFO" ]; then
  # INFO is the payload of Music's com.apple.Music.playerInfo notification
  STATE="$(jq -r '."Player State" // "" | ascii_downcase' <<<"$INFO")"
  TITLE="$(jq -r '.Name // ""' <<<"$INFO")"
  ARTIST="$(jq -r '.Artist // ""' <<<"$INFO")"
elif pgrep -xq Music; then
  # Only query Music if it is already running; `tell application` would launch it
  STATE=$(osascript -e 'tell application "Music" to get player state as string' 2>/dev/null)
  TITLE=$(osascript -e 'tell application "Music" to get name of current track' 2>/dev/null)
  ARTIST=$(osascript -e 'tell application "Music" to get artist of current track' 2>/dev/null)
fi

if [ "$STATE" = "playing" ]; then
  sketchybar --set music.title label="${TITLE} - ${ARTIST}" \
             --set music.icon icon=$ICON_MUSIC icon.color=$COLOR_BACKGROUND background.color=$COLOR_RED_BRIGHT
elif [ "$STATE" = "paused" ]; then
  sketchybar --set music.title label="${TITLE} - ${ARTIST}" \
             --set music.icon icon=$ICON_MUSIC icon.color=$COLOR_DEFAULT background.color=$COLOR_SURFACE1
else
  sketchybar --set music.title label="" \
             --set music.icon icon=$ICON_MUSIC icon.color=$COLOR_DEFAULT background.color=$COLOR_SURFACE1
fi
