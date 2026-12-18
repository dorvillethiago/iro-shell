import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import ".."

// Modern Spotlight/Raycast-inspired Application Launcher
PanelWindow {
    id: launcherRoot

    property var themeData: ({})
    property var targetScreen: null

    screen: targetScreen ?? (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "shell-launcher"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: (launcherState.isOpen && !closeAnim.running) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    visible: launcherState.isOpen || openAnim.running || closeAnim.running

    // The blurred wallpaper behind the card (see WallpaperGlass), shell.qml's backdropSource
    property string glassSource: ""

    // Theme Color Tokens
    readonly property real chassisOpacity: Glass.opacity(themeData.chassis_opacity ?? 0.92, themeData.background ?? Defaults.background, true)
    readonly property color colBg: {
        let base = Qt.color(themeData.background ?? Defaults.background);
        return Qt.rgba(base.r, base.g, base.b, chassisOpacity);
    }
    readonly property color colFg: themeData.foreground ?? Defaults.foreground
    readonly property color colMuted: themeData.foreground_muted ?? Defaults.foregroundMuted
    readonly property color colAccent: themeData.accent ?? Defaults.accent
    readonly property color colBorder: themeData.border ?? Defaults.border
    readonly property int radiusContainer: themeData.container_radius ?? 16
    readonly property int radiusItem: radiusContainer === 0 ? 0 : Math.max(4, Math.min(10, Math.round(radiusContainer * 0.6)))
    readonly property int internalPad: themeData.internal_padding ?? 12

    // Application state
    property var allApps: []
    property var filteredApps: []
    property int selectedIndex: 0

    // Settings and its pages, found by searching only: without a search the list is just apps.
    property var settingsTabs: []
    signal settingsRequested(string tab)
    readonly property var settingsEntries: [{ tab: "", name: "Settings", genericName: "Change how the desktop looks and works",
                                              glyph: "󰒓", comment: "preferences options" }]
        .concat(settingsTabs.map(t => ({ tab: t.id, name: t.name, genericName: "Settings · " + t.about, glyph: t.icon, comment: t.words ?? "" })))

    PersistentProperties {
        id: launcherState
        property bool isOpen: false
    }

    Component.onCompleted: {
        reloadApps();
    }

    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() {
            launcherRoot.reloadApps();
            launcherRoot.filterApps(searchHeader.text);
        }
    }

    // Modal Entrance & Exit Animations (Fade in from Top)
    ParallelAnimation {
        id: openAnim

        NumberAnimation {
            target: card
            property: "opacity"
            from: 0.0
            to: 1.0
            duration: Motion.durFast
            easing.type: Motion.easeStandard
        }

        NumberAnimation {
            target: card
            property: "yOffset"
            from: -24
            to: 0
            duration: Motion.durNormal
            easing.type: Motion.easeStandard
        }
    }

    ParallelAnimation {
        id: closeAnim

        NumberAnimation {
            target: card
            property: "opacity"
            to: 0.0
            duration: Motion.durExit
            easing.type: Motion.easeExit
        }

        NumberAnimation {
            target: card
            property: "yOffset"
            to: -24
            duration: Motion.durExit
            easing.type: Motion.easeExit
        }

        onFinished: {
            launcherState.isOpen = false;
        }
    }

    function toggle(scr): void {
        if (launcherState.isOpen && !closeAnim.running) {
            close();
        } else {
            open(scr);
        }
    }

    function open(scr): void {
        if (scr) targetScreen = scr;
        closeAnim.stop();
        launcherState.isOpen = true;
        searchHeader.clearInput();
        reloadApps();
        filterApps("");
        selectedIndex = 0;

        if (Motion.speedFactor === 0) {
            card.opacity = 1.0;
            card.yOffset = 0;
        } else {
            openAnim.restart();
        }

        Qt.callLater(() => {
            searchHeader.focusInput();
        });
    }

    function close(): void {
        if (!launcherState.isOpen && !openAnim.running) return;
        openAnim.stop();
        if (Motion.speedFactor === 0) {
            card.opacity = 0.0;
            card.yOffset = 0;
            launcherState.isOpen = false;
        } else {
            closeAnim.restart();
        }
    }

    function reloadApps(): void {
        try {
            const rawApps = DesktopEntries.applications.values;
            if (!rawApps) return;

            const seenIds = new Set();
            const list = [];

            for (let i = 0; i < rawApps.length; i++) {
                const entry = rawApps[i];
                if (!entry) continue;
                if (entry.noDisplay) continue;
                if (!entry.name || entry.name.trim().length === 0) continue;
                if (!entry.id || entry.id.trim().length === 0) continue;

                // Deduplicate by ID
                if (seenIds.has(entry.id)) continue;
                seenIds.add(entry.id);

                list.push(entry);
            }

            // Default sort: alphabetical by name
            list.sort((a, b) => a.name.localeCompare(b.name, undefined, { sensitivity: "base" }));
            launcherRoot.allApps = list;
        } catch (e) {
            console.warn("Failed to load applications:", e);
        }
    }

    function filterApps(query): void {
        if (!query || query.trim().length === 0) {
            launcherRoot.filteredApps = launcherRoot.allApps;
            launcherRoot.selectedIndex = 0;
            return;
        }

        const q = query.trim().toLowerCase();
        const scored = [];

        for (const app of launcherRoot.allApps.concat(settingsEntries)) {
            const name = (app.name ?? "").toLowerCase();
            const generic = (app.genericName ?? "").toLowerCase();
            const comment = (app.comment ?? "").toLowerCase();
            const id = (app.id ?? "").toLowerCase();

            let score = -1;

            if (name === q) {
                // Exact name match
                score = 1000;
            } else if (name.startsWith(q)) {
                // Name prefix match
                score = 600 - (name.length - q.length);
            } else {
                // Check word boundaries in name (e.g. "Zen Browser" matches "br")
                const words = name.split(/[\s\-_]+/);
                for (let w = 0; w < words.length; w++) {
                    if (words[w].startsWith(q)) {
                        score = 400 - w * 10;
                        break;
                    }
                }
            }

            if (score === -1) {
                if (name.includes(q)) {
                    // Substring in name
                    score = 300 - name.indexOf(q);
                } else if (generic.startsWith(q)) {
                    score = 250;
                } else if (generic.includes(q)) {
                    score = 200;
                } else if (id.startsWith(q)) {
                    score = 180;
                } else if (id.includes(q)) {
                    score = 150;
                } else if (comment.includes(q)) {
                    score = 100;
                }
            }

            if (score > 0) {
                scored.push({ app: app, score: score });
            }
        }

        // Sort descending by match score
        scored.sort((a, b) => b.score - a.score);
        launcherRoot.filteredApps = scored.map(item => item.app);
        launcherRoot.selectedIndex = 0;

        if (appList) {
            appList.positionViewAtIndex(0, ListView.Beginning);
        }
    }

    function navigateDown(): void {
        if (filteredApps.length === 0) return;
        selectedIndex = (selectedIndex + 1) % filteredApps.length;
        appList.positionViewAtIndex(selectedIndex, ListView.Contain);
    }

    function navigateUp(): void {
        if (filteredApps.length === 0) return;
        selectedIndex = (selectedIndex - 1 + filteredApps.length) % filteredApps.length;
        appList.positionViewAtIndex(selectedIndex, ListView.Contain);
    }

    function launchCurrent(): void {
        if (filteredApps.length === 0 || selectedIndex < 0 || selectedIndex >= filteredApps.length) return;
        launchApp(filteredApps[selectedIndex]);
    }

    Process {
        id: fallbackProc
    }

    function launchApp(app): void {
        if (!app) return;
        launcherRoot.close();
        if (app.tab !== undefined) {
            settingsRequested(app.tab);
            return;
        }

        try {
            if (typeof app.execute === "function") {
                app.execute();
            } else if (app.command && app.command.length > 0) {
                fallbackProc.command = app.command;
                fallbackProc.running = false;
                fallbackProc.running = true;
            }
        } catch (e) {
            console.error("Failed to execute app:", e);
        }
    }

    // Dismiss when clicking outside the floating card
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.ArrowCursor
        onClicked: launcherRoot.close()
    }

    CardShadow { target: card }
    WallpaperGlass {
        target: card
        source: launcherRoot.glassSource
    }
    // Main Floating Launcher Card
    Rectangle {
        id: card
        property real yOffset: 0

        width: Math.min(620, parent.width - 40)
        height: cardColumn.implicitHeight
        anchors.horizontalCenter: parent.horizontalCenter
        // In the middle of the desktop between the frame's edges (Frame.insets), or of the screen
        // over a fullscreen window, which covers the frame.
        anchors.horizontalCenterOffset: {
            if (Niri.fullscreenOn(launcherRoot.screen))
                return 0;
            const insets = Frame.insets(launcherRoot.screen?.name ?? "");
            return (insets.left - insets.right) / 2;
        }
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: yOffset

        radius: launcherRoot.radiusContainer
        color: launcherRoot.colBg
        border.width: 1
        border.color: Qt.rgba(launcherRoot.colBorder.r, launcherRoot.colBorder.g, launcherRoot.colBorder.b, 0.75)
        clip: true
        opacity: 0.0

        Behavior on color {
            ColorAnimation { duration: Motion.durFast }
        }
        Behavior on border.color {
            ColorAnimation { duration: Motion.durFast }
        }
        Behavior on radius {
            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }

        // Prevent clicks on card padding/background from dismissing the launcher
        MouseArea {
            anchors.fill: parent
        }

        // Inner Column containing Header, App List, and Footer
        Column {
            id: cardColumn
            width: parent.width

            // 1. Search Header with input and status
            SearchHeader {
                id: searchHeader
                width: parent.width
                fgColor: launcherRoot.colFg
                mutedColor: launcherRoot.colMuted
                accentColor: launcherRoot.colAccent
                internalPadding: launcherRoot.internalPad

                onTextChanged: launcherRoot.filterApps(text)
                onNavigateDown: launcherRoot.navigateDown()
                onNavigateUp: launcherRoot.navigateUp()
                onAccept: launcherRoot.launchCurrent()
                onCancel: launcherRoot.close()
                onClear: launcherRoot.filterApps("")
            }

            // Separator between header and list
            Rectangle {
                width: parent.width
                height: 1
                implicitHeight: 1
                color: Qt.rgba(launcherRoot.colBorder.r, launcherRoot.colBorder.g, launcherRoot.colBorder.b, 0.45)
            }

            // 2. Applications Results List
            AppList {
                id: appList
                width: parent.width
                apps: launcherRoot.filteredApps
                selectedIndex: launcherRoot.selectedIndex
                fgColor: launcherRoot.colFg
                mutedColor: launcherRoot.colMuted
                accentColor: launcherRoot.colAccent
                itemRadius: launcherRoot.radiusItem
                internalPadding: launcherRoot.internalPad
                maxHeight: 316
                animateHeight: launcherState.isOpen && !openAnim.running

                onAppActivated: (app) => launcherRoot.launchApp(app)
                onSelectIndex: (idx) => {
                    launcherRoot.selectedIndex = idx;
                }
            }

            // 3. Footer Bar with result count & shortcut legends
            LauncherFooter {
                id: launcherFooter
                width: parent.width
                count: launcherRoot.filteredApps.length
                totalCount: launcherRoot.allApps.length
                hasQuery: searchHeader.text.trim().length > 0
                fgColor: launcherRoot.colFg
                mutedColor: launcherRoot.colMuted
                accentColor: launcherRoot.colAccent
                borderColor: launcherRoot.colBorder
                internalPadding: launcherRoot.internalPad
            }
        }
    }
}
