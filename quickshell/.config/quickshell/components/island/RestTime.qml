import QtQuick
import QtQuick.Shapes
import Quickshell
import ".."

// The island's time at rest: the hour filling a ring, the time, the day. The lock screen's
// island shows the same one, so locking and unlocking seem to leave the island where it is.
Row {
    id: time

    property var theme: ({})
    readonly property color fg: theme.foreground ?? Defaults.foreground
    readonly property color muted: theme.foreground_muted ?? Defaults.foregroundMuted
    readonly property color accent: theme.accent ?? Defaults.accent
    readonly property color urgent: theme.urgent ?? Defaults.urgent
    readonly property color warning: theme.warning ?? Defaults.warning
    spacing: 9

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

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
        readonly property color tone: !battery ? time.accent
            : BatteryState.plugged ? time.accent : BatteryState.low ? time.urgent : BatteryState.runningLow ? time.warning : time.fg
        readonly property color track: battery && BatteryState.low ? time.urgent : time.fg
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
            running: hourRing.battery && BatteryState.charging && time.visible && Motion.speedFactor > 0
            loops: Animation.Infinite
            NumberAnimation { target: arc; property: "breath"; to: 0.35; duration: 1300; easing.type: Easing.InOutSine }
            NumberAnimation { target: arc; property: "breath"; to: 1; duration: 1300; easing.type: Easing.InOutSine }
            onRunningChanged: if (!running) arc.breath = 1
        }
    }

    Row {
        id: hm
        anchors.verticalCenter: parent.verticalCenter
        baselineOffset: hours.baselineOffset
        Text {
            textFormat: Text.PlainText
            id: hours
            text: Qt.formatTime(clock.date, "hh")
            color: time.fg
            font.family: Type.sans
            font.pixelSize: Type.body
            font.weight: Type.strong
            font.features: { "tnum": 1 }
        }
        Text {
            textFormat: Text.PlainText
            text: ":"
            color: time.fg
            font: hours.font
        }
        Text {
            textFormat: Text.PlainText
            text: Qt.formatTime(clock.date, "mm")
            color: time.fg
            font: hours.font
        }
    }

    Text {
        textFormat: Text.PlainText
        anchors.baseline: hm.baseline
        text: Qt.formatDate(clock.date, "ddd d")
        color: time.muted
        font.family: Type.sans
        font.pixelSize: Type.body
    }
}
