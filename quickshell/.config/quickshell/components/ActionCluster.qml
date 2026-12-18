import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import "."

Item {
    id: clusterRoot

    signal audioRequested()
    signal notificationsRequested()
    signal brightnessRequested()
    signal powerRequested()
    signal bluetoothRequested()
    signal networkRequested()
    property bool isAudioOpen: false
    property bool isNotificationsOpen: false
    property bool isBrightnessOpen: false
    property string output: ""   // the screen this bar is on
    property bool isPowerOpen: false
    property bool isBluetoothOpen: false
    property bool isNetworkOpen: false

    // The button that opens a popover, for a layout that opens it beside its button; null if none
    function buttonFor(name: string): Item {
        return ({ bluetooth: btBtn, network: netBtn, audio: audioBtn, notifications: notifBtn, brightness: brightnessBtn })[name] ?? null;
    }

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
            command = ["wpctl", "set-volume", "-l", UserSettings.volumeLimit.toFixed(1), "@DEFAULT_AUDIO_SINK@", isUp ? "5%+" : "5%-"];
            running = true;
        }
    }

    // Each action changes the sink once: wpctl is only the fallback.
    function toggleMute(): void {
        if (sink && sink.audio) {
            sink.audio.muted = !sink.audio.muted;
        } else {
            muteToggleProc.running = true;
        }
    }

    function adjustVolume(delta): void {
        if (sink && sink.audio) {
            sink.audio.volume = UserSettings.stepVolume(sink.audio.volume, delta);
        } else {
            volStepProc.step(delta > 0);
        }
    }

    property color accentColor: Defaults.accent
    property color supportColor: accentColor   // the notification count
    property color fgColor: Defaults.foreground
    property color mutedColor: Defaults.foregroundMuted
    property color urgentColor: Defaults.urgent
    property color surfaceColor: Defaults.surfaceVariant
    property color borderColor: Defaults.border
    property int cornerRadius: 16
    property int capsuleWidth: 42
    property int btnWidth: 24
    property int btnHeight: 24

    implicitWidth: capsuleWidth
    implicitHeight: clusterCol.implicitHeight
    width: implicitWidth
    height: implicitHeight

    Column {
        id: clusterCol
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 12

        // 1. Connectivity Capsule (Bluetooth & Internet / Network)
        Rectangle {
            id: connectivityCapsule
            width: clusterRoot.capsuleWidth
            height: connectivityCol.implicitHeight + 24
            radius: clusterRoot.cornerRadius === 0 ? 0 : Math.min(width / 2, clusterRoot.cornerRadius)
            color: clusterRoot.surfaceColor
            border.width: 1
            border.color: clusterRoot.borderColor

            Behavior on color {
                ColorAnimation { duration: Motion.durFast }
            }
            Behavior on border.color {
                ColorAnimation { duration: Motion.durFast }
            }
            Behavior on radius {
                NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
            }

            Column {
                id: connectivityCol
                anchors.centerIn: parent

                // Bluetooth Button, with the gap below it; not on a computer without an adapter
                Item {
                    id: btBtn
                    property real shown: BluetoothState.present ? 1 : 0
                    width: clusterRoot.btnWidth
                    height: (clusterRoot.btnHeight + 10) * shown
                    opacity: shown
                    visible: shown > 0
                    enabled: BluetoothState.present
                    anchors.horizontalCenter: parent.horizontalCenter
                    Behavior on shown {
                        enabled: BluetoothState.settled
                        NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized }
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        height: clusterRoot.btnHeight
                        verticalAlignment: Text.AlignVCenter
                        text: BluetoothState.glyph
                        color: clusterRoot.isBluetoothOpen ? clusterRoot.accentColor :
                               (btMouse.containsMouse ? clusterRoot.fgColor : clusterRoot.mutedColor)
                        font.family: Type.glyphs
                        font.pixelSize: 20

                        Behavior on color {
                            ColorAnimation { duration: Motion.durFast }
                        }
                    }

                    MouseArea {
                        id: btMouse
                        width: parent.width
                        height: Math.min(parent.height, clusterRoot.btnHeight)
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: clusterRoot.bluetoothRequested()
                    }
                }

                // Internet / Network Button
                Item {
                    id: netBtn
                    width: clusterRoot.btnWidth
                    height: clusterRoot.btnHeight
                    anchors.horizontalCenter: parent.horizontalCenter

                    Text {
                        anchors.centerIn: parent
                        text: NetworkState.glyph
                        color: clusterRoot.isNetworkOpen ? clusterRoot.accentColor :
                               (netMouse.containsMouse ? clusterRoot.fgColor : clusterRoot.mutedColor)
                        font.family: Type.glyphs
                        font.pixelSize: 20

                        Behavior on color {
                            ColorAnimation { duration: Motion.durFast }
                        }
                    }

                    MouseArea {
                        id: netMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: clusterRoot.networkRequested()
                    }
                }
            }
        }

        // 2. Quick Actions Capsule (Volume, Notifications, Brightness grouped with surface background)
        Rectangle {
            id: actionsCapsule
            width: clusterRoot.capsuleWidth
            height: actionsCol.implicitHeight + 24
            radius: clusterRoot.cornerRadius === 0 ? 0 : Math.min(width / 2, clusterRoot.cornerRadius)
            color: clusterRoot.surfaceColor
            border.width: 1
            border.color: clusterRoot.borderColor

            Behavior on color {
                ColorAnimation { duration: Motion.durFast }
            }
            Behavior on border.color {
                ColorAnimation { duration: Motion.durFast }
            }
            Behavior on radius {
                NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
            }

            Column {
                id: actionsCol
                anchors.centerIn: parent
                spacing: 10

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
                        font.family: Type.glyphs
                        font.pixelSize: 20

                        Behavior on color {
                            ColorAnimation { duration: Motion.durFast }
                        }
                    }

                    // The microphone is being played on the output
                    Rectangle {
                        visible: MicMonitor.on
                        x: parent.width - 6
                        y: -1
                        width: 7
                        height: 7
                        radius: 3.5
                        color: clusterRoot.urgentColor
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
                               (bellMouse.containsMouse ? clusterRoot.fgColor : clusterRoot.mutedColor)
                        font.family: Type.glyphs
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
                        color: Notifications.dnd ? clusterRoot.mutedColor : clusterRoot.supportColor

                        scale: visible ? 1.0 : 0.0
                        Behavior on scale {
                            NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeSpring; easing.overshoot: Motion.overshootBounce }
                        }

                        Text {
                            visible: Notifications.count > 9
                            anchors.centerIn: parent
                            text: Notifications.count > 99 ? "99+" : Notifications.count.toString()
                            font.family: Type.mono
                            font.pixelSize: 8
                            font.bold: true
                            color: Defaults.accentText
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

                // Brightness Button; scrolling changes the screen this bar is on
                Item {
                    id: brightnessBtn
                    width: clusterRoot.btnWidth
                    height: clusterRoot.btnHeight
                    anchors.horizontalCenter: parent.horizontalCenter

                    Text {
                        anchors.centerIn: parent
                        text: BrightnessState.glyph(clusterRoot.output)
                        color: clusterRoot.isBrightnessOpen ? clusterRoot.accentColor :
                               (brightnessMouse.containsMouse ? clusterRoot.fgColor : clusterRoot.mutedColor)
                        font.family: Type.glyphs
                        font.pixelSize: 20

                        Behavior on color {
                            ColorAnimation { duration: Motion.durFast }
                        }
                    }

                    MouseArea {
                        id: brightnessMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: clusterRoot.brightnessRequested()
                        onWheel: wheel => {
                            if (wheel.angleDelta.y !== 0)
                                BrightnessState.step(clusterRoot.output, wheel.angleDelta.y > 0 ? 5 : -5);
                        }
                    }
                }
            }
        }

        // 2. Standalone Power Button (at bottom, outside capsule)
        Item {
            id: powerBtn
            width: clusterRoot.btnWidth
            height: clusterRoot.btnHeight
            anchors.horizontalCenter: parent.horizontalCenter

            Text {
                anchors.centerIn: parent
                text: "⏻"
                color: (powerMouse.containsMouse || clusterRoot.isPowerOpen) ? clusterRoot.urgentColor : clusterRoot.mutedColor
                font.family: Type.glyphs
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
}
