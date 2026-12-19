pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import QtQuick.Shapes
import "../../components"

// The island at rest: one thing only. The time (the hour filling a ring, the day beside it);
// while music plays, what plays instead (its cover, its title, the sound as bars). One leaves at
// once, the other comes in once the island has nearly taken its size.
Item {
    id: rest

    property var theme: ({})
    // The theme's corners at 0: every corner here square, not only the big ones
    readonly property bool square: (theme.container_radius ?? 16) === 0
    function rr(r: real): real { return square ? 0 : r; }

    property bool playing: MediaState.isPlaying     // set by the tests
    readonly property color fg: theme.foreground ?? Defaults.foreground
    readonly property color muted: theme.foreground_muted ?? Defaults.foregroundMuted
    readonly property color accent: theme.support_color ?? theme.accent ?? Defaults.accent
    readonly property Item current: playing ? music : time

    // The line: a short, scrolling history of one smooth signal. The right end is now, the left
    // end travelTime ago, so each beat enters on the right as a wiggle, runs left and leaves; between
    // beats the line rests almost flat. Nothing moves on its own: all of it comes from the sound.
    // The signal, once a frame, on elapsed time (the same at 60 and 144 Hz):
    //   bass and mids mixed -> divided by their recent peak -> raised to beatEmphasis (hits stand
    //   out, steady sound stays low) -> smoothed twice -> softly limited -> times a steady
    //   oscillation of wobbleRate (its speed never changes, only its height) -> into the history.
    readonly property real travelTime: 0.7      // s from the right end to the left
    readonly property real wobbleRate: 3        // wiggles a second
    readonly property real secondSmoothing: 0.06   // s, both ways: rounds the start of each hit
    readonly property real beatEmphasis: 3
    readonly property real bassShare: 0.8       // of the mix; the mids have the rest
    readonly property real riseTime: 0.06       // s, the first smoothing going up
    readonly property real fallTime: 0.25       // s, and coming down
    readonly property real peakFall: 4          // s for the recent peak to fall away
    readonly property real peakFloor: 0.004     // so silence isn't made loud
    readonly property real edgeFade: 0.18       // of the width at each end, eased to the middle
    readonly property real maxHeight: 0.65      // of the half height the tallest wiggle reaches
    readonly property int waveWidth: 64
    readonly property int waveHeight: 20
    property real flowed: 0         // s the line has run
    property real peak: 0
    property real first: 0          // after the first smoothing
    property real second: 0         // after the second
    property var history: []        // [{t, v}], oldest first
    property var wave: []           // the line's points
    readonly property bool flat: second < 0.002
    FrameAnimation {
        // runs on after a pause until the line has settled flat, and while it fades out
        running: rest.visible && (rest.playing || music.visible || !rest.flat)
        onTriggered: {
            const dt = Math.min(frameTime, 0.05);
            const now = rest.flowed + dt;
            rest.flowed = now;
            // 1-2: the mix, against its recent peak
            const x = rest.playing ? rest.bassShare * AudioSpectrum.bass + (1 - rest.bassShare) * AudioSpectrum.mids : 0;
            rest.peak = Math.max(x, rest.peak * Math.exp(-dt / rest.peakFall), rest.peakFloor);
            // 3: beats stand out
            const e = Math.pow(Math.min(1, x / rest.peak), rest.beatEmphasis);
            // 4: smoothed twice
            rest.first += (e - rest.first) * (1 - Math.exp(-dt / (e > rest.first ? rest.riseTime : rest.fallTime)));
            rest.second += (rest.first - rest.second) * (1 - Math.exp(-dt / rest.secondSmoothing));
            // 5: the top squashed, not clipped
            const limited = Math.tanh(1.6 * rest.second) / Math.tanh(1.6);
            // 6: a steady wiggle
            const v = limited * Math.sin(2 * Math.PI * rest.wobbleRate * now);
            // 7: kept for travelTime and a little more
            const h = rest.history;
            h.push({ t: now, v: v });
            while (h.length > 2 && h[1].t < now - rest.travelTime - 0.05)
                h.shift();
            // drawn: x is a moment in the past, its value found between the two kept around it
            const pts = [], n = 72, w = rest.waveWidth, mid = rest.waveHeight / 2;
            const amp = (mid - 2) * rest.maxHeight;
            let j = h.length - 1;
            for (let i = 0; i < n; i++) {
                const u = i / (n - 1), at = now - u * rest.travelTime;
                while (j > 0 && h[j - 1].t > at) j--;
                let y = 0;
                if (j > 0 && h[j].t >= at) {
                    const a = h[j - 1], b = h[j];
                    y = a.v + (b.v - a.v) * ((at - a.t) / Math.max(1e-6, b.t - a.t));
                } else if (j === 0 && h[0].t <= at) {
                    y = h[0].v;
                }
                const edge = Math.min(u, 1 - u) / rest.edgeFade;
                const fade = edge >= 1 ? 1 : edge * edge * (3 - 2 * edge);
                pts.push(Qt.point((1 - u) * w, mid - amp * fade * y));
            }
            rest.wave = pts;
            if (rest.flowed > 100000) {     // keep the clock's numbers small
                for (const k of h) k.t -= 100000;
                rest.flowed -= 100000;
            }
        }
    }

    implicitWidth: current.implicitWidth
    implicitHeight: 20

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    // The time: the hour filling a ring, the time (its colon breathing), the day
    Row {
        id: time
        objectName: "restTime"
        anchors.centerIn: parent
        opacity: timeIn.k
        visible: opacity > 0.01
        Stagger { id: timeIn; shown: !rest.playing; delay: 120 }
        spacing: 9

        Shape {
            id: hourRing
            anchors.verticalCenter: parent.verticalCenter
            width: 14
            height: 14
            preferredRendererType: Shape.CurveRenderer
            // How far through the hour; back to empty at its turn without running backwards
            property real sweep: clock.date.getMinutes() / 60 * 360
            Behavior on sweep {
                enabled: hourRing.sweep > 0
                NumberAnimation { duration: Motion.durSlow; easing.type: Motion.easeStandard }
            }
            ShapePath {
                strokeColor: Qt.rgba(rest.fg.r, rest.fg.g, rest.fg.b, 0.15)
                strokeWidth: 2
                fillColor: "transparent"
                PathAngleArc { centerX: 7; centerY: 7; radiusX: 6; radiusY: 6; startAngle: 0; sweepAngle: 360 }
            }
            ShapePath {
                strokeColor: rest.accent
                strokeWidth: 2
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathAngleArc { centerX: 7; centerY: 7; radiusX: 6; radiusY: 6; startAngle: -90; sweepAngle: Math.max(0.01, hourRing.sweep) }
            }
        }

        Row {
            id: hm
            anchors.verticalCenter: parent.verticalCenter
            baselineOffset: hours.baselineOffset
            Text {
                id: hours
                text: Qt.formatTime(clock.date, "hh")
                color: rest.fg
                font.family: Type.sans
                font.pixelSize: Type.body
                font.weight: Type.strong
                font.features: { "tnum": 1 }
            }
            Text {
                id: colon
                text: ":"
                color: rest.fg
                font: hours.font
                // Slowly in and out, as long as it shows
                SequentialAnimation on opacity {
                    running: time.visible && Motion.durNormal > 0
                    loops: Animation.Infinite
                    onRunningChanged: if (!running) colon.opacity = 1
                    NumberAnimation { to: 0.3; duration: 1000; easing.type: Motion.easeInOut }
                    NumberAnimation { to: 1; duration: 1000; easing.type: Motion.easeInOut }
                }
            }
            Text {
                text: Qt.formatTime(clock.date, "mm")
                color: rest.fg
                font: hours.font
            }
        }

        Text {
            anchors.baseline: hm.baseline
            text: Qt.formatDate(clock.date, "ddd d")
            color: rest.muted
            font.family: Type.sans
            font.pixelSize: Type.body
        }
    }

    Row {
        id: music
        objectName: "restMusic"
        anchors.centerIn: parent
        opacity: musicIn.k
        visible: opacity > 0.01
        Stagger { id: musicIn; shown: rest.playing; delay: 120 }
        spacing: 8
        RoundedPicture {
            anchors.verticalCenter: parent.verticalCenter
            width: 18
            height: 18
            radius: rest.rr(5)
            color: Qt.rgba(rest.muted.r, rest.muted.g, rest.muted.b, 0.25)
            source: MediaState.artUrl
            sourceWidth: 64
            tint: rest.accent
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 180)
            elide: Text.ElideRight
            text: MediaState.title
            color: rest.fg
            font.family: Type.sans
            font.pixelSize: Type.body
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: text !== ""
            width: Math.min(implicitWidth, 120)
            elide: Text.ElideRight
            text: MediaState.artist
            color: rest.muted
            font.family: Type.sans
            font.pixelSize: Type.body
        }
        // The line
        Shape {
            anchors.verticalCenter: parent.verticalCenter
            width: rest.waveWidth
            height: rest.waveHeight
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: rest.accent
                strokeWidth: 2
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                PathPolyline { path: rest.wave }
            }
        }
    }
}
