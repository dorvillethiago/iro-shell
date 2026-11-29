import QtQuick
import ".."

// Page footer: how many settings differ from the defaults, and a way back that asks first.
Item {
    id: footer
    required property var theme
    property int changes: 0
    property bool busy: false
    property string question: "Restore the defaults?"
    property bool confirming: false
    signal restored()

    width: parent?.width ?? 0
    height: 57

    Rectangle {
        width: parent.width
        height: 1
        color: footer.theme.border ?? Defaults.border
    }

    component Pane: Item {
        id: pane
        property bool shown: false
        property int away: 8    // where it waits while hidden
        width: footer.width
        height: footer.height - 1
        y: 1 + (shown ? 0 : away)
        opacity: shown ? 1 : 0
        visible: opacity > 0.01
        enabled: shown
        Behavior on y { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }
        // One leaves before the other comes, so their texts don't overlap.
        Behavior on opacity {
            SequentialAnimation {
                PauseAnimation { duration: pane.shown ? Motion.durInstant : 0 }
                NumberAnimation { duration: pane.shown ? Motion.durFast : Motion.durInstant; easing.type: Motion.easeStandard }
            }
        }
    }

    Pane {
        shown: !footer.confirming
        away: -8
        Label {
            theme: footer.theme
            role: "caption"
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: footer.changes === 0 ? "Everything is at its default"
                : footer.changes + (footer.changes === 1 ? " setting" : " settings") + " changed from the defaults"
        }
        SettingsButton {
            theme: footer.theme
            height: 32
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            enabled: footer.changes > 0 && !footer.busy
            text: "Restore defaults"
            onClicked: footer.confirming = true
            Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
        }
    }
    Pane {
        shown: footer.confirming
        away: 8
        Label {
            theme: footer.theme
            anchors.left: parent.left
            anchors.right: choices.left
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            text: footer.question
        }
        // Cancel is where the pointer already is
        Row {
            id: choices
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            SettingsButton {
                theme: footer.theme
                height: 32
                kind: "danger"
                text: "Restore"
                onClicked: {
                    footer.confirming = false;
                    footer.restored();
                }
            }
            SettingsButton {
                theme: footer.theme
                height: 32
                text: "Cancel"
                onClicked: footer.confirming = false
            }
        }
    }
}
