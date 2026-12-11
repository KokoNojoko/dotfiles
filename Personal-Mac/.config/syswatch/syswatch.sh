#!/bin/bash
# syswatch: a tiny memory, swap and disk watcher.
#
# launchd runs this every 5 minutes (com.user.syswatch.plist). Each run reads a
# few numbers the kernel already keeps, appends them to a log, compares them
# with the last 30 minutes, and alerts only when a limit below is crossed.
# Nothing stays running between runs.
#
#   syswatch             one check (what launchd runs)
#   syswatch --status    show the latest readings and unread alerts
#   syswatch --test      send a test alert through every channel
#   syswatch --open      open the alert log and mark alerts as read
#   syswatch --clear     mark alerts as read without opening the log
#   syswatch --session-start   Claude Code SessionStart hook: report unread alerts
#   syswatch.sh --install  (run from the dotfiles copy) apply your edits
#
# Why a copy in ~/.local/bin: macOS privacy protection (TCC) blocks launchd jobs
# from reading ~/Documents, where the dotfiles live. So this file is the source,
# and --install copies it to ~/.local/bin/syswatch and (re)loads the launchd job.
# After changing a limit, run:  ~/.config/syswatch/syswatch.sh --install
#
# Data lives in ~/.local/state/syswatch:
#   metrics.csv   one row per run: swap, memory pressure, swap-outs, free disk
#   procs.tsv     the 20 biggest processes per run (by memory footprint)
#   alerts.log    every alert ever raised
#   unread        alerts not yet looked at (drives the SketchyBar icon)
#   cooldown      when each alert last fired

set -u
export LC_NUMERIC=C   # "1.4 GB" whether run from launchd or a terminal

# ---- Limits -----------------------------------------------------------------
SWAP_MAX_MB=4096        # swap in use above 4 GB
SWAP_GROWTH_MB=1024     # swap grew by more than 1 GB within WINDOW_S
PROC_MAX_MB=4096        # one process using more than 4 GB
PROC_GROWTH_MB=2048     # one process grew by more than 2 GB within WINDOW_S
DISK_MIN_GB=50          # less than 50 GB of free disk
WINDOW_S=1800           # "within 30 minutes"
COOLDOWN_S=3600         # the same alert fires at most once an hour
KEEP_METRICS_DAYS=30
KEEP_PROCS_DAYS=7

# ---- Paths ------------------------------------------------------------------
SELF="$HOME/.local/bin/syswatch"
PLIST="$HOME/Library/LaunchAgents/com.user.syswatch.plist"
STATE="$HOME/.local/state/syswatch"
METRICS="$STATE/metrics.csv"
PROCS="$STATE/procs.tsv"
ALERTS="$STATE/alerts.log"
UNREAD="$STATE/unread"
COOLDOWN="$STATE/cooldown"
NOTIFIER=/opt/homebrew/bin/terminal-notifier
SKETCHYBAR=/opt/homebrew/bin/sketchybar

mkdir -p "$STATE"
touch "$UNREAD" "$COOLDOWN"
now=$(date +%s)

# ---- Helpers ----------------------------------------------------------------

# Tell the top SketchyBar to refresh its alert icon (only if it is running).
refresh_bar() {
    pgrep -xq sketchybar && "$SKETCHYBAR" --trigger syswatch_alert >/dev/null 2>&1
    return 0
}

notify() {
    local key=$1 msg=$2
    if [[ -x $NOTIFIER ]]; then
        "$NOTIFIER" -title "System watch" -subtitle "Run /sysdiag in Claude for details" \
            -message "$msg" -sound default \
            -group "syswatch-$key" -execute "/bin/bash '$SELF' --open" >/dev/null 2>&1 && return
    fi
    # Fallback if terminal-notifier is missing or fails.
    /usr/bin/osascript -e "display notification \"${msg//\"/}\" with title \"System watch\" sound name \"default\"" >/dev/null 2>&1
}

# alert KEY MESSAGE: log it, notify, light the bar icon. Skipped if KEY fired
# within the last COOLDOWN_S seconds.
alert() {
    local key=$1 msg=$2 last
    last=$(awk -v k="$key" '$1 == k { t = $2 } END { print t + 0 }' "$COOLDOWN")
    (( now - last < COOLDOWN_S )) && return
    awk -v k="$key" '$1 != k' "$COOLDOWN" > "$COOLDOWN.tmp"
    echo "$key $now" >> "$COOLDOWN.tmp"
    mv "$COOLDOWN.tmp" "$COOLDOWN"

    echo "$(date '+%Y-%m-%d %H:%M') [$key] $msg" | tee -a "$ALERTS" >> "$UNREAD"
    notify "$key" "$msg"
    refresh_bar
}

