import QtQuick
import ".."
import "../island"
import "../pages"

// What is playing, as the hover card shows it. Its cover only when it is a file: nothing is
// fetched while locked. The last song stays in place while it fades out.
HoverSide {
    id: media
    required property var themeData
    property var player: null
    readonly property color accent: themeData.accent ?? Defaults.accent
    readonly property bool square: (themeData.container_radius ?? 16) === 0
    readonly property string art: {
        const url = String(player?.trackArtUrl ?? "");
        return url.startsWith("file://") ? url : "";
    }
    anchors.fill: undefined
    fg: themeData.foreground ?? Defaults.foreground
    muted: themeData.foreground_muted ?? Defaults.foregroundMuted
    shown: player !== null ? 1 : 0
    Behavior on shown { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
    title: player ? player.trackTitle || "Unknown title" : ""
    line: player?.trackArtist ?? ""
    lined: line !== ""

    picture: RoundedPicture {
        id: cover
        anchors.fill: parent
        radius: media.square ? 0 : 12
        color: media.themeData.surface_variant ?? Defaults.surfaceVariant
        tint: media.accent
        source: media.art
        sourceWidth: 160
        Text {
            anchors.centerIn: parent
            visible: cover.status !== Image.Ready
            text: "󰎈"
            color: media.muted
            font.family: Type.glyphs
            font.pixelSize: 26
        }
    }
    Row {
        x: 5                      // the last icon, not its room, ends under the words
        spacing: 4
        RailButton {
            icon: "󰒮"
            color: media.fg
            hoverColor: media.accent
            visible: media.player?.canGoPrevious ?? false
            onClicked: media.player.previous()
        }
        RailButton {
            icon: media.player?.isPlaying ? "󰏤" : "󰐊"
            color: media.fg
            hoverColor: media.accent
            visible: media.player?.canTogglePlaying ?? false
            onClicked: media.player.togglePlaying()
        }
        RailButton {
            icon: "󰒭"
            color: media.fg
            hoverColor: media.accent
            visible: media.player?.canGoNext ?? false
            onClicked: media.player.next()
        }
    }
}
