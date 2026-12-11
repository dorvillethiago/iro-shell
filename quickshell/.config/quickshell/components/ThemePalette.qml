pragma Singleton

import QtQuick
import Quickshell

// theme/palette.py, repeated for the previews in Settings, so a drafted color shows without
// running anything. Tests keep the two alike (test_apply.py and case_colors.qml expect the
// same colors). Read palette.py for what the steps mean and why tint() adds chroma.
Singleton {
    id: palette

    readonly property var steps: ["accent", "soft", "rich"]
    readonly property string grayAccent: "#e0e0e0"
    readonly property var tints: ({ soft: [3, 1.5, 4], rich: [6, 3, 8] })
    readonly property real minChroma: 4
    readonly property real richChroma: 36
    readonly property real richTone: 80

    // The bases of theme/colors.json, which offers them
    readonly property var bases: ({
        oled: { background: "#000000", surface: "#0a0a0a", surface_variant: "#141414", foreground: "#e0e0e0", foreground_muted: "#828282", border: "#222222", selection_bg: "#1c1c1c" },
        minimal: { background: "#111111", surface: "#181818", surface_variant: "#222222", foreground: "#e0e0e0", foreground_muted: "#8c8c8c", border: "#2a2a2a", selection_bg: "#2a2a2a" },
        grayish: { background: "#1a1b1e", surface: "#23252a", surface_variant: "#2d3036", foreground: "#e6e6e6", foreground_muted: "#9a9eab", border: "#363942", selection_bg: "#32353e" }
    })

    readonly property var m16: [[0.401288, 0.650173, -0.051461], [-0.250268, 1.204414, 0.045854], [-0.002079, 0.048952, 0.953127]]
    readonly property var m16Inv: [[1.8620678, -1.0112547, 0.14918678], [0.38752654, 0.62144744, -0.00897398], [-0.01584150, -0.03412294, 1.0499644]]
    readonly property var toXyz: [[0.41233895, 0.35762064, 0.18051042], [0.2126, 0.7152, 0.0722], [0.01932141, 0.11916382, 0.95034478]]
    readonly property var toRgb: [[3.2413774792388685, -1.5376652402851851, -0.49885366846268053], [-0.9691452513005321, 1.8758853451067872, 0.04156585616912061], [0.05562093689691305, -0.20395524564742123, 1.0571799111220335]]

    function mul(m, v) { return [0, 1, 2].map(i => m[i][0] * v[0] + m[i][1] * v[1] + m[i][2] * v[2]); }
    function yFromTone(tone) {
        const ft = (tone + 16) / 116;
        return 100 * (ft ** 3 > 216 / 24389 ? ft ** 3 : (116 * ft - 16) / (24389 / 27));
    }
    function toneFromY(y) {
        const t = y / 100;
        return 116 * (t > 216 / 24389 ? Math.cbrt(t) : (24389 / 27 * t + 16) / 116) - 16;
    }
    function linear(c) {
        const n = c / 255;
        return 100 * (n <= 0.040449936 ? n / 12.92 : ((n + 0.055) / 1.055) ** 2.4);
    }
    // Python's round(): halves go to the even number
    function roundEven(x) {
        const r = Math.round(x);
        return Math.abs(x % 1) === 0.5 && r % 2 !== 0 ? r - 1 : r;
    }
    function byte(l) {
        const n = Math.max(0, Math.min(100, l)) / 100;
        const v = n <= 0.0031308 ? n * 12.92 : 1.055 * n ** (1 / 2.4) - 0.055;
        return Math.max(0, Math.min(255, roundEven(v * 255)));
    }
    function hex(bytes) { return "#" + bytes.map(b => b.toString(16).padStart(2, "0")).join(""); }

    // Material's default viewing conditions
    readonly property var vc: {
        const la = 200 / Math.PI * yFromTone(50) / 100;
        const d = Math.max(0, Math.min(1, 1 - (1 / 3.6) * Math.exp((-la - 42) / 92)));
        const rgbW = mul(m16, [95.047, 100.0, 108.883]);
        const rgbD = rgbW.map(w => d * (100 / w) + 1 - d);
        const k = 1 / (5 * la + 1);
        const fl = k ** 4 * la + 0.1 * (1 - k ** 4) ** 2 * Math.cbrt(5 * la);
        const n = yFromTone(50) / 100;
        const nbb = 0.725 / n ** 0.2;
        const af = [0, 1, 2].map(i => (fl * rgbD[i] * rgbW[i] / 100) ** 0.42);
        const a = af.map(f => 400 * f / (f + 27.13));
        return { c: 0.69, rgbD: rgbD, fl: fl, n: n, z: 1.48 + Math.sqrt(n), nbb: nbb, aw: (2 * a[0] + a[1] + 0.05 * a[2]) * nbb };
    }

    // [hue, chroma, tone] of a #rrggbb color
    function hct(color) {
        const xyz = mul(toXyz, [1, 3, 5].map(i => linear(parseInt(color.substr(i, 2), 16))));
        const rgb = mul(m16, xyz);
        const a_ = [0, 1, 2].map(i => {
            const d = vc.rgbD[i] * rgb[i];
            const f = (vc.fl * Math.abs(d) / 100) ** 0.42;
            return (d < 0 ? -1 : 1) * 400 * f / (f + 27.13);
        });
        const a = (11 * a_[0] - 12 * a_[1] + a_[2]) / 11;
        const b = (a_[0] + a_[1] - 2 * a_[2]) / 9;
        const u = (20 * a_[0] + 20 * a_[1] + 21 * a_[2]) / 20;
        const p2 = (40 * a_[0] + 20 * a_[1] + a_[2]) / 20;
        const hue = ((Math.atan2(b, a) * 180 / Math.PI) % 360 + 360) % 360;
        const j = 100 * (p2 * vc.nbb / vc.aw) ** (vc.c * vc.z);
        const e = 0.25 * (Math.cos((hue < 20.14 ? hue + 360 : hue) * Math.PI / 180 + 2) + 3.8);
        const t = (50000 / 13 * e * vc.nbb) * Math.hypot(a, b) / (u + 0.305);
        return [hue, t ** 0.9 * (1.64 - 0.29 ** vc.n) ** 0.73 * Math.sqrt(j / 100), toneFromY(xyz[1])];
    }

    function xyz(j, chroma, hue) {
        const alpha = chroma === 0 || j === 0 ? 0 : chroma / Math.sqrt(j / 100);
        const t = (alpha / (1.64 - 0.29 ** vc.n) ** 0.73) ** (1 / 0.9);
        const h = hue * Math.PI / 180;
        const e = 0.25 * (Math.cos(h + 2) + 3.8);
        const p1 = e * (50000 / 13) * vc.nbb;
        const p2 = vc.aw * (j / 100) ** (1 / vc.c / vc.z) / vc.nbb;
        const sin = Math.sin(h), cos = Math.cos(h);
        const g = 23 * (p2 + 0.305) * t / (23 * p1 + 11 * t * cos + 108 * t * sin);
        const a = g * cos, b = g * sin;
        const a_ = [(460 * p2 + 451 * a + 288 * b) / 1403, (460 * p2 - 891 * a - 261 * b) / 1403, (460 * p2 - 220 * a - 6300 * b) / 1403];
        return mul(m16Inv, [0, 1, 2].map(i => {
            const base = Math.max(0, 27.13 * Math.abs(a_[i]) / (400 - Math.abs(a_[i])));
            return (a_[i] < 0 ? -1 : 1) * (100 / vc.fl) * base ** (1 / 0.42) / vc.rgbD[i];
        }));
    }

    function linearRgb(hue, chroma, tone) {
        const y = yFromTone(tone);
        let lo = 0, hi = 100;
        for (let i = 0; i < 40; i++) {
            const mid = (lo + hi) / 2;
            if (xyz(mid, chroma, hue)[1] < y) lo = mid; else hi = mid;
        }
        return mul(toRgb, xyz((lo + hi) / 2, chroma, hue));
    }

    function inGamut(rgb) { return rgb.every(c => c >= -0.01 && c <= 100.01); }

    function fromHct(hue, chroma, tone) {
        if (chroma < 0.5 || tone <= 0.01 || tone >= 99.99) {
            const v = byte(yFromTone(tone));
            return hex([v, v, v]);
        }
        let rgb = linearRgb(hue, chroma, tone);
        if (!inGamut(rgb)) {
            let lo = 0, hi = chroma;
            for (let i = 0; i < 25; i++) {
                const mid = (lo + hi) / 2;
                if (inGamut(linearRgb(hue, mid, tone))) lo = mid; else hi = mid;
            }
            rgb = linearRgb(hue, lo, tone);
        }
        return hex(rgb.map(byte));
    }

    function tint(color, hue, amount) {
        const own = hct(color);
        const a = own[1] * Math.cos(own[0] * Math.PI / 180) + amount * Math.cos(hue * Math.PI / 180);
        const b = own[1] * Math.sin(own[0] * Math.PI / 180) + amount * Math.sin(hue * Math.PI / 180);
        return fromHct(((Math.atan2(b, a) * 180 / Math.PI) % 360 + 360) % 360, Math.hypot(a, b), own[2]);
    }

    // { base, accent } as `step` shows them, like palette.apply()
    function apply(baseKey, accent, step) {
        const base = bases[baseKey] ?? bases.minimal;
        const color = String(accent).toLowerCase();
        const own = hct(color);
        if (!tints[step] || own[1] < minChroma) return { base: base, accent: color };
        const [surfaces, text, lines] = tints[step];
        const out = {};
        for (const key in base) {
            const amount = key === "foreground" ? text : (key === "foreground_muted" || key === "border") ? lines : surfaces;
            out[key] = tint(base[key], own[0], amount);
        }
        return { base: out, accent: step === "rich" ? fromHct(own[0], Math.max(own[1], richChroma), richTone) : color };
    }

    // The support color beside the accent, like palette.support(): off, neighbor, quiet or wallpaper.
    // hues: the wallpaper's chroma in each slice of hue, as wallpaper.py measures it.
    readonly property var supports: ["off", "neighbor", "quiet", "wallpaper"]
    function support(accent, mode, hues) {
        const color = String(accent).toLowerCase();
        const own = hct(color);
        if (!supports.slice(1).includes(mode) || own[1] < minChroma) return color;
        if (mode === "neighbor") return fromHct((own[0] + 40) % 360, own[1], own[2]);
        if (mode === "wallpaper" && hues && hues.length) {
            const width = 360 / hues.length;
            let amount = 0, farHue = 0;
            hues.forEach((v, i) => {
                const h = (i + 0.5) * width;
                if (hueGap(h, own[0]) >= 60 && (v > amount || (v === amount && h > farHue))) { amount = v; farHue = h; }
            });
            if (amount >= 0.3) return fromHct(farHue, Math.max(own[1], 40), Math.max(own[2], 75));
        }
        return fromHct(own[0], own[1] * 0.45, 75);
    }

    // [base, step] for a measured wallpaper and an accent, like look.choose() in theme/look.py
    function hueGap(a, b) { const d = Math.abs(a - b) % 360; return Math.min(d, 360 - d); }
    function choose(measured, accent) {
        const own = hct(String(accent).toLowerCase());
        const gray = own[1] < minChroma;
        const edge = measured.edge;
        const base = edge < 12 ? "oled" : edge < 30 ? "minimal"
            : !gray && hueGap(own[0], hct(bases.grayish.background)[0]) > 90 ? "minimal" : "grayish";
        if (gray) return [base, "accent"];
        const width = 360 / measured.hues.length;
        let strength = 0;
        measured.hues.forEach((v, i) => { if (hueGap((i + 0.5) * width, own[0]) <= 30) strength += v; });
        const c = measured.concentration;
        return [base, c >= 0.8 && strength >= 6 ? "rich" : c >= 0.5 && strength >= 2.5 ? "soft" : "accent"];
    }
}
