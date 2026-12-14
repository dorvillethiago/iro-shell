import QtQuick
import Quickshell
import Quickshell.Io
import "."
import "appearance"
import "settings"

// Colors: the accent, the base and how much of the accent's color it takes on, and the
// folder icons. Choices are drafts until saved, like Appearance's.
Item {
    id: colorsRoot

    property var themeData: ({})
    property bool isApplying: false

    // The accent as chosen: rich shows a faint one more colorful. Functions, not bindings:
    // onThemeDataChanged can run before a binding has caught up. A theme from before the
    // step "none" went shows it as the gray accent it gave.
    function savedAccent(): string {
        return themeData.color === "none" ? ThemePalette.grayAccent : (themeData.chosen_accent ?? themeData.accent ?? Defaults.accent);
    }
    function savedColor(): string { return ThemePalette.steps.includes(themeData.color) ? themeData.color : "accent"; }

    property string draftBase: themeData.base ?? "minimal"
    property string draftAccent: savedAccent()
    property bool draftAutoAccent: Boolean(themeData.auto_accent)
    property bool draftAutoLook: Boolean(themeData.auto_look)
    property string draftColor: savedColor()
    property string draftFolderIcons: themeData.folder_icons ?? "muted"
    property string draftSupport: themeData.support ?? "off"

    // The wallpaper's hues, for the support color it would give: the gallery keeps them, and
    // one not in it (one being tried) is measured once.
    FileView {
        id: galleryFile
        path: Quickshell.env("HOME") + "/.cache/theme/wallpapers.json"
        watchChanges: true
        onFileChanged: reload()
    }
    readonly property var galleryHues: {
        try {
            const item = (JSON.parse(galleryFile.text() || "{}").wallpapers ?? []).find(w => w.path === themeData.wallpaper);
            return item?.look?.hues ?? null;
        } catch (e) {
            return null;
        }
    }
    property var measuredHues: null
    property string measuredPath: ""
    readonly property var wallpaperHues: galleryHues ?? (measuredPath === themeData.wallpaper ? measuredHues : null) ?? []
    function measureWallpaper(): void {
        const path = themeData.wallpaper ?? "";
        if (!path || galleryHues || measuredPath === path) return;
        measuredPath = path;
        measuredHues = null;
        lookProc.running = false;
        lookProc.path = path;
        lookProc.command = ["python3", Quickshell.env("HOME") + "/dotfiles/theme/wallpaper.py", "--look", path];
        lookProc.running = true;
    }
    Process {
        id: lookProc
        property string path: ""
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const m = JSON.parse(text);
                    if (Array.isArray(m?.hues) && lookProc.path === colorsRoot.measuredPath) colorsRoot.measuredHues = m.hues;
                } catch (e) {}
            }
        }
    }
    onGalleryHuesChanged: measureWallpaper()
    Component.onCompleted: measureWallpaper()

    // The base and accent being drafted, as the theme would show them
    readonly property var drafted: ThemePalette.apply(draftBase, draftAccent, draftColor)

    readonly property bool hasChanges: draftBase !== (themeData.base ?? "minimal")
        || draftAccent.toLowerCase() !== savedAccent().toLowerCase()
        || draftAutoAccent !== Boolean(themeData.auto_accent)
        || draftAutoLook !== Boolean(themeData.auto_look)
        || draftColor !== savedColor()
        || draftFolderIcons !== (themeData.folder_icons ?? "muted")
        || draftSupport !== (themeData.support ?? "off")

    function resetDraft(): void {
        draftBase = themeData.base ?? "minimal";
        draftAccent = savedAccent();
        draftAutoAccent = Boolean(themeData.auto_accent);
        draftAutoLook = Boolean(themeData.auto_look);
        draftColor = savedColor();
        draftFolderIcons = themeData.folder_icons ?? "muted";
        draftSupport = themeData.support ?? "off";
    }

    onThemeDataChanged: {
        if (!isApplying) resetDraft();
        measureWallpaper();
    }
    onIsApplyingChanged: if (!isApplying) resetDraft()

    function saveChanges(): void {
        let args = [
            "--base", draftBase,
            "--color", draftColor,
            "--auto-accent", draftAutoAccent ? "on" : "off",
            "--auto-look", draftAutoLook ? "on" : "off",
            "--support", draftSupport,
            "--folder-icons", draftFolderIcons
        ];
        if (!draftAutoAccent && draftAccent) {
            args.push("--accent", draftAccent);
        }
        colorsRoot.applyRequested(args);
    }

    signal applyRequested(var args)

    Flickable {
        id: flick
        layer.enabled: visibleArea.heightRatio < 1.0
        layer.effect: ScrollFade { view: flick }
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

            AccentSection {
                theme: colorsRoot.themeData
                isAuto: colorsRoot.draftAutoAccent
                selectedAccent: colorsRoot.draftAccent
                onToggleAuto: colorsRoot.draftAutoAccent = !colorsRoot.draftAutoAccent
                onAccentSelected: color => colorsRoot.draftAccent = color
            }

            SupportSection {
                theme: colorsRoot.themeData
                current: colorsRoot.draftSupport
                accent: colorsRoot.drafted.accent
                hues: colorsRoot.wallpaperHues
                onChosen: mode => colorsRoot.draftSupport = mode
            }

            LookSection {
                theme: colorsRoot.themeData
                base: colorsRoot.draftBase
                step: colorsRoot.draftColor
                accent: colorsRoot.draftAccent
                isAuto: colorsRoot.draftAutoLook
                support: colorsRoot.draftSupport
                hues: colorsRoot.wallpaperHues
                onToggleAuto: colorsRoot.draftAutoLook = !colorsRoot.draftAutoLook
                onChosen: (base, step) => {
                    colorsRoot.draftBase = base;
                    colorsRoot.draftColor = step;
                }
            }

            FolderSection {
                theme: colorsRoot.themeData
                gray: colorsRoot.drafted.base.surface_variant
                light: colorsRoot.drafted.base.foreground
                accent: colorsRoot.drafted.accent
                current: colorsRoot.draftFolderIcons
                onChosen: v => colorsRoot.draftFolderIcons = v
            }
        }
    }

    ScrollPill {
        anchors.right: parent.right
        view: flick
        theme: colorsRoot.themeData
    }

    ActionFooter {
        id: footer
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.rightMargin: 12
        themeData: colorsRoot.themeData
        hasChanges: colorsRoot.hasChanges
        isApplying: colorsRoot.isApplying
        onResetRequested: colorsRoot.resetDraft()
        onSaveRequested: colorsRoot.saveChanges()
    }
}
