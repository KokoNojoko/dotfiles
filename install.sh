#!/usr/bin/env bash
# ================================
# Koko's Dotfiles installer
# macOS and WSL only
# ================================
# Asks its questions up front (work machine? git identity? sudo password),
# then runs every step unattended, one line per step. Full command output
# goes to ~/.dotfiles-install.log; a failed step shows its last lines.
#
# Runs on macOS's stock bash 3.2, so: no ${x,,}, mapfile or declare -A, and
# no ${s//█/...} on multi-byte characters (3.2 mangles them; use sed).

set -eo pipefail

# The repo is wherever this script lives, so a clone anywhere works.
DOTFILES="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
case "$DOTFILES" in
    "$HOME"/*) DOTFILES_SHOWN="~${DOTFILES#"$HOME"}" ;;
    *)         DOTFILES_SHOWN="$DOTFILES" ;;
esac
LOG="$HOME/.dotfiles-install.log"
LOG_SHOWN="~${LOG#"$HOME"}"            # how the path is printed
OS="$(uname -s)"
IS_WSL=false
IS_WORK_MACHINE=false
KEEP_GIT_IDENTITY=false
GIT_NAME=""
GIT_EMAIL=""

# ================================
# Look: Catppuccin Mocha
# ================================

if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
    hex() { printf '\033[38;2;%d;%d;%dm' "0x${1:0:2}" "0x${1:2:2}" "0x${1:4:2}"; }
    B=$'\033[1m' R=$'\033[0m'
else
    hex() { :; }
    B='' R=''
fi
MAUVE=$(hex cba6f7)     RED=$(hex f38ba8)      YELLOW=$(hex f9e2af)
GREEN=$(hex a6e3a1)     SAPPHIRE=$(hex 74c7ec) BLUE=$(hex 89b4fa)
TEXT=$(hex cdd6f4)      SUBTEXT1=$(hex bac2de) SUBTEXT0=$(hex a6adc8)
OVERLAY1=$(hex 7f849c)  OVERLAY0=$(hex 6c7086) SURFACE2=$(hex 585b70)

P="${MAUVE}${B}::${R}"                  # the "::" prefix on every line
say()  { printf '%s %s%s%s\n' "$P" "$TEXT" "$*" "$R"; }
note() { printf '%s %s%s%s\n' "$P" "$SUBTEXT0" "$*" "$R"; }
item() { printf '%s   %s-%s %s%s%s\n' "$P" "$OVERLAY1" "$R" "$SUBTEXT1" "$*" "$R"; }
error() { printf '%s %s%s%s\n' "$P" "$RED$B" "$*" "$R"; }
rule() { local i; for ((i = 0; i < $1; i++)); do printf '─'; done; }

ask() {     # ask "Question" "[hint]" → answer in $REPLY
    local hint=""
    if [[ -n "${2:-}" ]]; then hint=" ${OVERLAY1}$2${R}"; fi
    printf '%s %s%s%s%s ' "$P" "$BLUE$B" "$1" "$R" "$hint"
    IFS= read -r REPLY || REPLY=""
}

status_line() {     # status_line <colour> <mark> <name> <detail colour> <detail>
    printf '   %s%s%s %s%-20s%s%s%s%s\n' "$1" "$2" "$R" "$TEXT" "$3" "$R" "$4" "$5" "$R"
}

# ================================
# Title
# ================================

TITLE=(
    "       ██╗  ██╗ ██████╗ ██╗  ██╗ ██████╗ ██╗ ███████╗        "
    "       ██║ ██╔╝██╔═══██╗██║ ██╔╝██╔═══██╗╚═╝ ██╔════╝        "
    "       █████╔╝ ██║   ██║█████╔╝ ██║   ██║    ███████╗        "
    "       ██╔═██╗ ██║   ██║██╔═██╗ ██║   ██║    ╚════██║        "
    "       ██║  ██╗╚██████╔╝██║  ██╗╚██████╔╝    ███████║        "
    "       ╚═╝  ╚═╝ ╚═════╝ ╚═╝  ╚═╝ ╚═════╝     ╚══════╝        "
    ""
    "██████╗  ██████╗ ████████╗███████╗██╗██╗     ███████╗███████╗"
    "██╔══██╗██╔═══██╗╚══██╔══╝██╔════╝██║██║     ██╔════╝██╔════╝"
    "██║  ██║██║   ██║   ██║   █████╗  ██║██║     █████╗  ███████╗"
    "██║  ██║██║   ██║   ██║   ██╔══╝  ██║██║     ██╔══╝  ╚════██║"
    "██████╔╝╚██████╔╝   ██║   ██║     ██║███████╗███████╗███████║"
    "╚═════╝  ╚═════╝    ╚═╝   ╚═╝     ╚═╝╚══════╝╚══════╝╚══════╝"
)
TITLE_W=61
# One shade per row, blue → lavender → mauve → pink ("" for the gap row)
FADE=(89b4fa 95b7fb a0b9fc acbcfd b6bcfd bcb5fb "" c3affa c9a8f8 d3abf4 deb3f0 eabaeb f5c2e7)

paint() {   # paint <row> <hex>: blocks in the row's shade, shadow lines grey
    local c ch args=()
    c=$(hex "$2")
    args+=(-e "s/█/$c&/g")
    for ch in ╗ ║ ╝ ═ ╚ ╔; do args+=(-e "s/$ch/$SURFACE2&/g"); done
    printf '%s' "$1" | sed "${args[@]}"
    printf '%s' "$R"
}

show_title() {
    local cols pad=6 box_w sp blank row i
    cols=$(tput cols 2>/dev/null || echo 80)
    echo
    if (( cols < TITLE_W + pad * 2 + 4 )); then
        printf '  %s%sKOKO'"'"'S DOTFILES%s\n\n' "$MAUVE" "$B" "$R"
        return
    fi
    box_w=$((TITLE_W + pad * 2))
    sp=$(printf '%*s' "$pad" '')
    blank=$(printf '%*s' "$TITLE_W" '')
    printf '  %s╭%s╮%s\n' "$OVERLAY0" "$(rule "$box_w")" "$R"
    printf '  %s│%s%s%s%s│%s\n' "$OVERLAY0" "$sp" "$blank" "$sp" "$OVERLAY0" "$R"
    for i in "${!TITLE[@]}"; do
        if [[ -z "${TITLE[i]}" ]]; then row=$blank; else row=$(paint "${TITLE[i]}" "${FADE[i]}"); fi
        printf '  %s│%s%s%s%s%s│%s\n' "$OVERLAY0" "$R" "$sp" "$row" "$sp" "$OVERLAY0" "$R"
    done
    printf '  %s│%s%s%s%s│%s\n' "$OVERLAY0" "$sp" "$blank" "$sp" "$OVERLAY0" "$R"
    printf '  %s╰%s╯%s\n' "$OVERLAY0" "$(rule "$box_w")" "$R"
    echo
}

# ================================
# Step runner
# ================================
# run_step "Name" "spinner hint" function
# The function runs in a subshell (set -e applies, so its first failing
# command fails the step), with output appended to the log. Inside it, call
# `detail "text"` to show text after the ✓, or `warning "text"` to show a
# yellow ! instead. A failed step stops the install.

STEP_NOTE="$(mktemp)"
STEP_PID=""
SUDO_KEEPALIVE=""
FRAMES=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)

detail()  { printf 'ok\t%s\n' "$*" > "$STEP_NOTE"; }
warning() { printf 'warn\t%s\n' "$*" > "$STEP_NOTE"; }

cleanup() {
    if [[ -n "$STEP_PID" ]]; then
        pkill -P "$STEP_PID" 2>/dev/null || true
        kill "$STEP_PID" 2>/dev/null || true
    fi
    if [[ -n "$SUDO_KEEPALIVE" ]]; then
        pkill -P "$SUDO_KEEPALIVE" 2>/dev/null || true     # its sleep
        kill "$SUDO_KEEPALIVE" 2>/dev/null || true
    fi
    rm -f "$STEP_NOTE"
    if [[ -t 1 ]]; then printf '\033[?25h'; fi
}
trap cleanup EXIT
trap 'echo; exit 130' INT TERM

run_step() {
    local name=$1 hint=$2 fn=$3 rc=0 i=0 kind="" text="" start
    : > "$STEP_NOTE"
    start=$(wc -l < "$LOG")
    printf '\n===== %s =====\n' "$name" >> "$LOG"

    ( "$fn" ) >> "$LOG" 2>&1 < /dev/null &
    STEP_PID=$!

    if [[ -t 1 ]]; then
        printf '\033[?25l'
        while kill -0 "$STEP_PID" 2>/dev/null; do
            printf '\r\033[2K   %s%s%s %s%-20s%s%s%s%s' "$MAUVE" "${FRAMES[i % 10]}" "$R" \
                "$TEXT" "$name" "$R" "$OVERLAY0" "$hint" "$R"
            i=$((i + 1))
            sleep 0.08
        done
        printf '\r\033[2K\033[?25h'
    fi
    wait "$STEP_PID" || rc=$?
    STEP_PID=""

    if [[ $rc -ne 0 ]]; then
        status_line "$RED" "✗" "$name" "$RED" "failed (exit $rc)"
        echo
        tail -n +"$((start + 3))" "$LOG" | tr -d '\r' | tail -n 12 | while IFS= read -r l; do
            printf '     %s│%s %s%s%s\n' "$OVERLAY0" "$R" "$OVERLAY1" "$l" "$R"
        done
        echo
        note "Full output: $LOG_SHOWN"
        exit 1
    fi

    IFS=$'\t' read -r kind text < "$STEP_NOTE" || true
    if [[ "$kind" == "warn" ]]; then
        status_line "$YELLOW" "!" "$name" "$YELLOW" "$text"
    else
        status_line "$GREEN" "✓" "$name" "$OVERLAY1" "$text"
    fi
}

# ================================
# Steps: macOS
# ================================

step_homebrew() {
    if command -v brew &> /dev/null || [[ -x /opt/homebrew/bin/brew ]]; then
        detail "already installed"; return
    fi
    NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
}

step_brew_packages() {
    xargs brew install < "$DOTFILES/packages/brew.txt"
    detail "$(grep -c . "$DOTFILES/packages/brew.txt") formulae"
}

step_brew_apps() {
    xargs brew install --cask < "$DOTFILES/packages/brew-cask.txt"
    detail "$(paste -sd ',' "$DOTFILES/packages/brew-cask.txt" | sed 's/,/, /g')"
}

step_bottombar() {
    # Bottombar is a second sketchybar instance. Its config is linked by
    # dotstate (Personal-Mac/.config/bottombar); launchd reads it through the link.
    local src="$DOTFILES/Personal-Mac/.config/bottombar"
    local plist="$HOME/Library/LaunchAgents/com.user.bottombar.plist"
    if command -v sketchybar &> /dev/null && ! command -v bottombar &> /dev/null; then
        sudo mkdir -p /usr/local/bin
        sudo cp "$(command -v sketchybar)" /usr/local/bin/bottombar
    fi
    mkdir -p "$HOME/Library/LaunchAgents"
    sed "s|/Users/boikokobetsonojoko|$HOME|g" "$src/com.user.bottombar.plist" > "$plist"
    launchctl unload "$plist" 2>/dev/null || true
    launchctl load "$plist"
    detail "LaunchAgent loaded"
}

step_syswatch() {
    # Memory/swap/disk watcher, run by launchd every 5 minutes. Source is linked
    # by dotstate (Personal-Mac/.config/syswatch). --install copies it to ~/.local/bin,
    # because launchd jobs cannot read ~/Documents, and loads the launchd job.
    mkdir -p "$HOME/.local/state/syswatch"
    "$DOTFILES/Personal-Mac/.config/syswatch/syswatch.sh" --install
    detail "checks every 5 min"
}

step_claude_hooks() {
    # Claude Code hooks: syswatch alerts at session start, and a Ghostty
    # notification when Claude finishes or needs you. The scripts are linked by
    # dotstate; this merges the hook entries into ~/.claude/settings.json and
    # keeps every other setting.
    local settings="$HOME/.claude/settings.json"
    mkdir -p "$HOME/.claude"
    [[ -f $settings ]] || echo '{}' > "$settings"
    jq '
      def notify: [{hooks: [{type: "command", command: "$HOME/.claude/hooks/notify.sh", async: true, timeout: 10}]}];
      .hooks = (.hooks // {}) + {
        SessionStart: [{matcher: "startup|resume", hooks: [{type: "command", command: "$HOME/.local/bin/syswatch --session-start", timeout: 5}]}],
        Stop: notify, StopFailure: notify, Notification: notify
      }' "$settings" > "$settings.new" && mv "$settings.new" "$settings"
    detail "SessionStart, Stop, StopFailure, Notification"
}

# ================================
# Steps: WSL
# ================================

apt_install() { sudo env DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a apt-get install -y "$@"; }

step_apt() {
    sudo apt-get update
    xargs -a "$DOTFILES/packages/apt.txt" sudo env DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a apt-get install -y
    detail "$(grep -c . "$DOTFILES/packages/apt.txt") packages"
}

step_neovim() {
    if command -v nvim &> /dev/null; then detail "already installed"; return; fi
    local arch pkg tmp
    arch=$(uname -m)
    if [[ "$arch" == "aarch64" ]]; then arch=arm64; fi
    pkg="nvim-linux-${arch}"
    tmp=$(mktemp -d)
    curl -fsSLo "$tmp/$pkg.tar.gz" "https://github.com/neovim/neovim/releases/latest/download/$pkg.tar.gz"
    sudo rm -rf "/opt/$pkg"
    sudo tar -C /opt -xzf "$tmp/$pkg.tar.gz"
    sudo ln -sf "/opt/$pkg/bin/nvim" /usr/local/bin/nvim
    rm -rf "$tmp"
    detail "$(nvim --version | sed -n 1p)"
}

latest_tag() {  # latest_tag <owner/repo>: the tag of its latest GitHub release
    curl -fsSL "https://api.github.com/repos/$1/releases/latest" \
        | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p'
}

github_release() {
    # github_release <owner/repo> <binary> <file name>
    # Installs the latest release's binary into /usr/local/bin. In the file
    # name, {version} is the tag without its "v" and {arch} is x86_64 or arm64.
    local repo=$1 bin=$2 file=$3 tag arch tmp
    if command -v "$bin" &> /dev/null; then detail "already installed"; return; fi
    tag=$(latest_tag "$repo")
    arch=$(uname -m)
    if [[ "$arch" == "aarch64" ]]; then arch=arm64; fi
    file=${file//\{version\}/${tag#v}}
    file=${file//\{arch\}/$arch}
    tmp=$(mktemp -d)
    curl -fsSLo "$tmp/$file" "https://github.com/$repo/releases/download/$tag/$file"
    tar -C "$tmp" -xzf "$tmp/$file" "$bin"
    sudo install "$tmp/$bin" /usr/local/bin
    rm -rf "$tmp"
    detail "$tag"
}

step_lazygit() { github_release jesseduffield/lazygit lazygit 'lazygit_{version}_linux_{arch}.tar.gz'; }
step_lazysql() { github_release jorgerojas26/lazysql lazysql 'lazysql_Linux_{arch}.tar.gz'; }
step_lazyssh() { github_release Adembc/lazyssh     lazyssh 'lazyssh_Linux_{arch}.tar.gz'; }

step_yazi() {
    # Not in Ubuntu's archive; the project publishes a .deb on GitHub. Its
    # recommended extras (ffmpeg, ImageMagick...) are only for previews and
    # weigh hundreds of MB, so they're skipped.
    local tag tmp file
    if command -v yazi &> /dev/null; then detail "already installed"; return; fi
    tag=$(latest_tag sxyazi/yazi)
    file="yazi-$(uname -m)-unknown-linux-gnu.deb"
    tmp=$(mktemp -d)
    chmod 755 "$tmp"    # apt reads local .debs as its own _apt user
    curl -fsSLo "$tmp/$file" "https://github.com/sxyazi/yazi/releases/download/$tag/$file"
    apt_install --no-install-recommends "$tmp/$file"
    rm -rf "$tmp"
    detail "$tag"
}

step_node() {
    # nvm in ~/.nvm, then the current Node 24 LTS as its default. PROFILE=/dev/null
    # stops nvm's installer from editing .zshrc, which already loads nvm (and
    # is a dotstate link into this repo).
    local tag
    if [[ ! -s "$HOME/.nvm/nvm.sh" ]]; then
        tag=$(latest_tag nvm-sh/nvm)
        curl -fsSL "https://raw.githubusercontent.com/nvm-sh/nvm/$tag/install.sh" | PROFILE=/dev/null bash
    fi
    # nvm doesn't cope with set -e, so it runs in its own bash
    bash -c '
        source "$HOME/.nvm/nvm.sh"
        if [[ "$(nvm version 24)" == "N/A" ]]; then
            nvm install 24 && nvm alias default 24
        fi
    '
    detail "Node $(bash -c 'source "$HOME/.nvm/nvm.sh" && nvm version 24')"
}

step_lazydocker() {
    if command -v lazydocker &> /dev/null || [[ -x "$HOME/.local/bin/lazydocker" ]]; then
        detail "already installed"; return
    fi
    curl -fsSL https://raw.githubusercontent.com/jesseduffield/lazydocker/master/scripts/install_update_linux.sh | bash
}

step_fastfetch() {
    if command -v fastfetch &> /dev/null; then detail "already installed"; return; fi
    sudo add-apt-repository -y ppa:zhangsongcui3371/fastfetch || true
    sudo apt-get update
    if ! apt_install fastfetch; then warning "install failed (optional, skipped)"; fi
}

step_fastfetch_config() {
    # WSL mounts small read-only system disks (kernel modules, WSLg) that
    # fastfetch lists as 100% full. This is fastfetch's default module list
    # with read-only disks hidden. WSL only: on macOS the main disk is
    # read-only. An existing config is left alone.
    local file="$HOME/.config/fastfetch/config.jsonc"
    if [[ -e "$file" ]]; then detail "you already have one; left alone"; return; fi
    mkdir -p "${file%/*}"
    cat > "$file" <<'EOF'
{
  "$schema": "https://github.com/fastfetch-cli/fastfetch/raw/master/doc/json_schema.json",
  "modules": [
    "title", "separator", "os", "host", "kernel", "uptime", "packages",
    "shell", "display", "de", "wm", "wmtheme", "theme", "icons", "font",
    "cursor", "terminal", "terminalfont", "cpu", "gpu", "memory", "swap",
    { "type": "disk", "showReadOnly": false },
    "localip", "battery", "poweradapter", "locale", "break", "colors"
  ]
}
EOF
    detail "hides WSL's read-only system disks"
}

step_win32yank() {
    # Clipboard bridge so Neovim can copy and paste with Windows
    if command -v win32yank.exe &> /dev/null; then detail "already installed"; return; fi
    local tmp
    tmp=$(mktemp -d)
    curl -fsSLo "$tmp/win32yank.zip" https://github.com/equalsraf/win32yank/releases/download/v0.1.1/win32yank-x64.zip
    unzip -p "$tmp/win32yank.zip" win32yank.exe > "$tmp/win32yank.exe"
    chmod +x "$tmp/win32yank.exe"
    sudo mv "$tmp/win32yank.exe" /usr/local/bin/
    rm -rf "$tmp"
}

winget_apps() {
    # Prints "<id><TAB><name>" for each app in packages/winget.txt, where a
    # line is "<winget id>  # <name>" (the name defaults to the id).
    local line id name
    while IFS= read -r line || [[ -n "$line" ]]; do
        line=${line%$'\r'}
        id=${line%%#*}
        id=${id//[[:space:]]/}
        if [[ -z "$id" ]]; then continue; fi
        name=$id
        if [[ "$line" == *#* ]]; then
            name=${line#*#}
            name=${name#"${name%%[![:space:]]*}"}
        fi
        printf '%s\t%s\n' "$id" "$name"
    done < "$DOTFILES/packages/winget.txt"
}

joined() { local s; s=$(printf '%s, ' "$@"); printf '%s' "${s%, }"; }

step_windows_apps() {
    if ! command -v winget.exe &> /dev/null; then warning "winget.exe not found, skipped"; return; fi
    local id name present=0 new=() failed=() msg
    # The list is read on fd 3 and winget gets /dev/null: Windows programs
    # started from WSL swallow whatever is waiting on stdin, which used to
    # end this loop after the first app.
    while IFS=$'\t' read -r id name <&3; do
        # Check first: winget install exits non-zero for an app that's already there
        if winget.exe list --id "$id" -e --accept-source-agreements < /dev/null; then
            present=$((present + 1))
        elif winget.exe install --id "$id" -e --silent \
            --accept-package-agreements --accept-source-agreements < /dev/null; then
            new+=("$name")
        else
            failed+=("$name")
        fi
    done 3< <(winget_apps)
    msg="$present already there"
    if (( ${#new[@]} )); then msg="installed $(joined "${new[@]}"); $msg"; fi
    if (( ${#failed[@]} )); then
        warning "failed: $(joined "${failed[@]}"); $msg"
    else
        detail "$msg"
    fi
}

step_nerd_font() {
    local dir="$HOME/.local/share/fonts" style
    if [[ -f "$dir/MesloLGS NF Regular.ttf" ]]; then detail "already installed"; return; fi
    mkdir -p "$dir"
    for style in Regular Bold Italic "Bold Italic"; do
        curl -fsSLo "$dir/MesloLGS NF $style.ttf" \
            "https://github.com/romkatv/powerlevel10k-media/raw/master/MesloLGS%20NF%20${style// /%20}.ttf"
    done
    fc-cache -f "$dir"
    detail "MesloLGS NF"
}

win_env() {  # win_env NAME: a Windows environment variable, as a WSL path
    local value
    value=$(cd /mnt/c && cmd.exe /d /c "echo %$1%" < /dev/null | tr -d '\r')
    wslpath -u "$value"
}

step_windows_font() {
    # Windows Terminal draws WSL's text with Windows fonts, so MesloLGS NF has
    # to be installed on the Windows side too. Per-user install: copy the
    # TTFs the Nerd Font step downloaded into %LOCALAPPDATA%\Microsoft\Windows\Fonts
    # and register them under HKCU. No admin needed; Windows loads them at
    # the next sign-in.
    local fonts_dir style file added=0
    local reg_key='HKCU\Software\Microsoft\Windows NT\CurrentVersion\Fonts'
    fonts_dir="$(win_env LOCALAPPDATA)/Microsoft/Windows/Fonts"
    mkdir -p "$fonts_dir"
    for style in Regular Bold Italic "Bold Italic"; do
        file="MesloLGS NF $style.ttf"
        if [[ ! -f "$fonts_dir/$file" ]]; then
            cp "$HOME/.local/share/fonts/$file" "$fonts_dir/$file"
            added=$((added + 1))
        fi
        reg.exe add "$reg_key" /v "MesloLGS NF $style (TrueType)" /t REG_SZ \
            /d "$(wslpath -w "$fonts_dir/$file")" /f < /dev/null
    done
    if (( added )); then
        detail "installed; sign out of Windows and back in to load it"
    else
        detail "already installed"
    fi
}

step_windows_terminal() {
    # Windows Terminal's settings.json (stable and Preview): MesloLGS NF as
    # the font, and Catppuccin Mocha (from catppuccin/windows-terminal) as
    # the colour scheme and window theme. The scheme is also set on the
    # Ubuntu/WSL profiles, because Ubuntu's own scheme wins over the
    # defaults. The settings from before the first edit are kept as
    # settings.json.bak-dotfiles.
    local settings rc found=0 changed=0
    for settings in "$(win_env LOCALAPPDATA)"/Packages/Microsoft.WindowsTerminal*_8wekyb3d8bbwe/LocalState/settings.json; do
        if [[ ! -f "$settings" ]]; then continue; fi
        found=1
        rc=0
        python3 -I - "$settings" <<'PY' || rc=$?
import json, os, shutil, sys

NAME = "Catppuccin Mocha"
SCHEME = {
    "name": NAME,
    "cursorColor": "#F5E0DC", "selectionBackground": "#585B70",
    "background": "#1E1E2E", "foreground": "#CDD6F4",
    "black": "#45475A", "red": "#F38BA8", "green": "#A6E3A1", "yellow": "#F9E2AF",
    "blue": "#89B4FA", "purple": "#F5C2E7", "cyan": "#94E2D5", "white": "#BAC2DE",
    "brightBlack": "#585B70", "brightRed": "#F38BA8", "brightGreen": "#A6E3A1",
    "brightYellow": "#F9E2AF", "brightBlue": "#89B4FA", "brightPurple": "#F5C2E7",
    "brightCyan": "#94E2D5", "brightWhite": "#A6ADC8",
}
THEME = {
    "name": NAME,
    "tab": {"background": "#1E1E2EFF", "showCloseButton": "always", "unfocusedBackground": None},
    "tabRow": {"background": "#181825FF", "unfocusedBackground": "#11111BFF"},
    "window": {"applicationTheme": "dark"},
}

path = sys.argv[1]
with open(path, encoding="utf-8-sig") as f:   # Terminal may write a BOM
    data = json.load(f)                       # fails on comments: handled in bash
before = json.dumps(data, sort_keys=True)

def upsert(key, item):                        # replace by name, else append
    items = data.setdefault(key, [])
    for i, existing in enumerate(items):
        if isinstance(existing, dict) and existing.get("name") == item["name"]:
            items[i] = item
            return
    items.append(item)

upsert("schemes", SCHEME)
upsert("themes", THEME)
data["theme"] = NAME
profiles = data.setdefault("profiles", {})
if not isinstance(profiles, dict):            # very old list-style settings
    sys.exit(4)
defaults = profiles.setdefault("defaults", {})
defaults.setdefault("font", {})["face"] = "MesloLGS NF"
defaults["colorScheme"] = NAME
for profile in profiles.get("list", []):
    source = profile.get("source") or ""
    if "Wsl" in source or "Canonical" in source or "Ubuntu" in profile.get("name", ""):
        profile["colorScheme"] = NAME

if json.dumps(data, sort_keys=True) == before:
    sys.exit(3)
if not os.path.exists(path + ".bak-dotfiles"):
    shutil.copyfile(path, path + ".bak-dotfiles")
with open(path, "w", encoding="utf-8") as f:
    json.dump(data, f, indent=4, ensure_ascii=False)
    f.write("\n")
PY
        case $rc in
            0) changed=1 ;;
            3) ;;
            *) warning "couldn't edit settings.json; pick MesloLGS NF and Catppuccin Mocha in Terminal's Settings > Defaults > Appearance"
               return ;;
        esac
    done
    if (( ! found )); then
        warning "settings not found; open Windows Terminal once, then rerun"
    elif (( changed )); then
        detail "MesloLGS NF, Catppuccin Mocha"
    else
        detail "already MesloLGS NF, Catppuccin Mocha"
    fi
}

# ================================
# Steps: both
# ================================

step_oh_my_zsh() {
    if [[ -d "$HOME/.oh-my-zsh" ]]; then detail "already installed"; return; fi
    sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended
}

step_zsh_plugins() {
    # The plugins in .zshrc's plugins=() that don't come with Oh-My-Zsh
    local dir="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/plugins" entry name added=()
    for entry in \
        "zsh-autosuggestions     https://github.com/zsh-users/zsh-autosuggestions.git" \
        "zsh-syntax-highlighting https://github.com/zsh-users/zsh-syntax-highlighting.git" \
        "you-should-use          https://github.com/MichaelAquilina/zsh-you-should-use.git" \
        "zsh-bat                 https://github.com/fdellwing/zsh-bat.git"; do
        set -- $entry
        name=$1
        if [[ -d "$dir/$name" ]]; then continue; fi
        git clone --depth=1 "$2" "$dir/$name"
        added+=("$name")
    done
    if (( ${#added[@]} )); then detail "$(joined "${added[@]}")"; else detail "already installed"; fi
}

step_powerlevel10k() {
    local dir="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/themes/powerlevel10k"
    if [[ -d "$dir" ]]; then detail "already installed"; return; fi
    git clone --depth=1 https://github.com/romkatv/powerlevel10k.git "$dir"
}

step_oh_my_tmux() {
    if [[ -f "$HOME/.tmux/.tmux.conf" ]]; then
        detail "already installed"
    else
        # Keep any plugins already in ~/.tmux across the fresh clone
        local backup=""
        if [[ -d "$HOME/.tmux/plugins" ]]; then
            backup=$(mktemp -d)
            cp -r "$HOME/.tmux/plugins" "$backup/"
        fi
        rm -rf "$HOME/.tmux"
        git clone https://github.com/gpakosz/.tmux.git "$HOME/.tmux"
        if [[ -n "$backup" ]]; then
            mkdir -p "$HOME/.tmux/plugins"
            cp -r "$backup/plugins/." "$HOME/.tmux/plugins/"
            rm -rf "$backup"
        fi
    fi
    # ~/.tmux.conf must point to the oh-my-tmux base; dotstate links ~/.tmux.conf.local
    ln -sf "$HOME/.tmux/.tmux.conf" "$HOME/.tmux.conf"
}

step_tmux_plugins() {
    if [[ ! -d "$HOME/.tmux/plugins/tpm" ]]; then
        git clone https://github.com/tmux-plugins/tpm "$HOME/.tmux/plugins/tpm"
    fi
    if [[ ! -d "$HOME/.config/tmux/plugins/catppuccin" ]]; then
        mkdir -p "$HOME/.config/tmux/plugins"
        git clone -b v2.1.3 https://github.com/catppuccin/tmux.git "$HOME/.config/tmux/plugins/catppuccin/tmux"
    fi
    detail "TPM, Catppuccin"
}

step_dotstate() {
    if command -v dotstate &> /dev/null || [[ -x "$HOME/.local/bin/dotstate" ]]; then
        detail "already installed"; return
    fi
    # The tracked .zshrc already puts ~/.local/bin on PATH, so keep the
    # installer from appending to shell config files.
    curl -fsSL https://dotstate.serkan.dev/install.sh | bash -s -- --no-modify-path
    detail "~/.local/bin/dotstate"
}

step_git() {
    if [[ "$KEEP_GIT_IDENTITY" == true ]]; then
        detail "kept $(git config --global user.name)"
    elif [[ "$IS_WORK_MACHINE" == true ]]; then
        if [[ -n "$GIT_NAME" ]]; then git config --global user.name "$GIT_NAME"; fi
        if [[ -n "$GIT_EMAIL" ]]; then git config --global user.email "$GIT_EMAIL"; fi
        detail "work identity set; add SSH keys or a token for GitLab"
    else
        detail "personal .gitconfig comes from dotstate"
    fi
    git config --global init.defaultBranch main
    git config --global core.editor nvim
    git config --global pull.rebase false
}

step_default_shell() {
    if [[ "$SHELL" == *zsh ]]; then detail "already zsh"; return; fi
    sudo chsh -s "$(command -v zsh)" "$USER"
    detail "zsh, from your next terminal"
}

# ================================
# Main
# ================================

main() {
    printf "Koko's Dotfiles install log, %s\n" "$(date)" > "$LOG"
    show_title

    # ── Platform: macOS or WSL, nothing else ──
    local platform
    if [[ "$OS" == "Darwin" ]]; then
        platform="macOS $(sw_vers -productVersion) · $(uname -m)"
    elif grep -qi microsoft /proc/version 2>/dev/null; then
        IS_WSL=true
        platform="WSL · $(. /etc/os-release 2>/dev/null; echo "${PRETTY_NAME:-Linux}") · $(uname -m)"
        if ! command -v apt-get &> /dev/null; then
            error "This WSL distro has no apt. The installer needs Ubuntu or Debian."
            exit 1
        fi
    else
        error "Koko's Dotfiles are for macOS and WSL only."
        exit 1
    fi
    if [[ ! -f "$DOTFILES/packages/apt.txt" || ! -f "$DOTFILES/packages/brew.txt" ]]; then
        error "Can't find the package lists in $DOTFILES_SHOWN/packages."
        note "Run install.sh from inside the cloned repo."
        exit 1
    fi

    # ── Welcome ──
    printf '%s %s%sWelcome to Koko'"'"'s Dotfiles!%s\n' "$P" "$TEXT" "$B" "$R"
    note "My terminal setup for macOS and WSL: zsh, tmux, Neovim and the tools around them."
    echo
    say "Here's what this will do:"
    if [[ "$IS_WSL" == true ]]; then
        item "Install zsh, tmux, fzf, ripgrep, fd, bat, delta, btop and .NET 10 with apt"
        item "Install Neovim, lazygit, lazydocker, lazysql, lazyssh, yazi and fastfetch"
        item "Install Node 24 with nvm"
        local app_names=() app_id app_name
        while IFS=$'\t' read -r app_id app_name; do app_names+=("$app_name"); done < <(winget_apps)
        item "Install Windows apps with winget:"
        printf '%s       %s%s%s\n' "$P" "$SUBTEXT0" "$(joined "${app_names[@]}")" "$R"
    else
        item "Install Homebrew, Neovim, tmux, sketchybar and other CLI tools"
        item "Install lazygit, lazydocker, lazysql, lazyssh, btop, yazi and fastfetch"
        item "Install Ghostty"
    fi
    item "Install Oh-My-Zsh, Powerlevel10k, oh-my-tmux and their plugins"
    if [[ "$IS_WSL" == true ]]; then
        item "Install the MesloLGS Nerd Font in WSL and Windows"
        item "Set Windows Terminal to MesloLGS NF and Catppuccin Mocha"
        item "Hide WSL's read-only system disks in fastfetch"
    fi
    item "Install dotstate, which links your configs from this repo"
    if [[ "$IS_WSL" != true ]]; then item "Set up the bottom bar"; fi
    item "Set up git and make zsh your default shell"
    echo
    printf '%s %sDetected%s  %s%s%s\n' "$P" "$SAPPHIRE$B" "$R" "$TEXT" "$platform" "$R"
    echo

    # ── Questions, all up front so the rest runs unattended ──
    # One yes/no for everything: the configs expect all of these tools.
    ask "Install all of this?" "[Y/n]"
    if [[ $REPLY =~ ^[Nn] ]]; then
        note "Okay, nothing was installed."
        exit 0
    fi
    # Git identity: keep one that's already set (a rerun, or a personal
    # machine whose .gitconfig dotstate already linked); otherwise ask.
    local git_name="" git_email=""
    if command -v git &> /dev/null; then
        git_name=$(git config --global user.name || true)
        git_email=$(git config --global user.email || true)
    fi
    if [[ -n "$git_name" && -n "$git_email" ]]; then
        KEEP_GIT_IDENTITY=true
        printf '%s %sGit%s  %skeeping %s <%s>%s\n' "$P" "$SAPPHIRE$B" "$R" "$TEXT" "$git_name" "$git_email" "$R"
    else
        ask "Is this a work machine?" "[y/N]"
        if [[ $REPLY =~ ^[Yy]$ ]]; then
            IS_WORK_MACHINE=true
            ask "  Git name ›"
            GIT_NAME=$REPLY
            ask "  Git email ›"
            GIT_EMAIL=$REPLY
        fi
    fi
    note "Some steps need sudo. Enter your password once, here."
    sudo -v -p "$(printf '%s %sPassword for sudo ›%s ' "$P" "$BLUE$B" "$R")"
    # Keep sudo's timestamp fresh until the install finishes. Its output goes
    # to /dev/null so a leftover `sleep` can't hold a pipe open after exit.
    ( while kill -0 "$$" 2>/dev/null; do sudo -n true 2>/dev/null || true; sleep 50; done ) > /dev/null 2>&1 &
    SUDO_KEEPALIVE=$!
    echo

    # ── Install ──
    say "Installing. This takes a few minutes."
    note "Full output goes to $LOG_SHOWN"
    echo
    if [[ "$IS_WSL" == true ]]; then
        run_step "apt packages"        "the slow one..."              step_apt
        run_step "Neovim"              "downloading..."               step_neovim
        run_step "Lazygit"             "downloading..."               step_lazygit
        run_step "Lazydocker"          "downloading..."               step_lazydocker
        run_step "Lazysql"             "downloading..."               step_lazysql
        run_step "Lazyssh"             "downloading..."               step_lazyssh
        run_step "Yazi"                "downloading..."               step_yazi
        run_step "Node"                "installing nvm and Node..."   step_node
        run_step "Fastfetch"           "installing..."                step_fastfetch
        run_step "Fastfetch config"    "writing..."                   step_fastfetch_config
        run_step "win32yank"           "downloading..."               step_win32yank
        run_step "Windows apps"        "approve any Windows pop-ups"  step_windows_apps
    else
        run_step "Homebrew"            "installing..."                step_homebrew
        if [[ -x /opt/homebrew/bin/brew ]]; then eval "$(/opt/homebrew/bin/brew shellenv)"; fi
        run_step "Brew packages"       "the slow one..."              step_brew_packages
        run_step "Brew apps"           "installing..."                step_brew_apps
    fi
    run_step "Oh-My-Zsh"               "installing..."                step_oh_my_zsh
    run_step "Zsh plugins"             "cloning..."                   step_zsh_plugins
    run_step "Powerlevel10k"           "cloning..."                   step_powerlevel10k
    run_step "oh-my-tmux"              "cloning..."                   step_oh_my_tmux
    run_step "tmux plugins"            "cloning..."                   step_tmux_plugins
    if [[ "$IS_WSL" == true ]]; then
        run_step "Nerd Font"           "downloading..."               step_nerd_font
        run_step "Windows font"        "installing for Windows..."    step_windows_font
        run_step "Windows Terminal"    "updating settings..."         step_windows_terminal
    fi
    run_step "dotstate"                "downloading..."               step_dotstate
    if [[ "$IS_WSL" != true ]]; then
        run_step "Bottom bar"          "loading..."                   step_bottombar
        run_step "System watch"        "loading..."                   step_syswatch
        run_step "Claude hooks"        "merging..."                   step_claude_hooks
    fi
    run_step "Git"                     "configuring..."               step_git
    run_step "Default shell"           "switching..."                 step_default_shell
    echo

    # ── Done ──
    local w=50 repo_line="   repo $DOTFILES_SHOWN, then pick"
    if (( ${#repo_line} + 4 > w )); then w=$(( ${#repo_line} + 4 )); fi
    line() { printf '  %s│%s  %s%-*s%s%s│%s\n' "$OVERLAY0" "$R" "$2" $((w - 2)) "$1" "$R" "$OVERLAY0" "$R"; }
    printf '  %s╭─ %s%sAll done%s%s %s╮%s\n' "$OVERLAY0" "$GREEN" "$B" "$R" "$OVERLAY0" "$(rule $((w - 11)))" "$R"
    line "" ""
    line "Next steps" "$TEXT$B"
    line "1  Run ~/.local/bin/dotstate: Local mode," "$SUBTEXT1"
    line "$repo_line" "$SUBTEXT1"
    line "   this machine's profile" "$SUBTEXT1"
    line "2  Restart your terminal" "$SUBTEXT1"
    line "3  Open tmux; plugins install on first run" "$SUBTEXT1"
    line "" ""
    printf '  %s╰%s╯%s\n' "$OVERLAY0" "$(rule "$w")" "$R"
    echo
    if [[ "$IS_WSL" == true ]]; then
        printf '%s %sWSL%s  %sIf prompt icons show as boxes, sign out of Windows and back in once%s\n' \
            "$P" "$YELLOW$B" "$R" "$SUBTEXT0" "$R"
        echo
    fi
}

main "$@"
