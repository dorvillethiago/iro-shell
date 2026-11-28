import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "."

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

    // Dismiss on Escape key
    Item {
        anchors.fill: parent
        focus: dialogState.isOpen
        Keys.onEscapePressed: {
            if (createWebAppModal.isOpen) {
                createWebAppModal.close();
            } else {
                dialogRoot.close();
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
            Rectangle {
                id: sidebarPane
                width: 200
                height: parent.height
                color: dialogRoot.themeData.background ?? Defaults.background
                topLeftRadius: Math.max(0, (card.radius ?? 16) - 1)
                bottomLeftRadius: Math.max(0, (card.radius ?? 16) - 1)
                topRightRadius: 0
                bottomRightRadius: 0

                Behavior on color {
                    ColorAnimation { duration: Motion.durFast }
                }
                Behavior on topLeftRadius {
                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                }
                Behavior on bottomLeftRadius {
                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                }

                Column {
                    anchors.fill: parent
                    anchors.margins: dialogRoot.internalPad + 2
                    spacing: 12

                    // Sidebar App Header
                    Row {
                        width: parent.width
                        spacing: 10
                        height: 28

                        Text {
                            text: dialogRoot.dialogIcon
                            font.family: dialogRoot.fontFamily
                            font.pixelSize: 17
                            color: dialogRoot.themeData.accent ?? Defaults.accent
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: dialogRoot.dialogTitle
                            font.family: dialogRoot.fontFamily
                            font.pixelSize: 14
                            font.bold: true
                            color: dialogRoot.themeData.foreground ?? Defaults.foreground
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    // Separator
                    Rectangle {
                        width: parent.width
                        height: 1
                        color: dialogRoot.themeData.border ?? Defaults.border
                    }

                    // Navigation Category List
                    Column {
                        width: parent.width
                        spacing: 4

                        Repeater {
                            model: dialogRoot.tabs

                            Rectangle {
                                id: tabItem
                                required property var modelData
                                width: parent.width
                                height: 38
                                radius: (dialogRoot.themeData.border_radius ?? 16) === 0 ? 0 : Math.min(10, Math.round((dialogRoot.themeData.border_radius ?? 16) * 0.5))

                                Behavior on radius {
                                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                                }

                                readonly property bool isActive: dialogRoot.currentTab === modelData.id
                                color: isActive ? (dialogRoot.themeData.surface_variant ?? Defaults.surfaceVariant) : (tabMouse.containsMouse ? (dialogRoot.themeData.surface ?? Defaults.surface) : "transparent")

                                Behavior on color {
                                    ColorAnimation { duration: Motion.durFast }
                                }

                                Row {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 10

                                    // Active Strip
                                    Rectangle {
                                        width: 3
                                        height: tabItem.isActive ? 18 : 6
                                        radius: (dialogRoot.themeData.border_radius ?? 16) === 0 ? 0 : 1.5
                                        color: dialogRoot.themeData.accent ?? Defaults.accent
                                        anchors.verticalCenter: parent.verticalCenter
                                        opacity: tabItem.isActive ? 1.0 : 0.0

                                        Behavior on opacity {
                                            NumberAnimation { duration: Motion.durFast }
                                        }
                                        Behavior on height {
                                            NumberAnimation {
                                                duration: Motion.durNormal
                                                easing.type: Motion.easeSpring
                                                easing.overshoot: Motion.overshootBounce
                                            }
                                        }
                                    }

                                    // Tab Icon
                                    Text {
                                        text: tabItem.modelData.icon ?? "\uf013"
                                        font.family: dialogRoot.fontFamily
                                        font.pixelSize: 15
                                        color: tabItem.isActive ? (dialogRoot.themeData.accent ?? Defaults.accent) : (tabMouse.containsMouse ? (dialogRoot.themeData.foreground ?? Defaults.foreground) : (dialogRoot.themeData.foreground_muted ?? Defaults.foregroundMuted))
                                        anchors.verticalCenter: parent.verticalCenter

                                        Behavior on color {
                                            ColorAnimation { duration: Motion.durFast }
                                        }
                                    }

                                    // Tab Name
                                    Text {
                                        text: tabItem.modelData.name
                                        font.family: dialogRoot.fontFamily
                                        font.pixelSize: 13
                                        font.bold: tabItem.isActive
                                        color: tabItem.isActive ? (dialogRoot.themeData.foreground ?? Defaults.foreground) : (tabMouse.containsMouse ? (dialogRoot.themeData.foreground ?? Defaults.foreground) : (dialogRoot.themeData.foreground_muted ?? Defaults.foregroundMuted))
                                        anchors.verticalCenter: parent.verticalCenter

                                        Behavior on color {
                                            ColorAnimation { duration: Motion.durFast }
                                        }
                                    }
                                }

                                MouseArea {
                                    id: tabMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        dialogRoot.currentTab = tabItem.modelData.id;
                                    }
                                }
                            }
                        }
                    }
                }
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
                Item {
                    id: contentHeader
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: dialogRoot.internalPad + 4
                    height: 38

                    // Left: Tab Title & Contextual Subtitle
                    Column {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        Text {
                            id: activeTabTitle
                            text: {
                                for (let i = 0; i < dialogRoot.tabs.length; i++) {
                                    if (dialogRoot.tabs[i].id === dialogRoot.currentTab)
                                        return dialogRoot.tabs[i].name;
                                }
                                return "";
                            }
                            font.family: dialogRoot.fontFamily
                            font.pixelSize: 15
                            font.bold: true
                            color: dialogRoot.themeData.foreground ?? Defaults.foreground

                            Behavior on color {
                                ColorAnimation { duration: Motion.durFast }
                            }

                            property string trackedTab: dialogRoot.currentTab
                            onTrackedTabChanged: {
                                titleFadeAnim.restart();
                            }

                            SequentialAnimation {
                                id: titleFadeAnim
                                NumberAnimation { target: activeTabTitle; property: "opacity"; from: 0.35; to: 1.0; duration: Motion.durNormal; easing.type: Motion.easeStandard }
                            }
                        }

                        Text {
                            id: activeTabSubtitle
                            font.family: dialogRoot.fontFamily
                            font.pixelSize: 11
                            color: text.startsWith("Error") ? (dialogRoot.themeData.urgent ?? Defaults.urgent)
                                                            : (dialogRoot.themeData.foreground_muted ?? Defaults.foregroundMuted)
                            width: Math.min(implicitWidth, 440)
                            elide: Text.ElideRight
                            text: {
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

                            Behavior on color {
                                ColorAnimation { duration: Motion.durFast }
                            }
                        }
                    }

                    // Right: Close Button ✕ (Clean Header - Actions belong in page content)
                    Rectangle {
                        id: closeBtn
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: 28
                        height: 28
                        radius: (dialogRoot.themeData.border_radius ?? 16) === 0 ? 0 : 14
                        color: closeMouse.containsMouse ? (dialogRoot.themeData.surface_variant ?? Defaults.surfaceVariant) : "transparent"

                        Behavior on radius {
                            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                        }

                        Behavior on color {
                            ColorAnimation { duration: Motion.durFast }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: "✕"
                            font.pixelSize: 12
                            font.bold: true
                            color: closeMouse.containsMouse ? (dialogRoot.themeData.foreground ?? Defaults.foreground) : (dialogRoot.themeData.foreground_muted ?? Defaults.foregroundMuted)

                            rotation: closeMouse.containsMouse ? 90 : 0
                            Behavior on rotation {
                                NumberAnimation {
                                    duration: Motion.durNormal
                                    easing.type: Motion.easeStandard
                                }
                            }
                            Behavior on color {
                                ColorAnimation { duration: Motion.durFast }
                            }
                        }

                        MouseArea {
                            id: closeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: dialogRoot.close()
                        }
                    }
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
