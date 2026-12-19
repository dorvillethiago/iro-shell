pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Unified Motion Design System & Animation Tokens for QuickShell
// Provides harmonious timing, physics-based easing curves, and interaction scales
Singleton {
    id: motion

    // Active speed multiplier (0.0 = instant/off, 0.6 = fast, 1.0 = normal, 1.4 = smooth)
    property real speedFactor: 1.0

    // Reactive Theme Connection for live animation speed changes
    FileView {
        id: themeFile
        path: Quickshell.env("HOME") + "/.cache/theme/theme.json"
        watchChanges: true
        blockLoading: true
        onFileChanged: themeFile.reload()
        onLoaded: motion.applyTheme()
    }

    function reloadFromTheme(): void {
        themeFile.reload();
    }

    function applyTheme(): void {
        try {
            const raw = themeFile.text();
            if (!raw) return;
            const data = JSON.parse(raw);
            const val = data.anim_speed ?? data.animation_speed;
            if (val !== undefined && val !== null) {
                const num = Number(val);
                if (!isNaN(num)) {
                    speedFactor = Math.max(0.0, num);
                }
            }
        } catch (e) {
            // retain current speedFactor
        }
    }

    function setSpeed(val): void {
        const num = Number(val);
        if (!isNaN(num)) {
            speedFactor = Math.max(0.0, num);
        }
    }

    Component.onCompleted: {
        applyTheme();
    }

    // -------------------------------------------------------------
    // Timing Tokens (milliseconds) - dynamically scaled by speedFactor
    // -------------------------------------------------------------
    readonly property int durInstant: speedFactor === 0 ? 0 : Math.max(1, Math.round(80 * speedFactor))
    readonly property int durFast: speedFactor === 0 ? 0 : Math.max(1, Math.round(150 * speedFactor))
    readonly property int durNormal: speedFactor === 0 ? 0 : Math.max(1, Math.round(240 * speedFactor))
    readonly property int durSlow: speedFactor === 0 ? 0 : Math.max(1, Math.round(350 * speedFactor))
    readonly property int durShellFade: speedFactor === 0 ? 0 : Math.max(1, Math.round(450 * speedFactor))
    readonly property int durExit: speedFactor === 0 ? 0 : Math.max(1, Math.round(200 * speedFactor))
    readonly property int durWallpaper: speedFactor === 0 ? 0 : Math.max(1, Math.round(1000 * speedFactor))   // one wallpaper fading into the next

    // Settings closing: its pages (another process) fade over settingsPagesOut, and the shell's
    // frame waits settingsFoldWait before it folds, so the pages are mostly gone by then and none
    // is left past the frame's edge. Change one and look at the other.
    readonly property int settingsPagesOut: durFast
    readonly property int settingsFoldWait: durInstant

    // -------------------------------------------------------------
    // Easing Curves (Physics & Motion Profiles)
    // -------------------------------------------------------------
    readonly property int easeStandard: Easing.OutCubic      // Natural deceleration for sizes/positions
    readonly property int easeEmphasized: Easing.OutQuart    // Expressive high-impact deceleration
    readonly property int easeSnappy: Easing.OutQuad         // Ultra-responsive hover reactions
    readonly property int easeSpring: Easing.OutBack         // Tactile overshoot bounce for pills & cards
    readonly property int easeExit: Easing.InQuad            // Swift, clean exit without lingering
    readonly property int easeInOut: Easing.InOutCubic       // Balanced symmetrical morphing

    // -------------------------------------------------------------
    // Physics & Interaction Constants
    // -------------------------------------------------------------
    readonly property real overshootBounce: speedFactor === 0 ? 1.0 : 1.30             // Tactile energetic bounce for buttons/pills
    readonly property real overshootSubtle: speedFactor === 0 ? 1.0 : 1.12             // Elegant gentle pop for dialog windows
    readonly property real overshootShape: speedFactor === 0 ? 0 : 0.9                  // The island settling to a new size: a slight give
    readonly property real scaleHover: speedFactor === 0 ? 1.0 : 1.08                  // Standard hover scale
    readonly property real scalePress: speedFactor === 0 ? 1.0 : 0.94                  // Standard tactile press depression
    readonly property real scaleIntro: speedFactor === 0 ? 1.0 : 1.04                  // The chassis settling to its size at startup
}
