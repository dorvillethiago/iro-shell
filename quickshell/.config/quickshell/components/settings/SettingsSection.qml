import QtQuick
import ".."

// A titled group of controls. The value or the action always sits on the right.
Column {
    id: section

    required property var theme
    property string title: ""
    property string description: ""
    property string value: ""
    property string valueFace: "mono"
    property alias action: actionSlot.data
    default property alias content: body.data

    width: parent?.width ?? 0
    spacing: 10

    // Its turn as its page comes, by how far down it stands (-1: just there)
    property real turn: -1
    Connections {
        target: PageClock
        function onStarted(): void {
            section.turn = section.visible ? 32 * Math.max(0, Math.min(6, (section.mapToItem(null, 0, 0).y - PageClock.top) / 72)) : -1;
        }
    }
    opacity: turn < 0 ? 1 : PageClock.at(turn)
    transform: Translate { y: 6 * (1 - section.opacity) }

    Item {
        width: parent.width
        height: Math.max(heads.implicitHeight, actionSlot.childrenRect.height)
        Column {
            id: heads
            anchors.left: parent.left
            anchors.right: rightSide.left
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            Label { theme: section.theme; role: "heading"; text: section.title; width: parent.width }
            Label { theme: section.theme; role: "caption"; text: section.description; width: parent.width; visible: text !== "" }
        }
        Row {
            id: rightSide
            anchors.right: parent.right
            anchors.verticalCenter: section.description === "" ? parent.verticalCenter : undefined
            anchors.top: section.description === "" ? undefined : parent.top
            spacing: 8
            Label { theme: section.theme; face: section.valueFace; text: section.value; visible: text !== ""; anchors.verticalCenter: parent.verticalCenter }
            Item { id: actionSlot; width: childrenRect.width; height: childrenRect.height }
        }
    }
    Column { id: body; width: parent.width; spacing: 10 }
}
