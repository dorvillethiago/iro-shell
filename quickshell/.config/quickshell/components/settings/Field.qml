import QtQuick
import ".."

// A labeled text input.
Column {
    id: field
    required property var theme
    property string label: ""
    property string placeholder: ""
    property string face: "sans"
    property alias text: input.text
    property int inset: 0        // room at the start, for something placed over it
    property int insetEnd: 0     // and at the end
    property string note: ""     // shown instead of the input, which then takes no typing
    signal submitted()
    spacing: 6

    function focusInput(): void {
        input.forceActiveFocus();
    }

    Label { theme: field.theme; text: field.label }
    Rectangle {
        width: parent.width
        height: 34
        radius: (field.theme.border_radius ?? 16) === 0 ? 0 : 8
        color: field.theme.background ?? Defaults.background
        border.width: 1
        border.color: input.activeFocus ? (field.theme.accent ?? Defaults.accent) : (field.theme.border ?? Defaults.border)
        Behavior on border.color { ColorAnimation { duration: Motion.durFast } }

        TextInput {
            id: input
            anchors.fill: parent
            anchors.leftMargin: 10 + field.inset
            anchors.rightMargin: 10 + field.insetEnd
            readOnly: field.note !== ""
            opacity: field.note === "" ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
            verticalAlignment: TextInput.AlignVCenter
            font.family: Type.family(field.face)
            font.pixelSize: Type.body
            color: field.theme.foreground ?? Defaults.foreground
            selectByMouse: true
            clip: true
            Keys.onReturnPressed: field.submitted()
            Keys.onEnterPressed: field.submitted()

            Label { theme: field.theme; face: field.face; muted: true; text: field.placeholder; visible: input.text === ""; opacity: 0.7; anchors.fill: parent; verticalAlignment: Text.AlignVCenter }
        }

        Label {
            theme: field.theme
            muted: true
            anchors.fill: input
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            text: field.note
            opacity: field.note === "" ? 0 : 1
            visible: opacity > 0.001
            Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
        }
    }
}
