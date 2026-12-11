#!/bin/bash
# sysdiag report: live memory, swap and disk numbers plus syswatch's history,
# printed as compact text for Claude to read. Read-only: it changes nothing.
#
#   report.sh          memory, swap and history (about a second)
#   report.sh --disk   also measure the biggest folders (about a minute)

set -u
export LC_NUMERIC=C

STATE="$HOME/.local/state/syswatch"
METRICS="$STATE/metrics.csv"
PROCS="$STATE/procs.tsv"
now=$(date +%s)
page=$(sysctl -n hw.pagesize)

# Shared awk helpers: memory units, process names and ages.
AWK_LIB='
function mb(m,   u, v) {
    sub(/[+-]$/, "", m); u = substr(m, length(m)); v = m + 0
    if (u == "G") v *= 1024; else if (u == "K") v /= 1024; else if (u == "B") v /= 1048576
    return v
}
function gbs(v) { return v >= 1024 ? sprintf("%.1f GB", v / 1024) : sprintf("%d MB", v) }
function base(p,   a, n) { n = split(p, a, "/"); return a[n] }
function outer(p,   a, i, n) {
    n = split(p, a, "/")
    for (i = 1; i <= n; i++) if (a[i] ~ /\.app$/) { sub(/\.app$/, "", a[i]); return a[i] }
    return ""
}
function group(p,   o) {
    if (p ~ /WebKit\.framework/ || outer(p) == "Safari") return "Safari & WebKit pages"
    if (base(p) == "claude") return "Claude Code (CLI sessions)"
    o = outer(p); return o != "" ? o : base(p)
}
function label(pid, p,   b, o) {
    b = base(p); o = outer(p)
    if (b == "com.apple.WebKit.WebContent") return "WebKit page (Safari tab or Mail)"
    if (b == "claude") return "claude CLI" (index(anc, " " pid " ") ? " (THIS session)" : "")
    if (o != "" && o != b) return b " [" o "]"
    return b
}
function age(e,   d, h, m, x, n) {
    d = 0
    if (index(e, "-")) { split(e, x, "-"); d = x[1]; e = x[2] }
    n = split(e, x, ":")
    if (n == 3) { h = x[1] + 0; m = x[2] + 0 } else { h = 0; m = x[1] + 0 }
    if (d > 0) return d "d " h "h"
    if (h > 0) return h "h " m "m"
    return m "m"
}'

# This script's ancestors, so the current Claude session can be marked.
anc=" "; p=$$
while [ "${p:-1}" -gt 1 ]; do
    p=$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' ')
    anc="$anc$p "
done

# One sample of every process: footprint from top, full path and age from ps.
TOP=$(top -l 1 -F -o mem -n 2000 -stats pid,mem 2>/dev/null | awk '$1 == "PID" { s = 1; next } s && NF >= 2 { print $1, $2 }')
PS=$(ps -axo pid=,etime=,comm=)

# ---- Live ---------------------------------------------------------------------

echo "== Live ($(date '+%Y-%m-%d %H:%M')) =="

boot=$(sysctl -n kern.boottime | awk -F'[ ,]+' '{ print $4 }')
ram=$(sysctl -n hw.memsize)
level=$(sysctl -n kern.memorystatus_vm_pressure_level)
case $level in
    1) lvl="normal (green)" ;;
    2) lvl="WARNING (yellow)" ;;
    4) lvl="CRITICAL (red)" ;;
    *) lvl="unknown ($level)" ;;
esac
free_pct=$(memory_pressure 2>/dev/null | awk -F': ' '/free percentage/ { print $2 }')
read -r swap_total swap_used <<< "$(sysctl -n vm.swapusage | awk '{ t = $3; u = $6; sub(/,/, ".", t); sub(/,/, ".", u); printf "%d %d", t + 0, u + 0 }')"
eval "$(vm_stat | awk -F: '
    /occupied by compressor/ { gsub(/[ .]/, "", $2); print "comp=" $2 }
    /stored in compressor/   { gsub(/[ .]/, "", $2); print "stored=" $2 }
    /wired down/             { gsub(/[ .]/, "", $2); print "wired=" $2 }
    /^Swapins/               { gsub(/[ .]/, "", $2); print "swapins=" $2 }
    /^Swapouts/              { gsub(/[ .]/, "", $2); print "swapouts=" $2 }')"
read -r disk_total disk_free <<< "$(df -k /System/Volumes/Data | awk 'NR == 2 { print $2, $4 }')"
ssd_writes=$(ioreg -c IOBlockStorageDriver -r -w0 2>/dev/null | grep -o '"Bytes (Write)"=[0-9]*' | awk -F= '$2 > m { m = $2 } END { print m + 0 }')

