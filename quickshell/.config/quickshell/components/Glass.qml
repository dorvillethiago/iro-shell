pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// How see-through the frame and the cards are over their glass (WallpaperGlass.qml).
// A card shows its glass by how far the glass is from the card's own color, times what the
// card lets through: on a dark wallpaper and a black look, 8% of a dark glass shows nothing.
// So a glass with less contrast than a light wallpaper's gets a more see-through card, so it
// shows about as much as that one would. The theme's opacity stays what a light wallpaper
// gets, and the card gives up at most `maxDrop` of it: its text stays on a dark glass.
// That is for the frame and the cards at its edges. A card in the middle of the screen (the
// launcher) is as see-through as its text allows instead, as the windows are (theme/glass.py):
// the brightest tenth of the glass inside the frame may come through at most `ceiling` brighter
// than the card's color, so a sunlit middle keeps it solid however dark the edges are.
Singleton {
    id: glass

    // The glass's median brightness, 0 to 1, from wallpaper.py (-1 until it is known). It
    // eases to a new wallpaper's as the wallpaper fades in.
    property real level: -1
    Behavior on level {
        enabled: glass.level >= 0
        NumberAnimation { duration: Motion.durWallpaper; easing.type: Motion.easeStandard }
    }
    // The brightness only the brightest tenth of the glass inside the frame exceeds, counting
    // vivid colors as they look (glass.brightness in theme/glass.py); -1 until known
    property real behind: -1
    Behavior on behind {
        enabled: glass.behind >= 0
        NumberAnimation { duration: Motion.durWallpaper; easing.type: Motion.easeStandard }
    }

    // The contrast of a typical light wallpaper's glass with the Gray look, where the chosen
    // opacity shows enough; and the most a darker glass takes off it.
    readonly property real reference: 0.28
    readonly property real maxDrop: 0.2
    // How much brighter than the card the glass behind its text may come through (theme/glass.py's CEILING)
    readonly property real ceiling: 22 / 255

    FileView {
        id: levelFile
        path: Quickshell.env("HOME") + "/.cache/theme/wallpaper_glass.json"
        watchChanges: true
        onFileChanged: levelFile.reload()
        onLoaded: glass.read(levelFile.text())
    }

    function read(raw: string): void {
        try {
            const data = JSON.parse(raw);
            const known = v => typeof v === "number" && v >= 0 && v <= 1;
            if (known(data.level))
                level = data.level;
            if (known(data.behind))
                behind = data.behind;
        } catch (e) {
            // keep the last one
        }
    }

    // The opacity for a card of `background` whose chosen opacity is `chosen`; `middle` for a
    // card in the middle of the screen.
    function opacity(chosen: real, background: color, middle: bool): real {
        const bg = Qt.color(background);
        if (middle) {
            if (behind < 0)
                return chosen;
            const bgBright = (0.2126 * bg.r + 0.7152 * bg.g + 0.0722 * bg.b + Math.max(bg.r, bg.g, bg.b)) / 2;
            const diff = bgBright >= 0.5 ? bgBright - behind : behind - bgBright;
            const allowed = diff > 0 ? 1 - ceiling / diff : 0;
            return Math.min(chosen, Math.max(chosen - maxDrop, allowed));
        }
        if (level < 0)
            return chosen;
        const contrast = Math.abs(level - (0.2126 * bg.r + 0.7152 * bg.g + 0.0722 * bg.b));
        if (contrast >= reference)
            return chosen;
        const through = (1 - chosen) * reference / Math.max(contrast, 0.001);
        return Math.max(chosen - maxDrop, 1 - through);
    }
}
