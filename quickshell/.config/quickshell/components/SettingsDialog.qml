import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "."
import "settings"
import "wallpaper"

// Appearance & Settings Dialog with Two-Pane Sidebar Navigation
PanelWindow {
    id: dialogRoot

    property var themeData: ({})
    property var targetScreen: null

    readonly property var tabs: SettingsTabs.list
    property string currentTab: "colors"
    readonly property int internalPad: themeData.internal_padding ?? 12

    onThemeDataChanged: {
        if (themeData && themeData.anim_speed !== undefined) {
            Motion.setSpeed(themeData.anim_speed);
        }
    }

    screen: targetScreen ?? (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "shell-settings-dialog"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    visible: dialogState.isOpen || openAnim.running || closeAnim.running

    PersistentProperties {
        id: dialogState
        property bool isOpen: false
    }

    // niri blurs everything behind the dimmed backdrop
    BackgroundEffect.blurRegion: Region {
        item: backdrop
    }

    // Modal Entrance & Exit Animations (Fade in from Down)
    ParallelAnimation {
        id: openAnim

        NumberAnimation {
            target: backdrop
            property: "opacity"
            from: 0.0
            to: 1.0
            duration: Motion.durNormal
            easing.type: Motion.easeStandard
        }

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
            from: 24
            to: 0
            duration: Motion.durNormal
            easing.type: Motion.easeStandard
        }
    }

    ParallelAnimation {
        id: closeAnim

        NumberAnimation {
            target: backdrop
            property: "opacity"
            to: 0.0
            duration: Motion.durExit
            easing.type: Motion.easeExit
        }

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
            to: 24
            duration: Motion.durExit
            easing.type: Motion.easeExit
        }

        onFinished: {
            dialogState.isOpen = false;
            dialogRoot.dismissed();
        }
    }

    function openCreateWebApp(scr): void {
        open(scr, "webapps");
        createWebAppModal.open();
    }

    function toggle(scr, tab): void {
        if (typeof scr === "string") {
            tab = scr;
            scr = null;
        }
        if (dialogState.isOpen && !closeAnim.running) {
            if (tab && currentTab !== tab) {
                currentTab = tab;
            } else {
                close();
            }
        } else {
            open(scr, tab);
        }
    }

    function open(scr, tab): void {
        if (typeof scr === "string") {
            tab = scr;
            scr = null;
        }
        if (scr) targetScreen = scr;
        // Closed from the Wallpaper page within the hour: back to it, unless asked for another.
        const back = wallpaperPage.resume();
        if (tab) {
            currentTab = tab;
        } else if (back?.onPage) {
            currentTab = "wallpaper";
        } else if (!currentTab) {
            currentTab = "colors";
        }
        closeAnim.stop();
        peeking = false;
        dialogState.isOpen = true;
        colorsPage.resetDraft();
        appearancePage.resetDraft();
        inputPage.refresh();
        windowsPage.refresh();
        generalPage.refresh();
        if (currentTab === "apps") defaultAppsPage.refresh();
        if (currentTab === "wallpaper" && back?.onPage && back.preview) wallpaperPreview.open(back.preview);
        if (Motion.speedFactor === 0) {
            backdrop.opacity = 1.0;
            card.opacity = 1.0;
            card.yOffset = 0;
        } else {
            openAnim.restart();
        }
    }

    function close(): void {
        if (!dialogState.isOpen && !openAnim.running) return;
        wallpaperPage.remember(currentTab === "wallpaper", wallpaperPreview.isOpen ? wallpaperPreview.item : null);
        openAnim.stop();
        if (Motion.speedFactor === 0) {
            backdrop.opacity = 0.0;
            card.opacity = 0.0;
            dialogState.isOpen = false;
            dialogRoot.dismissed();
        } else {
            closeAnim.restart();
        }
    }

    // Closed and gone from the screen: settings.qml exits then. (Windows have their own `closed`.)
    signal dismissed()

    signal themeReloadRequested()

    property string applyError: ""
    property bool applying: false   // our own flag: Process.running turns true late

    // Something a page started is still writing. Settings is its own process and its children
    // die with it, so settings.qml waits for this before it exits: closing it fast once left a
    // new wallpaper on screen with the old theme, an old blur for Ctrl+O and an old lock screen.
    readonly property bool busy: applying || wallpaperPage.busy || UserSettings.saving || defaultAppsPage.saving
        || displayPage.isApplying || webappsPage.busy || createWebAppModal.busy

    Process {
        id: applyProc
        stderr: StdioCollector {
            id: applyErr
        }
        onExited: (code) => {
            dialogRoot.applying = false;
            dialogRoot.applyError = code === 0 ? ""
                : "Error: " + (applyErr.text.trim().split("\n").pop() || "theme update failed (exit " + code + ")");
            dialogRoot.themeReloadRequested();
        }
    }

    function runApply(args): void {
        applying = true;
        applyError = "";
        applyProc.command = ["python3", Quickshell.env("HOME") + "/dotfiles/theme/apply.py"].concat(args);
        applyProc.running = false;
        applyProc.running = true;
    }

    // Line under the tab title: the current page's status or error, else what the page is for.
    readonly property string tabStatus: ({
        colors: dialogRoot.applyError,
        appearance: dialogRoot.applyError,
        wallpaper: wallpaperPage.errorMessage,
        webapps: webappsPage.statusMessage,
        apps: defaultAppsPage.statusMessage,
        display: displayPage.statusMessage,
        input: inputPage.statusMessage,
        windows: windowsPage.statusMessage,
        general: generalPage.statusMessage
    })[dialogRoot.currentTab] ?? ""
    readonly property string tabSubtitle: tabStatus !== "" ? tabStatus
        : (dialogRoot.tabs.find(t => t.id === dialogRoot.currentTab)?.about ?? "")

    // Dismiss on Escape key. A Shortcut works whatever has keyboard focus; a Keys
    // handler here never saw the key once a text input had been focused.
    Item {
        anchors.fill: parent
        focus: dialogState.isOpen

        Shortcut {
            sequence: "Escape"
            enabled: dialogState.isOpen
            onActivated: {
                if (dialogRoot.peeking) {
                    dialogRoot.unpeek();
                } else if (createWebAppModal.isOpen) {
                    createWebAppModal.close();
                } else if (wallpaperPreview.isOpen) {
                    wallpaperPreview.close();
                } else if (dialogRoot.currentTab === "wallpaper" && wallpaperPage.dismiss()) {
                    // a filter menu closed
                } else {
                    dialogRoot.close();
                }
            }
        }
    }

    // Full screen: a wallpaper's picture over the whole screen, cropped as the desktop would show
    // it, with one quiet line; a click or Escape brings Settings back. It covers everything, so
    // it works before the picture is tried, and windows and blur don't get in the way.
    property bool peeking: false
    property var peekItem: null
    function peek(item): void { peekItem = item; peeking = true; }
    function unpeek(): void { peeking = false; }

    Item {
        id: veil
        anchors.fill: parent
        opacity: dialogRoot.peeking ? 0 : 1
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }

        // Dimmed Backdrop
        Scrim {
            id: backdrop
            dim: 0.4
            opacity: 0.0
            onClicked: dialogRoot.close()
        }

        CardShadow { target: card }
        // Central Two-Pane Card
        Rectangle {
            id: card
            property real yOffset: 0

            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round((parent.height - height) / 2 + yOffset)
            width: 780
            height: 620
            radius: dialogRoot.themeData.container_radius ?? 16
            color: dialogRoot.themeData.surface ?? Defaults.surface
            border.color: dialogRoot.themeData.border ?? Defaults.border
            border.width: 1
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

            MouseArea {
                anchors.fill: parent
                onClicked: (mouse) => { mouse.accepted = true; }
            }

            Row {
                anchors.fill: parent
                anchors.margins: 1

                // ---------------------------------------------------------
                // Left Pane: Navigation Sidebar (~180px)
                // ---------------------------------------------------------
                SettingsSidebar {
                    id: sidebarPane
                    page: dialogRoot // qmllint disable incompatible-type
                    cardRadius: card.radius
                    width: 200
                    height: parent.height
                }

                // ---------------------------------------------------------
                // Center Divider (1px)
                // ---------------------------------------------------------
                Rectangle {
                    width: 1
                    height: parent.height
                    color: dialogRoot.themeData.border ?? Defaults.border

                    Behavior on color {
                        ColorAnimation { duration: Motion.durFast }
                    }
                }

                // ---------------------------------------------------------
                // Right Pane: Active Content Area
                // ---------------------------------------------------------
                Item {
                    id: contentPane
                    width: parent.width - sidebarPane.width - 1
                    height: parent.height

                    // Top Header Bar with Integrated Title, Subtitle, and Contextual Actions
                    SettingsHeader {
                        id: contentHeader
                        page: dialogRoot // qmllint disable incompatible-type
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.margins: dialogRoot.internalPad + 4
                    }

                    // Header Divider
                    Rectangle {
                        id: headerDivider
                        anchors.top: contentHeader.bottom
                        anchors.topMargin: 10
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: dialogRoot.internalPad + 4
                        anchors.rightMargin: dialogRoot.internalPad + 4
                        height: 1
                        color: dialogRoot.themeData.border ?? Defaults.border

                        Behavior on color {
                            ColorAnimation { duration: Motion.durFast }
                        }
                    }

                    // Child Page Container with Smooth Cross-Fade & Vertical Lift Transition
                    Item {
                        id: pageContainer
                        anchors.top: headerDivider.bottom
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.margins: dialogRoot.internalPad + 4
                        anchors.rightMargin: dialogRoot.internalPad - 8
                        clip: true

                        // =========================================================
                        // Colors Page Wrapper
                        // =========================================================
                        Item {
                            id: colorsPageWrapper
                            anchors.fill: parent
                            readonly property bool isCurrent: dialogRoot.currentTab === "colors"
                            visible: opacity > 0.001
                            enabled: isCurrent
                            opacity: isCurrent ? 1.0 : 0.0

                            property real yShift: isCurrent ? 0 : 8
                            transform: Translate { y: colorsPageWrapper.yShift }

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: colorsPageWrapper.isCurrent ? Motion.durNormal : Motion.durFast
                                    easing.type: Motion.easeStandard
                                }
                            }
                            Behavior on yShift {
                                NumberAnimation {
                                    duration: Motion.durNormal
                                    easing.type: Motion.easeStandard
                                }
                            }

                            ColorsPage {
                                id: colorsPage
                                anchors.fill: parent
                                themeData: dialogRoot.themeData
                                isApplying: applyProc.running
                                onApplyRequested: (args) => dialogRoot.runApply(args)
                            }
                        }

                        // =========================================================
                        // Tab 1: Appearance Page Wrapper
                        // =========================================================
                        Item {
                            id: appearancePageWrapper
                            anchors.fill: parent
                            readonly property bool isCurrent: dialogRoot.currentTab === "appearance"
                            visible: opacity > 0.001
                            enabled: isCurrent
                            opacity: isCurrent ? 1.0 : 0.0

                            property real yShift: isCurrent ? 0 : 8
                            transform: Translate { y: appearancePageWrapper.yShift }

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: appearancePageWrapper.isCurrent ? Motion.durNormal : Motion.durFast
                                    easing.type: Motion.easeStandard
                                }
                            }
                            Behavior on yShift {
                                NumberAnimation {
                                    duration: Motion.durNormal
                                    easing.type: Motion.easeStandard
                                }
                            }

                            AppearancePage {
                                id: appearancePage
                                anchors.fill: parent
                                themeData: dialogRoot.themeData
                                isApplying: applyProc.running
                                onApplyRequested: (args) => dialogRoot.runApply(args)
                            }
                        }

                        // =========================================================
                        // Tab 2: Wallpaper Page Wrapper
                        // =========================================================
                        Item {
                            id: wallpaperPageWrapper
                            anchors.fill: parent
                            readonly property bool isCurrent: dialogRoot.currentTab === "wallpaper"
                            visible: opacity > 0.001
                            enabled: isCurrent
                            opacity: isCurrent ? 1.0 : 0.0

                            property real yShift: isCurrent ? 0 : 8
                            transform: Translate { y: wallpaperPageWrapper.yShift }

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: wallpaperPageWrapper.isCurrent ? Motion.durNormal : Motion.durFast
                                    easing.type: Motion.easeStandard
                                }
                            }
                            Behavior on yShift {
                                NumberAnimation {
                                    duration: Motion.durNormal
                                    easing.type: Motion.easeStandard
                                }
                            }

                            WallpaperPage {
                                id: wallpaperPage
                                anchors.fill: parent
                                anchors.rightMargin: 12
                                themeData: dialogRoot.themeData
                                onPreviewRequested: (item) => wallpaperPreview.open(item)
                            }
                        }

                        // =========================================================
                        // Tab 3: Web Apps Page Wrapper
                        // =========================================================
                        Item {
                            id: webappsPageWrapper
                            anchors.fill: parent
                            readonly property bool isCurrent: dialogRoot.currentTab === "webapps"
                            visible: opacity > 0.001
                            enabled: isCurrent
                            opacity: isCurrent ? 1.0 : 0.0

                            property real yShift: isCurrent ? 0 : 8
                            transform: Translate { y: webappsPageWrapper.yShift }

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: webappsPageWrapper.isCurrent ? Motion.durNormal : Motion.durFast
                                    easing.type: Motion.easeStandard
                                }
                            }
                            Behavior on yShift {
                                NumberAnimation {
                                    duration: Motion.durNormal
                                    easing.type: Motion.easeStandard
                                }
                            }

                            WebAppsPage {
                                id: webappsPage
                                anchors.fill: parent
                                anchors.rightMargin: 12
                                themeData: dialogRoot.themeData
                                onRequestCreate: createWebAppModal.open()
                            }
                        }

                        // =========================================================
                        // Tab 4: Default Apps Page Wrapper
                        // =========================================================
                        Item {
                            id: defaultAppsPageWrapper
                            anchors.fill: parent
                            readonly property bool isCurrent: dialogRoot.currentTab === "apps"
                            visible: opacity > 0.001
                            enabled: isCurrent
                            opacity: isCurrent ? 1.0 : 0.0

                            property real yShift: isCurrent ? 0 : 8
                            transform: Translate { y: defaultAppsPageWrapper.yShift }

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: defaultAppsPageWrapper.isCurrent ? Motion.durNormal : Motion.durFast
                                    easing.type: Motion.easeStandard
                                }
                            }
                            Behavior on yShift {
                                NumberAnimation {
                                    duration: Motion.durNormal
                                    easing.type: Motion.easeStandard
                                }
                            }

                            DefaultAppsPage {
                                id: defaultAppsPage
                                anchors.fill: parent
                                themeData: dialogRoot.themeData
                            }
                        }

                        // =========================================================
                        // Tab 5: Display Page Wrapper
                        // =========================================================
                        Item {
                            id: displayPageWrapper
                            anchors.fill: parent
                            readonly property bool isCurrent: dialogRoot.currentTab === "display"
                            visible: opacity > 0.001
                            enabled: isCurrent
                            opacity: isCurrent ? 1.0 : 0.0

                            property real yShift: isCurrent ? 0 : 8
                            transform: Translate { y: displayPageWrapper.yShift }

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: displayPageWrapper.isCurrent ? Motion.durNormal : Motion.durFast
                                    easing.type: Motion.easeStandard
                                }
                            }
                            Behavior on yShift {
                                NumberAnimation {
                                    duration: Motion.durNormal
                                    easing.type: Motion.easeStandard
                                }
                            }

                            DisplayPage {
                                id: displayPage
                                anchors.fill: parent
                                themeData: dialogRoot.themeData
                            }
                        }

                        // =========================================================
                        // Tab 6: Input Page Wrapper
                        // =========================================================
                        Item {
                            id: inputPageWrapper
                            anchors.fill: parent
                            readonly property bool isCurrent: dialogRoot.currentTab === "input"
                            visible: opacity > 0.001
                            enabled: isCurrent
                            opacity: isCurrent ? 1.0 : 0.0

                            property real yShift: isCurrent ? 0 : 8
                            transform: Translate { y: inputPageWrapper.yShift }

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: inputPageWrapper.isCurrent ? Motion.durNormal : Motion.durFast
                                    easing.type: Motion.easeStandard
                                }
                            }
                            Behavior on yShift {
                                NumberAnimation {
                                    duration: Motion.durNormal
                                    easing.type: Motion.easeStandard
                                }
                            }

                            InputPage {
                                id: inputPage
                                anchors.fill: parent
                                themeData: dialogRoot.themeData
                            }
                        }

                        // =========================================================
                        // Tab 7: Windows Page Wrapper
                        // =========================================================
                        Item {
                            id: windowsPageWrapper
                            anchors.fill: parent
                            readonly property bool isCurrent: dialogRoot.currentTab === "windows"
                            visible: opacity > 0.001
                            enabled: isCurrent
                            opacity: isCurrent ? 1.0 : 0.0

                            property real yShift: isCurrent ? 0 : 8
                            transform: Translate { y: windowsPageWrapper.yShift }

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: windowsPageWrapper.isCurrent ? Motion.durNormal : Motion.durFast
                                    easing.type: Motion.easeStandard
                                }
                            }
                            Behavior on yShift {
                                NumberAnimation {
                                    duration: Motion.durNormal
                                    easing.type: Motion.easeStandard
                                }
                            }

                            WindowsPage {
                                id: windowsPage
                                anchors.fill: parent
                                themeData: dialogRoot.themeData
                            }
                        }

                        // =========================================================
                        // Tab 8: General Page Wrapper
                        // =========================================================
                        Item {
                            id: generalPageWrapper
                            anchors.fill: parent
                            readonly property bool isCurrent: dialogRoot.currentTab === "general"
                            visible: opacity > 0.001
                            enabled: isCurrent
                            opacity: isCurrent ? 1.0 : 0.0

                            property real yShift: isCurrent ? 0 : 8
                            transform: Translate { y: generalPageWrapper.yShift }

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: generalPageWrapper.isCurrent ? Motion.durNormal : Motion.durFast
                                    easing.type: Motion.easeStandard
                                }
                            }
                            Behavior on yShift {
                                NumberAnimation {
                                    duration: Motion.durNormal
                                    easing.type: Motion.easeStandard
                                }
                            }

                            GeneralPage {
                                id: generalPage
                                anchors.fill: parent
                                themeData: dialogRoot.themeData
                            }
                        }
                    }
                }
            }
        }

        // A Wallhaven picture before it's downloaded (the Wallpaper page's Search tab)
        PreviewDialog {
            id: wallpaperPreview
            anchors.fill: parent
            page: wallpaperPage // qmllint disable incompatible-type
            onPeekRequested: (item) => dialogRoot.peek(item)
        }

        // Nested Modal: Create Web Application Dialog
        CreateWebAppDialog {
            id: createWebAppModal
            anchors.fill: parent
            themeData: dialogRoot.themeData
            onAppCreated: (name) => {
                if (webappsPage) {
                    webappsPage.refresh();
                }
            }
        }
    }

    // The small picture at once, the full one over it once it has come.
    Item {
        id: peekView
        anchors.fill: parent
        opacity: dialogRoot.peeking ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
        Rectangle { anchors.fill: parent; color: "black" }
        Image {
            anchors.fill: parent
            source: dialogRoot.peekItem?.thumb ?? ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
        Image {
            id: peekFull
            anchors.fill: parent
            source: peekView.visible ? (dialogRoot.peekItem?.picture ?? "") : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: width * (dialogRoot.screen?.devicePixelRatio ?? 1)
            opacity: status === Image.Ready ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
        }
    }

    Rectangle {
        id: peekLine
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 48
        width: peekText.implicitWidth + 28
        height: 34
        radius: height / 2
        color: Qt.rgba(0, 0, 0, 0.55)
        opacity: dialogRoot.peeking ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
        Label { id: peekText; anchors.centerIn: parent; theme: dialogRoot.themeData; color: Defaults.white; text: "Click or press Esc to come back" }
    }

    MouseArea {
        anchors.fill: parent
        visible: dialogRoot.peeking
        onClicked: dialogRoot.unpeek()
    }
}
