pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "components"

// Settings, as its own process. The shell starts it (components/SettingsApp.qml) ahead of
// time to wait hidden (IRO_SETTINGS_STANDBY), or with the screen and page to show, and it
// exits once the dialog has been shown and closed, so none of its memory stays behind. What only the shell may run (the wallpaper fade, swayidle, the notification
// server) the pages reach through `qs ipc`.
ShellRoot {
    id: root

    property var themeData: ({})
    property bool exitOnClose: true   // tests keep it running

    FileView {
        id: themeFile
        path: Quickshell.env("HOME") + "/.cache/theme/theme.json"
        watchChanges: true
        blockLoading: true
        onFileChanged: reload()
        onLoaded: root.applyTheme()
    }

    function applyTheme(): void {
        try {
            const raw = themeFile.text();
            if (raw && raw.trim().length > 0)
                root.themeData = JSON.parse(raw);
        } catch (e) {
            // keep the theme there is
        }
    }

    function screenNamed(name: string): var {
        return Quickshell.screens.find(s => s.name === name) ?? null;
    }

    Component.onCompleted: {
        applyTheme();
        try {
            const areas = JSON.parse(Quickshell.env("IRO_SETTINGS_AREAS") || "{}");
            for (const name in areas)
                settingsDialog.setArea(name, areas[name]);
        } catch (e) {}
        if (Quickshell.env("IRO_SETTINGS_STANDBY") === "1")
            return;   // shown when the shell asks (open, toggle, createWebApp)
        const screen = screenNamed(Quickshell.env("IRO_SETTINGS_SCREEN") ?? "");
        const tab = Quickshell.env("IRO_SETTINGS_TAB") ?? "";
        if (Quickshell.env("IRO_SETTINGS_WEBAPP") === "1")
            settingsDialog.openCreateWebApp(screen);
        else
            settingsDialog.open(screen, tab);
    }

    FontLoader {
        source: "file://" + Quickshell.env("HOME") + "/.local/share/fonts/JetBrainsMonoNF/JetBrainsMonoNerdFont-Regular.ttf"
    }

    SettingsDialog {
        id: settingsDialog
        themeData: root.themeData
        onThemeReloadRequested: themeFile.reload()
        onDismissed: root.leaving = true
        // The shell grows its frame for the pages and folds it back: tell it as it starts.
        onOpening: {
            root.leaving = false;
            root.said(["opening"]);
        }
        onClosing: root.said(["closing"])
        // The shell keeps its brightness dimming above whatever opens; this opened apart from it.
        onVisibleChanged: if (visible) {
            root.leaving = false;   // opened again while still finishing: stay
            Quickshell.execDetached(["qs", "ipc", "call", "dimming", "raise"]);
        }
    }

    // Closed: exit once what the pages started has finished, as it would die with this process.
    // While it finishes, the shell still sees this one running and sends an open to it.
    property bool leaving: false
    function finish(): void {
        if (root.exitOnClose) Qt.exit(0);
    }
    readonly property bool canExit: leaving && !settingsDialog.busy
    onCanExitChanged: if (canExit) root.finish()
    Timer {
        // never stay behind for long, whatever hangs; choosing a file takes as long as it takes
        running: root.leaving && !settingsDialog.picking
        interval: 120000
        onTriggered: root.finish()
    }

    // What the shell passes on: through the socket it named (IRO_SETTINGS_SOCKET), one JSON
    // array a line, which arrives at once, or else through `qs ipc`, which takes a new process.
    function call(fn: string, a: string, b: string): void {
        if (fn === "open")
            settingsDialog.open(root.screenNamed(b), a);
        else if (fn === "toggle")
            settingsDialog.toggle(root.screenNamed(b), a);
        else if (fn === "createWebApp")
            settingsDialog.openCreateWebApp(root.screenNamed(a));
        else if (fn === "close")
            settingsDialog.close();
        else if (fn === "area")
            settingsDialog.setArea(a, b);
    }

    readonly property string socketPath: Quickshell.env("IRO_SETTINGS_SOCKET") ?? ""
    // To the shell, on the socket it keeps open: one JSON array a line, as it writes to us.
    signal said(var message)
    SocketServer {
        active: root.socketPath !== ""
        path: root.socketPath
        handler: Socket {
            id: client
            // A Socket takes no children: joined to `said` by hand.
            function tell(message): void {
                if (!client.connected) return;
                client.write(JSON.stringify(message) + "\n");
                client.flush();
            }
            Component.onCompleted: root.said.connect(client.tell)
            Component.onDestruction: root.said.disconnect(client.tell)
            parser: SplitParser {
                onRead: line => {
                    let m;
                    try {
                        m = JSON.parse(line);
                    } catch (e) {
                        return;
                    }
                    if (Array.isArray(m))
                        root.call(String(m[0] ?? ""), String(m[1] ?? ""), String(m[2] ?? ""));
                }
            }
        }
    }

    IpcHandler {
        target: "settings"

        function toggle(tab: string, screen: string): void {
            root.call("toggle", tab, screen);
        }

        function open(tab: string, screen: string): void {
            root.call("open", tab, screen);
        }

        function createWebApp(screen: string): void {
            root.call("createWebApp", screen, "");
        }

        function close(): void {
            root.call("close", "", "");
        }

        function area(screen: string, area: string): void {
            root.call("area", screen, area);
        }
    }
}
