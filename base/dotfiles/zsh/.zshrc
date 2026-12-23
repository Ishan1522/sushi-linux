# --- Sushi Linux zsh ---
export EDITOR=nvim
export VISUAL=nvim
export PATH="$HOME/.local/bin:$PATH"

# history
HISTFILE=~/.zsh_history
HISTSIZE=50000
SAVEHIST=50000
setopt HIST_IGNORE_DUPS HIST_IGNORE_SPACE SHARE_HISTORY INC_APPEND_HISTORY

# nicer shell behaviour
setopt AUTO_CD INTERACTIVE_COMMENTS PROMPT_SUBST
bindkey -e
bindkey '^[[A' history-search-backward
bindkey '^[[B' history-search-forward

# completion
autoload -Uz compinit && compinit
zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Z}'

# prompt:  🍣 user@host ~/dir (git-branch) ❯   (plain ASCII on the Linux text console,
# which has no emoji font)
autoload -Uz vcs_info
precmd() { vcs_info }
zstyle ':vcs_info:git:*' formats ' (%b)'
if [[ $TERM == linux ]]; then
    PROMPT='%F{green}%n@%m%f %F{blue}%~%f%F{yellow}${vcs_info_msg_0_}%f %(?.%F{green}.%F{red})>%f '
else
    PROMPT='🍣 %F{green}%n@%m%f %F{blue}%~%f%F{yellow}${vcs_info_msg_0_}%f %(?.%F{green}.%F{red})❯%f '
fi

# aliases
alias ll='ls -lah --color=auto'
alias ls='ls --color=auto'
alias grep='grep --color=auto'
alias v='nvim'
alias gs='git status -sb'
alias update='sushi update'

# plugins (installed by the base role)
for p in /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh \
         /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh; do
    [ -r "$p" ] && source "$p"
done
