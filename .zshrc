# Rex has no shell setting and starts a login zsh, so hand its tabs to nu
# here, as terminal_shell does for Ghostty and herdr. `-c` calls stay in zsh.
if [[ -n $REX_BLOCK && -o login && -o interactive && -z $ZSH_EXECUTION_STRING ]] && command -v nu >/dev/null; then
  if (( ${#rex_argv} )); then
    # Rex is resuming an agent: it fills rex_argv and starts it at the first
    # prompt. Stay in zsh until the agent exits and Rex clears rex_argv.
    __rex_nu_after_resume() { (( ${#rex_argv} )) || exec nu; }
    precmd_functions+=(__rex_nu_after_resume)
  else
    # Rex resumed nothing in this pane. resume_rex_harnesses keeps its own record of the
    # harness conversation each pane ran, for the cases Rex loses. Only the
    # pane's first shell, the one login starts, resumes from it.
    if [[ -r ${RESUME_REX_HARNESSES_STATE:-~/.local/state/resume-rex-harnesses}/${REX_BLOCK#block:} && $(ps -o comm= -p $PPID) == *login ]] &&
      pane_command=$(~/dev/rex-tracks/bin/rex-tracks command); then
      RESUME_REX_HARNESSES_COMMAND=$pane_command exec nu -e 'let command = ($env.RESUME_REX_HARNESSES_COMMAND | lines); hide-env RESUME_REX_HARNESSES_COMMAND; run-external ...$command'
    fi
    exec nu
  fi
fi

export ZSH="$HOME/.oh-my-zsh"
ZSH_THEME="powerlevel10k/powerlevel10k"
DISABLE_AUTO_UPDATE="true"
plugins=(sudo zsh-autosuggestions zsh-syntax-highlighting)

# Instant prompt renders the prompt twice.
typeset -g POWERLEVEL9K_INSTANT_PROMPT=off

# Skips the completion folder permission check (compaudit), about 60 ms per
# shell. Run `compaudit` by hand to check those folders.
ZSH_DISABLE_COMPFIX=true

source $ZSH/oh-my-zsh.sh

function cling() {
    local folders=()
    for arg in "$@"; do
        if [ -d "$arg" ]; then
            folders+=("$arg")
        elif [ -f "$arg" ]; then
            folders+=("$(dirname "$arg")")
        fi
    done
    open -a Cling "${folders[@]}"
}

# Claude Code snapshots this shell for its tools; colour codes and icons break parsing of ls output.
if [[ -z $CLAUDECODE ]]; then
  alias l='eza -l --colour=always --icons=always'
  alias ls='eza -l --colour=always --icons=always'
  alias ll='eza -lah --colour=always --icons=always --group-directories-first'
  alias la='eza -a --colour=always --icons=always'
fi

bindkey '^E' end-of-line
bindkey '^A' beginning-of-line
bindkey '^N' menu-complete
bindkey '^P' reverse-menu-complete

# Sources the setup code a command prints, saved in ~/.cache/zsh-init so
# the command runs only when its binary is newer than the saved copy.
# The file name comes from the whole command line, so new flags save anew.
# Only for commands whose output never changes between shells: mise's
# output holds the current PATH, so mise stays uncached below.
_source_cached_init() {
  local binary=${commands[$1]}
  [[ -n $binary ]] || return
  local cache=${XDG_CACHE_HOME:-$HOME/.cache}/zsh-init/${(j:_:)${@//[^A-Za-z0-9-]/}}.zsh
  if [[ ! -s $cache || $binary -nt $cache ]]; then
    mkdir -p ${cache:h}
    "$@" >| $cache || { rm -f $cache; return 1; }
  fi
  source $cache
}

# fzf: Ctrl + T files, Alt + C cd
_source_cached_init fzf --zsh

# atuin: Ctrl + R history, shared with nushell. Loads after fzf to take
# Ctrl + R; Up stays zsh's own history.
_source_cached_init atuin init zsh --disable-up-arrow

# zoxide: `z <part of a path>` jumps to a folder visited before
_source_cached_init zoxide init zsh

alias skim='/Applications/Skim.app/Contents/MacOS/Skim'
alias vi="$EDITOR"

[[ ! -f ~/.p10k.zsh ]] || source ~/.p10k.zsh

# opencode; before mise activate, so mise's tools stay first in PATH
export PATH=/Users/xein/.opencode/bin:$PATH

eval "$(mise activate zsh)"
