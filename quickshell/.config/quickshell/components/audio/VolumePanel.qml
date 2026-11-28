import QtQuick
import ".."

// Master volume: mute toggle and slider.
// State and actions stay in AudioPopover; this is its layout.
Rectangle {
    id: volPanel

    required property AudioPopover page
    height: volCol.implicitHeight + (volPanel.page.internalPadding * 2)
    radius: volPanel.page.cornerRadius
    color: {
        let base = Qt.color(volPanel.page.bgColor);
        return Qt.rgba(base.r, base.g, base.b, volPanel.page.bgOpacity);
    }
    border.color: volPanel.page.borderColor
    border.width: 1
    clip: true

    Column {
        id: volCol
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: volPanel.page.internalPadding
        }
        spacing: 10

        // 1.1 Header: Icon, Title & Mute Badge
        Item {
            width: parent.width
            height: 24

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "󰕾"
                    font.family: volPanel.page.fontFamily
                    font.pixelSize: 16
                    color: volPanel.page.accentColor
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Volume"
                    font.family: volPanel.page.fontFamily
                    font.pixelSize: 13
                    font.bold: true
                    color: volPanel.page.fgColor
                }
            }

            MouseArea {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: 100
                cursorShape: Qt.PointingHandCursor
                onClicked: volPanel.page.toggleSinkMute()
            }
        }

        // 1.2 Capsule Volume Slider Track
        Rectangle {
            id: sinkSliderTrack
            width: parent.width
            height: 32
            radius: volPanel.page.cornerRadius === 0 ? 0 : Math.min(16, volPanel.page.cornerRadius)
            color: Qt.rgba(255, 255, 255, 0.05)
            border.color: sinkSliderMouse.containsMouse ? volPanel.page.accentColor : volPanel.page.borderColor
            border.width: 1
            clip: true

            Behavior on radius {
                NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
            }
            Behavior on border.color {
                ColorAnimation { duration: Motion.durFast }
            }

            // Progress Fill Bar
            Rectangle {
                id: sinkFillBar
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Math.max(0, Math.min(parent.width, parent.width * volPanel.page.sinkVolume))
                radius: volPanel.page.cornerRadius === 0 ? 0 : Math.min(16, volPanel.page.cornerRadius)
                color: volPanel.page.sinkMuted ? volPanel.page.mutedColor : volPanel.page.accentColor
                opacity: volPanel.page.sinkMuted ? 0.35 : 0.85

                Behavior on radius {
                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                }

                Behavior on width {
                    enabled: !volPanel.page.isDraggingSink
                    NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard }
                }
                Behavior on color {
                    ColorAnimation { duration: Motion.durFast }
                }
            }

            // Slider Text & Icon Overlay
            Item {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12

                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: volPanel.page.sinkMuted ? "󰝟" :
                          (volPanel.page.sinkVolume < 0.01 ? "󰝟" :
                          (volPanel.page.sinkVolume < 0.33 ? "󰕿" :
                          (volPanel.page.sinkVolume < 0.66 ? "󰖀" : "󰕾")))
                    font.family: volPanel.page.fontFamily
                    font.pixelSize: 13
                    color: volPanel.page.sinkMuted ? volPanel.page.urgentColor :
                           (volPanel.page.sinkVolume > 0.15 ? Defaults.accentText : volPanel.page.fgColor)
                }

                Text {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: Math.round(volPanel.page.sinkVolume * 100) + "%"
                    font.family: volPanel.page.fontFamily
                    font.pixelSize: 11
                    font.bold: true
                    color: volPanel.page.sinkMuted ? volPanel.page.mutedColor :
                           (volPanel.page.sinkVolume > 0.85 ? Defaults.accentText : volPanel.page.fgColor)
                }
            }

            MouseArea {
                id: sinkSliderMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor

                function updateFromMouse(mouseX) {
                    let ratio = Math.max(0.0, Math.min(1.0, mouseX / sinkSliderTrack.width));
                    volPanel.page.setSinkVolume(ratio);
                }

                onPressed: mouse => {
                    volPanel.page.isDraggingSink = true;
                    updateFromMouse(mouse.x);
                }
                onPositionChanged: mouse => {
                    if (pressed) {
                        updateFromMouse(mouse.x);
                    }
                }
                onReleased: {
                    volPanel.page.isDraggingSink = false;
                }
                onWheel: wheel => {
                    if (wheel.angleDelta.y > 0) {
                        volPanel.page.stepSinkVolume(0.05);
                    } else if (wheel.angleDelta.y < 0) {
                        volPanel.page.stepSinkVolume(-0.05);
                    }
                }
            }
        }

    }
}
