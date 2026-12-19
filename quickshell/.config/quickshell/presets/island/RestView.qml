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

    // The bars, cava's way, on every frame while they show. One gain for all of them, lowered
    // at once when one would pass the top and raised slowly otherwise, so the loudest moment
    // reaches the top and the rest stay in proportion. A bar jumps up at once and falls like a
    // dropped ball, slowly at first and faster after.
    property var shown: [0, 0, 0, 0, 0, 0]
    property var peaks: [0, 0, 0, 0, 0, 0]
    property var falling: [0, 0, 0, 0, 0, 0]       // s since each bar's last peak
    property real gain: 1
    property bool settled: false                   // the gain has reached the music once
    FrameAnimation {
        running: rest.playing && rest.visible
        onTriggered: {
            const dt = Math.min(frameTime, 0.05), raw = AudioSpectrum.bars;
            const shown = rest.shown.slice(), peaks = rest.peaks.slice(), falling = rest.falling.slice();
            let over = false, heard = false;
            for (let i = 0; i < 6; i++) {
                const v = (raw[i] ?? 0) * rest.gain;
                if (v > 0) heard = true;
                if (v >= shown[i]) {
                    peaks[i] = v;
                    falling[i] = 0;
                    shown[i] = v;
                } else {
                    falling[i] += dt;
                    shown[i] = Math.max(v, peaks[i] * (1 - 9 * falling[i] * falling[i]), 0);
                }
                if (shown[i] > 1) {
                    over = true;
                    shown[i] = 1;
                }
            }
            if (over) {
                rest.gain *= 1 - 1.3 * dt;
                rest.settled = true;
            } else if (heard) {
                rest.gain *= 1 + (rest.settled ? 0.07 : 6) * dt;
            }
            rest.shown = shown;
            rest.peaks = peaks;
            rest.falling = falling;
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
        // The bars, bass to treble, each in a slot of its own and grown from the middle on
        // whole pixels, so none ever moves sideways or blurs; a quiet bar is faint, a loud one full
        Item {
            anchors.verticalCenter: parent.verticalCenter
            width: 6 * 2 + 5 * 3
            height: 16
            Repeater {
                model: 6
                Rectangle {
                    required property int index
                    readonly property real level: rest.shown[index] ?? 0
                    x: index * 5
                    width: 2
                    height: Math.max(2, Math.round(level * 7) * 2)
                    y: (16 - height) / 2
                    radius: rest.rr(1)
                    color: rest.accent
                    opacity: 0.55 + 0.45 * level
                }
            }
        }
    }
}
