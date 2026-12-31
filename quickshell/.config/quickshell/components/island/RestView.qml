pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import QtQuick.Shapes
import ".."

// The island at rest: the time (the hour filling a ring, the day beside it), always. While music
// plays, the ring and the time make room for its line between them. Which song it is, a new one
// says as it starts (MomentView), and the hover card at any time.
Item {
    id: rest

    property var theme: ({})
    property bool playing: MediaState.isPlaying     // set by the tests
    readonly property color fg: theme.foreground ?? Defaults.foreground
    readonly property color muted: theme.foreground_muted ?? Defaults.foregroundMuted
    // The theme's own accent: the music's line, the hour ring
    readonly property color accent: theme.accent ?? Defaults.accent
    readonly property color urgent: theme.urgent ?? Defaults.urgent
    readonly property color warning: theme.warning ?? Defaults.warning

    // The line: a short, scrolling history of one smooth signal. The left end, at the
    // ring, is now, the right end travelTime ago, so each beat comes out of the ring as a wiggle,
    // runs right and is gone before the time; between beats the line rests almost flat. Nothing
    // moves on its own: all of it comes from the sound.
    // The signal, once a frame, on elapsed time (the same at 60 and 144 Hz):
    //   bass and mids mixed -> divided by their recent peak -> raised to beatEmphasis (hits stand
    //   out, steady sound stays low) -> smoothed twice -> softly limited -> times a steady
    //   oscillation of wobbleRate (its speed never changes, only its height) -> into the history.
    readonly property real travelTime: 0.7      // s from the left end to the right
    readonly property real wobbleRate: 3.5      // wiggles a second
    readonly property real secondSmoothing: 0.04   // s, both ways: rounds the start of each hit
    readonly property real beatEmphasis: 1.5    // on the rise above lately: a cube crushed all but the biggest hits
    readonly property real bassShare: 0.8       // of the mix; the mids have the rest
    readonly property real riseTime: 0.035      // s, the first smoothing going up
    readonly property real fallTime: 0.25       // s, and coming down
    readonly property real peakFall: 4          // s for the recent peak to fall away
    readonly property real peakFloor: 0.004     // so silence isn't made loud
    // A beat is how far the sound rises above what it has been doing lately: a held bass (a
    // drop's long sub) becomes the new normal and settles to the ripple floor, hits show on top
    readonly property real baselineTime: 1.5    // s the "lately" is
    readonly property real riseRoom: 0.35       // of the peak, the least room a rise is measured in (a held sound isn't made jumpy)
    readonly property real edgeFade: 0.18       // of the width at each end, eased to the middle
    readonly property real maxHeight: 0.65      // of the half height the tallest wiggle reaches
    // Between beats, while sound plays, never a flat bar: a faint ripple at least, from the sound's
    // steady level (gone in silence), and the line dims until beats come back
    // The bass sets the line's pace, the whole picture at once like a tape: with none (a build-up)
    // it winds down, and when it comes back (the drop) it picks up at once. travelTime and
    // wobbleRate are at 1x.
    readonly property real slowest: 0.55        // x, with no bass
    readonly property real fastest: 1           // x, with the bass there: the pace it was made for
    readonly property real bassPeakFall: 10     // s: long, so a build-up's risers don't come to count as bass
    readonly property real speedUp: 0.08        // s to pick up when the bass comes back
    readonly property real slowDown: 0.4        // s to wind down once it goes
    readonly property real bassHold: 0.15       // s a kick counts as bass still there (the gap between kicks)
    readonly property real bassFrom: 0.2        // of the bass's recent peak: below this, no bass
    readonly property real bassFull: 0.55       // and from this, all of it
    readonly property real bassFloor: 0.008     // the least that peak can be: faint bass isn't made strong
    // The drop: the bass coming back after it was gone gets a push, as big as the absence was
    // long (a build-up, a lot; a gap, a little; steady bass, none), fading out after
    readonly property real dropPace: 0.4        // x added to the pace at most
    readonly property real dropHeight: 0.35     // of the wiggle added at most
    readonly property real dropFade: 0.5        // s for the push to fade
    readonly property real absenceBuild: 0.8    // s of no bass for the absence to build up
    readonly property real absenceGrace: 0.4    // absence below this is the gap between kicks: no push
    // A snare (or a clap): a crack in its band rising above what that band has been doing
    // lately, which adds to the wiggle like a smaller second beat
    readonly property real snareTick: 0.55      // of the wiggle a full snare adds
    readonly property real snareLatelyTime: 0.6 // s its band's "lately" is
    readonly property real snareFloor: 0.0005   // the least its peak can be (the band is far quieter than the bass)
    readonly property real rippleFloor: 0.3     // of the full wiggle, while there is sound
    readonly property real silentRipple: 0.2    // and while it plays in silence (a song's first second): never a bar
    readonly property real quietOpacity: 0.55   // the line in a break with no beats; full while beats come
    readonly property real dimAfter: 2.5        // s for the line to dim once beats stop (a verse's soft ones keep it lit)
    readonly property real litBy: 3             // how little beat lights it fully
    readonly property int waveWidth: 64
    readonly property int waveHeight: 20
    property real flowed: 0         // s the line has run
    property real peak: 0
    property real lately: 0         // the sound lately (its baseline)
    property real first: 0          // after the first smoothing
    property real second: 0         // after the second
    property real steady: 0         // the sound against its peak, eased: is there any
    property real bassPeak: 0
    property real bassHere: 0       // is there bass: up at a kick, held through the gap to the next
    property real speed: 1          // the line's pace, x
    property real bassThere: 0      // how much the bass counts as there, 0 to 1
    property real absence: 0        // how long the bass has been gone, 0 to 1
    property real snarePeak: 0
    property real snareLately: 0
    property real snare: 0          // a snare now, 0 to 1: up at once, down in about a sixth of a second
    property real drop: 0           // the push now, 0 to 1
    property real beat: 0           // after the limit: how strong a beat is now
    property real lineHeight: 0     // the wiggle's height now, the beat's or the floor's
    readonly property real lit: quietOpacity + (1 - quietOpacity) * Math.min(1, glow * litBy)
    property real glow: 0           // the beats, eased slowly down: how lit the line is
    property var history: []        // [{t, v}], oldest first
    property var wave: []           // the line's points, along its middle
    readonly property real lineWidth: 2
    // Nothing left to show: the history it draws is flat too, not only the signal now (a pause
    // stopped it while the last 0.7 s still held a fading wiggle, frozen on the screen)
    property bool flat: true
    // On a laptop's battery the line goes: it redraws the island every frame
    readonly property bool lineWanted: playing && !BatteryState.onBattery
    // Its room, 0 to 1, between the ring and the time. It opens first and the line comes in; when
    // the line goes it fades first, or the time would run over it.
    readonly property bool roomy: lineWanted || lineIn.k > 0.01
    readonly property int roomWidth: waveWidth + lineWidth + time.spacing
    property real room: 0
    Component.onCompleted: room = roomy ? 1 : 0
    // The island takes its new size at the same moment (IslandShape.resize): the same time and
    // curve here, so its edges and what it holds move as one
    onRoomyChanged: {
        making.stop();
        making.to = roomy ? 1 : 0;
        making.duration = roomy ? Motion.durSlow + 100 : Motion.durNormal + 60;
        making.easing.overshoot = roomy ? Motion.overshootShape : Motion.overshootShape / 2;
        making.start();
    }
    NumberAnimation { id: making; target: rest; property: "room"; easing.type: Motion.easeSpring }
    Stagger { id: lineIn; shown: rest.lineWanted; delay: 120 }
    FrameAnimation {
        // runs on after a pause until the line has settled flat, so the next song starts afresh
        running: rest.visible && (rest.lineWanted || lineIn.k > 0 || (!rest.flat && !BatteryState.onBattery))
        onTriggered: {
            const dt = Math.min(frameTime, 0.05);
            // the pace, from the bass alone against its own recent peak
            const bass = rest.playing ? AudioSpectrum.bass : 0;
            rest.bassPeak = Math.max(bass, rest.bassPeak * Math.exp(-dt / rest.bassPeakFall), rest.bassFloor);
            const kick = Math.min(1, bass / rest.bassPeak);
            rest.bassHere += (kick - rest.bassHere) * (1 - Math.exp(-dt / (kick > rest.bassHere ? 0.03 : rest.bassHold)));
            const present = Math.max(0, Math.min(1, (rest.bassHere - rest.bassFrom) / (rest.bassFull - rest.bassFrom)));
            rest.bassThere = present;
            // the drop: absence builds while there is no bass and goes once it is back, a little
            // after, so the bass coming back meets it still there
            rest.absence += ((1 - present) - rest.absence) * (1 - Math.exp(-dt / (present < 0.5 ? rest.absenceBuild : 0.25)));
            const owed = Math.max(0, (rest.absence - rest.absenceGrace) / (1 - rest.absenceGrace));
            rest.drop = Math.max(rest.drop * Math.exp(-dt / rest.dropFade), present * owed);
            const want = rest.slowest + (rest.fastest - rest.slowest) * present * present * (3 - 2 * present)
                       + rest.dropPace * rest.drop;
            rest.speed += (want - rest.speed) * (1 - Math.exp(-dt / (want > rest.speed ? rest.speedUp : rest.slowDown)));
            // the line runs on its own clock, at that pace: its history and its wiggle alike
            const now = rest.flowed + dt * rest.speed;
            rest.flowed = now;
            // 1-2: the mix, against its recent peak
            const x = rest.playing ? rest.bassShare * AudioSpectrum.bass + (1 - rest.bassShare) * AudioSpectrum.mids : 0;
            rest.peak = Math.max(x, rest.peak * Math.exp(-dt / rest.peakFall), rest.peakFloor);
            // 3: beats stand out
            rest.lately += (x - rest.lately) * (1 - Math.exp(-dt / rest.baselineTime));
            const rise = Math.max(0, x - rest.lately) / Math.max(rest.peak - rest.lately, rest.riseRoom * rest.peak);
            const e = Math.pow(Math.min(1, rise), rest.beatEmphasis);
            // 4: smoothed twice
            rest.first += (e - rest.first) * (1 - Math.exp(-dt / (e > rest.first ? rest.riseTime : rest.fallTime)));
            rest.second += (rest.first - rest.second) * (1 - Math.exp(-dt / rest.secondSmoothing));
            // 5: the top squashed, not clipped
            const limited = Math.tanh(1.6 * rest.second) / Math.tanh(1.6);
            // between beats, a ripple while there is sound; lit by the beats, dimming without them
            rest.steady += (Math.min(1, x / rest.peak) - rest.steady) * (1 - Math.exp(-dt / 0.4));
            // silence dims it at once; a break between beats, slowly
            const silent = rest.steady < 0.05;
            rest.glow += (limited - rest.glow) * (1 - Math.exp(-dt / (limited > rest.glow ? 0.08 : silent ? 0.25 : rest.dimAfter)));
            rest.beat = limited;
            // the snare: its band's rise above its own lately
            const crack = rest.playing ? AudioSpectrum.snare : 0;
            rest.snarePeak = Math.max(crack, rest.snarePeak * Math.exp(-dt / rest.peakFall), rest.snareFloor);
            rest.snareLately += (crack - rest.snareLately) * (1 - Math.exp(-dt / rest.snareLatelyTime));
            const snap = Math.min(1, Math.max(0, crack - rest.snareLately)
                         / Math.max(rest.snarePeak - rest.snareLately, rest.riseRoom * rest.snarePeak));
            rest.snare += (snap - rest.snare) * (1 - Math.exp(-dt / (snap > rest.snare ? 0.015 : 0.15)));
            const height = Math.max(Math.min(1.4, limited + rest.snareTick * rest.snare), rest.rippleFloor * Math.min(1, rest.steady * 4),
                                    rest.playing ? rest.silentRipple : 0) * (1 + rest.dropHeight * rest.drop);
            rest.lineHeight = height;
            // 6: a steady wiggle
            const v = height * Math.sin(2 * Math.PI * rest.wobbleRate * now);
            // 7: kept for travelTime and a little more
            const h = rest.history;
            h.push({ t: now, v: v });
            while (h.length > 2 && h[1].t < now - rest.travelTime - 0.05)
                h.shift();
            // drawn: x is a moment in the past, its value found between the two kept around it
            const pts = [], n = 48, w = rest.waveWidth, mid = rest.waveHeight / 2;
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
                pts.push(Qt.point(u * w, mid - amp * fade * y));
            }
            rest.wave = pts;
            rest.flat = rest.second < 0.002 && rest.steady < 0.002 && h.every(k => Math.abs(k.v) < 0.002);
            if (rest.flowed > 100000) {     // keep the clock's numbers small
                for (const k of h) k.t -= 100000;
                rest.flowed -= 100000;
            }
        }
    }

    // Where it is going, not where `room` is: the island eases there itself
    implicitWidth: hourRing.width + hm.implicitWidth + date.implicitWidth + 2 * time.spacing + (roomy ? roomWidth : 0)
    implicitHeight: 20

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    // The time: the hour filling a ring, the time, the day
    Row {
        id: time
        objectName: "restTime"
        anchors.centerIn: parent
        anchors.alignWhenCentered: !making.running      // whole pixels would shake it on the way
        spacing: 9

        // The ring, and after it the room for the line
        Item {
            width: hourRing.width + rest.room * rest.roomWidth
            height: rest.waveHeight

            Shape {
                id: hourRing
                anchors.verticalCenter: parent.verticalCenter
                width: 14
                height: 14
                preferredRendererType: Shape.CurveRenderer
                // On a laptop the ring is the battery: plain on battery, the urgent colour when low,
                // the accent breathing slowly on the charger.
                // Elsewhere, how far through the hour; back to empty at its turn without running backwards
                readonly property bool battery: BatteryState.present
                readonly property color tone: !battery ? rest.accent
                    : BatteryState.plugged ? rest.accent : BatteryState.low ? rest.urgent : BatteryState.runningLow ? rest.warning : rest.fg
                readonly property color track: battery && BatteryState.low ? rest.urgent : rest.fg
                property real sweep: battery ? BatteryState.percent / 100 * 360 : clock.date.getMinutes() / 60 * 360
                Behavior on sweep {
                    enabled: hourRing.battery || hourRing.sweep > 0
                    NumberAnimation { duration: Motion.durSlow; easing.type: Motion.easeStandard }
                }
                ShapePath {
                    strokeColor: Qt.rgba(hourRing.track.r, hourRing.track.g, hourRing.track.b, hourRing.battery && BatteryState.low ? 0.3 : 0.15)
                    strokeWidth: 2
                    fillColor: "transparent"
                    PathAngleArc { centerX: 7; centerY: 7; radiusX: 6; radiusY: 6; startAngle: 0; sweepAngle: 360 }
                }
                ShapePath {
                    id: arc
                    property real breath: 1
                    // the colour fades on its own; the breath dims it on top (a fade on the stroke
                    // itself restarted with every breath and never arrived)
                    property color shown: hourRing.tone
                    Behavior on shown { ColorAnimation { duration: Motion.durNormal } }
                    strokeColor: Qt.rgba(shown.r, shown.g, shown.b, breath)
                    strokeWidth: 2
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    PathAngleArc { centerX: 7; centerY: 7; radiusX: 6; radiusY: 6; startAngle: -90; sweepAngle: Math.max(0.01, hourRing.sweep) }
                }
                SequentialAnimation {
                    running: hourRing.battery && BatteryState.charging && rest.visible && Motion.speedFactor > 0
                    loops: Animation.Infinite
                    NumberAnimation { target: arc; property: "breath"; to: 0.35; duration: 1300; easing.type: Easing.InOutSine }
                    NumberAnimation { target: arc; property: "breath"; to: 1; duration: 1300; easing.type: Easing.InOutSine }
                    onRunningChanged: if (!running) arc.breath = 1
                }
            }

            // The line: bright where it is now (at the ring), fading into the past like a trail.
            // A small canvas stroked with a gradient: a filled band through Shape's curve renderer,
            // worked out again every frame, cost about three times as much
            Canvas {
                id: lineCanvas
                objectName: "restLine"
                anchors.verticalCenter: parent.verticalCenter
                width: rest.waveWidth + rest.lineWidth
                height: rest.waveHeight
                x: hourRing.width + (parent.width - hourRing.width + time.spacing - width) / 2     // the middle of its room
                visible: opacity > 0
                opacity: rest.lit * lineIn.k
                renderStrategy: Canvas.Immediate
                onPaint: {
                    const ctx = getContext("2d"), pts = rest.wave, c = rest.accent;
                    ctx.reset();
                    ctx.translate(rest.lineWidth, 0);     // room for its round end
                    if (pts.length < 2) return;
                    const grad = ctx.createLinearGradient(0, 0, rest.waveWidth, 0);
                    grad.addColorStop(0, Qt.rgba(c.r, c.g, c.b, 1));
                    grad.addColorStop(0.55, Qt.rgba(c.r, c.g, c.b, 0.55));
                    grad.addColorStop(1, Qt.rgba(c.r, c.g, c.b, 0.08));
                    ctx.strokeStyle = grad;
                    ctx.lineWidth = rest.lineWidth;
                    ctx.lineCap = "round";
                    ctx.lineJoin = "round";
                    ctx.beginPath();
                    ctx.moveTo(pts[0].x, pts[0].y);
                    for (let i = 1; i < pts.length; i++)
                        ctx.lineTo(pts[i].x, pts[i].y);
                    ctx.stroke();
                }
                Connections {
                    target: rest
                    function onWaveChanged() { lineCanvas.requestPaint(); }
                }
            }
        }

        Row {
            id: hm
            anchors.verticalCenter: parent.verticalCenter
            baselineOffset: hours.baselineOffset
            Text {
                textFormat: Text.PlainText
                id: hours
                text: UserSettings.clockTime(clock.date).split(":")[0]
                color: rest.fg
                font.family: Type.sans
                font.pixelSize: Type.body
                font.weight: Type.strong
                font.features: { "tnum": 1 }
            }
            Text {
                textFormat: Text.PlainText
                text: ":"
                color: rest.fg
                font: hours.font
            }
            Text {
                textFormat: Text.PlainText
                text: Qt.formatTime(clock.date, "mm")
                color: rest.fg
                font: hours.font
            }
            Text {
                textFormat: Text.PlainText
                objectName: "restHalf"
                anchors.baseline: hours.baseline
                leftPadding: 4
                visible: text !== ""
                text: UserSettings.clockHalf(clock.date)
                color: rest.muted
                font.family: Type.sans
                font.pixelSize: Type.body
            }
        }

        Text {
            id: date
            textFormat: Text.PlainText
            anchors.baseline: hm.baseline
            text: Qt.formatDate(clock.date, "ddd d")
            color: rest.muted
            font.family: Type.sans
            font.pixelSize: Type.body
        }
    }
}
