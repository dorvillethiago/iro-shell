import QtQuick

// What one island shows, and nothing about how: a small state machine.
//   view: "panel" | "launcher" | "wallpaper"   opened, until closed (open wins over the rest)
//         "moment"                              something just happened, for a moment
//         "hover"                               the pointer rests on it
//         "rest"                                otherwise
// Moments: while something is open they are dropped (what is open shows the same, or the
// notification centre keeps it); a notification isn't cut short by a level or a key; a new
// one of the same kind replaces the one showing. A notification waits while hovered.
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

    readonly property string view: opened !== "" ? opened
        : moment !== null ? "moment"
        : hoverShown ? "hover" : "rest"

    readonly property var durations: ({ volume: 1500, brightness: 1500, capslock: 1500, track: 3000, notification: 4000 })

    function show(kind: string, data: var): void {
        if (shows[kind] === false || opened !== "")
            return;
        const levels = ["volume", "brightness", "capslock", "track"];
        if (moment?.kind === "notification" && kind !== "notification" && levels.includes(kind))
            return;
        moment = { kind: kind, data: data };
        momentTimer.interval = durations[kind] ?? 2000;
        momentTimer.restart();
    }
    function endMoment(): void {
        momentTimer.stop();
        moment = null;
    }

    function open(what: string, detail: string): void {
        endMoment();
        hoverShown = false;
        opened = what;
        page = detail ?? "";
    }
    function close(): void {
        opened = "";
        page = "";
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
            if (state.hovered && state.moment?.kind === "notification")
                restart();
            else
                state.moment = null;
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
