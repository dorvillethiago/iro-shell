import QtQuick
import "."
import "appearance"

// Appearance Settings Page: Coordinates Theme Base, Accent, Radius, Speed, and Save Action
Item {
    id: appearanceRoot

    property var themeData: ({})
    property string fontFamily: ""

    // Pure in-memory draft state: zero background subprocesses while clicking!
    property string draftBase: themeData.base ?? "minimal"
    property string draftAccent: themeData.accent ?? Defaults.accent
    property int draftRadius: themeData.border_radius ?? 16
    property int draftPadding: themeData.internal_padding ?? 12
    property real draftSpeed: typeof themeData.anim_speed === "number" ? themeData.anim_speed : 1.0
    property bool draftAutoAccent: Boolean(themeData.auto_accent)
    property bool isApplying: false

    readonly property bool hasChanges: {
        if (draftBase !== (themeData.base ?? "minimal")) return true;
        if ((draftAccent ?? "").toLowerCase() !== (themeData.accent ?? Defaults.accent).toLowerCase()) return true;
        if (draftRadius !== (themeData.border_radius ?? 16)) return true;
        if (draftPadding !== (themeData.internal_padding ?? 12)) return true;
        if (Math.abs(draftSpeed - (themeData.anim_speed ?? 1.0)) > 0.05) return true;
        if (draftAutoAccent !== Boolean(themeData.auto_accent)) return true;
        return false;
    }

    function resetDraft(): void {
        draftBase = themeData.base ?? "minimal";
        draftAccent = themeData.accent ?? Defaults.accent;
        draftRadius = themeData.border_radius ?? 16;
        draftPadding = themeData.internal_padding ?? 12;
        draftSpeed = typeof themeData.anim_speed === "number" ? themeData.anim_speed : 1.0;
        draftAutoAccent = Boolean(themeData.auto_accent);
    }

    onThemeDataChanged: {
        if (!isApplying) {
            resetDraft();
        }
        if (themeData && themeData.anim_speed !== undefined) {
            Motion.setSpeed(themeData.anim_speed);
        }
    }

    onIsApplyingChanged: {
        if (!isApplying) {
            resetDraft();
        }
    }

    function saveChanges(): void {
        let args = [
            "--base", draftBase,
            "--radius", String(draftRadius),
            "--internal-padding", String(draftPadding),
            "--anim-speed", String(draftSpeed),
            "--auto-accent", draftAutoAccent ? "on" : "off"
        ];
        if (!draftAutoAccent && draftAccent) {
            args.push("--accent", draftAccent);
        }
        Motion.setSpeed(draftSpeed);
        appearanceRoot.applyRequested(args);
    }

    signal applyRequested(var args)

    Column {
        id: appearanceCol
        anchors.fill: parent
        anchors.leftMargin: 2
        anchors.rightMargin: 2
        spacing: 14

        // Section 1: Dark Base Variant Cards
        BaseSection {
            width: parent.width
            themeData: appearanceRoot.themeData
            fontFamily: appearanceRoot.fontFamily
            selectedBase: appearanceRoot.draftBase
            onBaseSelected: (key) => appearanceRoot.draftBase = key
        }

        // Section 2: Accent Color Swatches & Auto-Accent Mode
        AccentSection {
            width: parent.width
            themeData: appearanceRoot.themeData
            fontFamily: appearanceRoot.fontFamily
            isAuto: appearanceRoot.draftAutoAccent
            selectedAccent: appearanceRoot.draftAccent
            onToggleAuto: appearanceRoot.draftAutoAccent = !appearanceRoot.draftAutoAccent
            onAccentSelected: (color) => appearanceRoot.draftAccent = color
        }

        // Section 3: Corner Radius Presets
        RadiusSection {
            width: parent.width
            themeData: appearanceRoot.themeData
            fontFamily: appearanceRoot.fontFamily
            selectedRadius: appearanceRoot.draftRadius
            onRadiusSelected: (rad) => appearanceRoot.draftRadius = rad
        }

        // Section 4: Internal Padding Presets
        PaddingSection {
            width: parent.width
            themeData: appearanceRoot.themeData
            fontFamily: appearanceRoot.fontFamily
            selectedPadding: appearanceRoot.draftPadding
            onPaddingSelected: (pad) => appearanceRoot.draftPadding = pad
        }

        // Section 5: Animation Speed Presets & Live Motion Preview
        SpeedSection {
            width: parent.width
            themeData: appearanceRoot.themeData
            fontFamily: appearanceRoot.fontFamily
            selectedSpeed: appearanceRoot.draftSpeed
            onSpeedSelected: (spd) => appearanceRoot.draftSpeed = spd
        }

        // Section 6: Save & Discard Action Footer
        ActionFooter {
            width: parent.width
            themeData: appearanceRoot.themeData
            fontFamily: appearanceRoot.fontFamily
            hasChanges: appearanceRoot.hasChanges
            isApplying: appearanceRoot.isApplying
            onResetRequested: appearanceRoot.resetDraft()
            onSaveRequested: appearanceRoot.saveChanges()
        }
    }
}
