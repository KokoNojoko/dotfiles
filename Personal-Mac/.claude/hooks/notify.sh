#!/bin/bash
# Claude Code hook: tell me when Claude finishes, fails, or needs me.
#
# Sends a Ghostty desktop notification. Clicking it brings that Ghostty window
# forward, and AeroSpace switches to its workspace. It also rings the terminal
# bell, so tmux marks the window and Ghostty puts a bell in the tab title.
#
# Wired in ~/.claude/settings.json for Stop, StopFailure and Notification.
# Reads the hook's JSON on stdin and always exits 0, so it never blocks Claude.
#
# How it reaches Ghostty: hooks have no terminal of their own, so this looks up
# the terminal Claude runs in. Inside tmux, tmux would swallow the notification
# escape code, so it writes to the tmux client's terminal (the Ghostty one).

input=$(cat)
field() { /usr/bin/jq -r "$1 // empty" <<< "$input" 2>/dev/null; }

event=$(field .hook_event_name)
cwd=$(field .cwd)
project=${cwd##*/}
[[ -z $cwd || $cwd == "$HOME" ]] && project="~"

# First meaningful line of a message, without markdown, at most 120 characters.
first_line() {
    grep -v '^[[:space:]]*$' | grep -v '^[[:space:]]*|' | head -1 |
        sed -E 's/^[[:space:]#>*-]+//; s/[*`]//g' | cut -c1-120
}

case $event in
    Stop)
        title="✅ Claude finished · $project"
        body=$(field .last_assistant_message | first_line)
        if [[ -z $body ]]; then
            transcript=$(field .transcript_path)
            [[ -f $transcript ]] && body=$(tail -n 300 "$transcript" |
                /usr/bin/jq -R 'fromjson?' 2>/dev/null |
                /usr/bin/jq -rs '[.[] | select(.type == "assistant") | .message.content[]? | select(.type == "text") | .text] | last // empty' 2>/dev/null |
                first_line)
        fi
        body=${body:-Done.} ;;
    StopFailure)
        title="❌ Claude stopped with an error · $project"
        body=$(field '.error.message // .error' | first_line)
        body=${body:-Check the terminal.} ;;
    Notification)
        type=$(field .notification_type)
        body=$(field .message | first_line)
        # "Waiting for your input" repeats the Stop notification a minute later.
        [[ $type == idle_prompt || $body == *"waiting for your input"* ]] && exit 0
        title="⏳ Claude needs you · $project"
        body=${body:-Check the terminal.} ;;
    *)
        exit 0 ;;
esac

# Find the terminals: pane_tty gets the bell, client_tty gets the notification.
pane_tty="" client_tty=""
tmux_bin=$(command -v tmux || echo /opt/homebrew/bin/tmux)
if [[ -n ${TMUX:-} && -x $tmux_bin ]]; then
    pane_tty=$("$tmux_bin" display-message -p -t "${TMUX_PANE:-}" '#{pane_tty}' 2>/dev/null)
    client_tty=$("$tmux_bin" display-message -p -t "${TMUX_PANE:-}" '#{client_tty}' 2>/dev/null)
else
    p=$PPID
    while [[ ${p:-1} -gt 1 ]]; do
        t=$(ps -o tty= -p "$p" 2>/dev/null | tr -d ' ')
        if [[ -n $t && $t != "??" ]]; then client_tty=/dev/$t; break; fi
        p=$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' ')
    done
    pane_tty=$client_tty
fi

# The bell is cheap and harmless, so always ring it.
[[ -w $pane_tty ]] && printf '\a' > "$pane_tty"

# Skip the banner if Ghostty is already the front app: you're looking at it.
front=$(lsappinfo info -only bundleid "$(lsappinfo front)" 2>/dev/null)
[[ $front == *com.mitchellh.ghostty* && -z ${NOTIFY_FORCE:-} ]] && exit 0

# The notification escape code can't contain control characters, and ";" ends the title.
clean() { tr -d '\000-\037\177' <<< "$1"; }
title=$(clean "${title//;/,}")
body=$(clean "$body")

if [[ -w $client_tty ]]; then
    printf '\033]777;notify;%s;%s\007' "$title" "$body" > "$client_tty"
elif [[ -x /opt/homebrew/bin/terminal-notifier ]]; then
    # Not in a terminal Claude can reach (e.g. an IDE): use a plain macOS banner.
    /opt/homebrew/bin/terminal-notifier -title "$title" -message "$body" \
        -activate com.mitchellh.ghostty -group "claude-$project" >/dev/null 2>&1
fi
exit 0
