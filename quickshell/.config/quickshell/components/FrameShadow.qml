pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Shapes

// The frame's soft shadow: an inner shadow along the desktop's opening, drawn in the chassis's own
// window just under the frame, so it never moves apart from it (in the overview, while workspaces
// slide) and falls on whatever is beneath, windows included, as a raised frame's would.
// The graphics card blurs a dark band where the frame is and keeps what falls inside the opening.
// (Not Canvas: its shadowBlur runs on the processor and froze the shell for minutes at 64 px.)
// Each strength cross-fades into the next.
Item {
    id: shadow

    property var themeData: ({})
    // The opening, from the chassis.
    property int openX: 0
    property int openY: 0
    property int openW: 100
    property int openH: 100
    property int openR: 16
    // Off where the first frame must already show it (the lock, which takes over from its cover).
    property bool animated: true

    // For each strength: reach (the blur, at most 64), darkness, and how far the band reaches into
    // the opening (the edge's darkness). Each reaches far: a short one ends in a harsh line.
    readonly property var strengths: ({ faint: [52, 0.35, 7], soft: [58, 0.5, 11], deep: [64, 0.7, 16] })
    readonly property string strength: strengths[themeData.frame_shadow] ? themeData.frame_shadow : "off"

    // Shown until the last strength has faded out.
    readonly property bool fading: [0, 1, 2].some(i => (layers.itemAt(i)?.opacity ?? 0) > 0)
    visible: strength !== "off" || fading

    Repeater {
        id: layers
        model: ["faint", "soft", "deep"]

        Item {
            id: level
            required property string modelData
            readonly property int reach: shadow.strengths[modelData][0]
            readonly property real dark: shadow.strengths[modelData][1]
            readonly property int spread: shadow.strengths[modelData][2]
            anchors.fill: parent
            opacity: shadow.strength === modelData ? 1 : 0
            Behavior on opacity {
                enabled: shadow.animated
                NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
            }

            Loader {
                anchors.fill: parent
                active: level.opacity > 0 || shadow.strength === level.modelData
                sourceComponent: Item {
                    objectName: "frameShadow"

                    // The frame as a dark band, reaching well past the screen so that the blur is as
                    // strong along the thin top and right frame as along the wide left one.
                    Shape {
                        id: band
                        readonly property int out: level.reach * 2
                        x: -out
                        y: -out
                        width: shadow.width + out * 2
                        height: shadow.height + out * 2
                        visible: false
                        layer.enabled: true
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            fillColor: "black"
                            strokeWidth: -1
                            fillRule: ShapePath.OddEvenFill
                            PathRectangle { x: 0; y: 0; width: band.width; height: band.height }
                            PathRectangle {
                                x: shadow.openX + band.out + level.spread
                                y: shadow.openY + band.out + level.spread
                                width: shadow.openW - level.spread * 2
                                height: shadow.openH - level.spread * 2
                                radius: shadow.openR
                            }
                        }
                    }

                    // The band reaches a little into the opening, so its blur is darkest at the edge.
                    MultiEffect {
                        objectName: "frameShadowBlur"
                        x: band.x
                        y: band.y
                        width: band.width
                        height: band.height
                        source: band
                        autoPaddingEnabled: false
                        blurEnabled: true
                        blurMax: level.reach
                        blur: 1
                        opacity: Math.min(1, level.dark * 1.4)
                        maskEnabled: true
                        maskSource: maskInBand
                    }

                    // The opening, placed as in the band, for the mask.
                    Item {
                        id: maskInBand
                        width: band.width
                        height: band.height
                        visible: false
                        layer.enabled: true
                        Rectangle {
                            x: shadow.openX + band.out
                            y: shadow.openY + band.out
                            width: shadow.openW
                            height: shadow.openH
                            radius: shadow.openR
                        }
                    }
                }
            }
        }
    }
}