gb() { awk -v m="$1" 'BEGIN { printf "%.1f GB", m / 1024 }'; }

# Readable process name from a PID: top cuts names at 16 characters.
proc_name() {
    local name
    name=$(ps -p "$1" -o comm= 2>/dev/null)
    name=${name##*/}
    case $name in
        com.apple.WebKit.WebContent) name="Safari/WebKit tab" ;;
        "") name=$2 ;;
    esac
    echo "$name"
}

# ---- Commands -----------------------------------------------------------------

case ${1:-} in
    --install)
        src=$(cd "$(dirname "$0")" && pwd -P)
        [[ -f $src/com.user.syswatch.plist ]] || { echo "Run --install from the dotfiles copy: ~/.config/syswatch/syswatch.sh --install"; exit 1; }
        mkdir -p "$HOME/.local/bin" "$HOME/Library/LaunchAgents"
        cp "$src/syswatch.sh" "$SELF" && chmod +x "$SELF"
        sed "s|/Users/boikokobetsonojoko|$HOME|g" "$src/com.user.syswatch.plist" > "$PLIST"
        launchctl unload "$PLIST" 2>/dev/null
        launchctl load "$PLIST"
        echo "Installed $SELF and loaded the launchd job (checks every 5 min)."
        exit 0 ;;
    --test)
        COOLDOWN_S=0
        alert "test" "Test alert: notifications and the bar icon work."
        echo "Test alert sent."
        exit 0 ;;
    --open)
        [[ -s $ALERTS ]] || echo "No alerts yet." > "$ALERTS"
        open -t "$ALERTS"
        : > "$UNREAD"
        refresh_bar
        exit 0 ;;
    --clear)
        : > "$UNREAD"
        refresh_bar
        exit 0 ;;
    --session-start)
        # Prints nothing when there are no unread alerts, so the hook stays silent.
        [[ -s $UNREAD ]] || exit 0
        count=$(grep -c . "$UNREAD")
        /usr/bin/jq -n --arg n "$count" --arg alerts "$(cat "$UNREAD")" '{
            systemMessage: "⚠️ syswatch: \($n) unread system alert(s). Run /sysdiag for details.",
            hookSpecificOutput: {
                hookEventName: "SessionStart",
                additionalContext: "syswatch (the memory/swap/disk watcher) has \($n) unread alert(s):\n\($alerts)\nMention this in one line at the start of your first reply and offer /sysdiag. Do not run it unless the user asks."
            }
        }'
        exit 0 ;;
    --status)
        echo "Latest readings (swap in MB; pressure 1 = normal, 2 = warning, 4 = critical):"
        [[ -s $METRICS ]] && { head -1 "$METRICS"; tail -n 6 "$METRICS" | grep -v '^epoch'; } | column -t -s,
        echo
        echo "Unread alerts: $(grep -c . "$UNREAD")"
        grep . "$UNREAD"
        exit 0 ;;
    "") ;;
    *)
        sed -n '9,15p' "$0"
        exit 1 ;;
esac

# ---- 1. Read the numbers ------------------------------------------------------

# "total = 3072,00M  used = 2238,81M ..." (the decimal mark depends on locale)
swap_mb=$(sysctl -n vm.swapusage | awk '{ v = $6; sub(/,/, ".", v); printf "%d", v + 0 }')
pressure=$(sysctl -n kern.memorystatus_vm_pressure_level)   # 1 normal, 2 warning, 4 critical
swapouts=$(vm_stat | awk '/^Swapouts/ { gsub(/\./, "", $2); print $2 }')
disk_free_gb=$(df -g /System/Volumes/Data | awk 'NR == 2 { print $4 }')

