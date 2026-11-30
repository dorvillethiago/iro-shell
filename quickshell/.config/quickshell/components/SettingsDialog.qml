import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "."
import "settings"

// Appearance & Settings Dialog with Two-Pane Sidebar Navigation
PanelWindow {
    id: dialogRoot

    property var themeData: ({})
    property var targetScreen: null

    property var tabs: [
        { id: "appearance", words: "theme accent corners animation dark light", about: "Colors, corners and motion", name: "Appearance", icon: "󰏘" },
        { id: "wallpaper", words: "background picture", about: "Pick the desktop background", name: "Wallpaper", icon: "󰸉" },
        { id: "webapps", words: "website pwa", about: "Websites that run as apps", name: "Web Apps", icon: "󰖟" },
        { id: "apps", words: "browser email terminal files", about: "Which app opens what", name: "Default Apps", icon: "󰀻" },
        { id: "display", words: "screen resolution", about: "Monitor resolution, scale and arrangement", name: "Display", icon: "󰍹" },
        { id: "input", words: "pointer trackpad layout", about: "Mouse, keyboard and touchpad", name: "Input", icon: "󰍽" },
        { id: "windows", words: "gaps", about: "Spacing, size and focus", name: "Windows", icon: "󰖲" },
        { id: "general", words: "lock idle night light screenshot", about: "Locking, night light, clock and more", name: "General", icon: "󰒓" }
    ]
    property string currentTab: "appearance"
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
        if (tab) {
            currentTab = tab;
        } else if (!currentTab) {
            currentTab = "appearance";
        }
        closeAnim.stop();
        dialogState.isOpen = true;
        appearancePage.resetDraft();
        inputPage.refresh();
        windowsPage.refresh();
        generalPage.refresh();
        if (currentTab === "apps") defaultAppsPage.refresh();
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
        openAnim.stop();
        if (Motion.speedFactor === 0) {
            backdrop.opacity = 0.0;
            card.opacity = 0.0;
            dialogState.isOpen = false;
        } else {
            closeAnim.restart();
        }
    }

    signal themeReloadRequested()

    property string applyError: ""

    Process {
        id: applyProc
        stderr: StdioCollector {
            id: applyErr
        }
        onExited: (code) => {
            dialogRoot.applyError = code === 0 ? ""
                : "Error: " + (applyErr.text.trim().split("\n").pop() || "theme update failed (exit " + code + ")");
            dialogRoot.themeReloadRequested();
        }
    }

    function runApply(args): void {
        applyError = "";
        applyProc.command = ["python3", Quickshell.env("HOME") + "/dotfiles/theme/apply.py"].concat(args);
        applyProc.running = false;
        applyProc.running = true;
    }

    // Line under the tab title: the current page's status or error, else what the page is for.
    readonly property string tabStatus: ({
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
                if (createWebAppModal.isOpen) {
                    createWebAppModal.close();
                } else {
                    dialogRoot.close();
                }
            }
        }
    }

    // Dimmed Backdrop
    Scrim {
        id: backdrop
        dim: 0.4
        opacity: 0.0
        onClicked: dialogRoot.close()
    }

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
