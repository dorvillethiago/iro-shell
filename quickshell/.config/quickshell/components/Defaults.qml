pragma Singleton

import QtQuick
import Quickshell

// Every color the shell hard-codes, defined once.
// Strings, so they can be used wherever a value from theme.json is.
Singleton {
    // Theme colors. The live values come from ~/.cache/theme/theme.json (written by
    // theme/apply.py); these apply only until it's loaded, or if a key is missing.
    readonly property string accent: "#90d5ff"
    readonly property string background: "#111111"
    readonly property string surface: "#181818"
    readonly property string surfaceVariant: "#222222"
    readonly property string border: "#2a2a2a"
    readonly property string foreground: "#e0e0e0"
    readonly property string foregroundMuted: "#888888"
    readonly property string urgent: "#e06c75"
    // Status: theme.json has the theme's own (success, warning, info); these until it's read
    readonly property string warning: "#e5c07b"
    readonly property string info: "#61afef"

    // Fixed colors, the same under every theme.
    readonly property string accentText: "#111111"          // text and icons on an accent fill
    readonly property string accentTextMuted: "#333333"     // secondary text on an accent fill
    readonly property string white: "#ffffff"               // text over images
    readonly property string softWhite: "#dddddd"           // secondary text over images
    readonly property string success: "#70c080"
    readonly property string popoverBackground: "#141414"

    // The space between windows and around them: niri's `gaps` in config.kdl, which the
    // layouts line up with
    readonly property int windowGaps: 22
}
