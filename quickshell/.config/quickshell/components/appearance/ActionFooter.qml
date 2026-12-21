import QtQuick
import ".."
import "../settings"

// Section 5: Save & Discard Action Footer
Item {
    id: root

    property var themeData: ({})
    property bool hasChanges: false
    property bool isApplying: false

    signal resetRequested()
    signal saveRequested()

    width: parent ? parent.width : 500
    height: 38

    Row {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
        opacity: root.hasChanges ? 1.0 : 0.0
        visible: opacity > 0.01

        Behavior on opacity {
            NumberAnimation { duration: Motion.durFast }
        }

        Rectangle {
            width: 7
            height: 7
            radius: 3.5
            color: root.themeData.accent ?? Defaults.accent
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            text: root.isApplying ? "Saving changes..." : "Unsaved changes"
            font.family: Type.sans
            font.pixelSize: Type.caption
            color: root.themeData.foreground_muted ?? Defaults.foregroundMuted
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    Row {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        SettingsButton {
            theme: root.themeData
            height: 32
            text: "Reset"
            opacity: (root.hasChanges && !root.isApplying) ? 1.0 : 0.0
            visible: opacity > 0.01
            onClicked: root.resetRequested()

            Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
        }

        // Save & Apply Button
        Rectangle {
            id: saveBtn
            readonly property bool canSave: root.hasChanges && !root.isApplying
            width: saveRow.implicitWidth + 24
            height: 32
            radius: (root.themeData.border_radius ?? 16) === 0 ? 0 : Math.min(8, Math.round((root.themeData.border_radius ?? 16) * 0.5))
            color: canSave ? (root.themeData.accent ?? Defaults.accent) : (root.themeData.surface_variant ?? Defaults.surfaceVariant)
            opacity: canSave ? 1.0 : (root.isApplying ? 0.7 : 0.45)

            Behavior on color { ColorAnimation { duration: Motion.durFast } }
            Behavior on opacity { NumberAnimation { duration: Motion.durFast } }

            Row {
                id: saveRow
                anchors.centerIn: parent
                spacing: 6

                Text {
                    text: root.isApplying ? "󰑐" : (root.hasChanges ? "󰄬" : "✓")
                    font.family: Type.glyphs
                    font.pixelSize: Type.body
                    font.bold: true
                    color: saveBtn.canSave ? (root.themeData.accent_text ?? Defaults.accentText) : (root.themeData.foreground_muted ?? Defaults.foregroundMuted)
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    text: root.isApplying ? "Applying..." : (root.hasChanges ? "Save Changes" : "Saved")
                    font.family: Type.sans
                    font.pixelSize: Type.caption
                    font.weight: Type.strong
                    color: saveBtn.canSave ? (root.themeData.accent_text ?? Defaults.accentText) : (root.themeData.foreground_muted ?? Defaults.foregroundMuted)
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            MouseArea {
                id: saveMouse
                anchors.fill: parent
                hoverEnabled: saveBtn.canSave
                cursorShape: saveBtn.canSave ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: {
                    if (saveBtn.canSave) {
                        root.saveRequested();
                    }
                }
            }
        }
    }
}
