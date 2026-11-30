import QtQuick
import ".."
import "../settings"

// Master volume: mute toggle, slider and the switch for going above 100%.
// State and actions stay in AudioPopover; this is its layout.
Rectangle {
    id: volPanel

    required property AudioPopover page
    readonly property real level: volPanel.page.sinkVolume / UserSettings.volumeLimit   // 1 fills the slider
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
        PanelHeader {
            page: volPanel.page
            icon: "󰕾"
            title: "Volume"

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
                width: Math.max(0, Math.min(parent.width, parent.width * volPanel.level))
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

            // Where 100% is, while the slider goes further
            Rectangle {
                x: Math.round(parent.width / UserSettings.boostLimit)
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: 12
                color: volPanel.page.sinkVolume > 1 ? Defaults.accentText : volPanel.page.fgColor
                opacity: UserSettings.volumeBoost ? 0.5 : 0

                Behavior on opacity {
                    NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard }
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
                    font.family: Type.glyphs
                    font.pixelSize: 13
                    color: volPanel.page.sinkMuted ? volPanel.page.urgentColor :
                           (volPanel.level > 0.15 ? Defaults.accentText : volPanel.page.fgColor)
                }

                Text {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: Math.round(volPanel.page.sinkVolume * 100) + "%"
                    font.family: Type.mono
                    font.pixelSize: Type.caption
                    font.bold: true
                    color: volPanel.page.sinkMuted ? volPanel.page.mutedColor :
                           (volPanel.level > 0.85 ? Defaults.accentText : volPanel.page.fgColor)
                }
            }

            MouseArea {
                id: sinkSliderMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor

                function updateFromMouse(mouseX) {
                    let ratio = Math.max(0.0, Math.min(1.0, mouseX / sinkSliderTrack.width));
                    volPanel.page.setSinkVolume(ratio * UserSettings.volumeLimit);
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

        // 1.3 Going above 100%
        Item {
            width: parent.width
            height: 24

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: "Allow above 100%"
                font.family: Type.sans
                font.pixelSize: Type.caption
                color: UserSettings.volumeBoost ? volPanel.page.fgColor : volPanel.page.mutedColor
            }

            Toggle {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                theme: ({
                    accent: volPanel.page.accentColor,
                    foreground: volPanel.page.fgColor,
                    foreground_muted: volPanel.page.mutedColor,
                    border_radius: volPanel.page.cornerRadius
                })
                on: UserSettings.volumeBoost
                onClicked: volPanel.page.toggleVolumeBoost()
            }
        }
    }
}
