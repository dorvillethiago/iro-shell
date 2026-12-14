import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import Quickshell
import "."

// The battery on the frame: the bottom outline of the window area lights up from the
// left as far as the charge, round both lower corners, and the number sits in the
// bottom-right corner of the frame. Hovering the number says how long it lasts.
// The line fades in from the outline's color at the left to its own at the lit end.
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

    // Where the lit end is, across: round the left corner, along the edge, round the right.
    readonly property real quarter: Math.PI * r / 2
    readonly property real straight: Math.max(0, cutoutW - 2 * cornerR)
    readonly property real headX: drawn <= quarter ? cornerR - r * Math.cos(drawn / Math.max(r, 0.001))
        : drawn <= quarter + straight ? cornerR + drawn - quarter
        : cutoutW - cornerR + r * Math.sin(Math.min(Math.PI / 2, (drawn - quarter - straight) / Math.max(r, 0.001)))

    // The line is a mask over a gradient: it rises out of the outline's border color at
    // the left and reaches its own color at the lit end.
    Item {
        id: line
        x: edge.cutoutX
        y: edge.baseY - edge.cornerR - edge.stroke
        width: edge.cutoutW
        height: edge.cornerR + 2 * edge.stroke + 1
        visible: edge.drawn > 0.5 && width > 0

        Shape {
            id: stroke
            anchors.fill: parent
            visible: false
            layer.enabled: true
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: "white"
                strokeWidth: edge.stroke
                fillColor: "transparent"
                capStyle: ShapePath.FlatCap
                strokeStyle: ShapePath.DashLine
                // One dash as long as the charge; dash lengths count in stroke widths.
                dashPattern: [edge.drawn / edge.stroke, (edge.length + 10) / edge.stroke]

                startX: edge.inset
                startY: edge.stroke + edge.inset
                PathArc {
                    x: edge.cornerR
                    y: edge.cornerR + edge.stroke
                    radiusX: edge.r; radiusY: edge.r
                    direction: PathArc.Counterclockwise
                }
                PathLine { x: edge.cutoutW - edge.cornerR; y: edge.cornerR + edge.stroke }
                PathArc {
                    x: edge.cutoutW - edge.inset
                    y: edge.stroke + edge.inset
                    radiusX: edge.r; radiusY: edge.r
                    direction: PathArc.Counterclockwise
                }
            }
        }

        Rectangle {
            id: ramp
            anchors.fill: parent
            visible: false
            layer.enabled: true
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: edge.borderColor }
                GradientStop {
                    position: Math.max(0.001, Math.min(1, edge.headX / Math.max(1, edge.cutoutW)))
                    color: edge.lineColor
                }
            }
        }

        MultiEffect {
            anchors.fill: parent
            source: ramp
            maskEnabled: true
            maskSource: stroke
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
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
        // Edges combine with |, which qmllint 6.12 types as an int; Quickshell takes it.
        anchor.gravity: Edges.Top | Edges.Left // qmllint disable incompatible-type
        anchor.edges: Edges.Top | Edges.Right // qmllint disable incompatible-type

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
