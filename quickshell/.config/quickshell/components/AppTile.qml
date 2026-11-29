import QtQuick
import QtQuick.Effects
import "."

// One app tile: rounded active window icon.
// FocusedApp owns two of these and cross-animates them ("focus pull"): `opacity`
// fades the whole tile, `blur` defocuses the icon only.
// Both are 0/1 at rest, so the tile is pixel-crisp when idle.
Item {
    id: tile

    property string name: ""
    property string iconSource: ""
    property bool hovered: false

    property color fgColor: Defaults.foreground
    property color mutedColor: Defaults.foregroundMuted
    property color accentColor: Defaults.accent
    property int iconSize: 26
    property int iconRadius: (root.themeData.border_radius ?? 16) === 0 ? 0 : Math.round(iconSize * 0.22)

    // Transition state: icon defocus, 0 (sharp) .. 1 (fully out of focus).
    property real blur: 0

    implicitWidth: iconBox.width
    implicitHeight: iconBox.height
    width: implicitWidth
    height: implicitHeight
    visible: opacity > 0.001

    Item {
        id: iconBox
        width: tile.iconSize
        height: tile.iconSize
        anchors.centerIn: parent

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
                text: tile.name ? tile.name.charAt(0).toUpperCase() : "?"
                color: tile.accentColor
                font.family: Type.sans
                font.pixelSize: Type.heading
                font.weight: Type.strong
            }
        }
    }
}
