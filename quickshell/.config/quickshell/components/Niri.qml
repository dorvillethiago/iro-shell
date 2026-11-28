pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Shared, event-driven mirror of niri's window/workspace state.
// One `niri msg --json event-stream` for the whole shell (not per screen);
// niri replays the full state on connect, so a restart is always safe.
Singleton {
    id: niri

    // id -> niri Window / Workspace objects (as sent by the event stream)
    property var windows: ({})
    property var workspaces: ({})

    // output name -> the window selected on that output's visible workspace (or absent).
    // This is "the last focused app on this screen": it survives focus moving to the
    // other monitor, and is cleared when this screen shows an empty workspace.
    readonly property var activeWindowByOutput: {
        const result = {};
        for (const id in workspaces) {
            const ws = workspaces[id];
            if (ws.is_active && ws.active_window_id !== null && windows[ws.active_window_id])
                result[ws.output] = windows[ws.active_window_id];
        }
        return result;
    }

    // Reassign (never mutate in place) so bindings re-evaluate.
    function _patchWindow(id, fn) {
        if (!windows[id]) return;
        const w = Object.assign({}, windows);
        w[id] = Object.assign({}, w[id]);
        fn(w[id]);
        windows = w;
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
        } else if (evt.WorkspaceUrgencyChanged) {
            const e = evt.WorkspaceUrgencyChanged;
            if (!workspaces[e.id]) return;
            const ws = Object.assign({}, workspaces);
            ws[e.id] = Object.assign({}, ws[e.id], { is_urgent: e.urgent });
            workspaces = ws;
        } else if (evt.WindowsChanged) {
            const w = {};
            for (const win of evt.WindowsChanged.windows) w[win.id] = win;
            windows = w;
        } else if (evt.WindowOpenedOrChanged) {
            const win = evt.WindowOpenedOrChanged.window;
            const w = Object.assign({}, windows);
            if (win.is_focused) {
                for (const id in w)
                    if (w[id].is_focused) w[id] = Object.assign({}, w[id], { is_focused: false });
            }
            w[win.id] = win;
            windows = w;
        } else if (evt.WindowClosed) {
            const w = Object.assign({}, windows);
            delete w[evt.WindowClosed.id];
            windows = w;
        } else if (evt.WindowFocusChanged) {
            const focusedId = evt.WindowFocusChanged.id;
            const w = {};
            for (const id in windows) {
                const isF = (windows[id].id === focusedId);
                w[id] = windows[id].is_focused === isF ? windows[id] : Object.assign({}, windows[id], { is_focused: isF });
            }
            windows = w;
        } else if (evt.WindowUrgencyChanged) {
            const e = evt.WindowUrgencyChanged;
            _patchWindow(e.id, w => w.is_urgent = e.urgent);
        }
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
