pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// niri's side of Compositor.qml, the only file that reads this: an event-driven mirror of its
// workspaces, and of which app each window is and where it is.
// One `niri msg --json event-stream` for the whole shell (not per screen);
// niri replays the full state on connect, so a restart is always safe.
Singleton {
    id: niri

    // id -> niri Workspace objects (as sent by the event stream)
    property var workspaces: ({})
    // window id -> its app's id. Titles change all the time and aren't kept.
    property var apps: ({})
    // window id -> [width, height] of its tile, borders included: a full-screen window's is the
    // whole screen (niri doesn't say otherwise that a window is full screen)
    property var sizes: ({})
    // window id -> the id of the workspace it is on
    property var places: ({})
    property bool overview: false

    readonly property var focused: Object.values(workspaces).find(w => w.is_focused) ?? null
    readonly property int focusedWorkspace: focused?.id ?? -1
    readonly property int focusedWindow: focused?.active_window_id ?? -1

    // What Compositor.qml promises the shell, from niri's own objects
    readonly property var spaces: Object.values(workspaces).map(w => ({
        id: w.id, screen: w.output ?? "", index: w.idx ?? 0, name: w.name ?? "",
        active: w.is_active ?? false, focused: w.is_focused ?? false, urgent: w.is_urgent ?? false,
        window: w.active_window_id ?? -1
    }))
    readonly property var logout: ["niri", "msg", "action", "quit", "--skip-confirmation"]
    readonly property string screensOff: "niri msg action power-off-monitors"
    readonly property string screensOn: "niri msg action power-on-monitors"
    function visit(space: var): void {
        go.command = ["sh", "-c", "niri msg action focus-monitor \"$1\" && niri msg action focus-workspace \"$2\"", "sh", space.screen, String(space.index)];
        go.running = false;
        go.running = true;
    }

    // niri sends a window's layout again and again while it moves: only another size counts.
    function _resized(changes: var): void {
        const changed = changes.filter(([id, layout]) => layout?.tile_size && String(sizes[id]) !== String(layout.tile_size));
        if (changed.length === 0) return;
        const all = Object.assign({}, sizes);
        for (const [id, layout] of changed) all[id] = layout.tile_size;
        sizes = all;
    }

    function _handle(evt) {
        if (evt.WorkspacesChanged) {
            const ws = {};
            for (const w of evt.WorkspacesChanged.workspaces) ws[w.id] = w;
            workspaces = ws;
        } else if (evt.WorkspaceActivated) {
            const e = evt.WorkspaceActivated;
            const target = workspaces[e.id];
            if (!target) return;
            const ws = {};
            for (const id in workspaces) {
                const w = Object.assign({}, workspaces[id]);
                if (w.output === target.output) w.is_active = (w.id === e.id);
                if (e.focused) w.is_focused = (w.id === e.id);
                ws[id] = w;
            }
            workspaces = ws;
        } else if (evt.WorkspaceActiveWindowChanged) {
            const e = evt.WorkspaceActiveWindowChanged;
            if (!workspaces[e.workspace_id]) return;
            const ws = Object.assign({}, workspaces);
            ws[e.workspace_id] = Object.assign({}, ws[e.workspace_id], { active_window_id: e.active_window_id });
            workspaces = ws;
        } else if (evt.WindowsChanged) {
            const all = {};
            for (const w of evt.WindowsChanged.windows) all[w.id] = w.app_id ?? "";
            apps = all;
            const placed = {};
            for (const w of evt.WindowsChanged.windows) placed[w.id] = w.workspace_id;
            places = placed;
            sizes = {};
            _resized(evt.WindowsChanged.windows.map(w => [w.id, w.layout]));
        } else if (evt.WindowOpenedOrChanged) {
            const w = evt.WindowOpenedOrChanged.window;
            _resized([[w.id, w.layout]]);
            if (apps[w.id] !== (w.app_id ?? ""))
                apps = Object.assign({}, apps, { [w.id]: w.app_id ?? "" });
            if (places[w.id] !== w.workspace_id)
                places = Object.assign({}, places, { [w.id]: w.workspace_id });
        } else if (evt.WindowClosed) {
            const all = Object.assign({}, apps);
            delete all[evt.WindowClosed.id];
            apps = all;
            const left = Object.assign({}, sizes);
            delete left[evt.WindowClosed.id];
            sizes = left;
            const placed = Object.assign({}, places);
            delete placed[evt.WindowClosed.id];
            places = placed;
        } else if (evt.WindowLayoutsChanged) {
            _resized(evt.WindowLayoutsChanged.changes);
        } else if (evt.OverviewOpenedOrClosed) {
            overview = evt.OverviewOpenedOrClosed.is_open;
        } else if (evt.WorkspaceUrgencyChanged) {
            const e = evt.WorkspaceUrgencyChanged;
            if (!workspaces[e.id]) return;
            const ws = Object.assign({}, workspaces);
            ws[e.id] = Object.assign({}, ws[e.id], { is_urgent: e.urgent });
            workspaces = ws;
        }
    }

    // The name of the screen with the focused workspace, else the first screen's.
    function focusedScreen(): string {
        for (const id in workspaces) {
            const w = workspaces[id];
            if (w.is_focused && w.output) return w.output;
        }
        return Quickshell.screens.length > 0 ? Quickshell.screens[0].name : "";
    }

    // Whether the window in front on this screen fills all of it. Known as soon as niri starts
    // to grow the window (a fractional scale rounds the screen's size: within a pixel).
    function fullscreenOn(screen: var): bool {
        if (!screen || overview) return false;
        for (const id in workspaces) {
            const w = workspaces[id];
            if (!w.is_active || w.output !== screen.name) continue;
            const size = sizes[w.active_window_id];
            return size !== undefined && Math.abs(size[0] - screen.width) <= 1 && Math.abs(size[1] - screen.height) <= 1;
        }
        return false;
    }

    Process { id: go }

    Process {
        id: stream
        command: ["niri", "msg", "--json", "event-stream"]
        running: true
        stdout: SplitParser {
            onRead: data => {
                try {
                    niri._handle(JSON.parse(data));
                } catch (e) {
                    console.warn("Niri: bad event:", e);
                }
            }
        }
        // If niri restarts or the stream dies, reconnect (event-driven, not polling).
        onExited: restartTimer.start()
    }

    Timer {
        id: restartTimer
        interval: 1000
        onTriggered: stream.running = true
    }
}
