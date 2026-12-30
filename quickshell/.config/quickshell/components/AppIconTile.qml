import QtQuick
import QtQuick.Effects
import Quickshell
import "."

// An app's icon in the launcher, in gray on a quiet tile; the selected one fades to its own
// colors and its tile takes the accent. The icon theme (Papirus) gives the icons one style. With no icon the tile
// shows the entry's glyph (Settings and its pages) or its first letter.
Item {
    id: tile

    property string icon: ""         // a theme name or a file path, as in a .desktop file
    property string glyph: ""
    property url mark: ""            // a site's own mark, instead of all that: always in its colors, with no tile
    readonly property bool marked: mark.toString() !== ""
    property string name: ""
    property color accentColor: Defaults.accent
    // The selected tile's fill: the theme's selection color (until one is given, a faint accent)
    property color selectionColor: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.22)
    property color fgColor: Defaults.foreground
    property bool selected: false
    property int radius: 8
    property int iconSize: 22
    property bool bare: false        // the icon alone, no tile (a compact row); it eases in when selected

    // A theme icon's path, or "" when the icon theme has none (tests put their own here)
    property var lookup: name => Quickshell.iconPath(name, true)
    // A web app's icon is a file named after the site: the icon theme's own drawing of it
    // goes first when there is one
    readonly property string source: {
        if (icon === "") return "";
        if (icon.startsWith("/")) {
            const base = icon.slice(icon.lastIndexOf("/") + 1).replace(/\.[^.]+$/, "");
            const themed = base !== "" ? lookup(base) : "";
            return themed !== "" ? themed : "file://" + icon;
        }
        return lookup(icon);
    }

    implicitWidth: 32
    implicitHeight: 32

    Rectangle {
        anchors.fill: parent
        radius: tile.radius
        visible: !tile.marked
        opacity: tile.bare && !tile.selected ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
        color: tile.selected ? tile.selectionColor
                             : Qt.rgba(tile.fgColor.r, tile.fgColor.g, tile.fgColor.b, 0.07)

        Behavior on color {
            ColorAnimation { duration: Motion.durFast; easing.type: Motion.easeSnappy }
        }
        Behavior on radius {
            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }
    }

    Image {
        id: image
        anchors.centerIn: parent
        width: tile.iconSize
        height: tile.iconSize
        source: tile.source
        sourceSize.width: 2 * tile.iconSize
        sourceSize.height: 2 * tile.iconSize
        smooth: true
        asynchronous: true
        fillMode: Image.PreserveAspectFit
        readonly property bool coming: status === Image.Ready || status === Image.Loading   // here, or on its way
        visible: status === Image.Ready
        opacity: tile.selected ? 1 : 0

        Behavior on opacity {
            NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard }
        }
    }

    Image {
        anchors.centerIn: parent
        visible: tile.marked
        width: 18 + (tile.width - 20) / 2       // 18 in a compact row, 24 in the selected one
        height: width
        source: tile.mark
        sourceSize: Qt.size(48, 48)
        smooth: true
    }

    // The gray version, on top of the colored one, fading out when selected
    MultiEffect {
        anchors.fill: image
        source: image
        visible: image.status === Image.Ready
        saturation: -1
        opacity: tile.selected ? 0 : 1

        Behavior on opacity {
            NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard }
        }
    }

    Text {
        anchors.centerIn: parent
        visible: !tile.marked && !image.coming && tile.glyph !== ""
        text: tile.glyph
        font.family: Type.glyphs
        font.pixelSize: Math.max(16, Math.round(tile.iconSize * 0.7))
        color: tile.accentColor
    }

    Text {
        anchors.centerIn: parent
        visible: !tile.marked && !image.coming && tile.glyph === ""
        text: tile.name.length > 0 ? tile.name.charAt(0).toUpperCase() : "?"
        font.family: Type.sans
        font.pixelSize: Math.max(Type.heading, Math.round(tile.iconSize * 0.6))
        font.weight: Type.strong
        color: tile.accentColor
    }
}
