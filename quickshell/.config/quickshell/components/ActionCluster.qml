import QtQuick
import Quickshell.Io

Column {
    id: clusterRoot
    spacing: 14

    signal appearanceRequested()

    property string fontFamily: ""
    property color accentColor: root.themeData.accent ?? "#90d5ff"
    property color fgColor: root.themeData.foreground ?? "#e0e0e0"
    property color mutedColor: root.themeData.foreground_muted ?? "#888888"
    property color urgentColor: root.themeData.urgent ?? "#e06c75"
    property int btnWidth: 24
    property int btnHeight: 24

    Process {
        id: poweroffProc
        command: ["systemctl", "poweroff"]
    }

    // Theme Button (Symmetric Contrast Circle from Nerd Font)
    Item {
        width: clusterRoot.btnWidth
        height: clusterRoot.btnHeight
        anchors.horizontalCenter: parent.horizontalCenter

        Text {
            anchors.centerIn: parent
            text: "\uf042"
            color: themeMouse.containsMouse ? clusterRoot.accentColor : clusterRoot.mutedColor
            font.family: clusterRoot.fontFamily
            font.pixelSize: 20

            rotation: themeMouse.containsMouse ? 180 : 0
            Behavior on rotation {
                NumberAnimation {
                    duration: Motion.durSlow
                    easing.type: Motion.easeSpring
                    easing.overshoot: Motion.overshootBounce
                }
            }

            Behavior on color {
                ColorAnimation { duration: Motion.durFast }
            }
        }

        MouseArea {
            id: themeMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: clusterRoot.appearanceRequested()
        }
    }

    // Settings Button (Symmetric Radial Gear from Nerd Font)
    Item {
        width: clusterRoot.btnWidth
        height: clusterRoot.btnHeight
        anchors.horizontalCenter: parent.horizontalCenter

        Text {
            anchors.centerIn: parent
            text: "󰒓"
            color: settingsMouse.containsMouse ? clusterRoot.fgColor : clusterRoot.mutedColor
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
        }
    }

    // Power Button (Symmetric Radial Power Ring from Nerd Font)
    Item {
        width: clusterRoot.btnWidth
        height: clusterRoot.btnHeight
        anchors.horizontalCenter: parent.horizontalCenter

        Text {
            anchors.centerIn: parent
            text: "⏻"
            color: powerMouse.containsMouse ? clusterRoot.urgentColor : clusterRoot.mutedColor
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
                poweroffProc.running = false;
                poweroffProc.running = true;
            }
        }
    }
}
