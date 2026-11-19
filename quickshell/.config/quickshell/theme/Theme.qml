pragma Singleton
import QtQuick

QtObject {
    readonly property color background: "#111111"
    readonly property color surface: "#181818"
    readonly property color surfaceVariant: "#222222"
    readonly property color border: "#2a2a2a"
    readonly property color borderSubtle: "#1f1f1f"
    readonly property color foreground: "#e0e0e0"
    readonly property color foregroundMuted: "#666666"
    readonly property color accent: "#e0e0e0"
    readonly property color urgent: "#e06c75"
    
    // Geometry calculations
    readonly property int outerPadding: 14
    readonly property int sidebarWidth: 64
    readonly property int desktopRadius: 16
    readonly property int windowRadius: 16
    readonly property int innerBorderWidth: 1

    // Desktop viewport cutout calculations
    // Left edge of cutout = sidebarWidth + outerPadding
    readonly property int cutoutLeft: sidebarWidth + outerPadding
    readonly property int cutoutTop: outerPadding
    readonly property int cutoutRightMargin: outerPadding
    readonly property int cutoutBottomMargin: outerPadding
}
