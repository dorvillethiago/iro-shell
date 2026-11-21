import QtQuick
import Quickshell
import Quickshell.Io

PopupWindow {
    id: popover

    property int yOffset: 18
    property string fontFamily: ""
    property color bgColor: "#141414"
    property color borderColor: "#2a2a2a"
    property color fgColor: "#e0e0e0"
    property color mutedColor: "#888888"
    property color accentColor: "#90d5ff"
    property color urgentColor: "#e06c75"
    property int cornerRadius: 14

    color: "transparent"
    grabFocus: true

    implicitWidth: card.width
    implicitHeight: card.height + yOffset

    mask: Region {
        item: card
    }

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

    function toggle(): void {
        if (visible) {
            close();
        } else {
            open();
        }
    }

    function open(): void {
        closeAnim.stop();
        visible = true;
        card.opacity = 0.0;
        card.x = -12;
        card.scale = 0.90;
        openAnim.restart();
    }

    function close(): void {
        if (!visible) return;
        if (Motion.speedFactor === 0) {
            visible = false;
            return;
        }
        openAnim.stop();
        closeAnim.restart();
    }

    onVisibleChanged: {
        if (visible) {
            card.opacity = 0.0;
            card.x = -12;
            card.scale = 0.90;
            openAnim.restart();
        }
    }

    // Dismiss if user clicks in the transparent yOffset area
    MouseArea {
        anchors.fill: parent
        z: -1
        onClicked: popover.close()
    }

    // Entrance animation (respecting Motion speed factor & easing)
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
            from: 0.90
            to: 1.0
            duration: Motion.durFast
            easing.type: Motion.easeStandard
        }

        NumberAnimation {
            target: card
            property: "x"
            from: -12
            to: 0
            duration: Motion.durFast
            easing.type: Motion.easeStandard
        }
    }

    // Exit animation (respecting Motion speed factor & easing)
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
            to: 0.94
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
            popover.visible = false;
        }
    }

    Rectangle {
        id: card
        anchors.top: parent.top
        anchors.left: parent.left
        width: 190
        height: contentCol.height + 34
        radius: popover.cornerRadius
        transformOrigin: Item.BottomLeft
        color: {
            let base = Qt.color(popover.bgColor);
            return Qt.rgba(base.r, base.g, base.b, 0.96);
        }
        border.width: 1
        border.color: popover.borderColor

        focus: true
        Keys.onEscapePressed: popover.close()

        Column {
            id: contentCol
            anchors.top: parent.top
            anchors.topMargin: 12
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width - 20
            spacing: 4

            // 1. Log Out
            Rectangle {
                width: parent.width
                height: 38
                radius: Math.max(4, popover.cornerRadius - 4)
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
                        font.family: popover.fontFamily
                        font.pixelSize: 17
                        color: logoutMouse.containsMouse ? popover.accentColor : popover.mutedColor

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
                        font.family: popover.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        color: logoutMouse.containsMouse ? popover.fgColor : popover.mutedColor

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
                        popover.close();
                        logoutProc.running = false;
                        logoutProc.running = true;
                    }
                }
            }

            // 2. Restart
            Rectangle {
                width: parent.width
                height: 38
                radius: Math.max(4, popover.cornerRadius - 4)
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
                        font.family: popover.fontFamily
                        font.pixelSize: 17
                        color: restartMouse.containsMouse ? popover.accentColor : popover.mutedColor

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
                        font.family: popover.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        color: restartMouse.containsMouse ? popover.fgColor : popover.mutedColor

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
                        popover.close();
                        rebootProc.running = false;
                        rebootProc.running = true;
                    }
                }
            }

            // Divider container with clean spacing
            Item {
                width: parent.width
                height: 7

                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width - 8
                    height: 1
                    color: Qt.rgba(popover.borderColor.r, popover.borderColor.g, popover.borderColor.b, 0.6)
                }
            }

            // 3. Shut Down
            Rectangle {
                width: parent.width
                height: 38
                radius: Math.max(4, popover.cornerRadius - 4)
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
                        font.family: popover.fontFamily
                        font.pixelSize: 17
                        color: shutdownMouse.containsMouse ? popover.urgentColor : popover.mutedColor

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
                        font.family: popover.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        color: shutdownMouse.containsMouse ? popover.urgentColor : popover.mutedColor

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
                        popover.close();
                        poweroffProc.running = false;
                        poweroffProc.running = true;
                    }
                }
            }
        }
    }
}
