pragma ComponentBehavior: Bound

import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io

// The downloaded wallpapers (~/Wallpapers, as wallpaper.py lists them), the one in use, and
// choosing one: the fade, then wallpaper.py --set, one change at a time. The Wallpaper page in
// Settings and any layout's own picker each make one; it draws nothing.
Item {
    id: lib
    visible: false

    property var themeData: ({})
    property var wallpapersList: []
    // An error to show, or "" when a new change starts
    signal failed(string message)

    // Reads the list again, as wallpaper.py last wrote it
    function reloadList(): void {
        wallpapersFile.reload();
        stateFile.reload();
        parseWallpapers();
    }

    // The wallpaper in use. state.json has it: wallpaper.py writes it there at every change, whoever
    // asked (this page, the island, Settings, the rotation). theme.json names it too, but only as
    // of the last theme change, so it counts only while there is no state.json.
    // A pick shows at once (optimisticPath), until the file says it too, or something newer.
    property string savedPath: ""
    FileView {
        id: stateFile
        path: Quickshell.env("HOME") + "/.cache/theme/state.json"
        watchChanges: true
        blockLoading: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            let saved;
            try {
                saved = JSON.parse(text()).wallpaper;
            } catch (e) {
                return;     // half written; the rest comes with the next change
            }
            if (typeof saved !== "string" || saved === "") return;
            lib.savedPath = saved;
            if (!lib.setting || saved === lib.optimisticPath) lib.optimisticPath = "";
        }
        onLoadFailed: lib.savedPath = ""
    }
    property string optimisticPath: ""
    // A change runs from the click until wallpaper.py --set has exited (saved, blurred,
    // re-themed) and the shell's fade has had its time. New picks wait it out: the page
    // ignores them, and a finished download's pick follows it.
    readonly property bool changing: setting || settle.running
    property bool setting: false   // our own flag: Process.running turns true late
    property string afterChange: ""
    onChangingChanged: {
        if (!changing && afterChange !== "") {
            const next = afterChange;
            afterChange = "";
            selectWallpaper(next);
        }
    }
    Timer {
        id: settle
        interval: Motion.durWallpaper
    }

    readonly property string activePath: {
        if (optimisticPath !== "") return optimisticPath;
        const tw = savedPath || (themeData?.wallpaper ?? "");
        if (tw !== "") return tw;
        return wallpapersList.length > 0 ? wallpapersList[0].path : "";
    }

    // Without a state.json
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
        onLoaded: lib.parseWallpapers()
    }

    function parseWallpapers(): void {
        try {
            const data = JSON.parse(wallpapersFile.text());
            if (data && data.wallpapers) lib.show(data.wallpapers);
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
            lib.setting = false;
            stateFile.reload();
            if (code !== 0) {
                lib.optimisticPath = "";
                lib.failed("Error: " + (setErr.text.trim().split("\n").pop() || "couldn't switch wallpaper (exit " + code + ")"));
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
                    if (res && res.wallpapers) lib.show(res.wallpapers);
                    if (res && res.settled === false) lib.scanAgain = true;
                } catch (e) {}
            }
        }
        onExited: {
            lib.isRefreshing = false;
            if (lib.scanAgain) Qt.callLater(lib.scan);
        }
    }

    // Anything added to, removed from or renamed in the folder starts a scan.
    FolderListModel {
        id: folder
        folder: "file://" + Quickshell.env("HOME") + "/Wallpapers"
        showDirs: false
        // It loads again after every change, renames included.
        onStatusChanged: if (status === FolderListModel.Ready) lib.folderChanged()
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

    property bool isRefreshing: false   // Process.running turns true too late to tell
    property bool scanAgain: false      // the folder changed during a scan

    // fade false: the desktop shows this picture already (a tried one, now downloaded).
    function selectWallpaper(path, fade): void {
        if (!path || path === lib.activePath || lib.changing) return;
        lib.optimisticPath = path;  // Instant optimistic UI update
        lib.failed("");
        lib.setting = true;
        const item = lib.wallpapersList.find(w => w.path === path);
        const needsLut = Boolean(lib.themeData?.theme_wallpaper) && !(item?.themed ?? false);
        if (fade !== false && !needsLut) {
            settle.restart();
            Quickshell.execDetached(["qs", "ipc", "call", "wallpaper", "change", item?.display ?? path]);
            setProc.command = ["python3", Quickshell.env("HOME") + "/dotfiles/theme/wallpaper.py", "--set", path, "--shown"];
        } else if (fade === false) {
            setProc.command = ["python3", Quickshell.env("HOME") + "/dotfiles/theme/wallpaper.py", "--set", path, "--shown"];
        } else {
            // Let wallpaper.py tint it first and trigger the shell fade to the tinted image.
            settle.restart();
            setProc.command = ["python3", Quickshell.env("HOME") + "/dotfiles/theme/wallpaper.py", "--set", path];
        }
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
        if (lib.wallpapersList.length === 0) {
            refresh();
        }
    }
}
