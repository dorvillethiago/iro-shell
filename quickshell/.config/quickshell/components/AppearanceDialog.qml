import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Appearance & Settings Dialog with Two-Pane Sidebar Navigation
PanelWindow {
    id: dialogRoot

    property var themeData: ({})
    property string fontFamily: ""
    property var targetScreen: null

    property string dialogTitle: "Settings"
    property string dialogIcon: "󰏘"
    property var tabs: [
        { id: "general", name: "General", icon: "󰒓" }
    ]
    property string currentTab: "general"

    screen: targetScreen ?? (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "shell-appearance-dialog"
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

    // Modal Entrance & Exit Animations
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
            property: "scale"
            from: 0.92
            to: 1.0
            duration: Motion.durNormal
            easing.type: Motion.easeStandard
        }

        NumberAnimation {
            target: card
            property: "yOffset"
            from: 16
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
            property: "scale"
            to: 0.95
            duration: Motion.durExit
            easing.type: Motion.easeExit
        }

        NumberAnimation {
            target: card
            property: "yOffset"
            to: 12
            duration: Motion.durExit
            easing.type: Motion.easeExit
        }

        onFinished: {
            dialogState.isOpen = false;
        }
    }

    function toggle(scr): void {
        if (dialogState.isOpen && !closeAnim.running) {
            close();
        } else {
            open(scr);
        }
    }

    function open(scr): void {
        if (scr) targetScreen = scr;
        closeAnim.stop();
        dialogState.isOpen = true;
        openAnim.restart();
    }

    function close(): void {
        if (!dialogState.isOpen && !openAnim.running) return;
        openAnim.stop();
        closeAnim.restart();
    }

    Process {
        id: applyProc
    }

    function runApply(args): void {
        applyProc.command = ["python3", Quickshell.env("HOME") + "/dotfiles/theme/apply.py"].concat(args);
        applyProc.running = false;
        applyProc.running = true;
    }

    // Dismiss on Escape key
    Item {
        anchors.fill: parent
        focus: dialogState.isOpen
        Keys.onEscapePressed: dialogRoot.close()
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
        width: 660
        height: 450
        radius: dialogRoot.themeData.container_radius ?? 16
        color: dialogRoot.themeData.surface ?? "#181818"
        border.color: dialogRoot.themeData.border ?? "#2a2a2a"
        border.width: 1
        clip: true
        opacity: 0.0
        scale: 0.92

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
                width: 180
                height: parent.height
                color: dialogRoot.themeData.background ?? "#111111"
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
                    anchors.margins: 14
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
                            color: dialogRoot.themeData.accent ?? "#90d5ff"
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: dialogRoot.dialogTitle
                            font.family: dialogRoot.fontFamily
                            font.pixelSize: 14
                            font.bold: true
                            color: dialogRoot.themeData.foreground ?? "#e0e0e0"
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    // Separator
                    Rectangle {
                        width: parent.width
                        height: 1
                        color: dialogRoot.themeData.border ?? "#2a2a2a"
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
                                radius: 8

                                readonly property bool isActive: dialogRoot.currentTab === modelData.id
                                color: isActive ? (dialogRoot.themeData.surface_variant ?? "#222222") : (tabMouse.containsMouse ? (dialogRoot.themeData.surface ?? "#181818") : "transparent")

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
                                        height: 16
                                        radius: 1.5
                                        color: dialogRoot.themeData.accent ?? "#90d5ff"
                                        anchors.verticalCenter: parent.verticalCenter
                                        opacity: tabItem.isActive ? 1.0 : 0.0

                                        Behavior on opacity {
                                            NumberAnimation { duration: Motion.durFast }
                                        }
                                    }

                                    // Tab Icon
                                    Text {
                                        text: tabItem.modelData.icon ?? "\uf013"
                                        font.family: dialogRoot.fontFamily
                                        font.pixelSize: 15
                                        color: tabItem.isActive ? (dialogRoot.themeData.accent ?? "#90d5ff") : (tabMouse.containsMouse ? (dialogRoot.themeData.foreground ?? "#ffffff") : (dialogRoot.themeData.foreground_muted ?? "#888888"))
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
                                        color: tabItem.isActive ? (dialogRoot.themeData.foreground ?? "#ffffff") : (tabMouse.containsMouse ? (dialogRoot.themeData.foreground ?? "#ffffff") : (dialogRoot.themeData.foreground_muted ?? "#888888"))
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
                color: dialogRoot.themeData.border ?? "#2a2a2a"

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

                // Top Header Row
                Row {
                    id: contentHeader
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 16
                    height: 28

                    // Active Tab Name as Header
                    Text {
                        text: {
                            for (let i = 0; i < dialogRoot.tabs.length; i++) {
                                if (dialogRoot.tabs[i].id === dialogRoot.currentTab)
                                    return dialogRoot.tabs[i].name;
                            }
                            return "";
                        }
                        font.family: dialogRoot.fontFamily
                        font.pixelSize: 16
                        font.bold: true
                        color: dialogRoot.themeData.foreground ?? "#ffffff"
                        anchors.verticalCenter: parent.verticalCenter

                        Behavior on color {
                            ColorAnimation { duration: Motion.durFast }
                        }
                    }

                    Item {
                        width: 1
                        height: 1
                    }

                    // Close Button ✕
                    Rectangle {
                        id: closeBtn
                        width: 28
                        height: 28
                        radius: 14
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        color: closeMouse.containsMouse ? (dialogRoot.themeData.surface_variant ?? "#222222") : "transparent"

                        Behavior on color {
                            ColorAnimation { duration: Motion.durFast }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: "✕"
                            font.pixelSize: 12
                            font.bold: true
                            color: closeMouse.containsMouse ? (dialogRoot.themeData.foreground ?? "#ffffff") : (dialogRoot.themeData.foreground_muted ?? "#888888")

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
                    anchors.topMargin: 12
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    height: 1
                    color: dialogRoot.themeData.border ?? "#2a2a2a"

                    Behavior on color {
                        ColorAnimation { duration: Motion.durFast }
                    }
                }

                // Child Page Container
                Item {
                    id: pageContainer
                    anchors.top: headerDivider.bottom
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 20

                    // =========================================================
                    // Tab 1: General (Theme Base, Dynamic Accent, Corner Radius)
                    // =========================================================
                    Column {
                        id: generalPage
                        anchors.fill: parent
                        anchors.leftMargin: 2
                        anchors.rightMargin: 2
                        spacing: 22
                        visible: dialogRoot.currentTab === "general"

                        // Section 1: Dark Base Variant Cards
                        Column {
                            width: parent.width
                            spacing: 10

                            Text {
                                text: "THEME BASE"
                                font.pixelSize: 10
                                font.bold: true
                                color: dialogRoot.themeData.foreground_muted ?? "#888888"

                                Behavior on color {
                                    ColorAnimation { duration: Motion.durFast }
                                }
                            }

                            Row {
                                width: parent.width
                                spacing: 12

                                readonly property var bases: [
                                    { key: "oled", name: "OLED Black", bg: "#000000" },
                                    { key: "minimal", name: "Minimal", bg: "#111111" },
                                    { key: "grayish", name: "Grayish", bg: "#1a1b1e" }
                                ]

                                Repeater {
                                    model: parent.bases

                                    Rectangle {
                                        id: baseCard
                                        required property var modelData
                                        width: Math.floor((generalPage.width - 24) / 3)
                                        height: 48
                                        radius: Math.max(6, (dialogRoot.themeData.window_radius ?? 16) - 8)
                                        color: modelData.bg

                                        readonly property bool isActive: (dialogRoot.themeData.base ?? "minimal") === modelData.key
                                        border.color: isActive ? (dialogRoot.themeData.accent ?? "#90d5ff") : (baseMouse.containsMouse ? (dialogRoot.themeData.foreground_muted ?? "#555555") : (dialogRoot.themeData.border ?? "#2a2a2a"))
                                        border.width: isActive ? 2 : 1

                                        Behavior on border.color {
                                            ColorAnimation { duration: Motion.durFast }
                                        }

                                        Row {
                                            anchors.centerIn: parent
                                            spacing: 8

                                            Rectangle {
                                                width: baseCard.isActive ? 12 : 6
                                                height: 6
                                                radius: 3
                                                color: baseCard.isActive ? (dialogRoot.themeData.accent ?? "#90d5ff") : (dialogRoot.themeData.foreground_muted ?? "#666666")
                                                anchors.verticalCenter: parent.verticalCenter

                                                Behavior on width {
                                                    NumberAnimation {
                                                        duration: Motion.durNormal
                                                        easing.type: Motion.easeSpring
                                                        easing.overshoot: Motion.overshootBounce
                                                    }
                                                }
                                                Behavior on color {
                                                    ColorAnimation { duration: Motion.durFast }
                                                }
                                            }

                                            Text {
                                                text: baseCard.modelData.name
                                                font.pixelSize: 12
                                                font.bold: baseCard.isActive
                                                color: baseCard.isActive ? (dialogRoot.themeData.foreground ?? "#ffffff") : (dialogRoot.themeData.foreground_muted ?? "#aaaaaa")
                                                anchors.verticalCenter: parent.verticalCenter

                                                Behavior on color {
                                                    ColorAnimation { duration: Motion.durFast }
                                                }
                                            }
                                        }

                                        MouseArea {
                                            id: baseMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: dialogRoot.runApply(["--base", baseCard.modelData.key])
                                        }
                                    }
                                }
                            }
                        }

                        // Section 2: Accent Color Swatches
                        Column {
                            width: parent.width
                            spacing: 10

                            Text {
                                text: "DYNAMIC ACCENT"
                                font.pixelSize: 10
                                font.bold: true
                                color: dialogRoot.themeData.foreground_muted ?? "#888888"

                                Behavior on color {
                                    ColorAnimation { duration: Motion.durFast }
                                }
                            }

                            Row {
                                width: parent.width
                                spacing: Math.floor((generalPage.width - (8 * 32)) / 7)

                                readonly property var accents: [
                                    "#e0e0e0",
                                    "#90d5ff",
                                    "#4ade80",
                                    "#f472b6",
                                    "#fbbf24",
                                    "#e06c75",
                                    "#c678dd",
                                    "#ffffff"
                                ]

                                Repeater {
                                    model: parent.accents

                                    Item {
                                        id: swatchItem
                                        required property string modelData
                                        width: 32
                                        height: 32

                                        readonly property bool isActive: (dialogRoot.themeData.accent ?? "").toLowerCase() === modelData.toLowerCase()

                                        Rectangle {
                                            anchors.fill: parent
                                            radius: 16
                                            color: "transparent"
                                            border.color: swatchItem.modelData
                                            border.width: 2

                                            opacity: swatchItem.isActive ? 1.0 : (swatchMouse.containsMouse ? 0.6 : 0.0)
                                            scale: swatchItem.isActive ? 1.0 : (swatchMouse.containsMouse ? 0.96 : 0.6)

                                            Behavior on opacity {
                                                NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeSnappy }
                                            }
                                            Behavior on scale {
                                                NumberAnimation {
                                                    duration: Motion.durFast
                                                    easing.type: Motion.easeSpring
                                                    easing.overshoot: Motion.overshootBounce
                                                }
                                            }
                                        }

                                        Rectangle {
                                            width: 24
                                            height: 24
                                            radius: 12
                                            anchors.centerIn: parent
                                            color: swatchItem.modelData

                                            scale: swatchMouse.pressed ? Motion.scalePress : (swatchMouse.containsMouse ? 1.15 : (swatchItem.isActive ? 1.05 : 1.0))
                                            Behavior on scale {
                                                NumberAnimation {
                                                    duration: Motion.durFast
                                                    easing.type: Motion.easeSpring
                                                    easing.overshoot: Motion.overshootBounce
                                                }
                                            }
                                        }

                                        MouseArea {
                                            id: swatchMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: dialogRoot.runApply(["--accent", swatchItem.modelData])
                                        }
                                    }
                                }
                            }
                        }

                        // Section 3: Corner Radius Presets
                        Column {
                            width: parent.width
                            spacing: 10

                            Row {
                                width: parent.width

                                Text {
                                    text: "CORNER RADIUS"
                                    font.pixelSize: 10
                                    font.bold: true
                                    color: dialogRoot.themeData.foreground_muted ?? "#888888"

                                    Behavior on color {
                                        ColorAnimation { duration: Motion.durFast }
                                    }
                                }

                                Item {
                                    width: 1
                                    height: 1
                                }

                                Text {
                                    anchors.right: parent.right
                                    text: (dialogRoot.themeData.border_radius ?? 16) + "px"
                                    font.pixelSize: 11
                                    font.bold: true
                                    color: dialogRoot.themeData.accent ?? "#90d5ff"

                                    Behavior on color {
                                        ColorAnimation { duration: Motion.durFast }
                                    }
                                }
                            }

                            Row {
                                width: parent.width
                                spacing: 8

                                readonly property var radii: [0, 8, 12, 16, 20, 24]

                                Repeater {
                                    model: parent.radii

                                    Rectangle {
                                        id: radiusPill
                                        required property int modelData
                                        width: Math.floor((generalPage.width - (5 * 8)) / 6)
                                        height: 36
                                        radius: Math.min(modelData, 8)
                                        color: isActive ? (dialogRoot.themeData.surface_variant ?? "#222222") : (radiusMouse.containsMouse ? (dialogRoot.themeData.background ?? "#141414") : "transparent")

                                        readonly property bool isActive: (dialogRoot.themeData.border_radius ?? 16) === modelData
                                        border.color: isActive ? (dialogRoot.themeData.accent ?? "#90d5ff") : (radiusMouse.containsMouse ? (dialogRoot.themeData.foreground_muted ?? "#555555") : (dialogRoot.themeData.border ?? "#2a2a2a"))
                                        border.width: isActive ? 2 : 1

                                        Behavior on color {
                                            ColorAnimation { duration: Motion.durFast }
                                        }
                                        Behavior on border.color {
                                            ColorAnimation { duration: Motion.durFast }
                                        }

                                        Text {
                                            anchors.centerIn: parent
                                            text: radiusPill.modelData + "px"
                                            font.pixelSize: 11
                                            font.bold: radiusPill.isActive
                                            color: radiusPill.isActive ? (dialogRoot.themeData.foreground ?? "#ffffff") : (dialogRoot.themeData.foreground_muted ?? "#888888")

                                            Behavior on color {
                                                ColorAnimation { duration: Motion.durFast }
                                            }
                                        }

                                        MouseArea {
                                            id: radiusMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: dialogRoot.runApply(["--radius", String(radiusPill.modelData)])
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
