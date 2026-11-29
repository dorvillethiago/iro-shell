import QtQuick
import QtQuick.Effects
import ".."

// What is playing, large, with its cover on the right edge.
Row {
    id: media
    required property var themeData
    property var player: null
    property int maxWidth: 560
    readonly property color accent: themeData.accent ?? Defaults.accent
    readonly property color fg: themeData.foreground ?? Defaults.foreground
    readonly property bool square: (themeData.border_radius ?? 16) === 0
    readonly property string art: {
        const url = String(player?.trackArtUrl ?? "");
        return url.startsWith("file://") ? url : "";   // nothing is fetched while locked
    }
    spacing: 24
    layoutDirection: Qt.RightToLeft

    Rectangle {
        width: 148
        height: 148
        radius: media.square ? 0 : 16
        color: Qt.rgba(0, 0, 0, 0.42)
        border.width: 1
        border.color: Qt.alpha(media.fg, 0.16)
        Text {
            anchors.centerIn: parent
            visible: cover.status !== Image.Ready
            text: "󰎈"
            color: media.accent
            font.family: Type.glyphs
            font.pixelSize: 44
        }
        Rectangle {
            id: coverMask
            anchors.fill: cover
            radius: media.square ? 0 : 15
            visible: false
            layer.enabled: true
        }
        Image {
            id: cover
            anchors.fill: parent
            anchors.margins: 1
            source: media.art
            sourceSize.width: 296
            sourceSize.height: 296
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            visible: status === Image.Ready
            layer.enabled: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: coverMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }
        }
    }
    Column {
        id: words
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(160, media.maxWidth - 148 - media.spacing)
        spacing: 4

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignRight
            text: media.player?.trackTitle || "Unknown title"
            textFormat: Text.PlainText
            elide: Text.ElideRight
            maximumLineCount: 2
            wrapMode: Text.Wrap
            color: media.fg
            font.family: Type.sans
            font.pixelSize: 24
            font.weight: Type.strong
        }
        Text {
            width: parent.width
            horizontalAlignment: Text.AlignRight
            visible: text !== ""
            text: media.player?.trackArtist ?? ""
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: Qt.alpha(media.fg, 0.75)
            font.family: Type.sans
            font.pixelSize: 16
        }
        Row {
            anchors.right: parent.right
            topPadding: 12
            spacing: 14
            RailButton {
                icon: "󰒮"
                color: Qt.alpha(media.fg, 0.8)
                hoverColor: media.accent
                visible: media.player?.canGoPrevious ?? false
                onClicked: media.player.previous()
            }
            RailButton {
                icon: media.player?.isPlaying ? "󰏤" : "󰐊"
                color: media.accent
                hoverColor: media.fg
                visible: media.player?.canTogglePlaying ?? false
                onClicked: media.player.togglePlaying()
            }
            RailButton {
                icon: "󰒭"
                color: Qt.alpha(media.fg, 0.8)
                hoverColor: media.accent
                visible: media.player?.canGoNext ?? false
                onClicked: media.player.next()
            }
        }
    }
}
