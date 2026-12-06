import QtQuick
import ".."

// One item that unfolds under whatever opens it. It brings its own gap, so put it in a
// Column without spacing.
Item {
    id: unfold
    property bool open: false
    property int gap: 8
    property bool clipOpen: true   // false: clipped only while it moves, so what sits beside the content shows
    default property alias content: inner.data

    width: parent?.width ?? 0
    // Not childrenRect: it leaves out what isn't visible yet, which depends on this height.
    readonly property real fullHeight: (inner.children[0]?.height ?? 0) + gap
    height: open ? fullHeight : 0
    visible: open || height > 0   // at once, so it can take focus
    enabled: open   // also takes the focus away, so it can't keep the keys
    clip: clipOpen || height !== fullHeight
    Behavior on height { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }

    Item {
        id: inner
        width: parent.width
        y: unfold.open ? unfold.gap : unfold.gap - 12
        opacity: unfold.open ? 1 : 0
        Behavior on y { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }
        Behavior on opacity { NumberAnimation { duration: unfold.open ? Motion.durNormal : Motion.durFast; easing.type: Motion.easeStandard } }
    }
}
