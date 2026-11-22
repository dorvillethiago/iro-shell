import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import "."

Column {
    id: clusterRoot
    spacing: 14

    signal audioRequested()
    signal notificationsRequested()
    signal settingsRequested()
    signal powerRequested()
    property bool isAudioOpen: false
    property bool isNotificationsOpen: false
    property bool isPowerOpen: false

    readonly property PwNode sink: Pipewire.defaultAudioSink

    PwObjectTracker {
        objects: [clusterRoot.sink]
    }

    readonly property real currentVol: clusterRoot.sink?.audio?.volume ?? 0.0
    readonly property bool isMuted: clusterRoot.sink?.audio?.muted ?? false

    Process {
        id: muteToggleProc
        command: ["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"]
    }

    Process {
        id: volStepProc
        function step(isUp) {
            command = ["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", isUp ? "5%+" : "5%-"];
            running = true;
        }
    }

    function toggleMute(): void {
        if (sink && sink.audio) {
            sink.audio.muted = !sink.audio.muted;
        }
        muteToggleProc.running = true;
    }

    function adjustVolume(delta): void {
        if (sink && sink.audio) {
            sink.audio.volume = Math.max(0.0, Math.min(1.0, sink.audio.volume + delta));
        }
        volStepProc.step(delta > 0);
    }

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

    // Audio Button (Speaker icon with dynamic volume/mute levels and scroll wheel support)
    Item {
        id: audioBtn
        width: clusterRoot.btnWidth
        height: clusterRoot.btnHeight
        anchors.horizontalCenter: parent.horizontalCenter

        Text {
            anchors.centerIn: parent
            text: clusterRoot.isMuted ? "󰝟" :
                  (clusterRoot.currentVol < 0.01 ? "󰝟" :
                  (clusterRoot.currentVol < 0.33 ? "󰕿" :
                  (clusterRoot.currentVol < 0.66 ? "󰖀" : "󰕾")))
            color: clusterRoot.isAudioOpen ? clusterRoot.accentColor :
                   (audioMouse.containsMouse ? clusterRoot.fgColor :
                   (clusterRoot.isMuted ? clusterRoot.urgentColor : clusterRoot.mutedColor))
            font.family: clusterRoot.fontFamily
            font.pixelSize: 20

            Behavior on color {
                ColorAnimation { duration: Motion.durFast }
            }
        }

        MouseArea {
            id: audioMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => {
                if (mouse.button === Qt.MiddleButton) {
                    clusterRoot.toggleMute();
                } else {
                    clusterRoot.audioRequested();
                }
            }
            onWheel: wheel => {
                if (wheel.angleDelta.y > 0) {
                    clusterRoot.adjustVolume(0.05);
                } else if (wheel.angleDelta.y < 0) {
                    clusterRoot.adjustVolume(-0.05);
                }
            }
        }
    }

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
                clusterRoot.notificationsRequested();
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
                clusterRoot.powerRequested();
            }
        }
    }
}
