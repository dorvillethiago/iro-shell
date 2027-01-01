pragma ComponentBehavior: Bound

import QtQuick
import ".."

// The ring at rest: a map of this screen's workspaces, an arc each, yours in the accent. From
// the bottom up the left side, over and down the right, so the first is on the left and the last
// on the right, as in the hover card's dots. When something wants you (Calls), a dot shows in the
// middle and the arc of the workspace it comes from lights up; from another screen, or nowhere
// known, only the dot.
//
// Yours keeps its length and the others share what is left, down to dots; from `wholeFrom` on
// they join into one ring that yours is a piece of. Going to another, yours glides there, the
// arcs it passes making room.
Item {
    id: map

    property string screenName: ""
    property color fg: Defaults.foreground
    property color accent: Defaults.accent

    // niri keeps an empty workspace at the end: not counted, unless you are on it
    readonly property var workspaces: Object.values(Niri.workspaces)
        .filter(w => w.output === map.screenName && (w.is_active || w.name || w.active_window_id != null))
        .sort((a, b) => a.idx - b.idx)
    readonly property int count: workspaces.length
    readonly property int yours: workspaces.findIndex(w => w.is_active)
    readonly property bool called: Calls.any

    readonly property int lineWidth: 2
    readonly property real ringRadius: (width - lineWidth) / 2
    readonly property real yourLength: 9        // px, at least
    readonly property real gap: 4.4             // px between two arcs' middles of their round ends
    readonly property int wholeFrom: 9
    readonly property real idleAlpha: 0.22
    readonly property real origin: Math.PI / 2  // where the first begins: the bottom

    // Where they are on the way: how many, and which is yours, both in between while they change
    property real shownCount: Math.max(1, count)
    property real at: Math.max(0, yours)
    property real whole: count >= wholeFrom ? 1 : 0
    property real yoursIn: yours >= 0 ? 1 : 0
    property real calledIn: called ? 1 : 0
    Behavior on shownCount { NumberAnimation { duration: Motion.durSlow; easing.type: Motion.easeStandard } }
    Behavior on at { NumberAnimation { duration: Motion.durSlow; easing.type: Motion.easeStandard } }
    Behavior on whole { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
    Behavior on yoursIn { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
    Behavior on calledIn { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }

    // Each arc's start and length (radians, clockwise from `origin`) and how much of it is there, and yours
    function arcs(n: real, you: real): var {
        const turn = 2 * Math.PI, dot = 0.01;
        if (n <= 1) return { each: [{ start: 0, length: turn, there: 1 }], yours: { start: 0, length: turn } };
        const least = yourLength / ringRadius;
        // the first gap opens as a second workspace comes
        const space = Math.min(gap / ringRadius * Math.min(1, n - 1), (turn - least - (n - 1) * dot) / n);
        const mine = Math.max(turn / n - space, least);
        const other = (turn - mine - n * space) / (n - 1);
        const each = [];
        let a = space / 2;
        for (let k = 0; k < Math.ceil(n); k++) {
            const there = Math.min(1, n - k), near = Math.max(0, 1 - Math.abs(k - you));
            const length = there * other + near * (mine - other);
            each.push({ start: a, length: length, there: there });
            a += length + there * space;
        }
        const i = Math.min(Math.floor(you), each.length - 1), j = Math.min(i + 1, each.length - 1), f = Math.max(0, you - i);
        const mix = (p, q) => p + (q - p) * Math.min(1, f);
        const from = mix(each[i].start, each[j].start), to = mix(each[i].start + each[i].length, each[j].start + each[j].length);
        return { each: each, yours: { start: from, length: to - from } };
    }
    readonly property var drawn: arcs(shownCount, at)
    onDrawnChanged: ring.requestPaint()
    onWholeChanged: ring.requestPaint()
    onYoursInChanged: ring.requestPaint()
    onFgChanged: ring.requestPaint()
    onAccentChanged: ring.requestPaint()

    // How lit each arc is by a call
    Repeater {
        id: lights
        model: map.count
        Item {
            required property int index
            readonly property var place: map.workspaces[index] ?? null
            property real lit: place && !place.is_active && Calls.from[place.id] ? 1 : 0
            Behavior on lit { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
            onLitChanged: ring.requestPaint()
        }
    }

    Canvas {
        id: ring
        anchors.fill: parent
        renderStrategy: Canvas.Immediate
        onPaint: {
            const ctx = getContext("2d"), all = map.drawn, r = map.ringRadius, c = width / 2;
            ctx.reset();
            ctx.lineWidth = map.lineWidth;
            ctx.lineCap = "round";
            const arc = (start, length, color, alpha) => {
                if (alpha <= 0) return;
                ctx.strokeStyle = Qt.rgba(color.r, color.g, color.b, alpha);
                ctx.beginPath();
                ctx.arc(c, c, r, map.origin + start, map.origin + start + Math.min(length, 2 * Math.PI - 0.0001));
                ctx.stroke();
            };
            arc(0, 2 * Math.PI, map.fg, map.idleAlpha * map.whole);
            all.each.forEach((a, k) => {
                const under = map.yoursIn === 1 && Math.abs(k - map.at) < 0.01;     // yours covers it whole
                if (under) return;
                const idle = map.idleAlpha * (1 - map.whole), lit = lights.itemAt(k)?.lit ?? 0;
                arc(a.start, a.length, map.fg, (idle + (1 - idle) * lit) * a.there);
            });
            arc(all.yours.start, all.yours.length, map.accent, map.yoursIn);
        }
    }

    Rectangle {
        objectName: "callDot"
        anchors.centerIn: parent
        // even, as the ring: an odd one's middle is half a pixel off, and it showed
        width: 6
        height: 6
        radius: 3
        color: map.fg
        opacity: map.calledIn
        scale: 0.4 + 0.6 * map.calledIn
        visible: opacity > 0
    }
}
