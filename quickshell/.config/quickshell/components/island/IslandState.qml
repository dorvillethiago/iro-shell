import QtQuick

// What one island shows, and nothing about how: a small state machine.
//   view: "panel" | "launcher" | "clipboard"    opened, until closed (open wins over the rest);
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
// rest of its time; a new one of the same kind replaces the one showing. A notification stays
// while hovered, and a little after (hoverGrace).
Item {
    id: state
    visible: false

    // Which moments to show: kind -> bool (missing: shown)
    property var shows: ({})

    property string opened: ""      // "", "panel", "launcher", "clipboard", "power", "password"
    property string page: ""        // in the panel: "" or a detail ("audio", "network", ...)
    property string tab: "panel"    // the open island's tab: "wallpaper", "media", "panel" or "inbox"
    property var moment: null       // { kind, data }
    property bool hovered: false
    property bool hoverShown: false
    property bool fromHover: false  // what is open was opened from the hover card
    property var waiting: null      // a notification that came while something was open
    property var paused: null       // a notification put aside for a level or a key
    property int pausedLeft: 0
    property double endsAt: 0       // when the moment showing has had its time
    // How much of its time a notification has left, 1 to 0, and whether it is running down
    // (not under the pointer)
    property real timeLeft: 1
    readonly property bool counting: moment?.kind === "notification" && !hovered
    NumberAnimation { id: countdown; target: state; property: "timeLeft"; to: 0 }
    // Just after a sudo answer: notifications wait, in case sudo asks again (see hold())
    property bool holding: false

    readonly property string view: opened !== "" ? opened
        : moment !== null ? "moment"
        : hoverShown ? "hover" : "rest"

    readonly property var durations: ({ volume: 1500, brightness: 1500, capslock: 1500, track: 2400, notification: 4000 })
    // How long a notification stays at least once the pointer leaves it
    readonly property int hoverGrace: 1500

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
            pausedLeft = Math.max(1500, endsAt - Date.now());
        } else if (kind === "notification") {
            paused = null;      // the newer one wins
        }
        present({ kind: kind, data: data }, durations[kind] ?? 2000);
    }
    function present(what: var, time: int): void {
        moment = what;
        endsAt = Date.now() + time;
        timeMoment(time);
    }
    // Ends the moment after this long; a notification under the pointer only once it leaves
    function timeMoment(time: int): void {
        momentTimer.stop();
        countdown.stop();
        if (hovered && moment?.kind === "notification")
            return;
        momentTimer.interval = time;
        momentTimer.start();
        if (moment?.kind === "notification") {
            timeLeft = Math.min(1, time / durations.notification);
            countdown.duration = time;
            countdown.start();
        }
    }
    function endMoment(): void {
        momentTimer.stop();
        countdown.stop();
        paused = null;
        moment = null;
    }

    // The wallpapers and what plays are tabs of the panel: opening one opens the panel there
    function open(what: string, detail: string): void {
        if (opened === "password" && what !== "password")
            return;
        fromHover = view === "hover";
        endMoment();
        hoverShown = false;
        const tabs = { media: "media", notifications: "inbox" };
        // The tab first: opened onto it, the panel shows it at once, not its own tab sliding over
        if (what === "wallpaper" || (what === "panel" && tabs[detail] !== undefined)) {
            tab = what === "wallpaper" ? "wallpaper" : tabs[detail];
            page = "";
            opened = "panel";
        } else {
            // Anything else leaves the panel as it is: it fades with the page it shows
            if (what === "panel") {
                tab = "panel";
                page = detail ?? "";
            }
            opened = what;
        }
    }
    function close(): void {
        const seen = opened === "panel" && tab === "inbox";
        // The tab and the page stay as they were while it fades out (opening the panel sets them again)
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
        const tabOf = what === "wallpaper" ? "wallpaper" : ({ media: "media", notifications: "inbox" })[detail] ?? "panel";
        const inPanel = what === "wallpaper" || what === "panel";
        if (inPanel ? opened === "panel" && tab === tabOf && (tabOf !== "panel" || page === (detail ?? "")) : opened === what)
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
        onTriggered: {
            if (state.paused) {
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
    onHoveredChanged: {
        hoverTimer.restart();
        if (moment?.kind === "notification")
            timeMoment(Math.max(hoverGrace, endsAt - Date.now()));
    }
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
