pragma Singleton
import QtQuick
import Quickshell

// Unified Motion Design System & Animation Tokens for QuickShell
// Provides harmonious timing, physics-based easing curves, and interaction scales
Singleton {
    id: motion

    // The pace of every animation: 1, the shell's one speed (no setting). 0 means none at all:
    // the tests start with it (IRO_MOTION_SPEED=0, tests/qml/run.py), and some change it with setSpeed.
    property real speedFactor: {
        const env = Number(Quickshell.env("IRO_MOTION_SPEED") ?? "");
        return Quickshell.env("IRO_MOTION_SPEED") && !isNaN(env) ? Math.max(0.0, env) : 1.0;
    }

    function setSpeed(val): void {
        const num = Number(val);
        if (!isNaN(num)) {
            speedFactor = Math.max(0.0, num);
        }
    }

    // -------------------------------------------------------------
    // Timing Tokens (milliseconds) - dynamically scaled by speedFactor
    // -------------------------------------------------------------
    readonly property int durInstant: speedFactor === 0 ? 0 : Math.max(1, Math.round(80 * speedFactor))
    readonly property int durFast: speedFactor === 0 ? 0 : Math.max(1, Math.round(150 * speedFactor))
    readonly property int durNormal: speedFactor === 0 ? 0 : Math.max(1, Math.round(240 * speedFactor))
    readonly property int durSlow: speedFactor === 0 ? 0 : Math.max(1, Math.round(350 * speedFactor))
    readonly property int durShellFade: speedFactor === 0 ? 0 : Math.max(1, Math.round(450 * speedFactor))
    readonly property int durWallpaper: speedFactor === 0 ? 0 : Math.max(1, Math.round(1000 * speedFactor))   // one wallpaper fading into the next

    readonly property int durCaret: speedFactor === 0 ? 0 : Math.max(1, Math.round(600 * speedFactor))   // a text cursor fading out, or in

    // Settings closing: its pages (another process) fade over settingsPagesOut; the island waits
    // that long before coming back.
    readonly property int settingsPagesOut: durFast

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
    readonly property real overshootReturn: speedFactor === 0 ? 0 : 1.7                 // The island back from under a full-screen window: a tenth too far
    readonly property real scalePress: speedFactor === 0 ? 0 : 0.94                  // Standard tactile press depression
}
