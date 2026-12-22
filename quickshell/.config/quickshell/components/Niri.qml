pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Shared, event-driven mirror of niri's workspaces, and of which app each window is.
// One `niri msg --json event-stream` for the whole shell (not per screen);
// niri replays the full state on connect, so a restart is always safe.
Singleton {
    id: niri

    // id -> niri Workspace objects (as sent by the event stream)
    property var workspaces: ({})
    // window id -> its app's id. Titles change all the time and aren't kept.
    property var apps: ({})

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
        } else if (evt.WindowOpenedOrChanged) {
            const w = evt.WindowOpenedOrChanged.window;
            if (apps[w.id] !== (w.app_id ?? ""))
                apps = Object.assign({}, apps, { [w.id]: w.app_id ?? "" });
        } else if (evt.WindowClosed) {
            const all = Object.assign({}, apps);
            delete all[evt.WindowClosed.id];
            apps = all;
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
