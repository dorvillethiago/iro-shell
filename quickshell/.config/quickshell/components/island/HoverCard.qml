pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import ".."
import "../pages"

// The pointer rests on the island: the time large over the coming days, and on the other side
// what plays, with its buttons; without a song, the app in front and the workspaces, laid out
// the same way. A paused song stays, so its play button doesn't go from under the pointer.
Item {
    id: card

    property bool active: false
    property bool toPanel: false    // it leaves for the panel, whose clock goes on from this one
    readonly property var clock: ({ x: 0, y: days.y, size: time.font.pixelSize, width: implicitWidth, shown: clockIn.k })
    signal mediaRequested()         // what plays was clicked: the media center
    property var theme: ({})
    // The theme's corners at 0: every corner here square, not only the big ones
    readonly property bool square: (theme.container_radius ?? 16) === 0
    function rr(r: real): real { return square ? 0 : r; }
    property string screenName: ""

    readonly property color fg: theme.foreground ?? Defaults.foreground
    readonly property color muted: theme.foreground_muted ?? Defaults.foregroundMuted
    readonly property color accent: theme.accent ?? Defaults.accent
    readonly property color surface: theme.surface_variant ?? Defaults.surfaceVariant
    readonly property color urgent: theme.urgent ?? Defaults.urgent
    readonly property color warning: theme.warning ?? Defaults.warning

    // Its parts arrive one after another while the island grows into it, and leave together
    visible: active || pictureCome.k > 0
    Stagger { id: clockIn; shown: card.active; delay: 110 }
    Stagger { id: dateIn; shown: card.active; delay: 150 }
    Stagger { id: wordsCome; shown: card.active; delay: 190 }
    Stagger { id: buttonsCome; shown: card.active; delay: 225 }
    Stagger { id: pictureCome; shown: card.active; delay: 260 }

    implicitWidth: 480
    implicitHeight: 84

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    // A song or none: the one fades out whole before the other comes
    property bool song: MediaState.hasMedia && MediaState.title !== ""
    property real songIn: song ? 1 : 0
    Behavior on songIn { enabled: card.active; NumberAnimation { duration: 2 * Motion.durFast } }

    // This screen's workspace, and the app in front on it
    readonly property var workspace: dots.workspaces.find(w => w.is_active) ?? null
    readonly property string windowApp: workspace?.active_window_id != null ? Niri.apps[workspace.active_window_id] ?? "" : ""
    readonly property var app: windowApp !== "" ? LauncherModel.appOf(windowApp) : null

    Column {
        id: days
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        Item {
            width: time.width
            height: time.height
            transform: Translate { y: clockIn.rise }
            Text {
                id: time
                opacity: card.toPanel ? 0 : clockIn.k
                textFormat: Text.PlainText
                text: UserSettings.clockTime(clock.date)
                color: card.fg
                font.family: Type.sans
                font.weight: Type.strong      // the owner's choice: Geist SemiBold for the large clock
                font.pixelSize: 30
                font.features: { "tnum": 1 }    // as the panel's
            }
            Text {
                id: half
                objectName: "hoverHalf"
                anchors.left: time.right
                anchors.baseline: time.baseline
                leftPadding: text === "" ? 0 : 5
                opacity: clockIn.k
                textFormat: Text.PlainText
                text: UserSettings.clockHalf(clock.date)
                color: card.muted
                font.family: Type.sans
                font.pixelSize: Type.body
            }
            // On a laptop, the battery beside the time, small: the accent on the charger, red when low
            Row {
                objectName: "hoverBattery"
                visible: BatteryState.present
                opacity: clockIn.k
                anchors.left: half.right
                anchors.leftMargin: 12
                anchors.verticalCenter: time.verticalCenter
                spacing: 4
                Text {
                    textFormat: Text.PlainText
                    anchors.verticalCenter: parent.verticalCenter
                    text: BatteryState.glyph
                    color: BatteryState.plugged ? card.accent : BatteryState.low ? card.urgent : BatteryState.runningLow ? card.warning : card.muted
                    font.family: Type.glyphs
                    font.pixelSize: Type.caption
                }
                Text {
                    textFormat: Text.PlainText
                    anchors.verticalCenter: parent.verticalCenter
                    text: BatteryState.percent + "%"
                    color: BatteryState.low ? card.urgent : BatteryState.runningLow ? card.warning : card.muted
                    font.family: Type.sans
                    font.pixelSize: Type.badge
                    font.features: { "tnum": 1 }
                }
            }
        }
        DayStrip {
            opacity: dateIn.k
            transform: Translate { y: dateIn.rise }
            today: clock.date
            fg: card.fg
            muted: card.muted
            accent: card.accent
            surface: Lit.tile(card.theme)
            radius: card.rr(9)
        }
    }

    // What plays: a click on it, but not on its buttons, opens the media center
    HoverSide {
        objectName: "hoverSong"
        active: card.active
        fg: card.fg
        muted: card.muted
        wordsIn: wordsCome
        buttonsIn: buttonsCome
        pictureIn: pictureCome
        shown: Math.max(0, 2 * card.songIn - 1)
        title: MediaState.title
        line: MediaState.artist
        passing: MediaState.back ? 8 : -8
        lined: MediaState.artist !== "" || !card.song
        clickable: true
        onClicked: card.mediaRequested()
        picture: PassingCover {
            objectName: "hoverCover"
            anchors.fill: parent
            upright: true
            travel: 14
            radius: card.rr(12)
            color: card.surface
            tint: card.accent
            source: MediaState.artUrl
            back: MediaState.back
            instant: !card.active
            sourceWidth: 160
        }
        MediaButtons {
            x: 6                      // the last icon, not its room, ends under the words
            size: 28
            iconSize: 17
            fg: card.fg
            accent: card.accent
        }
    }

    HoverSide {
        objectName: "hoverApp"
        active: card.active
        fg: card.fg
        muted: card.muted
        wordsIn: wordsCome
        buttonsIn: buttonsCome
        pictureIn: pictureCome
        shown: Math.max(0, 1 - 2 * card.songIn)
        title: card.app?.name ?? "Nothing open"
        line: card.workspace?.name ?? "Workspace " + (card.workspace?.idx ?? 1)
        picture: [
            Rectangle {
                anchors.fill: parent
                radius: card.rr(12)
                color: Lit.tile(card.theme)
            },
            SwapFade {
                id: front
                objectName: "hoverIcon"
                anchors.fill: parent
                value: card.app
                instant: !card.active
                AppIconTile {
                    anchors.fill: parent
                    iconSize: 44
                    selected: true    // in its own colours, on the tile behind it
                    selectionColor: "transparent"
                    accentColor: card.muted
                    fgColor: card.fg
                    icon: front.shown?.icon ?? ""
                    glyph: front.shown ? "" : "󰍹"
                    name: front.shown?.name ?? ""
                }
            }
        ]
        IslandDots {
            id: dots
            anchors.verticalCenter: parent?.verticalCenter
            screenName: card.screenName
            theme: card.theme
        }
    }
}
