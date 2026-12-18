import QtQuick
import QtQuick.Shapes

// One of the screen's corners, rounded: black outside a quarter circle. corner: 0 top left,
// 1 top right, 2 bottom left, 3 bottom right.
Shape {
    id: shape
    property int corner: 0
    property real radius: 16
    width: radius
    height: radius
    rotation: [0, 90, 270, 180][corner] ?? 0
    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        fillColor: "black"
        strokeWidth: -1
        startX: 0
        startY: 0
        PathLine { x: shape.radius; y: 0 }
        PathArc {
            x: 0
            y: shape.radius
            radiusX: shape.radius
            radiusY: shape.radius
            direction: PathArc.Counterclockwise
        }
        PathLine { x: 0; y: 0 }
    }
}
