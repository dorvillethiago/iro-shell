import QtQuick

// What one island shows, and nothing about how: a small state machine.
//   view: "panel" | "launcher" | "wallpaper"   opened, until closed (open wins over the rest)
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

    property string opened: ""      // "", "panel", "launcher", "wallpaper"
    property string page: ""        // in the panel: "" or a detail ("audio", "network", ...)
    property var moment: null       // { kind, data }
    property bool hovered: false
    property bool hoverShown: false
    property var waiting: null      // a notification that came while something was open
    property var paused: null       // a notification put aside for a level or a key
    property int pausedLeft: 0
    property double shownAt: 0

    readonly property string view: opened !== "" ? opened
        : moment !== null ? "moment"
        : hoverShown ? "hover" : "rest"

    readonly property var durations: ({ volume: 1500, brightness: 1500, capslock: 1500, track: 3000, notification: 4000 })

    function show(kind: string, data: var): void {
        if (shows[kind] === false)
            return;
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

    function open(what: string, detail: string): void {
        endMoment();
        hoverShown = false;
        opened = what;
        page = detail ?? "";
    }
    function close(): void {
        const seen = opened === "panel" && page === "notifications";
        opened = "";
        page = "";
        const w = waiting;
        waiting = null;
        if (w && !seen)
            show(w.kind, w.data);
    }
    // Opens it, or closes it if it is what shows (the same detail, for the panel)
    function toggle(what: string, detail: string): void {
        if (opened === what && page === (detail ?? ""))
            close();
        else
            open(what, detail);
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
    // after a short grace
    onHoveredChanged: hoverTimer.restart()
    Timer {
        id: hoverTimer
        interval: state.hovered ? 60 : 160
        onTriggered: state.hoverShown = state.hovered && state.opened === "" && state.moment === null
    }
}
