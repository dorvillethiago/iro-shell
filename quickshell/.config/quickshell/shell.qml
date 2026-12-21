pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "components"
import "components/island"

ShellRoot {
    id: root

    // Reactive Theme Connection (reloads on ~/.cache/theme/theme.json changes)
    FileView {
        id: themeFile
        path: Quickshell.env("HOME") + "/.cache/theme/theme.json"
        watchChanges: true
        blockLoading: true
        onFileChanged: {
            root.reloadTheme();
            root.reloadBackdrop();
        }
        onLoaded: root.applyTheme()
    }

    // Reactive State Connection (watches ~/.cache/theme/state.json for wallpaper updates)
    FileView {
        id: stateFile
        path: Quickshell.env("HOME") + "/.cache/theme/state.json"
        watchChanges: true
        blockLoading: true
        onFileChanged: {
            root.reloadBackdrop();
        }
    }

    // LineDebug: the island's line, what it hears and decides (see components/island/LineDebug.qml)
    // IpcHandler {
    //     target: "linedebug"
    //     function toggle(): void { AudioSpectrum.debugView = !AudioSpectrum.debugView; }
    // }

    // Direct IPC endpoint for Backdrop reload
    IpcHandler {
        target: "backdrop"

        function reload(): void {
            root.reloadBackdrop();
        }
    }

    // scripts/askpass.py, sudo's askpass: asks for the password, answered on its socket
    IpcHandler {
        target: "passwords"

        function ask(socket: string, command: string, retry: string): void {
            Passwords.ask(socket, command, retry === "1");
        }
    }

    // wallpaper.py asks for the fade to a picture; see WallpaperFade.qml
    IpcHandler {
        target: "wallpaper"

        function change(picture: string): void {
            WallpaperFade.change(picture);
        }

        // At login, before any swaybg: fades in from black.
        function start(picture: string): void {
            WallpaperFade.start(picture);
        }
    }

    // For the lock screen, which is another process: who sent notifications, never their text.
    IpcHandler {
        target: "lock"

        function notices(): string {
            return Notifications.summary();
        }
    }

    // Direct IPC endpoint for external scripts (e.g. apply.py)
    IpcHandler {
        target: "theme"

        function reload(): void {
            root.reloadTheme();
        }
    }

    // Direct IPC endpoint for Motion Animation Speed
    IpcHandler {
        target: "motion"

        function setSpeed(val: string): void {
            Motion.setSpeed(val);
        }

        function reload(): void {
            Motion.reloadFromTheme();
        }
    }

    // The island on the screen with niri's focused workspace (else the first)
    function islandFor(name: string): var {
        return islands.instances.find(w => (w.screen?.name ?? "") === name) ?? null;
    }
    function focusedIsland(): var {
        return islandFor(Niri.focusedScreen()) ?? islands.instances[0] ?? null;
    }
    function handle(target: string, action: string): bool {
        const w = focusedIsland();
        return w !== null && w.handle(target, action);
    }

    IpcHandler {
        id: launcherIpc
        target: "launcher"

        function toggle(): void { root.handle("launcher", "toggle"); }
        function open(): void { root.handle("launcher", "open"); }
        function close(): void { root.handle("launcher", "close"); }
    }

    // Direct IPC endpoint for Settings Dialog toggle
    IpcHandler {
        target: "settings"

        function toggle(): void { settingsDialog.toggle(); }
        function open(): void { settingsDialog.open(); }
        function openTab(tab: string): void { settingsDialog.open(null, tab); }
        function createWebApp(): void { settingsDialog.openCreateWebApp(); }
        function close(): void { settingsDialog.close(); }
    }

    // Backwards-compatible IPC endpoint for Appearance Dialog toggle
    IpcHandler {
        target: "appearance"

        function toggle(): void { settingsDialog.toggle(); }
        function open(): void { settingsDialog.open(); }
        function openTab(tab: string): void { settingsDialog.open(null, tab); }
        function createWebApp(): void { settingsDialog.openCreateWebApp(); }
        function close(): void { settingsDialog.close(); }
    }

    // Settings runs apart from the shell and opens later than the shell asked: it says when,
    // so the dimming goes above it, as it does above everything that opens.
    IpcHandler {
        target: "dimming"

        function raise(): void {
            BrightnessState.surfaceOpened();
        }
    }

    // Settings runs apart from the shell; what it shows of the shell's services it asks here.
    IpcHandler {
        target: "services"

        function error(): string {
            return SystemServices.error;
        }
    }

    IpcHandler {
        target: "calendar"

        function toggle(): void { root.handle("calendar", "toggle"); }
        function open(): void { root.handle("calendar", "open"); }
        function close(): void { root.handle("calendar", "close"); }
    }

    IpcHandler {
        target: "power"

        function toggle(): void { root.handle("power", "toggle"); }
        function open(): void { root.handle("power", "open"); }
        function close(): void { root.handle("power", "close"); }
    }

    IpcHandler {
        id: wallpapersIpc
        target: "wallpapers"

        function toggle(): void { root.handle("wallpapers", "toggle"); }
        function open(): void { root.handle("wallpapers", "open"); }
        function close(): void { root.handle("wallpapers", "close"); }
    }

    // Mod+S: opens the island's control center on the screen with the focused workspace
    IpcHandler {
        target: "hub"

        function toggle(): void { root.handle("hub", "toggle"); }
        function open(): void { root.handle("hub", "open"); }
        function close(): void { root.handle("hub", "close"); }
    }

    IpcHandler {
        id: audioIpc
        target: "audio"

        function toggle(): void { root.handle("audio", "toggle"); }
        function open(): void { root.handle("audio", "open"); }
        function close(): void { root.handle("audio", "close"); }
    }

    IpcHandler {
        target: "network"

        function toggle(): void { root.handle("network", "toggle"); }
        function open(): void { root.handle("network", "open"); }
        function close(): void { root.handle("network", "close"); }
    }

    IpcHandler {
        target: "bluetooth"

        function toggle(): void { root.handle("bluetooth", "toggle"); }
        function open(): void { root.handle("bluetooth", "open"); }
        function close(): void { root.handle("bluetooth", "close"); }
    }

    IpcHandler {
        target: "brightness"

        function toggle(): void { root.handle("brightness", "toggle"); }
        function open(): void { root.handle("brightness", "open"); }
        function close(): void { root.handle("brightness", "close"); }
    }

    IpcHandler {
        target: "notifications"

        function toggle(): void { root.handle("notifications", "toggle"); }
        function open(): void { root.handle("notifications", "open"); }
        function close(): void { root.handle("notifications", "close"); }
        function clear(): void { Notifications.dismissAll(); }
        function dnd(): void { Notifications.toggleDnd(); }
    }

    Component.onCompleted: {
        SystemServices.begin();
        Quickshell.watchFiles = true;
        applyTheme();
        reloadBackdrop();
        // Touch Notifications and Passwords singletons to register D-Bus / polkit agents at startup
        let _ = Notifications.count;
        let _p = Passwords.asking;
    }

    FontLoader {
        id: nerdFont
        source: "file://" + Quickshell.env("HOME") + "/.local/share/fonts/JetBrainsMonoNF/JetBrainsMonoNerdFont-Regular.ttf"
    }

    property var themeData: ({
        "theme": "tokyo-dark",
        "light": false,
        "theme_wallpaper": true,
        "container_radius": 16,
        "window_radius": 16,
        "outer_padding": 14,
        "chassis_opacity": 0.92,
        "background": Defaults.background,
        "border": Defaults.border,
        "accent": Defaults.accent,
        "foreground": Defaults.foreground,
        "foreground_muted": Defaults.foregroundMuted,
        "urgent": Defaults.urgent,
        "anim_speed": 1.0
    })

    // Dynamic Overview Backdrop source state (refreshes on wallpaper change)
    property double backdropEpoch: Date.now()
    readonly property string backdropSource: "file://" + Quickshell.env("HOME") + "/.cache/theme/wallpaper_blur.jpg?v=" + backdropEpoch
    // The glass of the island and Settings: the wallpaper blurred as the Blur setting asks, and
    // as it is with the blur off (wallpaper.py --glass), never the windows under them.
    readonly property string glassSource: "file://" + Quickshell.env("HOME") + "/.cache/theme/wallpaper_glass.jpg?v=" + backdropEpoch

    function reloadBackdrop(): void {
        backdropEpoch = Date.now();
    }

    // Reading is asynchronous: themeFile.onLoaded calls applyTheme() when it's done.
    function reloadTheme(): void {
        themeFile.reload();
    }

    function applyTheme(): void {
        try {
            const raw = themeFile.text();
            if (raw && raw.trim().length > 0) {
                root.themeData = JSON.parse(raw);
                if (root.themeData && root.themeData.anim_speed !== undefined) {
                    Motion.setSpeed(root.themeData.anim_speed);
                }
            }
        } catch (e) {
            // retain existing themeData
        }
    }

    // How strong floating shadows are (Appearance > Shadows).
    Binding { target: Shadow; property: "chosen"; value: root.themeData.frame_shadow ?? "off" }

    onThemeDataChanged: {
        if (root.themeData && root.themeData.anim_speed !== undefined) {
            Motion.setSpeed(root.themeData.anim_speed);
        }
    }

    // Settings: its own process, started on demand (SettingsApp.qml, settings.qml)
    SettingsApp {
        id: settingsDialog
    }

    // A Settings entry chosen in the launcher
    Connections {
        target: LauncherModel
        function onSettingsRequested(tab: string, screen: var): void {
            settingsDialog.open(screen, tab);
        }
    }

    // What opens lies above the dimming, so that has to be put on top again.
    onSettingsVisibleChanged: if (settingsVisible) BrightnessState.surfaceOpened()
    readonly property bool settingsVisible: settingsDialog.visible

    // Variants supplies modelData; qmllint now and then fails to see that.
    // qmllint disable required
    // Transparent Spacers: reserve layer-shell exclusive zones so tiled windows keep clear of the island
    Variants {
        id: spacerSets
        model: Quickshell.screens

        Spacers {
            required property var modelData
            screenTarget: modelData
            insets: root.islandFor(modelData?.name ?? "")?.insets ?? ({ left: 0, top: 0, right: 0, bottom: 0 })
        }
    }

    Variants {
        model: Quickshell.screens

        DimOverlay {
            required property var modelData
            screenTarget: modelData
        }
    }

    // Static Blurred Wallpaper Backdrop for Niri Overview (Mod+O) and workspace transitions
    Variants {
        id: backdrops
        model: Quickshell.screens

        Backdrop {
            required property var modelData
            screenTarget: modelData
        }
    }

    // One island per screen
    Variants {
        id: islands
        model: Quickshell.screens

        IslandWindow {
            required property var modelData
            screenTarget: modelData
            themeData: root.themeData
            glassSource: root.glassSource
            settings: settingsDialog
            onSettingsAreaChanged: settingsDialog.setArea(modelData?.name ?? "", settingsArea)
            Component.onCompleted: settingsDialog.setArea(modelData?.name ?? "", settingsArea)
        }
    }
    // qmllint enable required

    readonly property var islandWindows: islands.instances
}