awk -v now="$now" -v boot="$boot" -v booted="$(date -r "$boot" '+%Y-%m-%d %H:%M')" -v ram="$ram" -v lvl="$lvl" -v free_pct="${free_pct:-?}" \
    -v st="$swap_total" -v su="$swap_used" -v comp="$comp" -v stored="$stored" -v wired="$wired" \
    -v si="$swapins" -v so="$swapouts" -v page="$page" -v dt="$disk_total" -v df="$disk_free" -v w="$ssd_writes" '
function g(b) { return sprintf("%.1f GB", b / 1073741824) }
BEGIN {
    days = (now - boot) / 86400
    printf "Uptime: %.1f days (booted %s)\n", days, booted
    printf "RAM: %s | memory pressure: %s | free: %s\n", g(ram), lvl, free_pct
    printf "Compressed: %s holding %s | wired (kernel, cannot swap): %s\n", g(comp * page), g(stored * page), g(wired * page)
    printf "Swap in use: %d MB of %d MB allocated\n", su, st
    printf "Since boot: swapped out %s, swapped in %s, SSD writes %s%s\n", g(so * page), g(si * page), g(w), (days >= 1 ? " (" g(w / days) " per day)" : "")
    printf "Disk: %s free of %s\n", g(df * 1024), g(dt * 1024)
}'

# ---- Processes ----------------------------------------------------------------

echo
echo "== Top 15 processes by memory footprint (what Activity Monitor shows) =="
printf '%s\n' "$TOP" | awk -v anc="$anc" "$AWK_LIB"'
    FNR == NR { pid = $1; et[pid] = $2; line = $0; sub(/^ *[0-9]+ +[^ ]+ +/, "", line); path[pid] = line; next }
    shown < 15 && ($1 in path) {
        printf "%8s  pid %-6s  age %-7s  %s\n", gbs(mb($2)), $1, age(et[$1]), label($1, path[$1]); shown++
    }' <(printf '%s\n' "$PS") -

echo
echo "== Memory by app (all processes added up) =="
printf '%s\n' "$TOP" | awk -v anc="$anc" "$AWK_LIB"'
    FNR == NR { pid = $1; line = $0; sub(/^ *[0-9]+ +[^ ]+ +/, "", line); path[pid] = line; next }
    ($1 in path) { gname = group(path[$1]); sum[gname] += mb($2); cnt[gname]++ }
    END { for (k in sum) if (sum[k] >= 100) printf "%d\t%8s  %3d procs  %s\n", sum[k], gbs(sum[k]), cnt[k], k }
    ' <(printf '%s\n' "$PS") - | sort -rn | cut -f2- | head -12

# ---- History --------------------------------------------------------------------

echo
echo "== syswatch history (every 5 min) =="
if [[ ! -s $METRICS ]]; then
    echo "No history yet: syswatch has not logged anything (is the launchd job loaded? launchctl list | grep syswatch)."
else
    awk -F, -v now="$now" -v page="$page" '
    NR > 1 { n++; t[n] = $1; tm[n] = $2; sw[n] = $3; pr[n] = $4; so[n] = $5; dk[n] = $6 }
    function at(sec,   i) { for (i = n; i >= 1; i--) if (t[i] <= now - sec) return i; return 0 }
    END {
        if (n == 0) { print "No readings yet."; exit }
        printf "Logged: %s to %s (%d readings)\n", tm[1], tm[n], n

        line = sprintf("Swap MB: now %d", sw[n])
        split("3600 21600 86400 604800", secs, " "); split("1h 6h 24h 7d", names, " ")
        for (j = 1; j <= 4; j++) { i = at(secs[j]); if (i) line = line sprintf(" | %s ago %d", names[j], sw[i]) }
        print line

        max = -1; bad = 0; last_bad = ""
        for (i = 1; i <= n; i++) if (t[i] >= now - 86400) {
            if (sw[i] > max) { max = sw[i]; max_t = tm[i] }
            if (pr[i] > 1) { bad++; last_bad = tm[i] " (level " pr[i] ")" }
        }
        if (max >= 0) printf "Swap peak in last 24h: %d MB at %s\n", max, max_t
        for (i = 1; i <= n; i++) if (t[i] >= now - 86400) day++
        printf "Memory pressure above normal in last 24h: %d of %d readings%s\n", bad, day, (bad ? ", last at " last_bad : "")

        i = at(3600)
        if (i && so[n] >= so[i]) printf "Swapped out in the last hour: %.2f GB (above ~0.5 GB/h means it is swapping actively)\n", (so[n] - so[i]) * page / 1073741824

        i = at(86400); line = sprintf("Disk free GB: now %d", dk[n])
        if (i) line = line sprintf(" | 24h ago %d", dk[i])
        if (t[n] - t[1] > 86400) line = line sprintf(" | %s %d (%.1f GB/day)", tm[1], dk[1], (dk[1] - dk[n]) / ((t[n] - t[1]) / 86400))
        print line

        # Biggest swap jumps between consecutive readings in the last 24h.
        for (k = 1; k <= 5; k++) {
            best = 0; bi = 0
            for (i = 2; i <= n; i++) if (t[i] >= now - 86400 && !(i in used) && sw[i] - sw[i - 1] > best) { best = sw[i] - sw[i - 1]; bi = i }
            if (!bi) break
            used[bi] = 1
            jumps = jumps sprintf("\n  +%d MB between %s and %s on %s", best, substr(tm[bi - 1], 12), substr(tm[bi], 12), substr(tm[bi], 1, 10))
        }
        print "Biggest swap jumps in last 24h:" (jumps == "" ? " none" : jumps)
    }' "$METRICS"
