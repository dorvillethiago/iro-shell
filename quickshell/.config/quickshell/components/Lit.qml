pragma Singleton

import QtQuick
import Quickshell

// The light on what the island opens: a card a little lighter at its top, falling to the theme's
// background, with a rim that catches it. What lies on the card is a thin film, so the light goes
// on through it. Worked out from the theme's own colours, and never so strong that small text on
// a film gets hard to read.
Singleton {
    readonly property real strength: 0.75   // of the light, everywhere
    readonly property real knee: 130        // px from the top: most of the fall is behind it
    readonly property real reach: 330       // px: from here on, the background alone
    readonly property real leastContrast: 4.5

    function mix(a: color, b: color, t: real): color {
        return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1);
    }
    function luminance(c: color): real {
        const part = v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
        return 0.2126 * part(c.r) + 0.7152 * part(c.g) + 0.0722 * part(c.b);
    }
    function contrast(a: color, b: color): real {
        const x = luminance(a), y = luminance(b);
        return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05);
    }

    // The film: a card on the lit one, under the pointer, and its line
    function film(theme: var): color { return Qt.rgba(1, 1, 1, theme.light ? 0.7 : 0.05); }
    function filmHover(theme: var): color { return theme.light ? Qt.rgba(0, 0, 0, 0.04) : Qt.rgba(1, 1, 1, 0.085); }
    function filmEdge(theme: var): color { return theme.light ? Qt.rgba(0, 0, 0, 0.1) : Qt.rgba(1, 1, 1, 0.07); }

    // What a picture or an icon lies in, on a lit card or a flat one
    function tile(theme: var): color { return theme.light ? Qt.rgba(0, 0, 0, 0.05) : Qt.rgba(1, 1, 1, 0.08); }

    // The card's colour at its very top, and where the light has ended
    function top(theme: var): color {
        const back = Qt.color(theme.background ?? Defaults.background);
        if (theme.light)
            return Qt.color("#ffffff");
        const muted = Qt.color(theme.foreground_muted ?? Defaults.foregroundMuted);
        const full = mix(mix(back, Qt.color(theme.border ?? Defaults.border), 0.5), Qt.color(theme.accent ?? Defaults.accent), 0.035);
        for (let strength = 1; strength > 0; strength -= 0.05) {
            const lit = mix(back, full, strength);
            if (contrast(muted, mix(lit, Qt.color("#ffffff"), film(theme).a)) >= leastContrast)
                return lit;
        }
        return back;
    }
    function bottom(theme: var): color {
        const back = Qt.color(theme.background ?? Defaults.background);
        return theme.light ? mix(back, Qt.color("#000000"), 0.05) : back;
    }
    // Where the light ends on a card so high: at the other side of a low one (at rest, on hover), and
    // always at the same place from 220 px on, so a card that grows with what it holds keeps its light
    function reachOn(height: real): real {
        return height + Math.max(0, Math.min(1, (height - 110) / 110)) * Math.max(0, reach - height);
    }
    // How much of the light is left so far from the edge it comes from, `far` being where it ends
    function left(distance: real, far: real): real {
        const at = distance / Math.max(1, far), bend = knee / reach;
        return at <= bend ? 1 - 0.62 * at / bend : Math.max(0, 0.38 * (1 - at) / (1 - bend));
    }
}
