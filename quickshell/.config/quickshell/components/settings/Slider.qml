import QtQuick
import ".."

// A value to drag. `moved` follows the mouse, `chosen` comes once when it is let go.
// The fill starts at `origin`, so a value around zero fills to either side. `mark` shows a place
// on the track (as 100% on a volume that goes further), `muted` grays it, and with a `wheelStep`
// the wheel sends `stepped` (without one the wheel scrolls the page).
Item {
    id: slider
    required property var theme
    property real from: 0
    property real to: 1
    property real origin: from
    property real step: 0.1
    property real value: 0
    property real mark: NaN
    property bool muted: false
    property real wheelStep: 0
    property bool dragging: false
    property real draft: 0
    readonly property real shown: dragging ? draft : value
    signal moved(real value)
    signal chosen(real value)
    signal stepped(real delta)

    readonly property bool square: (theme.border_radius ?? 16) === 0
    // An amount: the theme's support color (amounts and counts take it; chosen and active things the accent)
    readonly property color accent: muted ? (theme.foreground_muted ?? Defaults.foregroundMuted) : (theme.support_color ?? theme.accent ?? Defaults.accent)
    readonly property color fg: theme.foreground ?? Defaults.foreground
    readonly property int knobSize: 16

    width: parent?.width ?? 0
    height: 28

    function snap(v): real {
        const steps = Math.round((Math.max(from, Math.min(to, v)) - from) / step);
        return Math.min(to, Number((from + steps * step).toFixed(4)));
    }
    function place(v): real {
        return (width - knobSize) * Math.max(0, Math.min(1, (v - from) / (to - from))) + knobSize / 2;
    }

    // One step by the keys (KeyNav), chosen at once
    function nudge(by: int): void {
        const v = snap(value + by * step);
        if (v === value) return;
        moved(v);
        chosen(v);
    }

    Rectangle {
        id: track
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: 4
        radius: slider.square ? 0 : 2
        color: Qt.alpha(slider.fg, mouse.containsMouse || slider.dragging ? 0.16 : 0.10)
        Behavior on color { ColorAnimation { duration: Motion.durFast } }

        Rectangle {
            readonly property real start: slider.origin === slider.from ? 0 : slider.place(slider.origin)
            readonly property real end: knob.x + knob.width / 2
            x: Math.min(start, end)
            width: Math.abs(end - start)
            height: parent.height
            radius: parent.radius
            color: slider.accent
            Behavior on color { ColorAnimation { duration: Motion.durFast } }
        }
        // Where the fill starts, when that isn't the end of the track
        Rectangle {
            visible: slider.origin !== slider.from
            x: slider.place(slider.origin) - 1
            anchors.verticalCenter: parent.verticalCenter
            width: 2
            height: 10
            radius: slider.square ? 0 : 1
            color: Qt.alpha(slider.fg, 0.30)
        }
        Rectangle {
            id: markTick
            readonly property bool inside: !isNaN(slider.mark) && slider.mark > slider.from && slider.mark < slider.to
            x: inside ? slider.place(slider.mark) - 1 : x
            anchors.verticalCenter: parent.verticalCenter
            width: 2
            height: 10
            radius: slider.square ? 0 : 1
            color: Qt.alpha(slider.fg, 0.30)
            opacity: inside ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
        }
    }

    Rectangle {
        id: halo
        anchors.centerIn: knob
        width: 28
        height: 28
        radius: slider.square ? 0 : 14
        color: Qt.alpha(slider.accent, 0.18)
        scale: slider.dragging ? 1 : mouse.containsMouse ? 0.85 : 0.5
        opacity: slider.dragging || mouse.containsMouse ? 1 : 0
        Behavior on scale { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeSpring; easing.overshoot: Motion.overshootBounce } }
        Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
    }
    Rectangle {
        id: knob
        anchors.verticalCenter: parent.verticalCenter
        width: slider.knobSize
        height: slider.knobSize
        radius: slider.square ? 0 : slider.knobSize / 2
        color: slider.accent
        Behavior on color { ColorAnimation { duration: Motion.durFast } }
        border.width: 3
        border.color: slider.theme.surface ?? Defaults.surface
        x: slider.place(slider.shown) - width / 2
        scale: slider.dragging ? 1.12 : 1
        Behavior on x { enabled: !slider.dragging; NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
        Behavior on scale { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeSpring; easing.overshoot: Motion.overshootBounce } }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        preventStealing: true   // the page scrolls otherwise
        cursorShape: Qt.PointingHandCursor
        function follow(x): void {
            const v = slider.snap(slider.from + (slider.to - slider.from) * (x - slider.knobSize / 2) / (width - slider.knobSize));
            if (slider.dragging && v === slider.draft) return;
            slider.draft = v;
            slider.moved(v);
        }
        onPressed: event => { follow(event.x); slider.dragging = true; }
        onPositionChanged: event => { if (pressed) follow(event.x); }
        onReleased: {
            slider.chosen(slider.draft);
            slider.dragging = false;   // after, so the knob doesn't go back to the old value first
        }
        onCanceled: slider.dragging = false
        onWheel: wheel => {
            if (slider.wheelStep <= 0 || wheel.angleDelta.y === 0) {
                wheel.accepted = false;
                return;
            }
            slider.stepped(wheel.angleDelta.y > 0 ? slider.wheelStep : -slider.wheelStep);
        }
    }
}
