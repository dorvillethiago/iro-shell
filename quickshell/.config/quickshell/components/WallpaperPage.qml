pragma ComponentBehavior: Bound

import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import "."
import "settings"
import "wallpaper"

// Wallpaper Page: Live Gallery, Hero Preview, and IPC Controller for Appearance Dialog
Item {
    id: wpPage

    property var themeData: ({})

    // -------------------------------------------------------------
    // Dynamic Theme Geometry & Radius Tokens
    // -------------------------------------------------------------
    readonly property int themeRadius: wpPage.themeData.border_radius ?? 16
    // Gallery card radius: smoothly scales with theme border_radius
    readonly property int cardRadius: themeRadius === 0 ? 0 : Math.max(4, Math.round(themeRadius * 0.70))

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

    function parseWallpapers(): void {
        try {
            const data = JSON.parse(wallpapersFile.text());
            if (data && data.wallpapers) wpPage.show(data.wallpapers);
        } catch (e) {}
    }

    // Subprocess execution for live wallpaper switching
    // Intentionally DOES NOT reload the gallery list on exit:
    // Wallpaper switching is an instant local state change; the shell fades the desktop (WallpaperFade.qml).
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

    function show(list): void {
        // A new list rebuilds the gallery, so only when something is different.
        if (JSON.stringify(list) !== JSON.stringify(wallpapersList)) wallpapersList = list;
    }

    // Scans the folder. `--wait` holds on while files are still being copied into it.
    Process {
        id: refreshProc
        stdout: SplitParser {
            onRead: (line) => {
                try {
                    const res = JSON.parse(line.trim());
                    if (res && res.wallpapers) wpPage.show(res.wallpapers);
                    if (res && res.settled === false) wpPage.scanAgain = true;
                } catch (e) {}
            }
        }
        onExited: {
            wpPage.isRefreshing = false;
            if (wpPage.scanAgain) Qt.callLater(wpPage.scan);
        }
    }

    // Anything added to, removed from or renamed in the folder starts a scan.
    FolderListModel {
        id: folder
        folder: "file://" + Quickshell.env("HOME") + "/Wallpapers"
        showDirs: false
        // It loads again after every change, renames included.
        onStatusChanged: if (status === FolderListModel.Ready) wpPage.folderChanged()
    }
    property string folderNames: ""
    property bool folderSeen: false

    function folderChanged(): void {
        if (folder.status !== FolderListModel.Ready) return;
        const names = Array.from({ length: folder.count }, (_, i) => folder.get(i, "fileName")).join("/");
        if (folderSeen && names === folderNames) return;
        const first = !folderSeen;
        folderSeen = true;
        folderNames = names;
        if (!first) scan();
    }

    // Subprocess to open ~/Wallpapers folder in Nautilus
    Process {
        id: openFolderProc
        command: ["nautilus", Quickshell.env("HOME") + "/Wallpapers"]
    }

    property bool isRefreshing: false   // Process.running turns true too late to tell
    property bool scanAgain: false      // the folder changed during a scan

    function openFolder(): void {
        openFolderProc.running = false;
        openFolderProc.running = true;
    }

    function selectWallpaper(path): void {
        if (!path || path === wpPage.activePath) return;
        wpPage.optimisticPath = path;  // Instant optimistic UI update
        wpPage.errorMessage = "";
        wpPage.superseding = setProc.running;
        // The shell fades the desktop at once, from the picture the scan prepared; --set only saves it.
        const item = wpPage.wallpapersList.find(w => w.path === path);
        Quickshell.execDetached(["qs", "ipc", "call", "wallpaper", "change", item?.display ?? path]);
        setProc.command = ["python3", Quickshell.env("HOME") + "/dotfiles/theme/wallpaper.py", "--set", path, "--shown"];
        setProc.running = false;
        setProc.running = true;
    }

    function refresh(): void {
        scan();
    }

    function scan(): void {
        if (isRefreshing) {
            scanAgain = true;
            return;
        }
        scanAgain = false;
        isRefreshing = true;
        refreshProc.command = ["python3", Quickshell.env("HOME") + "/dotfiles/theme/wallpaper.py", "--list", "--wait"];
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
            scan();   // a file can be replaced without the folder changing
            Qt.callLater(showActive);   // once the gallery is laid out
        }
    }

    // Brings the active wallpaper into view, in the middle where there's room.
    function showActive(): void {
        const file = activePath.split("/").pop();
        const i = wallpapersList.findIndex(w => w.path === activePath || w.filename === file);
        const row = galleryFlow.cardHeight + galleryFlow.spacing;
        const top = Math.floor(Math.max(0, i) / galleryFlow.columns) * row;
        const all = Math.ceil(wallpapersList.length / galleryFlow.columns) * row - galleryFlow.spacing;
        galleryFlickable.contentY = Math.max(0, Math.min(top - (galleryFlickable.height - row) / 2, all - galleryFlickable.height));
    }

    SettingsSection {
        id: header
        theme: wpPage.themeData
        title: "Gallery"
        description: "Images and GIFs from ~/Wallpapers"
        action: Row {
            spacing: 8
            SettingsButton { theme: wpPage.themeData; icon: "󰉋"; text: "Open folder"; onClicked: wpPage.openFolder() }
            SettingsButton { theme: wpPage.themeData; icon: "󰑐"; text: wpPage.isRefreshing ? "Scanning" : "Rescan"; onClicked: wpPage.refresh() }
        }
    }

    Flickable {
        id: galleryFlickable
        anchors.top: header.bottom
        anchors.topMargin: 10
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        flickableDirection: Flickable.VerticalFlick
        contentWidth: width
        contentHeight: galleryFlow.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Flow {
            id: galleryFlow
            readonly property int columns: 2
            readonly property int cardWidth: Math.floor((width - spacing * (columns - 1)) / columns)
            readonly property int cardHeight: Math.round(cardWidth * 9 / 16)
            width: parent.width
            spacing: 10
            add: Transition {
                NumberAnimation { properties: "opacity"; from: 0; to: 1; duration: Motion.durNormal }
                NumberAnimation { properties: "scale"; from: 0.94; to: 1; duration: Motion.durNormal; easing.type: Motion.easeEmphasized }
            }
            move: Transition {
                NumberAnimation { properties: "x,y"; duration: Motion.durNormal; easing.type: Motion.easeEmphasized }
            }

            Repeater {
                model: ScriptModel {
                    values: wpPage.wallpapersList
                    objectProp: "path"   // keeps the cards that are still there
                }

                WallpaperCard {
                    page: wpPage // qmllint disable incompatible-type
                    width: galleryFlow.cardWidth
                    height: galleryFlow.cardHeight
                }
            }
        }
    }

    ScrollPill {
        anchors.right: parent.right
        anchors.rightMargin: -12   // in the dialog's gutter
        view: galleryFlickable
        theme: wpPage.themeData
    }

    Column {
        anchors.centerIn: parent
        spacing: 6
        visible: wpPage.wallpapersList.length === 0 && !wpPage.isRefreshing

        Label { theme: wpPage.themeData; role: "heading"; text: "No wallpapers yet"; anchors.horizontalCenter: parent.horizontalCenter }
        Label { theme: wpPage.themeData; role: "caption"; text: "Put images or GIFs in ~/Wallpapers"; anchors.horizontalCenter: parent.horizontalCenter }
    }
}
