# zsh configuration
# Managed with GNU Stow in ~/dotfiles/zsh

# PATH is set in ~/.zshenv so non-interactive and login shells get it too.

# History settings
HISTFILE="$HOME/.zsh_history"
HISTSIZE=10000
SAVEHIST=10000
setopt SHARE_HISTORY          # Share history between active terminal sessions
setopt HIST_IGNORE_DUPS       # Do not record duplicate consecutive commands
setopt HIST_IGNORE_SPACE      # Do not record commands beginning with space
setopt HIST_REDUCE_BLANKS     # Clean up extra whitespace

# Interactive Tab completion styling
autoload -Uz compinit
compinit -d "$HOME/.cache/zcompdump"
zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}'
zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"

# Plugins (packaged in Fedora)
# 1. Autosuggestions (ghost text completion as you type)
if [ -f /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh ]; then
    source /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh
    ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE="fg=#555555"
    ZSH_AUTOSUGGEST_STRATEGY=(history completion)
fi

# 2. Syntax Highlighting (must be loaded after completion)
if [ -f /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]; then
    source /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
fi

# Helpful aliases
alias ls='ls --color=auto'
alias ll='ls -la'
alias grep='grep --color=auto'
alias neofetch='fastfetch'
alias appi='appimage install'    # appi ~/Downloads/Some.AppImage

# sudo asks for the password in the desktop's own prompt (scripts/askpass.py), and in the
# terminal when the desktop isn't there. Not when told to read it from stdin (-S).
if [[ -n $WAYLAND_DISPLAY && -x $HOME/.config/quickshell/scripts/askpass.py ]]; then
    export SUDO_ASKPASS="$HOME/.config/quickshell/scripts/askpass.py"
    sudo() {
        local a
        for a in "$@"; do
            [[ $a == -- || $a != -* ]] && break
            [[ $a == --stdin || $a == --askpass || ( $a != --* && $a == *[SA]* ) ]] && { command sudo "$@"; return; }
        done
        command sudo -A "$@"
    }
fi

# Node Version Manager (nvm)
# The nvm installer only patches ~/.bashrc (login shell is bash), but
# kitty launches zsh, so nvm must be loaded here too. No-op if nvm
# isn't installed. See docs/zsh.md.
export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"
[ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"

# fastfetch: use the theme engine's generated config when it exists
fastfetch() {
    local themed="${XDG_CACHE_HOME:-$HOME/.cache}/theme/fastfetch.jsonc"
    if [ -f "$themed" ]; then
        command fastfetch -c "$themed" "$@"
    else
        command fastfetch "$@"
    fi
}

# Dynamic Starship Prompt (synced with theme engine)
export STARSHIP_CONFIG="${XDG_CACHE_HOME:-$HOME/.cache}/theme/starship.toml"
if command -v starship >/dev/null 2>&1; then
    eval "$(starship init zsh)"
fi

# A new kitty window names the theme's color at the right end of its first prompt, until Enter.
# The theme engine works out the name (theme/color_names.py). See docs/zsh.md.
if [[ -o interactive && $TERM == xterm-kitty ]]; then
    zmodload zsh/system
    autoload -Uz add-zsh-hook
    typeset -g _iro_greeting= _iro_rprompt= _iro_fd= _iro_pipe=

    _iro_greeting_read() {
        local -a color
        color=("${(@f)$(cat -- "${XDG_CACHE_HOME:-$HOME/.cache}/theme/color-name" 2>/dev/null)}")
        _iro_greeting=
        (( $#color == 2 )) && _iro_greeting="%F{88}━━━━━━━━━%f  $color[1]%F{8}, the color of $color[2]%f"
    }

    # A theme change while it shows: the engine writes to this pipe (tell_greetings in theme/apply.py)
    _iro_greeting_changed() {
        local bytes
        sysread -i $1 bytes || { _iro_greeting_close; return 0; }
        _iro_greeting_read
        RPROMPT=$_iro_greeting
        zle reset-prompt
    }

    _iro_greeting_close() {
        [[ -n $_iro_fd ]] || return 0
        zle -F $_iro_fd; exec {_iro_fd}>&-; _iro_fd=
        command rm -f -- $_iro_pipe
    }

    _iro_greeting_show() {
        add-zsh-hook -d precmd _iro_greeting_show
        _iro_greeting_read
        [[ -n $_iro_greeting ]] || return 0
        _iro_rprompt=$RPROMPT
        RPROMPT=$_iro_greeting
        setopt transient_rprompt
        add-zsh-hook precmd _iro_greeting_end
        add-zsh-hook zshexit _iro_greeting_close
        [[ -d $XDG_RUNTIME_DIR ]] || return 0
        _iro_pipe=$XDG_RUNTIME_DIR/iro-greeting/$$
        [[ -d ${_iro_pipe:h} ]] || command mkdir -p -m 700 -- ${_iro_pipe:h}
        [[ -p $_iro_pipe ]] || command mkfifo -m 600 -- $_iro_pipe || return 0
        sysopen -rw -o cloexec -u _iro_fd $_iro_pipe && zle -F $_iro_fd _iro_greeting_changed
        return 0
    }

    _iro_greeting_end() {
        add-zsh-hook -d precmd _iro_greeting_end
        _iro_greeting_close
        RPROMPT=$_iro_rprompt
        unsetopt transient_rprompt
    }

    add-zsh-hook precmd _iro_greeting_show
fi

# Machine-local settings. An `if` keeps the exit status 0 when the file is absent.
if [[ -f ~/.zshrc.local ]]; then source ~/.zshrc.local; fi
