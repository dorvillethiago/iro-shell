import QtQuick
import ".."
import "../settings"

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
        spacing: 10

        // 3.1 Section Label & Mic Mute Toggle
        PanelHeader {
            page: inPanel.page
            icon: "󰍬"
            title: "Input device"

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
                    font.family: Type.glyphs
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
                font.family: Type.glyphs
                font.pixelSize: 13
                color: inPanel.page.mutedColor
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 24
                text: inPanel.page.source?.description || "Microphone"
                textFormat: Text.PlainText
                font.family: Type.sans
                font.pixelSize: Type.caption
                font.weight: Type.strong
                color: inPanel.page.fgColor
                elide: Text.ElideRight
            }
        }

        // 3.3 Microphone Level
        LevelSlider {
            page: inPanel.page
            icon: inPanel.page.sourceMuted ? "󰍭" : "󰍬"
            value: inPanel.page.sourceVolume
            muted: inPanel.page.sourceMuted
            onDraggingChanged: inPanel.page.isDraggingSource = dragging
            onMoved: value => inPanel.page.setSourceVolume(value)
            onStepped: delta => inPanel.page.stepSourceVolume(delta)
        }

        // 3.4 Listen to the microphone on the current output
        Item {
            width: parent.width
            height: 24

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: "Listen to mic"
                font.family: Type.sans
                font.pixelSize: Type.caption
                color: MicMonitor.on ? inPanel.page.fgColor : inPanel.page.mutedColor
            }

            Toggle {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                theme: ({
                    accent: inPanel.page.accentColor,
                    foreground: inPanel.page.fgColor,
                    foreground_muted: inPanel.page.mutedColor,
                    border_radius: inPanel.page.cornerRadius
                })
                on: MicMonitor.on
                onClicked: MicMonitor.toggle()
            }
        }

        LevelSlider {
            id: listenLevel
            page: inPanel.page
            visible: MicMonitor.on
            icon: "󰋋"
            value: MicMonitor.volume
            onMoved: value => MicMonitor.setVolume(value)
            onStepped: delta => MicMonitor.setVolume(MicMonitor.volume + delta)
        }

        Text {
            width: parent.width
            visible: text !== ""
            text: MicMonitor.error
            font.family: Type.sans
            font.pixelSize: Type.caption
            color: inPanel.page.urgentColor
            wrapMode: Text.Wrap
        }
    }
}
