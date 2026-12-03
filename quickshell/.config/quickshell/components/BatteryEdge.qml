import QtQuick
import QtQuick.Shapes
import Quickshell
import "."

// The battery on the frame: the bottom outline of the window area lights up from the
// left as far as the charge, round both lower corners, and the number sits in the
// bottom-right corner of the frame. Hovering the number says how long it lasts.
Item {
    id: edge
    anchors.fill: parent

    required property int cutoutX
    required property int cutoutY
    required property int cutoutW
    required property int cutoutH
    required property int cornerR
    required property int pad

    property color fgColor: Defaults.foreground
    property color mutedColor: Defaults.foregroundMuted
    property color accentColor: Defaults.accent
    property color urgentColor: Defaults.urgent
    property color backgroundColor: Defaults.background
    property color borderColor: Defaults.border

    readonly property real stroke: 1.5
    readonly property real inset: 0.5    // on the 1px outline the shell already draws
    readonly property real baseY: cutoutY + cutoutH - inset
    readonly property real r: Math.max(0, cornerR - inset)
    // Left corner, bottom edge, right corner.
    readonly property real length: Math.max(0, cutoutW - 2 * cornerR) + Math.PI * r
    readonly property color tone: BatteryState.charging ? accentColor
        : BatteryState.low ? urgentColor : fgColor
    readonly property color lineColor: BatteryState.charging || BatteryState.low ? tone
        : Qt.rgba(mutedColor.r, mutedColor.g, mutedColor.b, 0.7)

    // How much of the outline is lit, in pixels. Grows in from nothing.
    property real drawn: BatteryState.present ? length * BatteryState.percent / 100 : 0
    Behavior on drawn {
        NumberAnimation { duration: Motion.durSlow * 2; easing.type: Motion.easeStandard }
    }

    Shape {
        id: line
        anchors.fill: parent
        visible: edge.drawn > 0.5
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: edge.lineColor
            strokeWidth: edge.stroke
            fillColor: "transparent"
            capStyle: ShapePath.FlatCap
            strokeStyle: ShapePath.DashLine
            // One dash as long as the charge; dash lengths count in stroke widths.
            dashPattern: [edge.drawn / edge.stroke, (edge.length + 10) / edge.stroke]

            startX: edge.cutoutX + edge.inset
            startY: edge.baseY + edge.inset - edge.cornerR
            PathArc {
                x: edge.cutoutX + edge.cornerR
                y: edge.baseY
                radiusX: edge.r; radiusY: edge.r
                direction: PathArc.Counterclockwise
            }
            PathLine { x: edge.cutoutX + edge.cutoutW - edge.cornerR; y: edge.baseY }
            PathArc {
                x: edge.cutoutX + edge.cutoutW - edge.inset
                y: edge.baseY + edge.inset - edge.cornerR
                radiusX: edge.r; radiusY: edge.r
                direction: PathArc.Counterclockwise
            }
        }

        Behavior on opacity {
            NumberAnimation { duration: Motion.durNormal }
        }
        // Breathes slowly while charging.
        SequentialAnimation on opacity {
            running: BatteryState.charging && Motion.speedFactor > 0
            loops: Animation.Infinite
            NumberAnimation { to: 0.35; duration: 1300; easing.type: Easing.InOutSine }
            NumberAnimation { to: 1; duration: 1300; easing.type: Easing.InOutSine }
            onRunningChanged: if (!running) line.opacity = 1
        }
    }

    Text {
        id: number
        objectName: "batteryNumber"
        // Right-aligned with the window area, in the middle of the frame below it.
        x: edge.cutoutX + edge.cutoutW - width
        y: edge.cutoutY + edge.cutoutH + (edge.pad - height) / 2
        text: (BatteryState.charging ? "󱐋 " : "") + BatteryState.percent
        color: edge.tone
        font.family: Type.mono
        font.pixelSize: 10
        opacity: BatteryState.present && edge.pad >= 10 ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation { duration: Motion.durNormal }
        }
        Behavior on color {
            ColorAnimation { duration: Motion.durNormal }
        }

        MouseArea {
            id: hover
            anchors.fill: parent
            anchors.margins: -4
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
        }
    }

    // The time left, just above the number.
    PopupWindow {
        visible: hover.containsMouse && BatteryState.detail !== ""
        color: "transparent"
        implicitWidth: tip.implicitWidth
        implicitHeight: tip.implicitHeight

        anchor.item: number
        anchor.rect.x: number.width
        anchor.rect.y: -8
        anchor.gravity: Edges.Top | Edges.Left
        anchor.edges: Edges.Top | Edges.Right

        Rectangle {
            id: tip
            implicitWidth: tipText.implicitWidth + 20
            implicitHeight: tipText.implicitHeight + 12
            radius: edge.cornerR === 0 ? 0 : Math.min(edge.cornerR, height / 2)
            color: edge.backgroundColor
            border.width: 1
            border.color: edge.borderColor

            Text {
                id: tipText
                anchors.centerIn: parent
                text: BatteryState.detail
                color: edge.fgColor
                font.family: Type.sans
                font.pixelSize: Type.body
            }
        }
    }
}
