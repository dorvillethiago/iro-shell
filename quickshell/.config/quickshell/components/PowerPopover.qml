import QtQuick
import Quickshell
import Quickshell.Io
import "."

Item {
    id: powerCard

    signal requestClose()

    property string fontFamily: ""
    property color bgColor: "#141414"
    property color borderColor: "#2a2a2a"
    property color fgColor: "#e0e0e0"
    property color mutedColor: "#888888"
    property color accentColor: "#90d5ff"
    property color urgentColor: "#e06c75"
    property int cornerRadius: 14

    implicitWidth: card.width
    implicitHeight: card.height
    width: implicitWidth
    height: implicitHeight

    readonly property bool animating: openAnim.running || closeAnim.running

    // System commands
    Process {
        id: logoutProc
        command: ["niri", "msg", "action", "quit", "--skip-confirmation"]
    }

    Process {
        id: rebootProc
        command: ["systemctl", "reboot"]
    }

    Process {
        id: poweroffProc
        command: ["systemctl", "poweroff"]
    }

    function open(): void {
        closeAnim.stop();
        visible = true;
        card.opacity = 0.0;
        card.x = -10;
        card.scale = 0.94;
        card.forceActiveFocus();
        if (Motion.speedFactor === 0) {
            card.opacity = 1.0;
            card.x = 0;
            card.scale = 1.0;
        } else {
            openAnim.restart();
        }
    }

    function close(): void {
        if (!visible || closeAnim.running) return;
        if (Motion.speedFactor === 0) {
            visible = false;
            return;
        }
        openAnim.stop();
        closeAnim.restart();
    }

    function closeInstant(): void {
        openAnim.stop();
        closeAnim.stop();
        visible = false;
    }

    // Modal Entrance Animation
    ParallelAnimation {
        id: openAnim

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
            from: 0.94
            to: 1.0
            duration: Motion.durFast
            easing.type: Motion.easeStandard
        }

        NumberAnimation {
            target: card
            property: "x"
            from: -10
            to: 0
            duration: Motion.durFast
            easing.type: Motion.easeStandard
        }
    }

    // Modal Exit Animation
    ParallelAnimation {
        id: closeAnim

        NumberAnimation {
            target: card
            property: "opacity"
            from: 1.0
            to: 0.0
            duration: Motion.durExit
            easing.type: Motion.easeExit
        }

        NumberAnimation {
            target: card
            property: "scale"
            from: 1.0
            to: 0.95
            duration: Motion.durExit
            easing.type: Motion.easeExit
        }

        NumberAnimation {
            target: card
            property: "x"
            from: 0
            to: -8
            duration: Motion.durExit
            easing.type: Motion.easeExit
        }

        onFinished: {
            powerCard.visible = false;
        }
    }

    Rectangle {
        id: card
        width: 188
        height: contentCol.implicitHeight + 16
        radius: powerCard.cornerRadius
        transformOrigin: Item.BottomLeft
        color: {
            let base = Qt.color(powerCard.bgColor);
            return Qt.rgba(base.r, base.g, base.b, 0.96);
        }
        border.width: 1
        border.color: powerCard.borderColor

        focus: true
        Keys.onEscapePressed: powerCard.requestClose()

        Column {
            id: contentCol
            anchors.centerIn: parent
            width: parent.width - 16
            spacing: 4

            // 1. Log Out
            Rectangle {
                width: parent.width
                height: 38
                radius: Math.max(4, powerCard.cornerRadius - 4)
                color: logoutMouse.containsMouse ? Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.12) : "transparent"

                Behavior on color {
                    ColorAnimation {
                        duration: Motion.durFast
                        easing.type: Motion.easeSnappy
                    }
                }

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 12

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "󰍃"
                        font.family: powerCard.fontFamily
                        font.pixelSize: 17
                        color: logoutMouse.containsMouse ? powerCard.accentColor : powerCard.mutedColor

                        Behavior on color {
                            ColorAnimation {
                                duration: Motion.durFast
                                easing.type: Motion.easeSnappy
                            }
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Log Out"
                        font.family: powerCard.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        color: logoutMouse.containsMouse ? powerCard.fgColor : powerCard.mutedColor

                        Behavior on color {
                            ColorAnimation {
                                duration: Motion.durFast
                                easing.type: Motion.easeSnappy
                            }
                        }
                    }
                }

                MouseArea {
                    id: logoutMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        powerCard.close();
                        logoutProc.running = false;
                        logoutProc.running = true;
                    }
                }
            }

            // 2. Restart
            Rectangle {
                width: parent.width
                height: 38
                radius: Math.max(4, powerCard.cornerRadius - 4)
                color: restartMouse.containsMouse ? Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.12) : "transparent"

                Behavior on color {
                    ColorAnimation {
                        duration: Motion.durFast
                        easing.type: Motion.easeSnappy
                    }
                }

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 12

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "󰜉"
                        font.family: powerCard.fontFamily
                        font.pixelSize: 17
                        color: restartMouse.containsMouse ? powerCard.accentColor : powerCard.mutedColor

                        Behavior on color {
                            ColorAnimation {
                                duration: Motion.durFast
                                easing.type: Motion.easeSnappy
                            }
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Restart"
                        font.family: powerCard.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        color: restartMouse.containsMouse ? powerCard.fgColor : powerCard.mutedColor

                        Behavior on color {
                            ColorAnimation {
                                duration: Motion.durFast
                                easing.type: Motion.easeSnappy
                            }
                        }
                    }
                }

                MouseArea {
                    id: restartMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        powerCard.close();
                        rebootProc.running = false;
                        rebootProc.running = true;
                    }
                }
            }

            // Divider
            Item {
                width: parent.width
                height: 7

                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width - 8
                    height: 1
                    color: Qt.rgba(powerCard.borderColor.r, powerCard.borderColor.g, powerCard.borderColor.b, 0.6)
                }
            }

            // 3. Shut Down
            Rectangle {
                width: parent.width
                height: 38
                radius: Math.max(4, powerCard.cornerRadius - 4)
                color: shutdownMouse.containsMouse ? Qt.rgba(urgentColor.r, urgentColor.g, urgentColor.b, 0.16) : "transparent"

                Behavior on color {
                    ColorAnimation {
                        duration: Motion.durFast
                        easing.type: Motion.easeSnappy
                    }
                }

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 12

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "⏻"
                        font.family: powerCard.fontFamily
                        font.pixelSize: 17
                        color: shutdownMouse.containsMouse ? powerCard.urgentColor : powerCard.mutedColor

                        Behavior on color {
                            ColorAnimation {
                                duration: Motion.durFast
                                easing.type: Motion.easeSnappy
                            }
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Shut Down"
                        font.family: powerCard.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        color: shutdownMouse.containsMouse ? powerCard.urgentColor : powerCard.mutedColor

                        Behavior on color {
                            ColorAnimation {
                                duration: Motion.durFast
                                easing.type: Motion.easeSnappy
                            }
                        }
                    }
                }

                MouseArea {
                    id: shutdownMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        powerCard.close();
                        poweroffProc.running = false;
                        poweroffProc.running = true;
                    }
                }
            }
        }
    }
}
