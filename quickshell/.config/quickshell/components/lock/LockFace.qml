import QtQuick
import ".."
import "../island"

// The locked island: the time large over the coming days, and on the other side what plays over who sent
// notifications. With neither, it is only as wide as the time. Laid out like the hover card.
Item {
    id: face
    property bool active: false
    property var theme: ({})
    property string time: ""
    property string half: ""
    property date today
    property var player: null
    property var notices: []
    readonly property color fg: theme.foreground ?? Defaults.foreground
    readonly property color muted: theme.foreground_muted ?? Defaults.foregroundMuted
    readonly property bool sided: player !== null || notices.length > 0

    implicitWidth: sided ? 520 : Math.max(digits.implicitWidth, days.implicitWidth)
    implicitHeight: player !== null && notices.length > 0 ? 108 : 102
    width: implicitWidth
    height: implicitHeight

    // Its parts arrive one after another while the island grows, and leave together
    enabled: active
    visible: active || pictureCome.k > 0
    Stagger { id: clockIn; shown: face.active; delay: 110 }
    Stagger { id: dateIn; shown: face.active; delay: 150 }
    Stagger { id: wordsCome; shown: face.active; delay: 190 }
    Stagger { id: buttonsCome; shown: face.active; delay: 225 }
    Stagger { id: pictureCome; shown: face.active; delay: 260 }

    Row {
        id: digits
        height: 60
        spacing: 8
        opacity: clockIn.k
        transform: Translate { y: clockIn.rise }
        Text {
            id: big
            height: parent.height
            verticalAlignment: Text.AlignVCenter
            text: face.time
            textFormat: Text.PlainText
            color: face.fg
            font.family: Type.sans
            font.pixelSize: 68
            font.weight: Type.strong
            font.letterSpacing: -2
            font.features: { "tnum": 1 }
        }
        Text {
            anchors.baseline: big.baseline
            visible: text !== ""
            text: face.half
            textFormat: Text.PlainText
            color: face.muted
            font.family: Type.sans
            font.pixelSize: 16
        }
    }
    DayStrip {
        id: days
        anchors.bottom: parent.bottom
        opacity: dateIn.k
        transform: Translate { y: dateIn.rise }
        today: face.today
        fg: face.fg
        muted: face.muted
        accent: face.theme.accent ?? Defaults.accent
        surface: face.theme.surface_variant ?? Defaults.surfaceVariant
        radius: (face.theme.container_radius ?? 16) === 0 ? 0 : 9
    }

    LockMedia {
        anchors.right: parent.right
        width: parent.width
        height: 72
        y: face.notices.length > 0 ? 0 : (parent.height - height) / 2
        active: face.active
        themeData: face.theme
        player: face.player
        wordsIn: wordsCome
        buttonsIn: buttonsCome
        pictureIn: pictureCome
    }
    LockNotices {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 4      // in line with the days' numbers
        visible: list.length > 0
        opacity: pictureCome.k
        transform: Translate { y: pictureCome.rise }
        themeData: face.theme
        list: face.notices
        maxWidth: parent.width - days.width - 28
    }
}
