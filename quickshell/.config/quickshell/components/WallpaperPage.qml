pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "."
import "wallpaper"

// Wallpaper Page: Live Gallery, Hero Preview, and IPC Controller for Appearance Dialog
Item {
    id: wpPage

    property var themeData: ({})
    property string fontFamily: ""

    // -------------------------------------------------------------
    // Dynamic Theme Geometry & Radius Tokens
    // -------------------------------------------------------------
    readonly property int themeRadius: wpPage.themeData.border_radius ?? 16
    // Hero preview banner radius: smoothly scales with theme border_radius
    readonly property int heroRadius: themeRadius === 0 ? 0 : Math.max(4, Math.round(themeRadius * 0.85))
    // Gallery card radius: smoothly scales with theme border_radius
    readonly property int cardRadius: themeRadius === 0 ? 0 : Math.max(4, Math.round(themeRadius * 0.70))
    // Small pill / button radius
    readonly property int badgeRadius: themeRadius === 0 ? 0 : Math.min(8, Math.round(themeRadius * 0.50))

    property var wallpapersList: []

    // -----------------------------------------------------------------------
    // Active path: reactive from themeData.wallpaper (ground truth from
    // theme.json), with an *optimistic* local override applied immediately
    // on click so the UI feels instant without waiting for the script to
    // finish and theme.json to reload.
    //
    // Design rules:
    //   - themeData.wallpaper is the ONLY persistent source of truth.
    //   - optimisticPath is set on click and cleared once themeData catches up.
    //   - No PersistentProperties → no stale data across modal re-openings.
    // -----------------------------------------------------------------------
    property string optimisticPath: ""
    property string errorMessage: ""
    property bool superseding: false

    readonly property string activePath: {
        if (optimisticPath !== "") return optimisticPath;
        const tw = themeData?.wallpaper ?? "";
        if (tw !== "") return tw;
        return wallpapersList.length > 0 ? wallpapersList[0].path : "";
    }

    // Clear optimistic override once the persistent source confirms the change
    onThemeDataChanged: {
        const tw = themeData?.wallpaper ?? "";
        if (optimisticPath !== "" && tw === optimisticPath) {
            optimisticPath = "";
        }
    }

    // Static FileView for wallpapers cache (read on init / explicit refresh)
    FileView {
        id: wallpapersFile
        path: Quickshell.env("HOME") + "/.cache/theme/wallpapers.json"
        watchChanges: true
        blockLoading: true
        onFileChanged: wallpapersFile.reload()
        onLoaded: wpPage.parseWallpapers()
    }

    // Static FileView for live state (read on init / modal open)
    FileView {
        id: stateFile
        path: Quickshell.env("HOME") + "/.cache/theme/state.json"
        watchChanges: true
        blockLoading: true
        onFileChanged: {
            stateFile.reload();
        }
    }

    function parseWallpapers(): void {
        try {
            const data = JSON.parse(wallpapersFile.text());
            if (data && data.wallpapers && data.wallpapers.length > 0) {
                wpPage.wallpapersList = data.wallpapers;
            }
        } catch (e) {}
    }

    // Currently active wallpaper item metadata
    readonly property var activeItem: {
        const cur = wpPage.activePath;
        const curBase = cur.split("/").pop();
        for (let i = 0; i < wallpapersList.length; i++) {
            if (wallpapersList[i].path === cur) return wallpapersList[i];
            if (wallpapersList[i].filename === curBase) return wallpapersList[i];
        }
        return wallpapersList.length > 0 ? wallpapersList[0] : null;
    }

    // Subprocess execution for live wallpaper switching
    // Intentionally DOES NOT reload the gallery list on exit:
    // Wallpaper switching is an instant local state change + swww transition animation.
    // Preserving the card delegates in place guarantees ZERO visual flickering and NO bouncing.
    Process {
        id: setProc
        stderr: StdioCollector {
            id: setErr
        }
        onExited: (code) => {
            if (wpPage.superseding) {   // a newer pick killed this run
                wpPage.superseding = false;
                return;
            }
            if (code !== 0) {
                wpPage.optimisticPath = "";
                wpPage.errorMessage = "Error: " + (setErr.text.trim().split("\n").pop() || "couldn't switch wallpaper (exit " + code + ")");
            }
        }
    }

    // Subprocess execution for rescan / refresh
    Process {
        id: refreshProc
        command: ["python3", Quickshell.env("HOME") + "/dotfiles/theme/wallpaper.py", "--list"]
        stdout: SplitParser {
            onRead: (line) => {
                try {
                    const res = JSON.parse(line.trim());
                    if (res && res.wallpapers && res.wallpapers.length > 0) {
                        wpPage.wallpapersList = res.wallpapers;
                    }
                } catch (e) {}
            }
        }
    }

    // Subprocess to open ~/Wallpapers folder in Nautilus
    Process {
        id: openFolderProc
        command: ["nautilus", Quickshell.env("HOME") + "/Wallpapers"]
    }

    readonly property bool isRefreshing: refreshProc.running

    function openFolder(): void {
        openFolderProc.running = false;
        openFolderProc.running = true;
    }

    function selectWallpaper(path): void {
        if (!path || path === wpPage.activePath) return;
        wpPage.optimisticPath = path;  // Instant optimistic UI update
        wpPage.errorMessage = "";
        wpPage.superseding = setProc.running;
        setProc.command = ["python3", Quickshell.env("HOME") + "/dotfiles/theme/wallpaper.py", "--set", path];
        setProc.running = false;
        setProc.running = true;
    }

    function refresh(): void {
        refreshProc.running = false;
        refreshProc.running = true;
    }

    Component.onCompleted: {
        parseWallpapers();
        if (wpPage.wallpapersList.length === 0) {
            refresh();
        }
    }

    onVisibleChanged: {
        if (visible) {
            wallpapersFile.reload();
            parseWallpapers();
            if (wpPage.wallpapersList.length === 0) {
                refresh();
            }
        }
    }

    // -------------------------------------------------------------
    // 1. Hero Preview Banner (Current Active Wallpaper)
    // -------------------------------------------------------------
    ActiveWallpaperBanner {
        id: heroBanner
        page: wpPage // qmllint disable incompatible-type
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 2
        anchors.rightMargin: 2
    }

    // -------------------------------------------------------------
    // 2. Section Header: Standardized Section Label & In-Content Actions
    // -------------------------------------------------------------
    GalleryHeader {
        id: sectionHeader
        page: wpPage // qmllint disable incompatible-type
        anchors.top: heroBanner.bottom
        anchors.topMargin: 12
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 2
        anchors.rightMargin: 2
    }

    // -------------------------------------------------------------
    // 3. Scrollable Wallpaper Gallery Grid (Dynamic Vertical Space)
    // -------------------------------------------------------------
    Flickable {
        id: galleryFlickable
        anchors.top: sectionHeader.bottom
        anchors.topMargin: 10
        anchors.bottom: footerHint.top
        anchors.bottomMargin: 10
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 2
        anchors.rightMargin: 2
        flickableDirection: Flickable.VerticalFlick
        contentWidth: width
        contentHeight: galleryFlow.implicitHeight + 10
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Flow {
            id: galleryFlow
            width: parent.width
            spacing: 10

            Repeater {
                model: wpPage.wallpapersList

                WallpaperCard {
                    id: wpCard
                    page: wpPage // qmllint disable incompatible-type
                    width: Math.max(100, Math.floor((galleryFlow.width - 20) / 3))
                }
            }
            }
        }

    // Subtle Scroll Indicator Pill (Visible when wallpapers list overflows)
    Rectangle {
        id: scrollIndicator
        anchors.right: parent.right
        anchors.rightMargin: 2
        y: galleryFlickable.y + (galleryFlickable.visibleArea.yPosition * galleryFlickable.height)
        width: 3
        height: Math.max(16, galleryFlickable.visibleArea.heightRatio * galleryFlickable.height)
        radius: 1.5
        color: wpPage.themeData.accent ?? Defaults.accent
        opacity: (galleryFlickable.moving || galleryFlickable.dragging) ? 0.7 : (galleryFlickable.visibleArea.heightRatio < 1.0 ? 0.25 : 0.0)
        visible: opacity > 0.001

        Behavior on opacity {
            NumberAnimation { duration: Motion.durFast }
        }
    }

    // -------------------------------------------------------------
    // 4. Subtle Helpful Footer Hint
    // -------------------------------------------------------------
    Row {
        id: footerHint
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 2
        anchors.rightMargin: 2
        height: 16
        spacing: 6
        opacity: 0.65

        Text {
            text: "󰋼"
            font.family: wpPage.fontFamily
            font.pixelSize: 11
            color: wpPage.themeData.foreground_muted ?? Defaults.foregroundMuted
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            text: "Drop videos (.mp4, .webm) or images (.png, .webp, .jpg) into ~/Wallpapers"
            font.family: wpPage.fontFamily
            font.pixelSize: 10
            color: wpPage.themeData.foreground_muted ?? Defaults.foregroundMuted
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
