export ZSH="$HOME/.oh-my-zsh"

# Lazy tool commands (fallback if not installed)
command -v lazygit >/dev/null 2>&1 || alias lazygit="echo 'lazygit not installed'"
command -v lazydocker >/dev/null 2>&1 || alias lazydocker="echo 'lazydocker not installed'"
command -v lazysql >/dev/null 2>&1 || alias lazysql="echo 'lazysql not installed'"

ZSH_THEME="powerlevel10k/powerlevel10k"

plugins=(git zsh-autosuggestions zsh-syntax-highlighting you-should-use zsh-bat z)

source $ZSH/oh-my-zsh.sh

# ================================
# Detect OS
# ================================
case "$OSTYPE" in
  darwin*)   export OS_TYPE="mac" ;;
  linux*)
    if grep -qi microsoft /proc/version 2>/dev/null; then
      export OS_TYPE="wsl"
    else
      export OS_TYPE="linux"
    fi
    ;;
  *) export OS_TYPE="unknown" ;;
esac

# ================================
# Common Aliases
# ================================
alias zshconfig="nvim ~/.zshrc"
alias tmuxconfig="nvim ~/.config/tmux/tmux.conf.local"
alias zshreload="source ~/.zshrc"
alias ohmyzsh="nvim ~/.oh-my-zsh"
alias nvimconfig="nvim ~/.config/nvim"
alias lg="lazygit"
alias ld="lazydocker"
alias cs="./scripts/cs"
alias hris="~/Documents/company-suite/"

# Navigation shortcuts
alias ..="cd .."
alias ...="cd ../.."
alias ....="cd ../../.."

# Better ls
alias ll="ls -lah"
alias la="ls -A"
alias l="ls -CF"

# ================================
# OS-Specific Configuration
# ================================
if [[ "$OS_TYPE" == "mac" ]]; then
    # macOS-specific aliases
    alias ghosttycfg='nvim "$HOME/Library/Application Support/com.mitchellh.ghostty/config"'

    # .NET (macOS path)
    export DOTNET_ROOT="/usr/local/share/dotnet"
    export PATH="$DOTNET_ROOT:$PATH"
fi

if [[ "$OS_TYPE" == "wsl" ]]; then
    # WSL-specific aliases
    alias explorer="explorer.exe"
    alias open="explorer.exe"
    alias clip="clip.exe"
    alias pwsh="powershell.exe"

    # Open current directory in Windows Explorer
    alias winopen='explorer.exe $(wslpath -w .)'

    # .NET (Linux path) — user-local install takes priority: company-suite's global.json
    # pins 8.0.424, which Ubuntu's apt feed cannot provide (its dotnet-sdk-8.0 package tops
    # out at 8.0.127, a different feature band). Installed via dotnet-install.sh into
    # ~/.dotnet. /usr/lib/dotnet (apt-managed, has 10.0.108) stays on PATH after it.
    export DOTNET_ROOT="$HOME/.dotnet"
    export PATH="$HOME/.dotnet:$HOME/.dotnet/tools:/usr/lib/dotnet:$PATH"

    # Fix interop for some WSL setups
    export WSL_INTEROP_PATH="/run/WSL"

    # Windows home directory shortcut
    export WINHOME="/mnt/c/Users/$(cmd.exe /c 'echo %USERNAME%' 2>/dev/null | tr -d '\r')"
    alias cdwin='cd "$WINHOME"'
fi

if [[ "$OS_TYPE" == "linux" ]]; then
    # Native Linux config
    export DOTNET_ROOT="/usr/lib/dotnet"
    export PATH="$DOTNET_ROOT:$HOME/.dotnet/tools:$PATH"
fi

# ================================
# Path additions
# ================================
# Add local bin to PATH
export PATH="$HOME/.local/bin:$PATH"

# Neovim from /opt (for Linux appimage install)
[[ -d "/opt/nvim-linux64/bin" ]] && export PATH="/opt/nvim-linux64/bin:$PATH"

# ================================
# Powerlevel10k
# ================================
[[ ! -f ~/.p10k.zsh ]] || source ~/.p10k.zsh

# ================================
# Fastfetch on shell start (only in new tmux sessions)
# ================================
if command -v fastfetch &> /dev/null && [[ -n "$TMUX" ]] && [[ $(tmux display-message -p '#{window_panes}') -eq 1 ]] && [[ $(tmux display-message -p '#{pane_index}') -eq 1 ]]; then
  fastfetch
fi

# ================================
# Auto-start tmux
# ================================
if command -v tmux &> /dev/null && [ -z "$TMUX" ]; then
  tmux new-session || echo "tmux failed, continuing in shell"
fi
export PATH="$HOME/.nvm/versions/node/v24.11.1/bin:$PATH"
alias fixnet='sudo bash /usr/local/bin/wsl-fix-network.sh && cat /tmp/wsl-network.log'
