import QtQuick
import ".."

// What a page reads from the place that shows it, the island's control panel: its colours and
// sizes, whether it is open, and the tray. The tests give their pages one of these too.
QtObject {
    property var theme: ({})
    property bool active: false
    property var arrival: null      // the clock its parts arrive by; none: they are just there
    function arrive(start: real): real { return arrival ? arrival.at(start, 210) : 1; }
    signal done()                   // something ran that ends it (a tray menu's entry)

    readonly property bool square: (theme.container_radius ?? 16) === 0
    function rr(r: real): real { return square ? 0 : r; }
    readonly property color fg: theme.foreground ?? Defaults.foreground
    readonly property color muted: theme.foreground_muted ?? Defaults.foregroundMuted
    readonly property color accent: theme.accent ?? Defaults.accent
    readonly property color support: theme.support_color ?? accent    // amounts: a level's fill
    readonly property color accentInk: theme.background ?? Defaults.background
    readonly property color surface: theme.surface_variant ?? Defaults.surfaceVariant
    readonly property color border: theme.border ?? Defaults.border
    readonly property color idle: Qt.rgba(surface.r + (muted.r - surface.r) * 0.21, surface.g + (muted.g - surface.g) * 0.21,
                                          surface.b + (muted.b - surface.b) * 0.21, 1)
    readonly property int tileRadius: square ? 0 : Math.max(8, Math.min(18, (theme.container_radius ?? 16)))
    // Cards on the lit island (Lit.qml): see-through, so never for what must cover something
    readonly property color film: Lit.film(theme)
    readonly property color filmHover: Lit.filmHover(theme)
    readonly property color filmEdge: Lit.filmEdge(theme)
    // The island, whose own colour lies behind what must cover another (IslandShape.behind)
    property var bubble: null
    function behind(item: Item, down: real): color { return bubble ? bubble.behind(item, down) : (theme.background ?? Defaults.background); }
    readonly property real contentWidth: 340
    readonly property real gap: 10
    // The apps in the tray, for the inbox to show under its notifications; none unless given
    property var trayApps: []
    property var trayItem: null     // the app whose tray menu is open
    property bool trayMenu: false   // the inbox shows that app's menu
}
