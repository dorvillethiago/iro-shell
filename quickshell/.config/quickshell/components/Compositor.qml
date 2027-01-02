pragma Singleton

import QtQuick
import Quickshell

// The compositor Iro runs in, as the shell sees it: nothing else in the shell knows which one it
// is. Each compositor has a file that provides what is read here from `backend`.
Singleton {
    id: compositor

    readonly property var backend: Niri

    // Each workspace: { id, screen (its name), index (its place on that screen, from 1), name ("" for
    // none), active (shown on its screen), focused, urgent, window (the id of the one in front, or -1) }
    readonly property var workspaces: backend.spaces
    readonly property int focusedWorkspace: backend.focusedWorkspace
    readonly property int focusedWindow: backend.focusedWindow
    // window id -> its app's id, and -> the id of the workspace it is on
    readonly property var apps: backend.apps
    readonly property var places: backend.places

    // A screen's workspaces, in order
    function workspacesOn(screen: string): var {
        return workspaces.filter(w => w.screen === screen).sort((a, b) => a.index - b.index);
    }
    // The name of the screen with the focused workspace, else the first one's
    function focusedScreen(): string { return backend.focusedScreen(); }
    // Whether the window in front on this screen fills all of it
    function fullscreenOn(screen: var): bool { return backend.fullscreenOn(screen); }

    function visit(workspace: var): void { backend.visit(workspace); }
    readonly property var logout: backend.logout             // a command and its arguments
    readonly property string screensOff: backend.screensOff  // shell commands, for swayidle
    readonly property string screensOn: backend.screensOn
}
