#!/usr/bin/env bash
# Terminal UI helpers for the installer, in plain Bash (ANSI + read).
# Prompts read from $DOTS_TTY (default /dev/tty) so they work under `curl | bash`.
# Colors appear only when stdout is a terminal and NO_COLOR is unset.

if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
    UI_BOLD=$'\e[1m'; UI_DIM=$'\e[2m'; UI_RESET=$'\e[0m'
    UI_ACCENT=$'\e[38;5;153m'; UI_GREEN=$'\e[38;5;114m'
    UI_YELLOW=$'\e[38;5;179m'; UI_RED=$'\e[38;5;167m'
else
    UI_BOLD=''; UI_DIM=''; UI_RESET=''; UI_ACCENT=''; UI_GREEN=''; UI_YELLOW=''; UI_RED=''
fi

ui_header() { printf '\n%s%s━━ %s%s\n' "$UI_BOLD" "$UI_ACCENT" "$1" "$UI_RESET"; }
ui_info()   { printf '  %s\n' "$*"; }
ui_ok()     { printf '  %s✓%s %s\n' "$UI_GREEN" "$UI_RESET" "$*"; }
ui_warn()   { printf '  %s!%s %s\n' "$UI_YELLOW" "$UI_RESET" "$*"; }
ui_error()  { printf '  %s✗ %s%s\n' "$UI_RED" "$*" "$UI_RESET" >&2; }
ui_dim()    { printf '  %s%s%s\n' "$UI_DIM" "$*" "$UI_RESET"; }

# ui__read VAR: read one line of user input into VAR; returns 1 on EOF.
# The input stream is opened once so successive prompts read successive lines.
ui__read() {
    if [ -z "${UI_FD:-}" ]; then
        exec {UI_FD}<"${DOTS_TTY:-/dev/tty}" || return 1
    fi
    IFS= read -r -u "$UI_FD" "$1"
}

# ui_confirm PROMPT DEFAULT(y|n) -> 0 for yes, 1 for no.
ui_confirm() {
    local prompt="$1" def="${2:-n}" hint ans tries=0
    if [ "$def" = y ]; then hint='Y/n'; else hint='y/N'; fi
    while [ $tries -lt 3 ]; do
        printf '  %s?%s %s %s[%s]%s ' "$UI_ACCENT" "$UI_RESET" "$prompt" "$UI_DIM" "$hint" "$UI_RESET"
        if ! ui__read ans; then echo; ans=''; fi
        case "${ans,,}" in
            '')      [ "$def" = y ]; return ;;
            y|yes)   return 0 ;;
            n|no)    return 1 ;;
        esac
        tries=$((tries + 1))
        ui_dim "Please answer y or n."
    done
    [ "$def" = y ]
}

# ui_checklist RESULT_ARRAY_NAME "key|label|on|off"...
# Shows a numbered list; typing a number toggles it, Enter confirms.
ui_checklist() {
    local -n __result="$1"; shift
    local -a keys=() labels=() state=()
    local item i ans
    for item in "$@"; do
        IFS='|' read -r k l s <<<"$item"
        keys+=("$k"); labels+=("$l"); state+=("$s")
    done
    while true; do
        for i in "${!keys[@]}"; do
            if [ "${state[$i]}" = on ]; then
                printf '    %s[x]%s %d. %s\n' "$UI_GREEN" "$UI_RESET" $((i + 1)) "${labels[$i]}"
            else
                printf '    [ ] %d. %s\n' $((i + 1)) "${labels[$i]}"
            fi
        done
        printf '  %s?%s Toggle a number, or press Enter to continue: ' "$UI_ACCENT" "$UI_RESET"
        if ! ui__read ans; then echo; ans=''; fi
        [ -z "$ans" ] && break
        if [[ "$ans" =~ ^[0-9]+$ ]] && [ "$ans" -ge 1 ] && [ "$ans" -le "${#keys[@]}" ]; then
            i=$((ans - 1))
            if [ "${state[$i]}" = on ]; then state[$i]=off; else state[$i]=on; fi
        else
            ui_dim "Type a number between 1 and ${#keys[@]}."
        fi
    done
    __result=()
    for i in "${!keys[@]}"; do
        [ "${state[$i]}" = on ] && __result+=("${keys[$i]}")
    done
    return 0
}

# ui_choose RESULT_NAME DEFAULT_KEY "key|label"...
# One of several: typing a number picks it, Enter takes the default.
ui_choose() {
    local -n __choice="$1"; local def="$2"; shift 2
    local -a items=("$@")
    local i ans tries=0 mark
    for i in "${!items[@]}"; do
        mark=' '; [ "${items[$i]%%|*}" = "$def" ] && mark='●'
        printf '    %s%s%s %d. %s\n' "$UI_GREEN" "$mark" "$UI_RESET" $((i + 1)) "${items[$i]#*|}"
    done
    __choice="$def"
    while [ $tries -lt 3 ]; do
        printf '  %s?%s Pick a number, or press Enter to continue: ' "$UI_ACCENT" "$UI_RESET"
        if ! ui__read ans; then echo; ans=''; fi
        [ -z "$ans" ] && return 0
        if [[ "$ans" =~ ^[1-9]$ ]] && [ "$ans" -le "${#items[@]}" ]; then
            __choice="${items[$((ans - 1))]%%|*}"; return 0
        fi
        tries=$((tries + 1))
        ui_dim "Type a number between 1 and ${#items[@]}."
    done
    return 0
}

# ui_spin MESSAGE CMD... : run CMD with its output appended to $DOTS_LOG,
# showing a spinner on a terminal. Returns CMD's exit status.
ui_spin() {
    local msg="$1"; shift
    local log="${DOTS_LOG:-/dev/null}" rc frames='⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏' i=0
    [ "$log" = /dev/null ] || mkdir -p "$(dirname "$log")"
    printf '\n$ %s\n' "$*" >>"$log"
    if [ -t 1 ]; then
        "$@" >>"$log" 2>&1 &
        local pid=$!
        while kill -0 "$pid" 2>/dev/null; do
            printf '\r  %s%s%s %s' "$UI_ACCENT" "${frames:i++%${#frames}:1}" "$UI_RESET" "$msg"
            sleep 0.1
        done
        wait "$pid"; rc=$?
        printf '\r\e[K'
    else
        "$@" >>"$log" 2>&1; rc=$?
    fi
    if [ $rc -eq 0 ]; then ui_ok "$msg"; else ui_error "$msg (failed)"; fi
    return $rc
}
