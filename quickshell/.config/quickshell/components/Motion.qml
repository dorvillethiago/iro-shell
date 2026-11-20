pragma Singleton
import QtQuick
import Quickshell

// Unified Motion Design System & Animation Tokens for QuickShell
// Provides harmonious timing, physics-based easing curves, and interaction scales
Singleton {
    id: motion

    // -------------------------------------------------------------
    // Timing Tokens (milliseconds)
    // -------------------------------------------------------------
    readonly property int durInstant: 80      // Tactile clicks & press depression
    readonly property int durFast: 150        // Hover reactions, color fades, border glow
    readonly property int durNormal: 240      // Geometry shifts, size morphing, pill changes
    readonly property int durSlow: 350        // Modal pop, drawer entrance, window transitions
    readonly property int durShellFade: 450   // Desktop chassis & shell entrance fade-in
    readonly property int durExit: 200        // Graceful exits and dismissals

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
    readonly property real overshootBounce: 1.30             // Tactile energetic bounce for buttons/pills
    readonly property real overshootSubtle: 1.12             // Elegant gentle pop for dialog windows
    readonly property real scaleHover: 1.08                  // Standard hover scale
    readonly property real scalePress: 0.94                  // Standard tactile press depression
}
