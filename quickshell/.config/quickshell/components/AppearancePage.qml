import QtQuick
import "."
import "appearance"
import "settings"

// Appearance Settings Page: Coordinates Theme Base, Accent, Radius, Speed, and Save Action
Item {
    id: appearanceRoot

    property var themeData: ({})

    // The bases in theme/colors.json: `gray` is its surface_variant, `light` its foreground.
    readonly property var bases: [
        { label: "OLED", value: "oled", fill: "#000000", gray: "#141414", light: "#e0e0e0" },
        { label: "Minimal", value: "minimal", fill: "#111111", gray: "#222222", light: "#e0e0e0" },
        { label: "Grayish", value: "grayish", fill: "#1a1b1e", gray: "#2d3036", light: "#e6e6e6" }
    ]

    // Pure in-memory draft state: zero background subprocesses while clicking!
    property string draftBase: themeData.base ?? "minimal"
    property string draftAccent: themeData.accent ?? Defaults.accent
    property int draftRadius: themeData.border_radius ?? 16
    property int draftPadding: themeData.internal_padding ?? 12
    property real draftSpeed: typeof themeData.anim_speed === "number" ? themeData.anim_speed : 1.0
    property string draftStyle: themeData.anim_style ?? "grow"
    property bool draftAutoAccent: Boolean(themeData.auto_accent)
    property string draftFolderIcons: themeData.folder_icons ?? "muted"
    property string draftFrameShadow: themeData.frame_shadow ?? "off"
    property string draftWindowShadow: themeData.window_shadow ?? "off"
    property string draftFocusBorder: themeData.focus_border ?? "lit"
    property int draftBorderWidth: typeof themeData.border_width === "number" ? themeData.border_width : 1
    property int draftBlur: typeof themeData.blur === "number" ? themeData.blur : 50
    property int draftGrain: typeof themeData.grain === "number" ? themeData.grain : 20
    property real draftWindowOpacity: typeof themeData.window_opacity === "number" ? themeData.window_opacity : 0.8
    readonly property var shadowChoices: ["off", "faint", "soft", "deep"].map(v => ({ label: v[0].toUpperCase() + v.slice(1), value: v }))
    property bool isApplying: false

    readonly property bool hasChanges: {
        if (draftBase !== (themeData.base ?? "minimal")) return true;
        if ((draftAccent ?? "").toLowerCase() !== (themeData.accent ?? Defaults.accent).toLowerCase()) return true;
        if (draftRadius !== (themeData.border_radius ?? 16)) return true;
        if (draftPadding !== (themeData.internal_padding ?? 12)) return true;
        if (Math.abs(draftSpeed - (themeData.anim_speed ?? 1.0)) > 0.05) return true;
        if (draftStyle !== (themeData.anim_style ?? "grow")) return true;
        if (draftAutoAccent !== Boolean(themeData.auto_accent)) return true;
        if (draftFolderIcons !== (themeData.folder_icons ?? "muted")) return true;
        if (draftFrameShadow !== (themeData.frame_shadow ?? "off")) return true;
        if (draftWindowShadow !== (themeData.window_shadow ?? "off")) return true;
        if (draftFocusBorder !== (themeData.focus_border ?? "lit")) return true;
        if (draftBorderWidth !== (typeof themeData.border_width === "number" ? themeData.border_width : 1)) return true;
        if (draftBlur !== (typeof themeData.blur === "number" ? themeData.blur : 50)) return true;
        if (draftGrain !== (typeof themeData.grain === "number" ? themeData.grain : 20)) return true;
        if (Math.abs(draftWindowOpacity - (themeData.window_opacity ?? 0.8)) > 0.005) return true;
        return false;
    }

    function resetDraft(): void {
        draftBase = themeData.base ?? "minimal";
        draftAccent = themeData.accent ?? Defaults.accent;
        draftRadius = themeData.border_radius ?? 16;
        draftPadding = themeData.internal_padding ?? 12;
        draftSpeed = typeof themeData.anim_speed === "number" ? themeData.anim_speed : 1.0;
        draftStyle = themeData.anim_style ?? "grow";
        draftAutoAccent = Boolean(themeData.auto_accent);
        draftFolderIcons = themeData.folder_icons ?? "muted";
        draftFrameShadow = themeData.frame_shadow ?? "off";
        draftWindowShadow = themeData.window_shadow ?? "off";
        draftFocusBorder = themeData.focus_border ?? "lit";
        draftBorderWidth = typeof themeData.border_width === "number" ? themeData.border_width : 1;
        draftBlur = typeof themeData.blur === "number" ? themeData.blur : 50;
        draftGrain = typeof themeData.grain === "number" ? themeData.grain : 20;
        draftWindowOpacity = typeof themeData.window_opacity === "number" ? themeData.window_opacity : 0.8;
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
            "--anim-style", draftStyle,
            "--auto-accent", draftAutoAccent ? "on" : "off",
            "--folder-icons", draftFolderIcons,
            "--frame-shadow", draftFrameShadow,
            "--window-shadow", draftWindowShadow,
            "--focus-border", draftFocusBorder,
            "--border-width", String(draftBorderWidth),
            "--blur", String(draftBlur),
            "--grain", String(draftGrain),
            "--window-opacity", String(draftWindowOpacity)
        ];
        if (!draftAutoAccent && draftAccent) {
            args.push("--accent", draftAccent);
        }
        Motion.setSpeed(draftSpeed);
        appearanceRoot.applyRequested(args);
    }

    signal applyRequested(var args)

    Flickable {
        id: flick
        anchors.top: parent.top
        anchors.bottom: footer.top
        anchors.bottomMargin: 8
        anchors.left: parent.left
        anchors.right: parent.right
        contentWidth: width
        contentHeight: sections.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Column {
            id: sections
            width: parent.width - 12
            spacing: 24

            ChoiceSection {
                theme: appearanceRoot.themeData
                title: "Base"
                choices: appearanceRoot.bases
                current: appearanceRoot.draftBase
                onChosen: v => appearanceRoot.draftBase = v
            }

            AccentSection {
                theme: appearanceRoot.themeData
                isAuto: appearanceRoot.draftAutoAccent
                selectedAccent: appearanceRoot.draftAccent
                onToggleAuto: appearanceRoot.draftAutoAccent = !appearanceRoot.draftAutoAccent
                onAccentSelected: color => appearanceRoot.draftAccent = color
            }

            FolderSection {
                readonly property var base: appearanceRoot.bases.find(b => b.value === appearanceRoot.draftBase) ?? appearanceRoot.bases[1]
                theme: appearanceRoot.themeData
                gray: base.gray
                light: base.light
                accent: appearanceRoot.draftAccent || Defaults.accent
                current: appearanceRoot.draftFolderIcons
                onChosen: v => appearanceRoot.draftFolderIcons = v
            }

            ChoiceSection {
                theme: appearanceRoot.themeData
                title: "Shadows"
                description: "Under the frame, popovers and dialogs"
                choices: appearanceRoot.shadowChoices
                current: appearanceRoot.draftFrameShadow
                onChosen: v => appearanceRoot.draftFrameShadow = v
            }

            ChoiceSection {
                theme: appearanceRoot.themeData
                title: "Window shadow"
                description: "A soft shadow under windows"
                choices: appearanceRoot.shadowChoices
                current: appearanceRoot.draftWindowShadow
                onChosen: v => appearanceRoot.draftWindowShadow = v
            }

            // Lit fades the muted accent down from the top edge; Spread lays one gradient over
            // the whole screen, so each window shows its own part of it.
            ChoiceSection {
                theme: appearanceRoot.themeData
                title: "Focus border"
                description: "The outline of the window you're using"
                choices: [
                    { label: "Lit", value: "lit" },
                    { label: "Accent", value: "accent" },
                    { label: "Soft", value: "soft" },
                    { label: "Neutral", value: "neutral" },
                    { label: "Spread", value: "spread" }
                ]
                current: appearanceRoot.draftFocusBorder
                onChosen: v => appearanceRoot.draftFocusBorder = v
            }

            ChoiceSection {
                theme: appearanceRoot.themeData
                title: "Border width"
                face: "mono"
                description: "Around every window"
                value: current + " px"
                choices: [1, 2, 3].map(n => ({ label: String(n), value: n }))
                current: appearanceRoot.draftBorderWidth
                onChosen: v => appearanceRoot.draftBorderWidth = v
            }

            SliderSection {
                theme: appearanceRoot.themeData
                title: "Window opacity"
                description: "The background of the terminal and Files"
                value: shown >= 1 ? "Solid" : Math.round(shown * 100) + "%"
                from: 0.5
                to: 1
                step: 0.05
                current: appearanceRoot.draftWindowOpacity
                onChosen: v => appearanceRoot.draftWindowOpacity = v
            }

            SliderSection {
                theme: appearanceRoot.themeData
                title: "Blur"
                description: "Behind see-through windows, the frame and popovers"
                value: shown <= 0 ? "Off" : Math.round(shown) + "%"
                from: 0
                to: 100
                step: 10
                current: appearanceRoot.draftBlur
                onChosen: v => appearanceRoot.draftBlur = Math.round(v)
            }

            // The grain is part of niri's blur, so it folds away when the blur is off.
            Unfold {
                open: appearanceRoot.draftBlur > 0
                gap: 0
                SliderSection {
                    theme: appearanceRoot.themeData
                    title: "Grain"
                    description: "Fine noise over the blur, which also hides its banding"
                    value: shown <= 0 ? "None" : Math.round(shown) + "%"
                    from: 0
                    to: 100
                    step: 10
                    current: appearanceRoot.draftGrain
                    onChosen: v => appearanceRoot.draftGrain = Math.round(v)
                }
            }

            ChoiceSection {
                theme: appearanceRoot.themeData
                title: "Corner radius"
                face: "mono"
                value: current + " px"
                choices: [0, 8, 12, 16, 20, 24].map(n => ({ label: String(n), value: n, corner: n / 2 }))
                current: appearanceRoot.draftRadius
                onChosen: v => appearanceRoot.draftRadius = v
            }

            ChoiceSection {
                theme: appearanceRoot.themeData
                title: "Inner spacing"
                face: "mono"
                description: "Space inside popovers, dialogs and the launcher"
                value: current + " px"
                choices: [6, 8, 10, 12, 14, 16].map(n => ({ label: String(n), value: n }))
                current: appearanceRoot.draftPadding
                onChosen: v => appearanceRoot.draftPadding = v
            }

            // niri doesn't animate at all when the speed is Off, so the style folds away.
            Unfold {
                open: appearanceRoot.draftSpeed > 0
                gap: 0
                StyleSection {
                    theme: appearanceRoot.themeData
                    speed: appearanceRoot.draftSpeed
                    current: appearanceRoot.draftStyle
                    onChosen: v => appearanceRoot.draftStyle = v
                }
            }

            SpeedSection {
                theme: appearanceRoot.themeData
                current: appearanceRoot.draftSpeed
                onChosen: v => appearanceRoot.draftSpeed = v
            }
        }
    }

    ScrollPill {
        anchors.right: parent.right
        view: flick
        theme: appearanceRoot.themeData
    }

    ActionFooter {
        id: footer
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.rightMargin: 12
        themeData: appearanceRoot.themeData
        hasChanges: appearanceRoot.hasChanges
        isApplying: appearanceRoot.isApplying
        onResetRequested: appearanceRoot.resetDraft()
        onSaveRequested: appearanceRoot.saveChanges()
    }
}
