import QtQuick
import QtQuick.Effects

// One app tile: rounded icon + name rotated 90° (reads top-to-bottom).
// FocusedApp owns two of these and cross-animates them ("focus pull"): `opacity`
// fades the whole tile, `blur` defocuses the icon only (text never blurs).
// Both are 0/1 at rest, so the tile is pixel-crisp when idle.
Item {
    id: tile

    property string name: ""
    property string iconSource: ""
    property bool hovered: false

    property string fontFamily: ""
    property color fgColor: "#e0e0e0"
    property color mutedColor: "#888888"
    property color accentColor: "#90d5ff"
    property int iconSize: 26
    property int iconRadius: Math.round(iconSize * 0.22)
    property int maxNameLength: 220

    // Transition state: icon defocus, 0 (sharp) .. 1 (fully out of focus).
    property real blur: 0

    implicitWidth: content.width
    implicitHeight: content.height
    visible: opacity > 0.001

    Column {
        id: content
        anchors.centerIn: parent
        spacing: 10

        Item {
            id: iconBox
            width: tile.iconSize
            height: tile.iconSize
            anchors.horizontalCenter: parent.horizontalCenter

            // Defocus layer exists only mid-transition, so the icon is crisp at rest.
            layer.enabled: tile.blur > 0.01
            layer.effect: MultiEffect {
                blurEnabled: true
                blur: tile.blur
                blurMax: 10
                autoPaddingEnabled: true
            }

            // Rounded mask providing soft squircle corners for square icons.
            Rectangle {
                id: iconMask
                anchors.fill: parent
                radius: tile.iconRadius
                visible: false
                layer.enabled: true
            }

            // Displayed app icon, rendered crisp at HiDPI resolution with rounded corners.
            Image {
                id: icon
                anchors.fill: parent
                source: tile.iconSource
                sourceSize.width: tile.iconSize * 2
                sourceSize.height: tile.iconSize * 2
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true
                asynchronous: true
                visible: status === Image.Ready

                layer.enabled: true
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: iconMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0  // anti-aliased corners
                }
            }

            // Fallback when there's no resolvable icon: first letter in an accent ring.
            Rectangle {
                anchors.fill: parent
                visible: icon.status !== Image.Ready
                radius: width / 2
                color: "transparent"
                border.width: 1.5
                border.color: tile.accentColor

                Text {
                    anchors.centerIn: parent
                    text: tile.name.charAt(0).toUpperCase()
                    color: tile.accentColor
                    font.pixelSize: 13
                    font.bold: true
                }
            }
        }

        // Rotated 90° (reads top-to-bottom, like a book spine).
        Item {
            id: nameBox
            anchors.horizontalCenter: parent.horizontalCenter
            width: nameText.height
            height: Math.min(nameText.implicitWidth, tile.maxNameLength)

            Text {
                id: nameText
                anchors.centerIn: parent
                width: nameBox.height
                rotation: 90
                text: tile.name
                color: tile.hovered ? tile.fgColor : tile.mutedColor
                font.family: tile.fontFamily
                font.pixelSize: 13
                font.bold: true
                font.letterSpacing: 0.5
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignHCenter

                Behavior on color { ColorAnimation { duration: Motion.durFast } }
            }
        }
    }
}
