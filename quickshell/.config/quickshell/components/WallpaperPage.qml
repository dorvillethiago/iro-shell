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
    property string tab: "downloaded"   // or find, seen, favorites
    property string source: "wallhaven"  // what Find shows: wallhaven or bing
    readonly property string wallhaven: Quickshell.env("HOME") + "/dotfiles/theme/wallhaven.py"
    readonly property string bing: Quickshell.env("HOME") + "/dotfiles/theme/bing.py"

    // An online picture is Bing's when its id says so (bing-NAME), else Wallhaven's.
    function isBing(id): bool {
        return String(id ?? "").startsWith("bing-");
    }
    function scriptFor(id): string {
        return isBing(id) ? bing : wallhaven;
    }
    // Its file in ~/Wallpapers, without the extension: bing-NAME or wallhaven-ID.
    function fileStem(id): string {
        return isBing(id) ? id : "wallhaven-" + id;
    }

    // Starred wallpapers, by their name in ~/Wallpapers. A star shows at once; the file follows.
    property var favorites: []
    readonly property var favoriteWallpapers: wallpapersList.filter(w => favorites.includes(w.filename))
    readonly property string favoritesPath: Quickshell.env("HOME") + "/.config/dotfiles/wallpaper-favorites.json"
    FileView {
        id: favoritesFile
        path: wpPage.favoritesPath
        watchChanges: true
        printErrors: false   // none until the first star
        onFileChanged: reload()
        onLoaded: {
            if (wpPage.savingFavorites) return;   // ours, and older than what is shown
            try {
                const list = JSON.parse(text()).favorites;
                wpPage.favorites = Array.isArray(list) ? list.filter(n => typeof n === "string") : [];
            } catch (e) {}
        }
    }

    function isFavorite(path): bool {
        return favorites.includes(path.split("/").pop());
    }

    function toggleFavorite(path): void {
        const name = (path ?? "").split("/").pop();
        if (name === "") return;
        favorites = favorites.includes(name) ? favorites.filter(n => n !== name) : [name].concat(favorites);
        saveFavorites();
    }

    // One save at a time; stars clicked meanwhile are saved right after.
    property bool savingFavorites: false
    property bool favoritesDirty: false
    function saveFavorites(): void {
        if (savingFavorites) {
            favoritesDirty = true;
            return;
        }
        savingFavorites = true;
        favoritesProc.command = ["sh", "-c", 'mkdir -p "$(dirname "$1")" && printf "%s\\n" "$2" >"$1.new" && mv "$1.new" "$1"',
                                 "sh", favoritesPath, JSON.stringify({ favorites: favorites }, null, 2)];
        favoritesProc.running = true;
    }
    Process {
        id: favoritesProc
        onExited: {
            wpPage.savingFavorites = false;
            if (wpPage.favoritesDirty) {
                wpPage.favoritesDirty = false;
                wpPage.saveFavorites();
            }
        }
    }

    // To the trash, not deleted: the file manager can bring it back. Gone from the
    // gallery and the favorites at once; the folder's scan follows.
    function trash(path): void {
        if (!path || path === activePath) return;
        const name = path.split("/").pop();
        wallpapersList = wallpapersList.filter(w => w.path !== path);
        if (favorites.includes(name)) toggleFavorite(path);
        errorMessage = "";
        trashQueue = trashQueue.concat([path]);
        trashNext();
    }
    property var trashQueue: []
    property bool trashing: false   // our own flag: Process.running turns true late
    function trashNext(): void {
        if (trashing || trashQueue.length === 0) return;
        trashing = true;
        trashProc.command = ["gio", "trash", "--", trashQueue[0]];
        trashQueue = trashQueue.slice(1);
        trashProc.running = true;
    }
    Process {
        id: trashProc
        stderr: StdioCollector { id: trashErr }
        onExited: (code) => {
            wpPage.trashing = false;
            if (code !== 0) {
                wpPage.errorMessage = "Error: " + (trashErr.text.trim().split("\n").pop() || "couldn't move it to the trash");
            }
            if (wpPage.trashQueue.length > 0) wpPage.trashNext();
            else wpPage.scan();
        }
    }

    // An online picture downloaded before is in the gallery as wallhaven-ID.jpg or .png, or bing-NAME.jpg.
    function installedPath(id): string {
        const w = wallpapersList.find(w => (w.filename ?? "").startsWith(fileStem(id) + "."));
        return w ? w.path : "";
    }

    function inUse(id): bool {
        return activePath.split("/").pop().startsWith(fileStem(id) + ".");
    }

    function moreLike(item): void {
        tab = "find";
        source = "wallhaven";
        searchView.moreLike(item);
    }

    // Escape closes an open filter menu first.
    function dismiss(): bool {
        return searchView.closeMenu();
    }

    // Where you were, for an hour: Settings exits once closed, so the page saves its tab, the
    // search and the open preview then, and the next Settings comes back to them.
    readonly property string resumePath: Quickshell.env("HOME") + "/.cache/theme/wallpaper-page.json"
    readonly property int resumeFor: 60 * 60 * 1000
    property var resumed: undefined   // read once: null when there's nothing to come back to

    FileView {
        id: resumeFile
        path: wpPage.resumePath
        blockLoading: true
        blockWrites: true   // written as Settings closes, and it exits right after
        printErrors: false
    }

    // onPage: Settings was showing this page. preview: the picture open in the preview, if any.
    function remember(onPage, preview): void {
        resumeFile.setText(JSON.stringify({ at: Date.now(), onPage: onPage === true, tab: tab, source: source,
                                            preview: preview ?? null, search: searchView.snapshot() }) + "\n");
    }

    // Puts back what was saved and says what it was; only the first time it's asked.
    function resume(): var {
        if (resumed !== undefined) return null;
        resumed = null;
        let saved;
        try {
            saved = JSON.parse(resumeFile.text());
        } catch (e) {
            return null;
        }
        if (!saved || typeof saved.at !== "number" || Date.now() - saved.at > resumeFor || Date.now() < saved.at) return null;
        searchView.restore(saved.search);   // before its tab shows it, or it would search afresh
        if (["downloaded", "find", "seen", "favorites"].includes(saved.tab) && (saved.tab !== "seen" || seen.length > 0)) tab = saved.tab;
        if (saved.source === "wallhaven" || saved.source === "bing") source = saved.source;
        resumed = saved;
        return saved;
    }

    // A search result to preview, over the whole dialog (SettingsDialog shows it).
    signal previewRequested(var item)
    signal installed(string id, string path)
    signal installFailed(string id, string message)
    property string installingId: ""
    property bool installTrying: false   // what the running download is for

    // Downloads an online picture: into ~/Wallpapers, or with `trying` into the cache, to be
    // shown at once without joining the gallery (wallpaper.py keeps the last few).
    function install(item, trying): void {
        if (!item || installingId !== "") return;
        installingId = item.id;
        installTrying = trying === true;
        downloadProc.command = ["python3", scriptFor(item.id), "download", item.id].concat(installTrying ? ["--try"] : []);
        downloadProc.running = true;
    }

    // Every picture opened in the preview, newest first, as the search described it: the Seen
    // tab, and the last few in the preview to step between.
    readonly property int seenKept: 30
    property var seen: []
    FileView {
        id: seenFile
        path: Quickshell.env("HOME") + "/.cache/theme/wallhaven-seen.json"
        blockLoading: true
        blockWrites: true   // Settings may exit right after
        printErrors: false
        onLoaded: {
            try {
                const list = JSON.parse(text()).seen;
                wpPage.seen = Array.isArray(list) ? list.filter(t => t && typeof t.id === "string") : [];
            } catch (e) {
                wpPage.seen = [];
            }
        }
    }

    function see(item): void {
        if (!item || typeof item.id !== "string") return;
        seen = [item].concat(seen.filter(t => t.id !== item.id)).slice(0, seenKept);
        seenFile.setText(JSON.stringify({ seen: seen }) + "\n");
    }
    onPreviewRequested: (item) => see(item)

    // Seen pictures all gone (the file removed): nothing to show there.
    onSeenChanged: if (seen.length === 0 && tab === "seen") tab = "find"

    // A tried picture lives in the cache until it's downloaded or one of many tried.
    function isTried(path): bool {
        return path.startsWith(Quickshell.env("HOME") + "/.cache/theme/wallhaven-try/");
    }

    Process {
        id: downloadProc
        stdout: StdioCollector { id: downloadOut }
        stderr: StdioCollector { id: downloadErr }
        onExited: (code) => {
            const id = wpPage.installingId;
            const path = downloadOut.text.trim();
            if (code === 0 && path !== "") {
                // Tried: shown. Downloaded while tried: on screen already, only its new place is
                // saved. Otherwise only downloaded.
                const kept = !wpPage.installTrying && wpPage.isTried(wpPage.activePath)
                    && wpPage.activePath.split("/").pop() === path.split("/").pop();
                if ((wpPage.installTrying || kept) && wpPage.changing)
                    wpPage.afterChange = path;   // once the running change is done
                else if (wpPage.installTrying || kept)
                    wpPage.selectWallpaper(path, !kept);
                wpPage.scan();
                wpPage.installed(id, path);
            } else {
                wpPage.installFailed(id, downloadErr.text.trim().split("\n").pop() || "couldn't download it (exit " + code + ")");
            }
            // Last, so a tried picture is in use before its button stops saying Downloading.
            wpPage.installingId = "";
        }
    }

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
    // A change runs from the click until wallpaper.py --set has exited (saved, blurred,
    // re-themed) and the shell's fade has had its time. New picks wait it out: the page
    // ignores them, and a finished download's pick follows it.
    readonly property bool changing: setting || settle.running
    property bool setting: false   // our own flag: Process.running turns true late
    // Something here is still being written or fetched: Settings waits for it before it exits.
    readonly property bool busy: setting || savingFavorites || trashQueue.length > 0 || downloadProc.running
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
            wpPage.setting = false;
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

    // fade false: the desktop shows this picture already (a tried one, now downloaded).
    function selectWallpaper(path, fade): void {
        if (!path || path === wpPage.activePath || wpPage.changing) return;
        wpPage.optimisticPath = path;  // Instant optimistic UI update
        wpPage.errorMessage = "";
        wpPage.setting = true;
        // The shell fades the desktop at once, from the picture the scan prepared; --set only saves it.
        if (fade !== false) {
            settle.restart();
            const item = wpPage.wallpapersList.find(w => w.path === path);
            Quickshell.execDetached(["qs", "ipc", "call", "wallpaper", "change", item?.display ?? path]);
        }
        setProc.command = ["python3", Quickshell.env("HOME") + "/dotfiles/theme/wallpaper.py", "--set", path, "--shown"];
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

    Tabs {
        id: tabs
        width: parent.width
        theme: wpPage.themeData
        current: wpPage.tab
        model: [{ id: "downloaded", name: "Downloaded", count: wpPage.wallpapersList.length },
                { id: "find", name: "Find", count: -1 },
                { id: "seen", name: "Seen", count: wpPage.seen.length, hidden: wpPage.seen.length === 0 },
                { id: "favorites", name: "Favorites", count: wpPage.favoriteWallpapers.length }]
        onChosen: (id) => wpPage.tab = id
    }

    Item {
        id: downloadedView
        anchors.top: tabs.bottom
        anchors.topMargin: 16
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        opacity: wpPage.tab === "downloaded" ? 1 : 0
        visible: opacity > 0.001
        Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }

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
            layer.enabled: visibleArea.heightRatio < 1.0
            layer.effect: ScrollFade { view: galleryFlickable }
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
                // A card comes in through its own `entered`, not its opacity, which has a binding
                // of its own. A move stops an add halfway (a list that arrives as the cards come
                // in): it finishes the coming in too, or the card stays faint and small.
                add: Transition {
                    NumberAnimation { property: "entered"; from: 0; to: 1; duration: Motion.durNormal; easing.type: Motion.easeEmphasized }
                }
                move: Transition {
                    NumberAnimation { properties: "x,y"; duration: Motion.durNormal; easing.type: Motion.easeEmphasized }
                    NumberAnimation { property: "entered"; to: 1; duration: Motion.durNormal; easing.type: Motion.easeEmphasized }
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

    // Find with Bing chosen: under the search field, which keeps the source menu above it.
    BingView {
        page: wpPage // qmllint disable incompatible-type
        anchors.top: downloadedView.top
        anchors.topMargin: searchView.fieldBottom + 14
        anchors.bottom: downloadedView.bottom
        anchors.left: downloadedView.left
        anchors.right: downloadedView.right
        opacity: wpPage.tab === "find" && wpPage.source === "bing" ? 1 : 0
        visible: opacity > 0.001
        Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
    }

    SearchView {
        id: searchView
        page: wpPage // qmllint disable incompatible-type
        anchors.fill: downloadedView
        opacity: wpPage.tab === "find" ? 1 : 0
        visible: opacity > 0.001
        Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
    }

    // The Seen tab: every picture opened in the preview, newest first, as Search shows them.
    ResultGrid {
        id: seenView
        page: wpPage // qmllint disable incompatible-type
        anchors.fill: downloadedView
        items: wpPage.seen
        opacity: wpPage.tab === "seen" ? 1 : 0
        visible: opacity > 0.001
        Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
    }

    FavoritesView {
        page: wpPage // qmllint disable incompatible-type
        anchors.fill: downloadedView
        opacity: wpPage.tab === "favorites" ? 1 : 0
        visible: opacity > 0.001
        Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
    }
}
