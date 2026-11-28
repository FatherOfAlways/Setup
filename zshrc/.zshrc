# ---------- Ghostty ---------- #

# Manual Shell Integration Setup (only set when running inside Ghostty)
# More: https://ghostty.org/docs/features/shell-integration
if [ -n "${GHOSTTY_RESOURCES_DIR}" ]; then
    builtin source "${GHOSTTY_RESOURCES_DIR}/shell-integration/zsh/ghostty-integration"
fi


# ---------- Environment ---------- #

# Homebrew
# More: https://docs.brew.sh/Installation
if [[ -x /opt/homebrew/bin/brew ]]; then
  eval "$(/opt/homebrew/bin/brew shellenv)"                 # macOS
elif [[ -x /home/linuxbrew/.linuxbrew/bin/brew ]]; then
  eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"    # Linux
fi
[[ -d /usr/local/sbin ]] && export PATH="/usr/local/sbin:$PATH"

# packwiz
export PATH="$HOME/.local/bin:$PATH"


# ---------- Oh My Posh ---------- #

# Enable oh-my-posh (Vanilla)
# eval "$(oh-my-posh init zsh --config "$HOME/.poshthemes/TheCollabShortLongpath-2.4.omp.json")"

# Enable oh-my-posh (Advanced)
# LC_DEVICE_TYPE has to be set up on the client as environmental variable/custom SSH directive/startup command
if [[ "$LC_DEVICE_TYPE" == "iphone" ]]; then
  # Loads the compact theme if the LC_DEVICE_TYPE matches "iphone"
  eval "$(oh-my-posh init zsh --config "$HOME/.poshthemes/MainStripped-1.5.omp.json")"
else
  # Defaults to your main theme for everything else
  eval "$(oh-my-posh init zsh --config "$HOME/.poshthemes/MainLongpath-1.5.omp.json")"
fi


# ---------- ZSH Settings ---------- #

# Autocorrect
# setopt CORRECT

# One blank line before the first prompt of an SSH session (oh-my-posh handles the newline after)
autoload -Uz add-zsh-hook
_first_prompt_newline() {
  print ""
  add-zsh-hook -d precmd _first_prompt_newline   # remove itself after the first run
}
[[ -n "$SSH_CONNECTION" ]] && add-zsh-hook precmd _first_prompt_newline

# Word boundaries for Opt+Left/Right/Backspace (stop at / . =)
WORDCHARS='*?_-[]~&;!#$%^(){}<>'

# History
HISTFILE="$HOME/.zsh_history"
HISTSIZE=10000
SAVEHIST=$HISTSIZE
setopt EXTENDED_HISTORY          # Write timestamps to history
setopt HIST_EXPIRE_DUPS_FIRST    # Expire duplicate entries first
setopt HIST_IGNORE_DUPS          # Don't record dupes in a row
setopt HIST_IGNORE_ALL_DUPS      # Delete old dupe when new one logged
setopt HIST_FIND_NO_DUPS         # Do not display a line previously found
setopt HIST_IGNORE_SPACE         # Don't record lines starting with a space
setopt SHARE_HISTORY             # Share history across shell instances

# Native Tab Completion (before plugins/tools that register completions)
autoload -Uz compinit && compinit
zstyle ':completion:*' menu select   # Highlight the selected item in the Tab menu

# Colors (needed by the you-should-use message format below)
autoload -U colors && colors


# ---------- ZSH Plugins ---------- #

if [[ "$OSTYPE" == "darwin"* ]]; then
  ZSH_PLUGIN_DIR="/opt/homebrew/share"     # macOS (Homebrew)
else
  ZSH_PLUGIN_DIR="$HOME/.zsh/plugins"      # Ubuntu / Linux (Git Clones)
fi

# zsh-autosuggestions
source "$ZSH_PLUGIN_DIR/zsh-autosuggestions/zsh-autosuggestions.zsh"

# you-should-use
export YSU_MESSAGE_POSITION="before"
export YSU_MESSAGE_FORMAT="${fg[yellow]}💡 Command '${reset_color}${bold_color}${fg[blue]}%command${reset_color}${fg[yellow]}' has an existing alias: '${reset_color}${bold_color}${fg[blue]}%alias${reset_color}${fg[yellow]}'.${reset_color}"
source "$ZSH_PLUGIN_DIR/zsh-you-should-use/you-should-use.plugin.zsh"

# zsh-histlist (custom)
source "$HOME/.zsh/plugins/zsh-histlist/zsh-histlist.plugin.zsh"

# FZF
export FZF_DEFAULT_OPTS='--height 25% --layout=reverse'
[ -f ~/.fzf.zsh ] && source ~/.fzf.zsh

# zsh-syntax-highlighting (after everything that defines widgets)
source "$ZSH_PLUGIN_DIR/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"

# zsh-history-substring-search (after zsh-syntax-highlighting, per its README)
HISTORY_SUBSTRING_SEARCH_PREFIXED=true                        # Match only the beginning
HISTORY_SUBSTRING_SEARCH_HIGHLIGHT_FOUND=''                   # Disable string highlighting
HISTORY_SUBSTRING_SEARCH_HIGHLIGHT_NOT_FOUND=''
source "$ZSH_PLUGIN_DIR/zsh-history-substring-search/zsh-history-substring-search.zsh"

bindkey '^[[A' history-substring-search-up                    # Standard terminal escape sequences
bindkey '^[[B' history-substring-search-down
bindkey '^[OA' history-substring-search-up                    # SSH / Application Mode escape sequences
bindkey '^[OB' history-substring-search-down
if [[ -n "$terminfo[kcuu1]" ]]; then                          # terminfo fallback for dynamic terminal environments
  bindkey "$terminfo[kcuu1]" history-substring-search-up
fi
if [[ -n "$terminfo[kcud1]" ]]; then
  bindkey "$terminfo[kcud1]" history-substring-search-down
fi


# ---------- Tools ---------- #

# Node Version Manager (skipped where nvm isn't installed)
export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"                    # This loads nvm
[ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"  # This loads nvm bash_completion


# ---------- Aliases & Local ---------- #

[[ -f "$HOME/.zshrc_aliases" ]] && source "$HOME/.zshrc_aliases"   # Shared aliases
[[ -f "$HOME/.zshrc_local" ]]   && source "$HOME/.zshrc_local"     # Machine-specific (not synced)