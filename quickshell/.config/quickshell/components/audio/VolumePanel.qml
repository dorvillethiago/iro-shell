import QtQuick
import ".."
import "../settings"

// Master volume: mute toggle, slider and the switch for going above 100%.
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

        // 1.2 The level; a mark shows where 100% is while it goes further
        LevelSlider {
            page: volPanel.page
            value: volPanel.page.sinkVolume
            to: UserSettings.volumeLimit
            mark: UserSettings.volumeBoost ? 1 : NaN
            muted: volPanel.page.sinkMuted
            onDraggingChanged: volPanel.page.isDraggingSink = dragging
            onMoved: value => volPanel.page.setSinkVolume(value)
            onStepped: delta => volPanel.page.stepSinkVolume(delta)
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
