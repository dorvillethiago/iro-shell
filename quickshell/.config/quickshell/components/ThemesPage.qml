pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "."
import "appearance"
import "settings"

// Themes: pick a curated palette, toggle wallpaper tinting, and choose folder icon style.
// Each choice applies at once. The dialog runs one apply at a time and keeps only the newest
// waiting, so the page keeps showing its own choices until the applies are done.
Item {
    id: themesRoot

    property var themeData: ({})
    property bool isApplying: false

    // Single source of truth: theme/colors.json (overridable via IRO_COLORS_JSON in tests).
    FileView {
        id: catalogFile
        path: Quickshell.env("IRO_COLORS_JSON") || (Quickshell.env("HOME") + "/dotfiles/theme/colors.json")
        blockLoading: true
        printErrors: false
        onLoaded: themesRoot.parseCatalog()
    }

    property var themeList: []
    property var themesById: ({})
    property string defaultTheme: "iro"

    // Material You's colors as last made from the wallpaper (theme/material.py), for its card
    FileView {
        id: materialFile
        path: Quickshell.env("HOME") + "/.cache/theme/material.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: themesRoot.parseCatalog()
    }
    function madeFromWallpaper(entry: var): var {
        let made = null;
        try { made = JSON.parse(materialFile.text() || "{}").theme; } catch (e) {}
        return entry.dynamic && made ? Object.assign({}, entry, made, { name: entry.name, dynamic: true }) : entry;
    }
    function parseCatalog(): void {
        try {
            const parsed = JSON.parse(catalogFile.text() || "{}");
            const raw = parsed.themes ?? {};
            const list = [];
            for (const key of Object.keys(raw)) {
                const entry = themesRoot.madeFromWallpaper(raw[key]);
                const norm = entry.ansi?.normal ?? {};
                list.push(Object.assign({
                    id: key,
                    swatches: [entry.accent, entry.support, norm.red, norm.green, norm.yellow, norm.blue].filter(Boolean)
                }, entry));
            }
            const byId = {};
            for (const t of list)
                byId[t.id] = t;          // Material You: as made from the wallpaper
            themesById = byId;
            themeList = list;
            if (parsed.default?.theme) defaultTheme = parsed.default.theme;
        } catch (e) {}
    }

    Component.onCompleted: parseCatalog()

    function savedTheme(): string {
        return themeData.theme ?? defaultTheme;
    }
    function savedThemeWallpaper(): bool {
        return themeData.theme_wallpaper !== undefined ? Boolean(themeData.theme_wallpaper) : false;
    }
    function savedThemeWallpaperStrength(): int {
        return typeof themeData.theme_wallpaper_strength === "number" ? Math.round(themeData.theme_wallpaper_strength) : 50;
    }

    property string draftTheme: savedTheme()
    property bool draftThemeWallpaper: savedThemeWallpaper()
    property int draftThemeWallpaperStrength: savedThemeWallpaperStrength()
    property string draftFolderIcons: themeData.folder_icons ?? "muted"

    readonly property var draftedTheme: themesById[draftTheme] ?? ({
        background: themeData.background ?? Defaults.background,
        surface: themeData.surface ?? Defaults.surface,
        surface_variant: themeData.surface_variant ?? Defaults.surfaceVariant,
        foreground: themeData.foreground ?? Defaults.foreground,
        foreground_muted: themeData.foreground_muted ?? Defaults.foregroundMuted,
        border: themeData.border ?? Defaults.border,
        accent: themeData.accent ?? Defaults.accent
    })

    readonly property bool hasChanges: draftTheme !== savedTheme()
        || draftThemeWallpaper !== savedThemeWallpaper()
        || draftThemeWallpaperStrength !== savedThemeWallpaperStrength()
        || draftFolderIcons !== (themeData.folder_icons ?? "muted")

    function resetDraft(): void {
        draftTheme = savedTheme();
        draftThemeWallpaper = savedThemeWallpaper();
        draftThemeWallpaperStrength = savedThemeWallpaperStrength();
        draftFolderIcons = themeData.folder_icons ?? "muted";
    }

    onThemeDataChanged: if (!isApplying && !waiting) resetDraft()

    // Theme tiles and folder styles wait a moment after the last click, so clicking through
    // several runs one apply, not one each. The highlight moves at once; only the apply waits.
    readonly property bool waiting: applyTimer.running
    Timer {
        id: applyTimer
        interval: 250
        onTriggered: themesRoot.saveChanges()
    }
    function applySoon(): void {
        applyTimer.restart();
    }

    function saveChanges(): void {
        applyTimer.stop();
        themesRoot.applyRequested([
            "--theme", draftTheme,
            "--theme-wallpaper", draftThemeWallpaper ? "on" : "off",
            "--theme-wallpaper-strength", String(draftThemeWallpaperStrength),
            "--folder-icons", draftFolderIcons
        ]);
    }

    signal applyRequested(var args)

    readonly property int cardRadius: (themeData.border_radius ?? 16) === 0 ? 0 : 10

    Flickable {
        id: flick
        layer.enabled: visibleArea.heightRatio < 1.0
        layer.effect: ScrollFade { view: flick }
        anchors.top: parent.top
        anchors.bottom: parent.bottom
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

            Grid {
                id: themeGrid
                width: parent.width
                columns: 2
                columnSpacing: 10
                rowSpacing: 10

                Repeater {
                    model: themesRoot.themeList

                    Rectangle {
                        id: tile
                        required property var modelData
                        readonly property bool selected: themesRoot.draftTheme === modelData.id
                        readonly property string themeId: modelData.id
                        width: Math.floor((themeGrid.width - themeGrid.columnSpacing) / 2)
                        height: 64
                        radius: themesRoot.cardRadius
                        color: modelData.background ?? Defaults.background
                        border.width: selected ? 2 : 1
                        border.color: selected ? (themesRoot.themeData.accent ?? Defaults.accent)
                            : tileMouse.containsMouse ? (modelData.accent ?? Defaults.accent)
                            : (modelData.border ?? Defaults.border)

                        Behavior on border.color { ColorAnimation { duration: Motion.durFast } }
                        Behavior on radius { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }

                        Column {
                            anchors.fill: parent
                            anchors.margins: 10
                            spacing: 8

                            Item {
                                width: parent.width
                                height: nameLabel.implicitHeight

                                Label {
                                    id: nameLabel
                                    theme: themesRoot.themeData
                                    role: "body"
                                    font.weight: tile.selected ? Type.strong : Font.Normal
                                    text: tile.modelData.name ?? tile.modelData.id
                                    color: tile.modelData.foreground ?? Defaults.foreground
                                    elide: Text.ElideRight
                                    width: parent.width - (lightTag.visible ? lightTag.width + 6 : 0)
                                }

                                Rectangle {
                                    id: lightTag
                                    visible: Boolean(tile.modelData.light || tile.modelData.dynamic)
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    height: lightText.implicitHeight + 4
                                    width: lightText.implicitWidth + 10
                                    radius: themesRoot.cardRadius === 0 ? 0 : 4
                                    color: tile.modelData.surface_variant ?? Defaults.surfaceVariant

                                    Label {
                                        id: lightText
                                        theme: themesRoot.themeData
                                        role: "badge"
                                        text: tile.modelData.dynamic ? "Wallpaper" : "Light"
                                        color: tile.modelData.foreground_muted ?? Defaults.foregroundMuted
                                        anchors.centerIn: parent
                                    }
                                }
                            }

                            Row {
                                spacing: 6
                                Repeater {
                                    model: tile.modelData.swatches ?? []
                                    Rectangle {
                                        required property string modelData
                                        width: 12
                                        height: 12
                                        radius: themesRoot.cardRadius === 0 ? 0 : 6
                                        color: modelData
                                    }
                                }
                            }
                        }

                        MouseArea {
                            id: tileMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (themesRoot.draftTheme === tile.modelData.id) return;
                                themesRoot.draftTheme = tile.modelData.id;
                                themesRoot.applySoon();
                            }
                        }
                    }
                }
            }

            SettingsSection {
                theme: themesRoot.themeData
                title: "Wallpaper"
                description: "Tint the wallpaper to match the theme"
                action: Toggle {
                    theme: themesRoot.themeData
                    on: themesRoot.draftThemeWallpaper
                    onClicked: { themesRoot.draftThemeWallpaper = !themesRoot.draftThemeWallpaper; themesRoot.saveChanges(); }
                }
            }

            // Tint strength only applies while wallpaper tinting is enabled.
            Unfold {
                open: themesRoot.draftThemeWallpaper
                gap: 0
                SliderSection {
                    theme: themesRoot.themeData
                    title: "Tint strength"
                    description: "How strongly the wallpaper shifts toward the theme"
                    value: Math.round(shown) + "%"
                    from: 10
                    to: 100
                    step: 10
                    current: themesRoot.draftThemeWallpaperStrength
                    onChosen: v => {
                        if (themesRoot.draftThemeWallpaperStrength === Math.round(v)) return;
                        themesRoot.draftThemeWallpaperStrength = Math.round(v);
                        themesRoot.saveChanges();
                    }
                }
            }

            FolderSection {
                theme: themesRoot.themeData
                gray: themesRoot.draftedTheme.surface_variant ?? Defaults.surfaceVariant
                light: themesRoot.draftedTheme.foreground ?? Defaults.foreground
                accent: themesRoot.draftedTheme.accent ?? Defaults.accent
                current: themesRoot.draftFolderIcons
                onChosen: v => {
                    if (themesRoot.draftFolderIcons === v) return;
                    themesRoot.draftFolderIcons = v;
                    themesRoot.applySoon();
                }
            }
        }
    }

    ScrollPill {
        anchors.right: parent.right
        view: flick
        theme: themesRoot.themeData
    }
}
