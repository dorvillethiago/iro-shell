import QtQuick
import QtQuick.Shapes
import ".."

// A laptop's battery, small: filled as far as its charge. Plain on battery, the warning color
// running low, red when low; on the charger the accent, with a bolt.
Item {
    id: icon

    property color fg: Defaults.foreground
    property color accent: Defaults.accent
    property color warning: Defaults.warning
    property color urgent: Defaults.urgent
    property color behind: Defaults.background      // what it lies on: the bolt's outline
    readonly property color tone: BatteryState.plugged ? accent : BatteryState.low ? urgent : BatteryState.runningLow ? warning : fg
    property color shown: tone
    Behavior on shown { ColorAnimation { duration: Motion.durNormal } }
    readonly property color faint: Qt.rgba(shown.r, shown.g, shown.b, 0.45)
    readonly property alias fill: charge.width
    readonly property real room: shell.width - 5     // the fill of a full one

    width: 23
    height: 11

    Rectangle {
        id: shell
        width: 20
        height: parent.height
        radius: 3
        color: "transparent"
        border.width: 1
        border.color: icon.faint
        Rectangle {
            id: charge
            x: 2.5
            y: 2.5
            // never quite empty: a sliver is still a battery
            width: Math.max(1.5, icon.room * BatteryState.percent / 100)
            height: parent.height - 5
            radius: 1.5
            color: icon.shown
            Behavior on width { NumberAnimation { duration: Motion.durSlow; easing.type: Motion.easeStandard } }
        }
    }
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        x: 21
        width: 2
        height: 4
        radius: 1
        color: icon.faint
    }
    Shape {
        id: bolt
        objectName: "batteryBolt"
        property real on: BatteryState.plugged ? 1 : 0
        Behavior on on { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
        x: 5
        y: -1
        width: 10
        height: 13
        opacity: on
        visible: opacity > 0
        preferredRendererType: Shape.CurveRenderer
        // its outline first, in what the icon lies on, then the bolt
        ShapePath {
            strokeColor: icon.behind
            strokeWidth: 2.5
            joinStyle: ShapePath.RoundJoin
            fillColor: icon.behind
            PathSvg { path: "M6.2 0.8L1.6 7.2H4.6L3.6 12.2L8.4 5.6H5.4Z" }
        }
        ShapePath {
            strokeColor: "transparent"
            fillColor: icon.fg
            PathSvg { path: "M6.2 0.8L1.6 7.2H4.6L3.6 12.2L8.4 5.6H5.4Z" }
        }
    }
}
