pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "components"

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

    // LineDebug: the island's line, what it hears and decides (see presets/island/LineDebug.qml)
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

    // Direct IPC endpoint for Application Launcher toggle
    IpcHandler {
        id: launcherIpc
        target: "launcher"

        // The layout's own launcher, if it has one (Frame.handle), else the shell's
        function toggle(): void {
            if (Frame.handle("launcher", "toggle")) return;
            sidebarPopovers.close();
            appLauncher.toggle();
        }

        function open(): void {
            if (Frame.handle("launcher", "open")) return;
            sidebarPopovers.close();
            appLauncher.open();
        }

        function close(): void {
            Frame.handle("launcher", "close");
            appLauncher.close();
        }
    }

    // Direct IPC endpoint for Settings Dialog toggle
    IpcHandler {
        target: "settings"

        function toggle(): void {
            sidebarPopovers.close();
            settingsDialog.toggle();
        }

        function open(): void {
            sidebarPopovers.close();
            settingsDialog.open();
        }

        function openTab(tab: string): void {
            sidebarPopovers.close();
            settingsDialog.open(null, tab);
        }

        function createWebApp(): void {
            sidebarPopovers.close();
            settingsDialog.openCreateWebApp();
        }

        function close(): void {
            settingsDialog.close();
        }
    }

    // Backwards-compatible IPC endpoint for Appearance Dialog toggle
    IpcHandler {
        target: "appearance"

        function toggle(): void {
            sidebarPopovers.close();
            settingsDialog.toggle();
        }

        function open(): void {
            sidebarPopovers.close();
            settingsDialog.open();
        }

        function openTab(tab: string): void {
            sidebarPopovers.close();
            settingsDialog.open(null, tab);
        }

        function createWebApp(): void {
            sidebarPopovers.close();
            settingsDialog.openCreateWebApp();
        }

        function close(): void {
            settingsDialog.close();
        }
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

    // The calendar, where the layout has one (Frame)
    IpcHandler {
        target: "calendar"

        function toggle(): void {
            Frame.handle("calendar", "toggle");
        }

        function open(): void {
            Frame.handle("calendar", "open");
        }

        function close(): void {
            Frame.handle("calendar", "close");
        }
    }

    // Opens the power dialog, alone; the layout's own power where it has one (the island)
    function openPower(screen): void {
        if (Frame.handle("power", "open")) return;
        sidebarPopovers.close();
        settingsDialog.close();
        appLauncher.close();
        powerDialog.open(screen);
    }
    function togglePower(screen): void {
        if (Frame.handle("power", "toggle")) return;
        if (powerDialog.isOpen) powerDialog.close();
        else openPower(screen);
    }

    // Direct IPC endpoint for the power dialog
    IpcHandler {
        target: "power"

        function toggle(): void {
            root.togglePower();
        }

        function open(): void {
            root.openPower();
        }

        function close(): void {
            Frame.handle("power", "close");
            powerDialog.close();
        }
    }

    // The downloaded wallpapers to pick from (Mod+Shift+W): the layout's own picker where it has
    // one (Frame.handle), else Settings > Wallpaper
    IpcHandler {
        id: wallpapersIpc
        target: "wallpapers"

        function toggle(): void {
            if (!Frame.handle("wallpapers", "toggle")) root.wallpaperSettings();
        }

        function open(): void {
            if (!Frame.handle("wallpapers", "open")) root.wallpaperSettings();
        }

        function close(): void {
            Frame.handle("wallpapers", "close");
        }
    }
    function wallpaperSettings(): void {
        const name = Niri.focusedScreen();
        settingsDialog.open(Quickshell.screens.find(s => s.name === name) ?? null, "wallpaper");
    }

    // The hub (Mod+S), where the layout has one (Frame): on the screen with the focused workspace.
    IpcHandler {
        target: "hub"

        function toggle(): void {
            Frame.handle("hub", "toggle");
        }

        function open(): void {
            Frame.handle("hub", "open");
        }

        function close(): void {
            Frame.handle("hub", "close");
        }
    }

    // Direct IPC endpoint for Audio popover & controls
    IpcHandler {
        id: audioIpc
        target: "audio"

        function toggle(): void {
            if (!Frame.handle("audio", "toggle")) sidebarPopovers.toggleAudio();
        }

        function open(): void {
            if (!Frame.handle("audio", "open")) sidebarPopovers.openAudio();
        }

        function close(): void {
            Frame.handle("audio", "close");
            sidebarPopovers.close();
        }
    }

    // Direct IPC endpoint for the internet popover
    IpcHandler {
        target: "network"

        function toggle(): void {
            if (!Frame.handle("network", "toggle")) sidebarPopovers.toggleNetwork();
        }

        function open(): void {
            if (!Frame.handle("network", "open")) sidebarPopovers.openNetwork();
        }

        function close(): void {
            Frame.handle("network", "close");
            sidebarPopovers.close();
        }
    }

    // Direct IPC endpoint for the Bluetooth popover
    IpcHandler {
        target: "bluetooth"

        function toggle(): void {
            if (!Frame.handle("bluetooth", "toggle")) sidebarPopovers.toggleBluetooth();
        }

        function open(): void {
            if (!Frame.handle("bluetooth", "open")) sidebarPopovers.openBluetooth();
        }

        function close(): void {
            Frame.handle("bluetooth", "close");
            sidebarPopovers.close();
        }
    }

    IpcHandler {
        target: "brightness"

        function toggle(): void {
            if (!Frame.handle("brightness", "toggle")) sidebarPopovers.toggleBrightness();
        }

        function open(): void {
            if (!Frame.handle("brightness", "open")) sidebarPopovers.openBrightness();
        }

        function close(): void {
            Frame.handle("brightness", "close");
            sidebarPopovers.close();
        }
    }

    // Direct IPC endpoint for Notifications toggle & management
    IpcHandler {
        target: "notifications"

        function toggle(): void {
            if (!Frame.handle("notifications", "toggle")) sidebarPopovers.toggleNotifications();
        }

        function open(): void {
            if (!Frame.handle("notifications", "open")) sidebarPopovers.openNotifications();
        }

        function close(): void {
            Frame.handle("notifications", "close");
            sidebarPopovers.close();
        }

        function clear(): void {
            Notifications.dismissAll();
        }

        function dnd(): void {
            Notifications.toggleDnd();
        }
    }

    Component.onCompleted: {
        SystemServices.begin();
        Quickshell.watchFiles = true;
        applyTheme();
        reloadBackdrop();
        // Touch Notifications singleton to initialize D-Bus server at startup
        let _ = Notifications.count;
    }

    FontLoader {
        id: cjkFont
        source: "file:///usr/share/fonts/google-noto-sans-cjk-vf-fonts/NotoSansCJK-VF.ttc"
    }

    FontLoader {
        id: nerdFont
        source: "file://" + Quickshell.env("HOME") + "/.local/share/fonts/JetBrainsMonoNF/JetBrainsMonoNerdFont-Regular.ttf"
    }

    property var themeData: ({
        "container_radius": 16,
        "window_radius": 16,
        "outer_padding": 14,
        "internal_padding": 12,
        "sidebar_width": 50,
        "chassis_opacity": 0.92,
        "background": Defaults.background,
        "border": Defaults.border,
        "accent": Defaults.accent,
        "auto_accent": false,
        "foreground": Defaults.foreground,
        "foreground_muted": Defaults.foregroundMuted,
        "urgent": Defaults.urgent,
        "anim_speed": 1.0
    })

    // Dynamic Overview Backdrop source state (refreshes on wallpaper change)
    property double backdropEpoch: Date.now()
    readonly property string backdropSource: "file://" + Quickshell.env("HOME") + "/.cache/theme/wallpaper_blur.jpg?v=" + backdropEpoch
    // The glass of the frame and the cards: the wallpaper blurred as the Blur setting asks, and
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

    // How strong the floating cards' shadows are: the frame's (Appearance > Shadows).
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

    // Application Launcher Modal Dialog
    AppLauncher {
        id: appLauncher
        themeData: root.themeData
        glassSource: root.glassSource
    }
    // A Settings entry chosen in any launcher
    Connections {
        target: LauncherModel
        function onSettingsRequested(tab: string, screen: var): void {
            settingsDialog.open(screen, tab);
        }
    }

    PowerDialog {
        id: powerDialog
        themeData: root.themeData
    }

    // Asks for the password when an app wants an admin action (the polkit agent)
    PolkitDialog {
        id: polkitDialog
        themeData: root.themeData
    }

    // Sidebar Popovers (Calendar, Notifications, Audio, Bluetooth, Brightness & Internet) Overlay
    SidebarPopovers {
        id: sidebarPopovers
        themeData: root.themeData
        glassSource: root.glassSource
    }

    // Floating Notification Toast Overlay (top middle of the desktop)
    NotificationToasts {
        id: notificationToasts
        themeData: root.themeData
        glassSource: root.glassSource
    }

    // The hub: each screen's right frame widens into a bar with Iro's actions and the apps' tray
    // icons (HubBar, in the chassis window below). One thing open at a time: the hub and the
    // other shell windows close each other (the layout's own panels through Frame.closePanels).
    Connections {
        target: HubState
        function onOpened() {
            sidebarPopovers.close();
            appLauncher.close();
            settingsDialog.close();
            if (powerDialog.isOpen) powerDialog.close();
        }
    }
    Connections {
        target: sidebarPopovers
        function onActivePopupChanged() {
            if (sidebarPopovers.activePopup !== "") Frame.closePanels();
        }
    }
    Connections {
        target: appLauncher
        function onVisibleChanged() {
            if (appLauncher.visible) Frame.closePanels();
        }
    }
    Connections {
        target: powerDialog
        function onIsOpenChanged() {
            if (powerDialog.isOpen) Frame.closePanels();
        }
    }
    Connections {
        target: polkitDialog
        function onIsOpenChanged() {
            if (polkitDialog.isOpen) Frame.closePanels();
        }
    }

    // What opens lies above the dimming, so that has to be put on top again.
    readonly property string overlays: [settingsDialog, appLauncher, powerDialog, polkitDialog, sidebarPopovers, notificationToasts]
        .map(w => w.visible ? "open " + (w.screen?.name ?? "") : "").join()
    onOverlaysChanged: if (overlays.includes("open")) BrightnessState.surfaceOpened()

    // Variants supplies modelData; qmllint now and then fails to see that.
    // qmllint disable required
    // 0. Transparent Spacers: Reserve layer-shell exclusive zones so tiled windows respect the container
    Variants {
        id: spacerSets
        model: Quickshell.screens

        Spacers {
            required property var modelData
            screenTarget: modelData
        }
    }

    // Settings is told where its pages go on each screen, as the layout says (Frame.settingsArea)
    Variants {
        model: Quickshell.screens

        QtObject {
            required property var modelData
            readonly property var area: Frame.settingsArea(modelData?.name ?? "")
            readonly property bool card: Frame.settingsCard(modelData?.name ?? "")
            onAreaChanged: settingsDialog.setArea(modelData?.name ?? "", area, card)
            onCardChanged: settingsDialog.setArea(modelData?.name ?? "", area, card)
            Component.onCompleted: settingsDialog.setArea(modelData?.name ?? "", area, card)
        }
    }

    Variants {
        model: Quickshell.screens

        DimOverlay {
            required property var modelData
            screenTarget: modelData
        }
    }

    // 0.1 Static Blurred Wallpaper Backdrop for Niri Overview (Mod+O) and workspace transitions
    Variants {
        id: backdrops
        model: Quickshell.screens

        Backdrop {
            required property var modelData
            screenTarget: modelData
        }
    }

    // qmllint enable required

    // What the layout tells the rest of the shell (Frame.qml) needs the theme for its defaults
    Binding {
        target: Frame
        property: "themeData"
        value: root.themeData
    }

    // The desktop's layout, one per screen: the preset chosen in Settings (Presets.qml), built
    // from presets/NAME/Preset.qml. Built here rather than by a Loader so that each window has
    // its screen from the start. Switching layouts closes what is open, then swaps the windows.
    Variants {
        id: layoutSlots
        model: Quickshell.screens

        Scope {
            id: slot
            required property var modelData
            property var window: null
            readonly property url source: Presets.source
            onSourceChanged: build()
            Component.onCompleted: build()
            Component.onDestruction: if (window) window.destroy()

            function build(): void {
                if (window) {
                    Frame.closePanels();
                    sidebarPopovers.close();
                    appLauncher.close();
                    window.destroy();
                    window = null;
                }
                const name = Presets.name;
                const c = Qt.createComponent(source);
                if (c.status !== Component.Ready) {
                    Presets.fail(name, c.errorString());
                    if (name === Presets.fallback) console.warn("The desktop has no layout to show");
                    return;   // failing changes the source, which builds the fallback
                }
                const w = c.createObject(slot, {
                    modelData: slot.modelData,
                    options: Qt.binding(() => Presets.options),
                    themeData: Qt.binding(() => root.themeData),
                    glassSource: Qt.binding(() => root.glassSource),
                    kanjiFont: Qt.binding(() => cjkFont.name),
                    settings: settingsDialog,
                    popovers: sidebarPopovers,
                    launcher: appLauncher,
                    power: powerDialog
                });
                if (!w) {
                    Presets.fail(name, "it couldn't be created");
                    return;
                }
                // qmllint disable missing-property
                w.powerRequested.connect(screen => root.togglePower(screen));   // a QObject to qmllint; every preset has it
                // qmllint enable missing-property
                window = w;
            }
        }
    }
    // The layout's windows, one per screen (for the tests)
    readonly property var layoutWindows: layoutSlots.instances.map(s => s.window)
}
