pragma Singleton

import QtQuick
import Quickshell

// The shadows' strengths (Appearance > Shadows, `frame_shadow` in theme.json), shared by the island
// and the cards that float above the desktop.
Singleton {
    // For each: reach (the blur, at most 64), darkness, and spread. Each reaches far: a short
    // shadow ends in a harsh line.
    readonly property var strengths: ({ faint: [52, 0.35, 7], soft: [58, 0.5, 11], deep: [64, 0.7, 16] })

    // The chosen strength's name, set by the shell from the theme, and its numbers (null for none).
    property string chosen: "off"
    readonly property var current: strengths[chosen] ?? null
    // The last one shown: turning shadows off fades that one out.
    property var last: strengths.soft
    onCurrentChanged: if (current) last = current
}
