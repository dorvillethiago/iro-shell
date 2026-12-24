import QtQuick
import ".."
import "../settings"

// A card of an island page (Wi-Fi, Bluetooth): its title, at the right a switch or a chip, then
// what it holds
Rectangle {
    id: card

    required property var host       // the control panel: its colours and sizes
    property string title
    property bool switchable: false  // a switch beside the title
    property bool switchOn: false
    property bool shown: true        // folds away (and unfolds) instead of vanishing
    property string chip: ""         // or a chip that does something
    property bool chipOn: false
    signal switched()
    signal chipClicked()
    default property alias content: inner.data

    width: parent?.width ?? 0
    // Unfolds and folds, and eases to a new height when what it holds changes
    height: shown ? inner.implicitHeight + 24 : 0
    Behavior on height { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
    // As the page opens, one card after another
    opacity: folds * host.arrive(30 + 45 * Math.min(3, y / 90))
    transform: Translate { y: 6 * (1 - card.host.arrive(30 + 45 * Math.min(3, card.y / 90))) }
    property real folds: shown ? 1 : 0
    Behavior on folds { NumberAnimation { duration: shown ? Motion.durNormal : Motion.durFast; easing.type: Motion.easeStandard } }
    visible: height > 0.5
    clip: true
    radius: host.tileRadius
    color: host.surface
    border.color: host.border

    Column {
        id: inner
        x: 12
        y: 12
        width: parent.width - 24
        spacing: 8
        Item {
            width: parent.width
            height: 26
            Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: card.title
                color: card.host.fg
                font.family: Type.sans
                font.pixelSize: Type.body
                font.weight: Type.strong
            }
            Toggle {
                visible: card.switchable
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                theme: card.host.theme
                on: card.switchOn
                onClicked: card.switched()
            }
            PagePill {
                visible: card.chip !== "" && !card.switchable
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                host: card.host
                text: card.chip
                lit: card.chipOn
                onClicked: card.chipClicked()
            }
        }
    }
}