# The 20 biggest processes by memory footprint, as "epoch<TAB>pid<TAB>mb<TAB>name".
# Footprint (what Activity Monitor shows) includes compressed memory, so it
# catches leaks that the resident size from ps would hide.
procs=$(top -l 1 -F -o mem -n 20 -stats pid,mem,command 2>/dev/null | awk -v now="$now" '
    started && NF >= 3 {
        m = $2; sub(/[+-]$/, "", m)
        unit = substr(m, length(m)); v = m + 0
        if (unit == "G") v *= 1024; else if (unit == "K") v /= 1024; else if (unit == "B") v /= 1048576
        name = $3; for (i = 4; i <= NF; i++) name = name " " $i
        printf "%s\t%s\t%d\t%s\n", now, $1, v, name
    }
    $1 == "PID" { started = 1 }')

# ---- 2. Compare with the last 30 minutes (before saving this run) -----------

since=$(( now - WINDOW_S ))

# Swap growth: now minus the lowest swap reading in the window.
swap_min=$(awk -F, -v since="$since" -v cur="$swap_mb" '
    NR > 1 && $1 >= since && $3 < min { min = $3 } BEGIN { min = cur } END { print min }' "$METRICS" 2>/dev/null)
swap_growth=$(( swap_mb - ${swap_min:-$swap_mb} ))

# Process growth: each current process minus its lowest reading in the window,
# biggest growth first, as "pid<TAB>mb<TAB>growth<TAB>name".
growth=$(awk -F'\t' -v since="$since" '
    FNR == NR { if ($1 >= since && (!($2 in min) || $3 < min[$2])) min[$2] = $3; next }
    ($2 in min) && $3 > min[$2] { printf "%s\t%s\t%d\t%s\n", $2, $3, $3 - min[$2], $4 }
' "$PROCS" - <<< "$procs" 2>/dev/null | sort -t$'\t' -k3,3nr)

# ---- 3. Save this run -------------------------------------------------------

[[ -s $METRICS ]] || echo "epoch,time,swap_mb,pressure,swapouts,disk_free_gb" > "$METRICS"
echo "$now,$(date '+%Y-%m-%d %H:%M'),$swap_mb,$pressure,$swapouts,$disk_free_gb" >> "$METRICS"
[[ -n $procs ]] && echo "$procs" >> "$PROCS"

# ---- 4. Check the limits ----------------------------------------------------

biggest=$(head -1 <<< "$procs")
if [[ -n $biggest ]]; then
    IFS=$'\t' read -r _ big_pid big_mb big_name <<< "$biggest"
    biggest_txt="Biggest: $(proc_name "$big_pid" "$big_name") at $(gb "$big_mb")."
else
    biggest_txt=""
fi

top_grower=$(head -1 <<< "$growth")
if [[ -n $top_grower ]]; then
    IFS=$'\t' read -r g_pid _ g_mb g_name <<< "$top_grower"
    grower_txt="Fastest grower: $(proc_name "$g_pid" "$g_name") +$(gb "$g_mb")."
else
    grower_txt=""
fi

if (( pressure >= 4 )); then
    alert "pressure" "Memory pressure is RED (critical). $biggest_txt"
elif (( pressure >= 2 )); then
    alert "pressure" "Memory pressure is yellow (warning). $biggest_txt"
fi

(( swap_mb > SWAP_MAX_MB )) &&
    alert "swap_high" "Swap is at $(gb "$swap_mb") (limit $(gb "$SWAP_MAX_MB")). $biggest_txt"

(( swap_growth > SWAP_GROWTH_MB )) &&
    alert "swap_growth" "Swap grew by $(gb "$swap_growth") in 30 min, now $(gb "$swap_mb"). $grower_txt"

while IFS=$'\t' read -r _ pid mb name; do
    [[ -z ${mb:-} ]] && continue
    (( mb > PROC_MAX_MB )) || break   # sorted biggest first, so stop at the first small one
    n=$(proc_name "$pid" "$name")
    alert "proc_big:$n" "$n is using $(gb "$mb") (PID $pid)."
done <<< "$procs"

while IFS=$'\t' read -r pid mb g name; do
    [[ -z ${g:-} ]] && continue
    (( g > PROC_GROWTH_MB )) || break
    n=$(proc_name "$pid" "$name")
    alert "proc_growth:$n" "$n grew by $(gb "$g") in 30 min, now $(gb "$mb") (PID $pid)."
done <<< "$growth"

(( disk_free_gb < DISK_MIN_GB )) &&
    alert "disk_low" "Only $disk_free_gb GB of disk space left."

# ---- 5. Trim old data once a day --------------------------------------------

last_trim=$(cat "$STATE/last_trim" 2>/dev/null || echo 0)
if (( now - last_trim > 86400 )); then
    awk -F, -v cut=$(( now - KEEP_METRICS_DAYS * 86400 )) 'NR == 1 || $1 >= cut' "$METRICS" > "$METRICS.tmp" && mv "$METRICS.tmp" "$METRICS"
    awk -F'\t' -v cut=$(( now - KEEP_PROCS_DAYS * 86400 )) '$1 >= cut' "$PROCS" > "$PROCS.tmp" && mv "$PROCS.tmp" "$PROCS"
    echo "$now" > "$STATE/last_trim"
fi

exit 0
