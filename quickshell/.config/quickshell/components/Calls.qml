pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import "."

// What wants you and hasn't been seen: each notification that came since the inbox was last
// open, and where it came from. The resting island shows it (IslandMap). A call ends when the
// inbox opens, its notification closes, its app comes to the front or its workspace is visited.
Singleton {
    id: calls

    // { note, windows }: the notification, and the ids of its app's windows (none: not known)
    property var list: []

    // From which workspaces (id -> true), and whether anything calls at all. The compositor's own
    // mark, a window asking for attention, counts too.
    readonly property var from: {
        const out = {};
        if (Notifications.dnd) return out;
        for (const c of list) {
            const w = workspaceOf(c.windows);
            if (w !== -1) out[w] = true;
        }
        for (const w of Compositor.workspaces)
            if (w.urgent && !w.focused) out[w.id] = true;
        return out;
    }
    readonly property bool any: !Notifications.dnd && (list.length > 0 || Object.keys(from).length > 0)

    // The one workspace all these windows are on; -1 when there are none, or they are on several
    function workspaceOf(windows: var): int {
        const on = new Set(windows.map(w => Compositor.places[w]).filter(w => w !== undefined && w !== null));
        return on.size === 1 ? [...on][0] : -1;
    }

    // The windows of the app that sent this. A web page's notification comes from its browser,
    // which names the site in it: that site's own window (a web app), if it has one.
    function windowsOf(note: var): var {
        const low = s => String(s ?? "").toLowerCase();
        const names = [low(note.desktopEntry), low(note.appName)].filter(s => s !== "");
        const ids = Object.keys(Compositor.apps).map(Number);
        if (names.some(n => n.includes("chrom"))) {
            const words = low(note.body).split(/[^a-z0-9.-]+/);
            const site = ids.filter(id => {
                const app = low(Compositor.apps[id]);
                return app.startsWith("chrome-") && words.includes(app.slice(7).split("__")[0]);
            });
            if (site.length > 0) return site;
        }
        const last = s => s.split(".").pop();
        return ids.filter(id => {
            const app = low(Compositor.apps[id]);
            return app !== "" && names.some(n => n === app || last(n) === last(app) || n === low(LauncherModel.appOf(Compositor.apps[id]).name));
        });
    }

    function add(note: var): void {
        // Kept from before a reload, or said to matter only in passing
        if (!note || note.lastGeneration || note.transient || note.urgency === NotificationUrgency.Low) return;
        const windows = windowsOf(note);
        if (windows.includes(Compositor.focusedWindow)) return;     // it is being looked at
        note.closed?.connect(() => calls.drop(c => c.note === note));
        list = list.filter(c => c.note !== note).concat([{ note: note, windows: windows }]);
    }
    function drop(which: var): void {
        const left = list.filter(c => !which(c));
        if (left.length !== list.length) list = left;
    }
    function seen(): void { drop(() => true); }

    Connections {
        target: Notifications
        function onToastRequested(notification: var): void { calls.add(notification); }
    }
    Connections {
        target: Compositor
        function onFocusedWindowChanged(): void { calls.drop(c => c.windows.includes(Compositor.focusedWindow)); }
        function onFocusedWorkspaceChanged(): void { calls.drop(c => calls.workspaceOf(c.windows) === Compositor.focusedWorkspace); }
    }
}
