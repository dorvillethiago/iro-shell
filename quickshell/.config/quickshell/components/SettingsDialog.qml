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
    property string fontFamily: ""
    property var targetScreen: null

    property string dialogTitle: "Settings"
    property string dialogIcon: "󰒓"
    property var tabs: [
        { id: "appearance", name: "Appearance", icon: "󰏘" },
        { id: "wallpaper", name: "Wallpaper", icon: "󰸉" },
        { id: "webapps", name: "Web Apps", icon: "󰖟" },
        { id: "display", name: "Display", icon: "󰍹" }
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

    // Line under the tab title: a description, or the current page's status or error.
    readonly property string tabSubtitle: {
        if (dialogRoot.currentTab === "appearance") {
            if (dialogRoot.applyError !== "") return dialogRoot.applyError;
            return "Theme variant, dynamic accent, geometry & motion";
        } else if (dialogRoot.currentTab === "wallpaper") {
            if (wallpaperPage && wallpaperPage.errorMessage !== "") return wallpaperPage.errorMessage;
            let count = wallpaperPage ? wallpaperPage.wallpapersList.length : 0;
            return count > 0 ? (count + " wallpapers available • Live swww wallpaper engine") : "Desktop wallpapers & dynamic palette extraction";
        } else if (dialogRoot.currentTab === "webapps") {
            if (webappsPage && webappsPage.statusMessage !== "") return webappsPage.statusMessage;
            let total = webappsPage ? webappsPage.webappsList.length : 0;
            let running = 0;
            if (webappsPage && webappsPage.webappsList) {
                for (let i = 0; i < total; i++) {
                    if (webappsPage.webappsList[i].running) running++;
                }
            }
            return total + " installed web apps" + (running > 0 ? (" • " + running + " running") : "") + " • Isolated profiles";
        } else if (dialogRoot.currentTab === "display") {
            if (displayPage && displayPage.statusMessage !== "") return displayPage.statusMessage;
            let dCount = displayPage && displayPage.displays ? displayPage.displays.length : 0;
            return dCount > 0 ? (dCount + (dCount === 1 ? " connected display" : " connected displays") + " • Niri Wayland compositor") : "Configure monitor scale factors and desktop layout";
        }
        return "";
    }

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
    Rectangle {
        id: backdrop
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.55)
        opacity: 0.0

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.ArrowCursor
            onClicked: dialogRoot.close()
        }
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
                    anchors.margins: dialogRoot.internalPad + 8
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
                            fontFamily: dialogRoot.fontFamily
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
                            themeData: dialogRoot.themeData
                            fontFamily: dialogRoot.fontFamily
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
                            themeData: dialogRoot.themeData
                            fontFamily: dialogRoot.fontFamily
                            onRequestCreate: createWebAppModal.open()
                        }
                    }

                    // =========================================================
                    // Tab 4: Display Page Wrapper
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
                            fontFamily: dialogRoot.fontFamily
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
        fontFamily: dialogRoot.fontFamily
        onAppCreated: (name) => {
            if (webappsPage) {
                webappsPage.refresh();
            }
        }
    }
}
