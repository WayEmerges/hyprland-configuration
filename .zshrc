# Auto-start tmux in every new interactive terminal
if [[ -z "$TMUX" && "$TERM" != screen* && "$TERM" != tmux* ]] && command -v tmux >/dev/null; then
  exec tmux new-session -A -s main
fi

# ls colors: classic Ubuntu/xterm-style palette (~/.dircolors). Codes are
# ANSI indices, so they follow kitty's color scheme automatically.
if command -v dircolors >/dev/null 2>&1; then
  eval "$(dircolors "$HOME/.dircolors")"
fi

# Terminal/pane title: just the username, not user@host:cwd
DISABLE_AUTO_TITLE="true"
function _term_title() { print -Pn "\e]0;c3ntral\a" }
precmd_functions+=(_term_title)

export ZSH="$HOME/.oh-my-zsh"

ZSH_THEME="robbyrussell"

plugins=(git sudo pip docker gh)

[[ -f ~/.bash_aliases ]] && source ~/.bash_aliases

source $ZSH/oh-my-zsh.sh

alias memgt100m='ps -eo comm,rss --no-headers | awk '\''{rss[$1]+=$2} END{for (c in rss) if (rss[c]>102400) printf "%-20s %6.2f GB\n", c, rss[c]/1024/1024}'\'' | sort -k2,2nr'

function precmd {
    if ! builtin zle; then
        print -n "\e]133;D\e\\"
    fi
}
function preexec {
    print -n "\e]133;C\e\\"
}

if command -v zoxide >/dev/null 2>&1; then
  eval "$(zoxide init zsh)"
fi

fastfetch
