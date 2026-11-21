import QtQuick
import Quickshell.Io

Column {
    id: clusterRoot
    spacing: 14

    signal settingsRequested()

    property string fontFamily: ""
    property color accentColor: root.themeData.accent ?? "#90d5ff"
    property color fgColor: root.themeData.foreground ?? "#e0e0e0"
    property color mutedColor: root.themeData.foreground_muted ?? "#888888"
    property color urgentColor: root.themeData.urgent ?? "#e06c75"
    property color bgColor: root.themeData.background ?? "#141414"
    property color borderColor: root.themeData.border ?? "#2a2a2a"
    property int cornerRadius: root.themeData.container_radius ?? 14
    property int btnWidth: 24
    property int btnHeight: 24

    // Notifications Button (Bell icon placeholder from Nerd Font)
    Item {
        width: clusterRoot.btnWidth
        height: clusterRoot.btnHeight
        anchors.horizontalCenter: parent.horizontalCenter

        Text {
            anchors.centerIn: parent
            text: "󰂚"
            color: bellMouse.containsMouse ? clusterRoot.fgColor : clusterRoot.mutedColor
            font.family: clusterRoot.fontFamily
            font.pixelSize: 20

            Behavior on color {
                ColorAnimation { duration: Motion.durFast }
            }
        }

        MouseArea {
            id: bellMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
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
            color: (powerMouse.containsMouse || powerPopup.visible) ? clusterRoot.urgentColor : clusterRoot.mutedColor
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
            onClicked: powerPopup.toggle()
        }

        PowerPopover {
            id: powerPopup
            fontFamily: clusterRoot.fontFamily
            bgColor: clusterRoot.bgColor
            borderColor: clusterRoot.borderColor
            fgColor: clusterRoot.fgColor
            mutedColor: clusterRoot.mutedColor
            accentColor: clusterRoot.accentColor
            urgentColor: clusterRoot.urgentColor
            cornerRadius: clusterRoot.cornerRadius
            yOffset: 22

            anchor.item: powerBtn
            anchor.rect.x: powerBtn.width + 28
            anchor.gravity: Edges.Right | Edges.Top
            anchor.edges: Edges.Left | Edges.Bottom
        }
    }
}
