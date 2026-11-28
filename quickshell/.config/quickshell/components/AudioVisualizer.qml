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
    property var levels: [0.0, 0.0, 0.0, 0.0]
    property bool audioActive: false
    property int restartDelay: 1000     // ms; doubles while the analyzer keeps failing

    // Completely hidden when nothing is playing
    opacity: audioActive ? 1.0 : 0.0
    visible: opacity > 0.01

    Behavior on opacity {
        NumberAnimation {
            duration: 300
            easing.type: Easing.OutQuad
        }
    }

    Timer {
        id: silenceTimer
        interval: 800
        repeat: false
        onTriggered: vizRoot.audioActive = false
    }

    Process {
        id: spectrumProc
        command: [
            "python3",
            Quickshell.env("HOME") + "/dotfiles/quickshell/.config/quickshell/scripts/audio-spectrum.py"
        ]
        running: true
        stdout: SplitParser {
            onRead: line => {
                let parts = line.trim().split(" ");
                if (parts.length >= 4) {
                    vizRoot.restartDelay = 1000;
                    let parsed = [];
                    let hasEnergy = false;
                    for (let i = 0; i < 4; i++) {
                        let val = parseFloat(parts[i]) || 0.0;
                        parsed.push(val);
                        if (val > 0.03) hasEnergy = true;
                    }
                    vizRoot.levels = parsed;

                    if (hasEnergy) {
                        vizRoot.audioActive = true;
                        silenceTimer.stop();
                    } else if (vizRoot.audioActive && !silenceTimer.running) {
                        silenceTimer.start();
                    }
                }
            }
        }
        onExited: {
            silenceTimer.stop();
            vizRoot.audioActive = false;
            vizRoot.levels = [0.0, 0.0, 0.0, 0.0];
            spectrumRestartTimer.interval = vizRoot.restartDelay;
            vizRoot.restartDelay = Math.min(vizRoot.restartDelay * 2, 30000);
            spectrumRestartTimer.start();
        }
    }

    // The analyzer exits if the audio server goes away, so start it again.
    Timer {
        id: spectrumRestartTimer
        onTriggered: spectrumProc.running = true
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
