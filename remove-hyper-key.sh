#!/usr/bin/env bash
# One-off cleanup, run from WSL: removes what the old Hyper key step of
# install.sh put on Windows (portable AutoHotkey, its Startup shortcut and
# the Office-key registry tweak). Safe to run more than once.
# Delete this file once every machine is clean.
set -eo pipefail

if ! command -v powershell.exe &> /dev/null; then
    echo "powershell.exe not found: run this from WSL on the Windows laptop." >&2
    exit 1
fi

ps_script='
$startup = [Environment]::GetFolderPath("Startup")
$items = @(
    "$env:LOCALAPPDATA\Programs\AutoHotkey",
    "$startup\Hyper key.lnk",
    "$startup\hyper.ahk",
    "HKCU:\Software\Classes\ms-officeapp\Shell"
)
Stop-Process -Name AutoHotkey64 -ErrorAction SilentlyContinue
foreach ($item in $items) {
    if (Test-Path $item) {
        Remove-Item $item -Recurse -Force
        Write-Output "removed  $item"
    } else {
        Write-Output "not there  $item"
    }
}
'

# -EncodedCommand (UTF-16LE, base64) so the multi-line script reaches
# PowerShell intact through WSL's command-line handoff.
encoded=$(printf '%s' "$ps_script" | iconv -f UTF-8 -t UTF-16LE | base64 | tr -d '\n')
powershell.exe -NoProfile -NonInteractive -EncodedCommand "$encoded" < /dev/null | tr -d '\r'
