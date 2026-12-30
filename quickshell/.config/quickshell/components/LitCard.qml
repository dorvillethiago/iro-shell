import QtQuick

// The light over a flat card (Lit.qml), as large as it: the rim that catches it, then the face
// inside. What it lies in has to fade as one (layer.enabled): each part fading on its own, the
// rim would shine through the face. Shared by the island and Settings, which take each other's place and must look the same.
Rectangle {
    id: rim

    required property var theme
    property color base: theme.background ?? Defaults.background     // the flat card's own colour
    property color line: theme.border ?? Defaults.border             // and its border
    property real glow: Lit.strength    // how strong the light is
    property real above: 1              // 1: from the top. 0: from the bottom, the top belonging to the screen's edge
    property real seen: height          // of its height, what isn't off the screen
    readonly property real reach: Math.min(Lit.reach, Lit.reachOn(seen))      // px: where the light ends

    readonly property bool light: theme.light ?? false
    readonly property color high: light ? "#ffffff" : Lit.mix(base, Qt.color("#ffffff"), 0.32)
    readonly property color low: light ? line : Lit.mix(base, Qt.color("#ffffff"), 0.1)
    property color lit: Lit.top(theme)
    property color ground: Lit.bottom(theme)
    Behavior on base { ColorAnimation { duration: Motion.durFast } }
    Behavior on line { ColorAnimation { duration: Motion.durFast } }
    Behavior on lit { ColorAnimation { duration: Motion.durFast } }
    Behavior on ground { ColorAnimation { duration: Motion.durFast } }

    // The colour it shows `y` px down
    function colorAt(y: real): color {
        return face.shade(Math.max(0, Math.min(face.height, y - 1)));
    }

    visible: opacity > 0
    gradient: Gradient {
        GradientStop { position: 0; color: Lit.mix(rim.low, rim.high, rim.above) }
        GradientStop { position: Math.min(0.5, 160 / Math.max(1, rim.height)); color: rim.low }
        GradientStop { position: 0.55; color: rim.low }
        GradientStop { position: 1; color: Lit.mix(rim.low, rim.light ? rim.line : rim.high, 1 - rim.above) }
    }
    Rectangle {
        id: face
        readonly property color dark: Lit.mix(rim.base, rim.ground, rim.glow * rim.above)
        // Where the light bends, from the top and from the bottom, in px: between these it is even
        readonly property var bends: {
            const bend = rim.reach * Lit.knee / Lit.reach;
            return [0, bend, rim.reach, height - rim.reach, height - bend, height].map(y => Math.max(0, Math.min(height, y))).sort((a, b) => a - b);
        }
        function place(stop: int): real { return bends[stop] / Math.max(1, height); }
        // Its colour `y` px down
        function shade(y: real): color {
            const light = rim.above * Lit.left(y, rim.reach) + (1 - rim.above) * Lit.left(height - y, rim.reach);
            return Lit.mix(dark, rim.lit, rim.glow * light);
        }
        anchors.fill: parent
        anchors.margins: 1
        radius: Math.max(0, parent.radius - 1)
        gradient: Gradient {
            GradientStop { position: face.place(0); color: face.shade(face.bends[0]) }
            GradientStop { position: face.place(1); color: face.shade(face.bends[1]) }
            GradientStop { position: face.place(2); color: face.shade(face.bends[2]) }
            GradientStop { position: face.place(3); color: face.shade(face.bends[3]) }
            GradientStop { position: face.place(4); color: face.shade(face.bends[4]) }
            GradientStop { position: face.place(5); color: face.shade(face.bends[5]) }
        }
    }
}
