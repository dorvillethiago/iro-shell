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

# ui__key VAR: read one key into VAR as up, down, space, enter or other; returns 1 on EOF.
# Arrow keys arrive as ESC [ A / ESC [ B (or ESC O A in application mode); j/k work too.
ui__key() {
    local -n __key="$1"; local c rest
    if [ -z "${UI_FD:-}" ]; then
        exec {UI_FD}<"${DOTS_TTY:-/dev/tty}" || return 1
    fi
    IFS= read -rsn1 -u "$UI_FD" c || return 1
    case "$c" in
        $'\e') IFS= read -rsn2 -t 0.05 -u "$UI_FD" rest
               case "$rest" in '[A'|OA) __key=up ;; '[B'|OB) __key=down ;; *) __key=other ;; esac ;;
        k) __key=up ;;
        j) __key=down ;;
        ' ') __key=space ;;
        ''|$'\r') __key=enter ;;
        *) __key=other ;;
    esac
}

# ui__list CURSOR HINT LINE...: draw a list with the cursor on line CURSOR (0-based),
# then a dim hint. Redraws over the last list when UI__DRAWN lines are up.
ui__list() {
    local cur="$1" hint="$2" i; shift 2
    local -a rows=("$@")
    [ "${UI__DRAWN:-0}" -gt 0 ] && printf '\e[%dA' "$UI__DRAWN"
    for i in "${!rows[@]}"; do
        if [ "$i" -eq "$cur" ]; then
            printf '\r\e[K  %s❯%s %s\n' "$UI_ACCENT" "$UI_RESET" "${rows[$i]}"
        else
            printf '\r\e[K    %s\n' "${rows[$i]}"
        fi
    done
    printf '\r\e[K  %s%s%s\n' "$UI_DIM" "$hint" "$UI_RESET"
    UI__DRAWN=$(($# + 1))
}

# ui__collapse SUMMARY: replace the drawn list with one line saying what was picked.
ui__collapse() {
    local i
    printf '\e[%dA' "$UI__DRAWN"
    for ((i = 0; i < UI__DRAWN; i++)); do printf '\r\e[K\n'; done
    printf '\e[%dA\r  %s✓%s %s\n' "$UI__DRAWN" "$UI_GREEN" "$UI_RESET" "$1"
    UI__DRAWN=0
}

# ui_checklist RESULT_ARRAY_NAME "key|label|on|off"...
# Arrow keys move, Space turns the item on or off, Enter confirms.
ui_checklist() {
    local -n __result="$1"; shift
    local -a keys=() labels=() state=() lines=()
    local item i k l s key cur=0 summary=''
    for item in "$@"; do
        IFS='|' read -r k l s <<<"$item"
        keys+=("$k"); labels+=("$l"); state+=("$s")
    done
    UI__DRAWN=0
    while true; do
        lines=()
        for i in "${!keys[@]}"; do
            if [ "${state[$i]}" = on ]; then lines+=("${UI_GREEN}■${UI_RESET} ${labels[$i]}")
            else lines+=("${UI_DIM}□${UI_RESET} ${labels[$i]}"); fi
        done
        ui__list "$cur" "↑↓ move · Space turn on or off · Enter continue" "${lines[@]}"
        ui__key key || break
        case "$key" in
            up)    [ "$cur" -gt 0 ] && cur=$((cur - 1)) ;;
            down)  [ "$cur" -lt $((${#keys[@]} - 1)) ] && cur=$((cur + 1)) ;;
            space) if [ "${state[$cur]}" = on ]; then state[$cur]=off; else state[$cur]=on; fi ;;
            enter) break ;;
        esac
    done
    __result=()
    for i in "${!keys[@]}"; do
        if [ "${state[$i]}" = on ]; then __result+=("${keys[$i]}"); summary+="${summary:+, }${labels[$i]}"; fi
    done
    ui__collapse "${summary:-None}"
    return 0
}

# ui_choose RESULT_NAME DEFAULT_KEY "key|label"...
# One of several: arrow keys move, Enter picks. The cursor starts on the default.
ui_choose() {
    local -n __choice="$1"; local def="$2"; shift 2
    local -a items=("$@") lines=()
    local i key cur=0
    for i in "${!items[@]}"; do
        [ "${items[$i]%%|*}" = "$def" ] && cur=$i
    done
    UI__DRAWN=0
    while true; do
        lines=()
        for i in "${!items[@]}"; do
            if [ "$i" -eq "$cur" ]; then lines+=("${UI_GREEN}●${UI_RESET} ${items[$i]#*|}")
            else lines+=("${UI_DIM}○${UI_RESET} ${items[$i]#*|}"); fi
        done
        ui__list "$cur" "↑↓ move · Enter choose" "${lines[@]}"
        if ! ui__key key; then cur=-1; break; fi
        case "$key" in
            up)    [ "$cur" -gt 0 ] && cur=$((cur - 1)) ;;
            down)  [ "$cur" -lt $((${#items[@]} - 1)) ] && cur=$((cur + 1)) ;;
            enter) break ;;
        esac
    done
    # EOF (no keyboard) keeps the default.
    if [ "$cur" -ge 0 ]; then __choice="${items[$cur]%%|*}"; else __choice="$def"; fi
    for i in "${!items[@]}"; do
        [ "${items[$i]%%|*}" = "$__choice" ] && ui__collapse "${items[$i]#*|}"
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
