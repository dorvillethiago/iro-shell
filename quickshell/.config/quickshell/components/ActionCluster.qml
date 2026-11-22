import QtQuick
import Quickshell
import Quickshell.Io

Column {
    id: clusterRoot
    spacing: 14

    signal notificationsRequested(real centerY)
    signal settingsRequested()
    signal powerRequested(real bottomY)
    property bool isNotificationsOpen: false
    property bool isPowerOpen: false

    property string fontFamily: ""
    property color accentColor: (typeof root !== "undefined" && root.themeData) ? (root.themeData.accent ?? "#90d5ff") : "#90d5ff"
    property color fgColor: (typeof root !== "undefined" && root.themeData) ? (root.themeData.foreground ?? "#e0e0e0") : "#e0e0e0"
    property color mutedColor: (typeof root !== "undefined" && root.themeData) ? (root.themeData.foreground_muted ?? "#888888") : "#888888"
    property color urgentColor: (typeof root !== "undefined" && root.themeData) ? (root.themeData.urgent ?? "#e06c75") : "#e06c75"
    property color bgColor: (typeof root !== "undefined" && root.themeData) ? (root.themeData.background ?? "#141414") : "#141414"
    property color borderColor: (typeof root !== "undefined" && root.themeData) ? (root.themeData.border ?? "#2a2a2a") : "#2a2a2a"
    property int cornerRadius: (typeof root !== "undefined" && root.themeData) ? (root.themeData.container_radius ?? 14) : 14
    property int btnWidth: 24
    property int btnHeight: 24

    // Notifications Button (Bell icon connected to Notification Daemon)
    Item {
        id: notifBtn
        width: clusterRoot.btnWidth
        height: clusterRoot.btnHeight
        anchors.horizontalCenter: parent.horizontalCenter

        Text {
            anchors.centerIn: parent
            text: Notifications.dnd ? "󰂛" : "󰂚"
            color: clusterRoot.isNotificationsOpen ? clusterRoot.accentColor :
                   (bellMouse.containsMouse ? clusterRoot.fgColor :
                   (Notifications.count > 0 ? clusterRoot.fgColor : clusterRoot.mutedColor))
            font.family: clusterRoot.fontFamily
            font.pixelSize: 20

            Behavior on color {
                ColorAnimation { duration: Motion.durFast }
            }
        }

        // Unread Notifications Badge / Dot Indicator
        Rectangle {
            visible: Notifications.count > 0
            x: parent.width - (Notifications.count > 9 ? 8 : 6)
            y: -1
            width: Notifications.count > 9 ? 15 : 7
            height: Notifications.count > 9 ? 12 : 7
            radius: Notifications.count > 9 ? 6 : 3.5
            color: Notifications.dnd ? clusterRoot.mutedColor : clusterRoot.accentColor

            scale: visible ? 1.0 : 0.0
            Behavior on scale {
                NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeSpring; easing.overshoot: Motion.overshootBounce }
            }

            Text {
                visible: Notifications.count > 9
                anchors.centerIn: parent
                text: Notifications.count > 99 ? "99+" : Notifications.count.toString()
                font.family: clusterRoot.fontFamily
                font.pixelSize: 8
                font.bold: true
                color: "#111111"
            }
        }

        MouseArea {
            id: bellMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                let pt = notifBtn.mapToItem(null, 0, 0);
                clusterRoot.notificationsRequested(pt.y + notifBtn.height / 2);
            }
        }
    }

    // Settings Button (Symmetric Radial Gear from Nerd Font)
    Item {
        id: settingsBtn
        width: clusterRoot.btnWidth
        height: clusterRoot.btnHeight
        anchors.horizontalCenter: parent.horizontalCenter

        Text {
            anchors.centerIn: parent
            text: "󰒓"
            color: settingsMouse.containsMouse ? clusterRoot.accentColor : clusterRoot.mutedColor
            font.family: clusterRoot.fontFamily
            font.pixelSize: 20

            rotation: settingsMouse.containsMouse ? 60 : 0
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
            id: settingsMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: clusterRoot.settingsRequested()
        }
    }

    // Power Button (Symmetric Radial Power Ring from Nerd Font)
    Item {
        id: powerBtn
        width: clusterRoot.btnWidth
        height: clusterRoot.btnHeight
        anchors.horizontalCenter: parent.horizontalCenter

        Text {
            anchors.centerIn: parent
            text: "⏻"
            color: (powerMouse.containsMouse || clusterRoot.isPowerOpen) ? clusterRoot.urgentColor : clusterRoot.mutedColor
            font.family: clusterRoot.fontFamily
            font.pixelSize: 20

            Behavior on color {
                ColorAnimation { duration: Motion.durFast }
            }
        }

        MouseArea {
            id: powerMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                let pt = powerBtn.mapToItem(null, 0, 0);
                clusterRoot.powerRequested(pt.y + powerBtn.height);
            }
        }
    }
}
