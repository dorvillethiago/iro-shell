pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "."

Item {
    id: vizRoot

    width: 24
    height: 22

    property color barColor: root.themeData.accent ?? Defaults.accent
    property var levels: AudioSpectrum.levels
    property bool audioActive: AudioSpectrum.active

    // Completely hidden when nothing is playing
    opacity: audioActive ? 1.0 : 0.0
    visible: opacity > 0.01

    Behavior on opacity {
        NumberAnimation {
            duration: 300
            easing.type: Easing.OutQuad
        }
    }

    Process {
        id: muteToggleProc
        command: ["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"]
    }

    // 4 vertical bars side-by-side
    Row {
        anchors.centerIn: parent
        spacing: 2.5

        Repeater {
            model: 4

            Item {
                required property int index
                width: 3
                height: 18

                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    // Height animates between 3px and 18px (full blast)
                    height: Math.max(3, Math.min(18, 3 + (vizRoot.levels[index] || 0) * 15))
                    radius: 1.5
                    color: vizRoot.barColor

                    Behavior on height {
                        NumberAnimation {
                            duration: 65
                            easing.type: Easing.OutQuad
                        }
                    }
                }
            }
        }
    }

    MouseArea {
        id: vizMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            muteToggleProc.running = false;
            muteToggleProc.running = true;
        }
    }
}
