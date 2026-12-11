---
name: sysdiag
description: Diagnose this Mac's memory, swap and disk use with syswatch's logged history, then say what grew, when, and what to do about it. Use when the user runs /sysdiag, when a syswatch alert fired, or when they ask why memory, swap, disk or the Mac is high or slow ("system diagnosis", "check my RAM / swap / disk", "why is my Mac hot").
argument-hint: "[--disk]"
allowed-tools: Bash(~/.claude/skills/sysdiag/scripts/report.sh), Bash(~/.claude/skills/sysdiag/scripts/report.sh --disk), Bash(syswatch --status), Bash(syswatch --clear)
---

# System diagnosis

syswatch (a launchd job in the dotfiles, `~/.config/syswatch`) logs memory, swap and disk every 5 minutes to `~/.local/state/syswatch`, together with the 20 biggest processes. It alerts with a notification and a red SketchyBar icon. This skill explains those numbers.

## 1. Gather

Run the report once:

```
~/.claude/skills/sysdiag/scripts/report.sh
```

Add `--disk` if the user passed `--disk`, if an unread alert is `disk_low`, if free disk is under 50 GB, or if the question is about storage. It takes about a minute, so tell the user before you run it.

The report is read-only and covers live numbers, the top processes, memory grouped by app, the history, growers, alerts and known problems. Run another command only if the report leaves a specific question open. Examples: `ollama ps`, `ps -o pid,ppid,etime,command -p <pid>`, or `du -sh <path>` on one folder.

## 2. Read the numbers correctly (macOS)

- **Memory pressure is the signal, not "memory used".** macOS fills spare RAM with cache on purpose. If pressure is normal (green), memory is fine, whatever the free percentage says.
- **Swap stays allocated until a restart.** Swap that is high but steady, with pressure normal, is leftover from earlier; a restart clears it. It is only a live problem if it is growing now: look at recent swap jumps, at "Swapped out in the last hour", or at pressure above normal.
- **"Since boot" counters add up over the whole uptime.** Large totals after weeks of uptime can come from an old event. Use the history and the last-hour figures for what is happening now.
- **Footprint** (top, and Activity Monitor's Memory column) includes compressed memory. Use it, not RSS.
- **WebKit pages** (`com.apple.WebKit.WebContent`) are usually Safari tabs, one process per site. They also include Mail and other WebKit apps. Treat them as a group.
- **Wired memory** belongs to the kernel and cannot be swapped. 2 to 4 GB is normal.

Known patterns on this Mac:
- **WidgetRenderer_Activities** leaked 88 GB on 2026-11-21. A SketchyBar item was running a Shortcut every 5 s. If that process is growing, check `~/.config/sketchybar` and `~/.config/bottombar` for timer-driven `shortcuts run` or `osascript`.
- **Old `claude` CLI sessions** each hold 250 to 300 MB for as long as they stay open. The report marks the one this skill runs in as THIS session.
- **Ollama** keeps a model in RAM for about 5 minutes after use. 9 GB of models are on disk in `~/.ollama/models`.
- Earlier disk findings (2026-12-11): the Notion cache was 11 GB with Notion closed, a Docker installer left 2.1 GB in `~/Library/Application Support/com.docker.install`, and Claude's app data was 12 GB.

## 3. Find the cause

- Line up the time of the alert or swap jump with the growers. Which process or app grew in the same window?
- Is it still growing? A big 1-hour grower means it is happening now. If it only shows in the 24-hour list, it was earlier.
- Is it one process (a leak) or many processes (for example 30 Safari tabs)? Each needs a different fix.
- A process marked "(ended)" was the cause, but it has already gone.

## 4. Report

Keep the answer short and in plain words:

1. **Verdict.** One line: **OK**, **Keep an eye on it**, or **Act now**, and why.
2. **Table.** Memory, Swap and Disk rows. Columns: now, trend (from history), verdict.
3. **What happened.** What grew, when, and by how much, from the history. Leave this out if nothing happened.
4. **Fixes.** Ranked, and concrete: what to quit (name and PID), which tabs to close, whether to restart, which cache path to clear. Give the expected gain for each.

## 5. Rules

- **Diagnose only.** Never quit, kill or delete anything without the user's explicit OK naming that process (PID) or path. Then act only on what they approved.
- Never stop THIS Claude session. Ask before stopping any other `claude` session, because it may be in use.
- After you report, if there were unread alerts, run `syswatch --clear` to mark them read (this hides the bar icon) and say that you did.
- If an alert keeps firing for something harmless, suggest raising that limit. The limits are at the top of `~/.config/syswatch/syswatch.sh`, and `~/.config/syswatch/syswatch.sh --install` applies them. Don't change them unless asked.
- If the report says syswatch has no history, check `launchctl list | grep syswatch` and `~/.local/state/syswatch/launchd.err.log`.
