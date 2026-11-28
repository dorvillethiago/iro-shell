import QtQuick
import ".."

// Microphone: active device, mute button and level slider.
// State and actions stay in AudioPopover; this is its layout.
Rectangle {
    id: inPanel

    required property AudioPopover page
    height: inCol.implicitHeight + (inPanel.page.internalPadding * 2)
    radius: inPanel.page.cornerRadius
    color: {
        let base = Qt.color(inPanel.page.bgColor);
        return Qt.rgba(base.r, base.g, base.b, inPanel.page.bgOpacity);
    }
    border.color: inPanel.page.borderColor
    border.width: 1
    clip: true
    visible: inPanel.page.source !== null

    Column {
        id: inCol
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: inPanel.page.internalPadding
        }
        spacing: 8

        // 3.1 Section Label & Mic Mute Toggle
        Item {
            width: parent.width
            height: 20

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "󰍬"
                    font.family: inPanel.page.fontFamily
                    font.pixelSize: 12
                    color: inPanel.page.accentColor
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "INPUT DEVICE"
                    font.family: inPanel.page.fontFamily
                    font.pixelSize: 10
                    font.bold: true
                    color: inPanel.page.mutedColor
                }
            }

            // Mic Mute Button
            Rectangle {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: 20
                width: 24
                radius: inPanel.page.cornerRadius === 0 ? 0 : 4
                color: inPanel.page.sourceMuted ?
                       Qt.rgba(inPanel.page.urgentColor.r, inPanel.page.urgentColor.g, inPanel.page.urgentColor.b, 0.2) :
                       (micMuteMouse.containsMouse ? Qt.rgba(255, 255, 255, 0.08) : "transparent")
                border.color: inPanel.page.sourceMuted ? inPanel.page.urgentColor : inPanel.page.borderColor
                border.width: 1

                Behavior on radius {
                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                }

                Text {
                    anchors.centerIn: parent
                    text: inPanel.page.sourceMuted ? "󰍭" : "󰍬"
                    font.family: inPanel.page.fontFamily
                    font.pixelSize: 11
                    color: inPanel.page.sourceMuted ? inPanel.page.urgentColor : inPanel.page.fgColor
                }

                MouseArea {
                    id: micMuteMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: inPanel.page.toggleSourceMute()
                }
            }
        }

        // 3.2 Active Source Name
        Row {
            width: parent.width
            spacing: 8

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: inPanel.page.getDeviceIcon(inPanel.page.source?.description, false)
                font.family: inPanel.page.fontFamily
                font.pixelSize: 13
                color: inPanel.page.mutedColor
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 24
                text: inPanel.page.source?.description || "Microphone"
                textFormat: Text.PlainText
                font.family: inPanel.page.fontFamily
                font.pixelSize: 11
                font.bold: true
                color: inPanel.page.fgColor
                elide: Text.ElideRight
            }
        }

        // 3.3 Microphone Slider Track
        Rectangle {
            id: sourceSliderTrack
            width: parent.width
            height: 24
            radius: inPanel.page.cornerRadius === 0 ? 0 : Math.min(12, inPanel.page.cornerRadius)
            color: Qt.rgba(255, 255, 255, 0.05)
            border.color: sourceSliderMouse.containsMouse ? inPanel.page.accentColor : inPanel.page.borderColor
            border.width: 1
            clip: true

            Behavior on radius {
                NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
            }

            // Progress Fill Bar
            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Math.max(0, Math.min(parent.width, parent.width * inPanel.page.sourceVolume))
                radius: inPanel.page.cornerRadius === 0 ? 0 : Math.min(12, inPanel.page.cornerRadius)
                color: inPanel.page.sourceMuted ? inPanel.page.mutedColor : inPanel.page.accentColor
                opacity: inPanel.page.sourceMuted ? 0.35 : 0.85

                Behavior on radius {
                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                }

                Behavior on width {
                    enabled: !inPanel.page.isDraggingSource
                    NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard }
                }
            }

            // Slider Text Overlay
            Item {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10

                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: inPanel.page.sourceMuted ? "󰍭" : "󰍬"
                    font.family: inPanel.page.fontFamily
                    font.pixelSize: 11
                    color: inPanel.page.sourceMuted ? inPanel.page.urgentColor :
                           (inPanel.page.sourceVolume > 0.15 ? Defaults.accentText : inPanel.page.fgColor)
                }

                Text {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: Math.round(inPanel.page.sourceVolume * 100) + "%"
                    font.family: inPanel.page.fontFamily
                    font.pixelSize: 10
                    font.bold: true
                    color: inPanel.page.sourceMuted ? inPanel.page.mutedColor :
                           (inPanel.page.sourceVolume > 0.85 ? Defaults.accentText : inPanel.page.fgColor)
                }
            }

            MouseArea {
                id: sourceSliderMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor

                function updateFromMouse(mouseX) {
                    let ratio = Math.max(0.0, Math.min(1.0, mouseX / sourceSliderTrack.width));
                    inPanel.page.setSourceVolume(ratio);
                }

                onPressed: mouse => {
                    inPanel.page.isDraggingSource = true;
                    updateFromMouse(mouse.x);
                }
                onPositionChanged: mouse => {
                    if (pressed) {
                        updateFromMouse(mouse.x);
                    }
                }
                onReleased: {
                    inPanel.page.isDraggingSource = false;
                }
                onWheel: wheel => {
                    if (wheel.angleDelta.y > 0) {
                        inPanel.page.stepSourceVolume(0.05);
                    } else if (wheel.angleDelta.y < 0) {
                        inPanel.page.stepSourceVolume(-0.05);
                    }
                }
            }
        }
    }
}
