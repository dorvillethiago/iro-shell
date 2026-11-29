#!/usr/bin/env bash
# Locks the screen and returns once it is locked (so it can run before the computer sleeps).
# The lock screen is QuickShell's (lock.qml). If it doesn't come up, or ends in any way other
# than a correct password, swaylock takes over: the compositor stays locked in between.
set -u
here="$(dirname "$(readlink -f "$0")")"
state="${XDG_RUNTIME_DIR:?}/iro-lock"
UNLOCKED=42     # lock.qml ends with this after a correct password, and only then

wait_for() {    # wait_for TENTHS CONDITION...
    local n="$1"; shift
    while [ "$n" -gt 0 ]; do "$@" && return 0; sleep 0.1; n=$((n - 1)); done
    "$@"
}
is_ready() { [ -e "$state.ready" ]; }

swaylock_until_unlocked() {
    local tries=0 pid
    while [ "$tries" -lt 5 ]; do
        swaylock -c 111111 9>&- & pid=$!
        sleep 0.5
        kill -0 "$pid" 2>/dev/null && : >"$state.ready"
        wait "$pid" && return 0
        tries=$((tries + 1))
    done
    return 1
}

hold() {
    local pid
    echo $$ >"$state.pid"
    IRO_LOCK_READY="$state.ready" QS_DISABLE_CRASH_HANDLER=1 qs -p "$here/../lock.qml" 9>&- >/dev/null 2>&1 & pid=$!
    started() { is_ready || ! kill -0 "$pid" 2>/dev/null; }
    wait_for 40 started
    is_ready || kill -9 "$pid" 2>/dev/null
    wait "$pid"
    [ $? = "$UNLOCKED" ] || swaylock_until_unlocked
    rm -f "$state.ready" "$state.pid"
}

# Without PAM rules every password would be refused, so don't lock what can't be unlocked.
if [ ! -e "${IRO_PAM_FILE:-/etc/pam.d/swaylock}" ]; then
    echo "lock.sh: /etc/pam.d/swaylock is missing; install swaylock" >&2
    command -v notify-send >/dev/null && notify-send "The screen wasn't locked" "Install swaylock: without it no password would unlock it"
    exit 1
fi

if [ "${1:-}" = --hold ]; then
    hold
    exit
fi

exec 9>"$state.flock"
if flock -n 9; then
    rm -f "$state.ready" "$state.pid"
    setsid "$0" --hold >/dev/null 2>&1 </dev/null &      # keeps 9, so it is the one that holds the lock
fi
exec 9>&-
wait_for 100 is_ready    # also when it was locked already
