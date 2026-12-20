import QtQuick

// What one island shows, and nothing about how: a small state machine.
//   view: "panel" | "launcher"                  opened, until closed (open wins over the rest);
//                                               the panel has tabs: wallpapers, what plays, itself
//         "power"                               lock, log out, restart, shut down
//         "password"                            a password is asked (Passwords): nothing else
//                                               opens over it, and it closes when it is answered
//         "moment"                              something just happened, for a moment
//         "hover"                               the pointer rests on it
//         "rest"                                otherwise
// Moments: while something is open they are dropped (what is open shows the same), but a
// notification waits and shows once it closes (unless the notifications were what showed); a
// level or a key during a notification shows at once, and the notification comes back for the
// rest of its time; a new one of the same kind replaces the one showing. A notification waits
// while hovered.
Item {
    id: state
    visible: false

    // Which moments to show: kind -> bool (missing: shown)
    property var shows: ({})

    property string opened: ""      // "", "panel", "launcher", "power", "password"
    property string page: ""        // in the panel: "" or a detail ("audio", "network", ...)
    property string tab: "panel"    // the open island's tab: "wallpaper", "media", "panel" or "inbox"
    property var moment: null       // { kind, data }
    property bool hovered: false
    property bool hoverShown: false
    property var waiting: null      // a notification that came while something was open
    property var paused: null       // a notification put aside for a level or a key
    property int pausedLeft: 0
    property double shownAt: 0
    // Just after a sudo answer: notifications wait, in case sudo asks again (see hold())
    property bool holding: false

    readonly property string view: opened !== "" ? opened
        : moment !== null ? "moment"
        : hoverShown ? "hover" : "rest"

    readonly property var durations: ({ volume: 1500, brightness: 1500, capslock: 1500, track: 2400, notification: 4000 })

    function show(kind: string, data: var): void {
        if (shows[kind] === false)
            return;
        if (holding && kind === "notification") {
            waiting = { kind: kind, data: data };
            return;
        }
        if (opened !== "") {
            if (kind === "notification")
                waiting = { kind: kind, data: data };
            return;
        }
        if (moment?.kind === "notification" && kind === "track")
            return;     // the music shows beside the workspaces anyway
        if (moment?.kind === "notification" && kind !== "notification") {
            paused = moment;
            pausedLeft = Math.max(1500, momentTimer.interval - (Date.now() - shownAt));
        } else if (kind === "notification") {
            paused = null;      // the newer one wins
        }
        present({ kind: kind, data: data }, durations[kind] ?? 2000);
    }
    function present(what: var, time: int): void {
        moment = what;
        shownAt = Date.now();
        momentTimer.interval = time;
        momentTimer.restart();
    }
    function endMoment(): void {
        momentTimer.stop();
        paused = null;
        moment = null;
    }

    // The wallpapers and what plays are tabs of the panel: opening one opens the panel there
    function open(what: string, detail: string): void {
        if (opened === "password" && what !== "password")
            return;
        endMoment();
        hoverShown = false;
        const tabs = { media: "media", notifications: "inbox" };
        // The tab first: opened onto it, the panel shows it at once, not its own tab sliding over
        if (what === "wallpaper" || (what === "panel" && tabs[detail] !== undefined)) {
            tab = what === "wallpaper" ? "wallpaper" : tabs[detail];
            page = "";
            opened = "panel";
        } else {
            tab = "panel";
            page = detail ?? "";
            opened = what;
        }
    }
    function close(): void {
        const seen = opened === "panel" && tab === "inbox";
        // The tab and the page stay as they were while it fades out (opening sets them again)
        opened = "";
        if (holding)
            return;     // the waiting notification shows once the hold ends
        const w = waiting;
        waiting = null;
        if (w && !seen)
            show(w.kind, w.data);
    }
    // Opens it, or closes it if it is what shows (the same detail, for the panel)
    function toggle(what: string, detail: string): void {
        const tabOf = what === "wallpaper" ? "wallpaper" : what !== "panel" ? "panel"
            : ({ media: "media", notifications: "inbox" })[detail] ?? "panel";
        if (opened === (what === "wallpaper" ? "panel" : what) && tab === tabOf && (tabOf !== "panel" || page === (detail ?? "")))
            close();
        else
            open(what, detail);
    }

    // Notifications wait this long (a retry of the password reopens it meanwhile), then the
    // waiting one shows, if nothing is open
    function hold(time: int): void {
        holding = true;
        holdTimer.interval = time;
        holdTimer.restart();
    }
    Timer {
        id: holdTimer
        onTriggered: {
            state.holding = false;
            if (state.opened === "" && state.waiting) {
                const w = state.waiting;
                state.waiting = null;
                state.show(w.kind, w.data);
            }
        }
    }

    Timer {
        id: momentTimer
        // a notification waits while the pointer is on it
        running: false
        onTriggered: {
            if (state.hovered && state.moment?.kind === "notification") {
                restart();
            } else if (state.paused) {
                const back = state.paused;
                state.paused = null;
                state.present(back, state.pausedLeft);
            } else {
                state.moment = null;
            }
        }
    }

    // The hover card comes at once (just long enough to ignore a pointer passing over), and goes
    // after a short grace. A new track matters little: the pointer on it ends it, for the card.
    onHoveredChanged: hoverTimer.restart()
    Timer {
        id: hoverTimer
        interval: state.hovered ? 60 : 160
        onTriggered: {
            if (state.hovered && state.moment?.kind === "track" && state.opened === "")
                state.endMoment();
            state.hoverShown = state.hovered && state.opened === "" && state.moment === null;
        }
    }
}
