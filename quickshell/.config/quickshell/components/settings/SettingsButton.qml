import QtQuick
import ".."

// A button with an icon, a label or both. A new label cross-fades and the width eases to it;
// a width set from outside stays as set. Disabled, it fades back.
Rectangle {
    id: button
    required property var theme
    property string icon: ""
    property string text: ""
    property string face: "sans"     // of the text
    property string kind: "normal"   // normal, primary (a page's main action) or danger
    signal clicked()
    readonly property int themeRadius: theme.border_radius ?? 16

    height: 28
    opacity: enabled ? 1.0 : 0.45
    Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
    implicitWidth: shownText === "" ? height : row.implicitWidth + 20
    width: implicitWidth
    Behavior on implicitWidth { enabled: button.ready; NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }

    // What the row shows: the label and icon, swapped halfway through the cross-fade.
    property string shownText: text
    property string shownIcon: icon
    property bool ready: false
    Component.onCompleted: ready = true
    onTextChanged: relabel()
    onIconChanged: relabel()
    function relabel(): void {
        if (!ready || Motion.durFast === 0) {
            shownText = text;
            shownIcon = icon;
        } else if (text !== shownText || icon !== shownIcon) {
            swap.restart();
        }
    }
    SequentialAnimation {
        id: swap
        NumberAnimation { target: row; property: "opacity"; to: 0; duration: Motion.durFast; easing.type: Motion.easeExit }
        ScriptAction {
            script: {
                button.shownText = button.text;
                button.shownIcon = button.icon;
            }
        }
        NumberAnimation { target: row; property: "opacity"; to: 1; duration: Motion.durFast; easing.type: Motion.easeStandard }
    }

    // A small spring of the row, for a change worth noticing (a star given).
    function pop(): void {
        if (Motion.durFast > 0) popAnim.restart();
    }
    SequentialAnimation {
        id: popAnim
        NumberAnimation { target: row; property: "scale"; to: 1.12; duration: Motion.durFast; easing.type: Motion.easeSnappy }
        NumberAnimation { target: row; property: "scale"; to: 1; duration: Motion.durNormal; easing.type: Motion.easeSpring; easing.overshoot: Motion.overshootSubtle }
    }
    radius: themeRadius === 0 ? 0 : Math.min(8, Math.round(themeRadius * 0.5))
    readonly property color fg: theme.foreground ?? Defaults.foreground
    readonly property color fill: kind === "primary" ? (theme.accent ?? Defaults.accent) : (theme.urgent ?? Defaults.urgent)
    readonly property color ink: kind === "normal" ? fg : (kind === "primary" ? (theme.accent_text ?? Defaults.accentText) : Defaults.accentText)
    color: kind === "normal" ? Qt.alpha(fg, mouse.pressed ? 0.20 : mouse.containsMouse ? 0.14 : 0.07)
                             : mouse.pressed ? Qt.darker(fill, 1.1) : mouse.containsMouse ? Qt.lighter(fill, 1.1) : fill
    Behavior on color { ColorAnimation { duration: Motion.durFast } }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6
        Label { theme: button.theme; face: "glyphs"; text: button.shownIcon; visible: text !== ""; color: button.ink }
        Label { theme: button.theme; face: button.face; text: button.shownText; visible: text !== ""; color: button.ink; font.weight: button.kind !== "normal" ? Type.strong : Font.Normal }
    }
    MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: button.clicked() }
}
