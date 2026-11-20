import QtQuick
import QtQuick.Shapes

Shape {
    id: chassis
    anchors.fill: parent

    required property int cutoutX
    required property int cutoutY
    required property int cutoutW
    required property int cutoutH
    required property int cornerR
    required property color chassisBg

    ShapePath {
        fillColor: chassis.chassisBg
        strokeColor: "transparent"
        fillRule: ShapePath.OddEvenFill

        // Outer screen rect (clockwise)
        startX: 0; startY: 0
        PathLine { x: chassis.width; y: 0 }
        PathLine { x: chassis.width; y: chassis.height }
        PathLine { x: 0; y: chassis.height }
        PathLine { x: 0; y: 0 }

        // Inner desktop cutout (counter-clockwise with rounded corners)
        PathMove { x: chassis.cutoutX + chassis.cornerR; y: chassis.cutoutY }
        PathLine { x: chassis.cutoutX + chassis.cutoutW - chassis.cornerR; y: chassis.cutoutY }
        PathArc {
            x: chassis.cutoutX + chassis.cutoutW
            y: chassis.cutoutY + chassis.cornerR
            radiusX: chassis.cornerR; radiusY: chassis.cornerR
            direction: PathArc.Clockwise
        }
        PathLine { x: chassis.cutoutX + chassis.cutoutW; y: chassis.cutoutY + chassis.cutoutH - chassis.cornerR }
        PathArc {
            x: chassis.cutoutX + chassis.cutoutW - chassis.cornerR
            y: chassis.cutoutY + chassis.cutoutH
            radiusX: chassis.cornerR; radiusY: chassis.cornerR
            direction: PathArc.Clockwise
        }
        PathLine { x: chassis.cutoutX + chassis.cornerR; y: chassis.cutoutY + chassis.cutoutH }
        PathArc {
            x: chassis.cutoutX
            y: chassis.cutoutY + chassis.cutoutH - chassis.cornerR
            radiusX: chassis.cornerR; radiusY: chassis.cornerR
            direction: PathArc.Clockwise
        }
        PathLine { x: chassis.cutoutX; y: chassis.cutoutY + chassis.cornerR }
        PathArc {
            x: chassis.cutoutX + chassis.cornerR
            y: chassis.cutoutY
            radiusX: chassis.cornerR; radiusY: chassis.cornerR
            direction: PathArc.Clockwise
        }
    }
}
