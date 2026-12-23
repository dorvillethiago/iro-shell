import QtQuick

// A text field's cursor that fades instead of blinking, at the terminal's pace (kitty.conf),
// and glides after the letters, which are there at once.
// It is solid while typing, and stays solid after about 15 seconds without: a fade in the
// island redraws its whole window, the size of the screen.
//     cursorDelegate: Caret { field: input }
Item {
    id: caret
    required property TextInput field

    width: 1
    visible: field.cursorVisible

    // The field puts this item at its new place at once; the bar in it follows
    property real place: x
    Behavior on place {
        enabled: caret.visible
        NumberAnimation { duration: Motion.durInstant; easing.type: Motion.easeStandard }
    }

    // Half over the place itself, so it stays as far from the letter before as from the one after
    Rectangle {
        objectName: "caretBar"
        x: caret.place - caret.x - 1
        width: 2
        height: parent.height
        radius: 1
        color: caret.field.color
    }

    function wake(): void {
        fade.stop();
        opacity = 1;
        if (visible && Motion.durCaret > 0)
            fade.start();
    }
    onVisibleChanged: wake()
    Component.onCompleted: wake()
    Connections {
        target: caret.field
        function onCursorPositionChanged(): void { caret.wake(); }
        function onTextChanged(): void { caret.wake(); }
    }

    SequentialAnimation {
        id: fade
        loops: 12
        NumberAnimation { target: caret; property: "opacity"; to: 0; duration: Motion.durCaret; easing.type: Easing.InOutQuad }
        NumberAnimation { target: caret; property: "opacity"; to: 1; duration: Motion.durCaret; easing.type: Easing.InOutQuad }
    }
}
