pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "components"

// Settings, as its own process. The shell starts it (components/SettingsApp.qml) with the
// screen and page to show, and it exits once the dialog has closed, so none of its memory
// stays behind. What only the shell may run (the wallpaper fade, swayidle, the notification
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
        const screen = screenNamed(Quickshell.env("IRO_SETTINGS_SCREEN") ?? "");
        const tab = Quickshell.env("IRO_SETTINGS_TAB") ?? "";
        if (Quickshell.env("IRO_SETTINGS_WEBAPP") === "1")
            settingsDialog.openCreateWebApp(screen);
        else
            settingsDialog.open(screen, tab);
    }

    FontLoader {
        source: "file:///usr/share/fonts/google-noto-sans-cjk-vf-fonts/NotoSansCJK-VF.ttc"
    }

    FontLoader {
        source: "file://" + Quickshell.env("HOME") + "/.local/share/fonts/JetBrainsMonoNF/JetBrainsMonoNerdFont-Regular.ttf"
    }

    SettingsDialog {
        id: settingsDialog
        themeData: root.themeData
        onThemeReloadRequested: themeFile.reload()
        onDismissed: root.leaving = true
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
        // never stay behind for long, whatever hangs
        running: root.leaving
        interval: 120000
        onTriggered: root.finish()
    }

    // The shell passes on what it's asked while this is open.
    IpcHandler {
        target: "settings"

        function toggle(tab: string, screen: string): void {
            settingsDialog.toggle(root.screenNamed(screen), tab);
        }

        function open(tab: string, screen: string): void {
            settingsDialog.open(root.screenNamed(screen), tab);
        }

        function createWebApp(screen: string): void {
            settingsDialog.openCreateWebApp(root.screenNamed(screen));
        }

        function close(): void {
            settingsDialog.close();
        }
    }
}