fi

if [[ -s $PROCS ]]; then
    for win in 3600:1h 86400:24h; do
        secs=${win%%:*}; name=${win##*:}
        echo
        echo "== Biggest growers in the last $name (from syswatch's top-20 snapshots) =="
        awk -F'\t' -v since=$(( now - secs )) -v anc="$anc" "$AWK_LIB"'
            FNR == NR { split($0, f, " "); pid = f[1]; line = $0; sub(/^ *[0-9]+ +[^ ]+ +/, "", line); path[pid] = line; next }
            $1 >= since {
                if (!($2 in first)) { first[$2] = $3; ft[$2] = $1 }
                lastv[$2] = $3; lt[$2] = $1; nm[$2] = $4; if ($1 > newest) newest = $1
            }
            END {
                for (pid in first) {
                    g = lastv[pid] - first[pid]
                    if (g < 100) continue
                    who = (pid in path) ? label(pid, path[pid]) : nm[pid] " (ended)"
                    printf "%d\t+%-8s %s -> %s  pid %-6s %s%s\n", g, gbs(g), gbs(first[pid]), gbs(lastv[pid]), pid, who, (lt[pid] == newest || !(pid in path) ? "" : " (left the top 20)")
                }
            }' <(printf '%s\n' "$PS") "$PROCS" | sort -rn | cut -f2- | head -6 | grep . || echo "Nothing grew by more than 100 MB."
    done
fi

# ---- Alerts -------------------------------------------------------------------

echo
echo "== Alerts =="
if [[ -s $STATE/unread ]]; then
    echo "Unread ($(grep -c . "$STATE/unread")):"
    sed 's/^/  /' "$STATE/unread"
else
    echo "Unread: none"
fi
if [[ -s $STATE/alerts.log ]]; then
    recent=$(grep -v '\[test\]' "$STATE/alerts.log" | tail -8)
    echo "Last 8 in the log:${recent:+$'\n'}${recent:- none}" | sed '2,$s/^/  /'
fi

# ---- Worth knowing ------------------------------------------------------------

echo
echo "== Worth knowing =="
printf '%s\n' "$TOP" | awk -v anc="$anc" "$AWK_LIB"'
    FNR == NR { pid = $1; et[pid] = $2; line = $0; sub(/^ *[0-9]+ +[^ ]+ +/, "", line); path[pid] = line; next }
    ($1 in path) && base(path[$1]) == "claude" && index(et[$1], "-") && !index(anc, " " $1 " ") {
        printf "Old Claude Code session: pid %s, running %s, using %s\n", $1, age(et[$1]), gbs(mb($2))
    }
    ($1 in path) && base(path[$1]) == "WidgetRenderer_Activities" && mb($2) > 500 {
        printf "WidgetRenderer_Activities is at %s (leaked 88 GB on 2026-11-21; check bar scripts)\n", gbs(mb($2))
    }' <(printf '%s\n' "$PS") -
if pgrep -xq ollama && command -v ollama >/dev/null; then
    loaded=$(ollama ps 2>/dev/null | tail -n +2)
    [[ -n $loaded ]] && echo "Ollama has models loaded in memory:" && echo "$loaded" | sed 's/^/  /'
fi
snaps=$(tmutil listlocalsnapshots / 2>/dev/null | grep -c 'com.apple')
(( snaps > 0 )) && echo "Time Machine local snapshots: $snaps (they count as System Data)"
echo "(end of report)"

# ---- Disk (only with --disk) ---------------------------------------------------

if [[ ${1:-} == --disk ]]; then
    echo
    echo "== Biggest folders in your home folder, 1 GB and up (path order) =="
    du -xk -d 3 "$HOME" 2>/dev/null | awk -v h="$HOME/" '$1 >= 1048576 { p = $0; sub(/^[0-9]+\t/, "", p); sub(h, "~/", p); printf "%7.1f GB  %s\n", $1 / 1048576, p }' | sort -k3
    echo
    echo "== Biggest node_modules folders in ~/Documents =="
    find "$HOME/Documents" -name node_modules -type d -prune -print0 2>/dev/null | xargs -0 du -sk 2>/dev/null | sort -rn | head -5 | awk '{ s = $1; $1 = ""; printf "%7.1f GB %s\n", s / 1048576, $0 }'
fi
