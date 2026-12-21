import QtQuick
import ".."

// What a page reads from the place that shows it (the island's control panel is one): its
// colours and sizes, whether it is shown, and the tray. The side bar's popovers use this one.
QtObject {
    id: host
    property var theme: ({})
    property bool active: false
    signal done()                   // something ran that ends it (a tray menu's entry)
    signal opened()                 // each time it is opened, also when it already showed

    readonly property bool square: (theme.container_radius ?? 16) === 0
    function rr(r: real): real { return square ? 0 : r; }
    readonly property color fg: theme.foreground ?? Defaults.foreground
    readonly property color muted: theme.foreground_muted ?? Defaults.foregroundMuted
    readonly property color accent: theme.accent ?? Defaults.accent
    readonly property color accentInk: theme.accent_text ?? Defaults.accentText
    readonly property color surface: theme.surface_variant ?? Defaults.surfaceVariant
    readonly property color border: theme.border ?? Defaults.border
    readonly property color idle: Qt.rgba(surface.r + (muted.r - surface.r) * 0.21, surface.g + (muted.g - surface.g) * 0.21,
                                          surface.b + (muted.b - surface.b) * 0.21, 1)
    readonly property int tileRadius: square ? 0 : Math.max(8, Math.min(18, (theme.container_radius ?? 16)))
    readonly property color cardHover: (theme.light ?? false) ? Qt.darker(surface, 1.07) : Qt.lighter(surface, 1.16)
    // A card's fill and edge: the island's, or the frame's glass when each card floats
    property color cardColor: surface
    property color cardBorder: border
    readonly property real contentWidth: 340
    readonly property real gap: 10
    // The apps in the tray, for the inbox to show under its notifications; none unless given
    property var trayApps: []
    property var trayItem: null
    property bool trayMenu: false
}
