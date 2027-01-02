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

    property string tab: "downloaded"   // or find, seen, collections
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

    // The collections, and the menu that puts a picture in them
    readonly property alias collections: store
    readonly property alias collectionMenu: menu
    WallpaperCollections { id: store }
    // The pictures of one that are there, in its order
    function picturesOf(name): var {
        const names = store.find(name)?.pictures ?? [];
        return names.map(n => wallpapersList.find(w => w.filename === n)).filter(w => w);
    }

    // To the trash, not deleted: the file manager can bring it back. Gone from the
    // gallery and the collections at once; the folder's scan follows.
    function trash(path): void {
        if (!path || path === activePath) return;
        wallpapersList = wallpapersList.filter(w => w.path !== path);
        store.forget(path);
        errorMessage = "";
        trashQueue = trashQueue.concat([path]);
        trashNext();
    }
    property var trashQueue: []
    property bool trashing: false   // our own flag: Process.running turns true late
    function trashNext(): void {
        if (trashing || trashQueue.length === 0) return;
        trashing = true;
        // Shared: it goes from the other computers too, each into its own trash
        trashProc.command = sharedFolder !== "" ? ["python3", Quickshell.env("HOME") + "/dotfiles/theme/shared.py", "trash", trashQueue[0]]
                                                : ["gio", "trash", "--", trashQueue[0]];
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
            if (wpPage.trashQueue.length > 0) {
                wpPage.trashNext();
            } else {
                wpPage.scan();
                wpPage.askToShare();
            }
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

    readonly property Item menuShown: menu.isOpen ? menu.panel : shareCard.isOpen ? shareCard.panel : searchView.menuShown

    // Escape closes an open menu first, then leaves an opened collection.
    function dismiss(): bool {
        return menu.close() || shareCard.close() || searchView.closeMenu() || (tab === "collections" && collectionsView.back());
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
        resumeFile.setText(JSON.stringify({ at: Date.now(), onPage: onPage === true, tab: tab, source: source, collection: collectionsView.opened,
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
        if (saved.tab === "favorites") saved.tab = "collections";   // as it was called before
        if (typeof saved.collection === "string" && store.find(saved.collection)) collectionsView.open(saved.collection);
        if (["downloaded", "find", "seen", "collections"].includes(saved.tab) && (saved.tab !== "seen" || seen.length > 0)) tab = saved.tab;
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
                if (!wpPage.installTrying) wpPage.askToShare();
            } else {
                wpPage.installFailed(id, downloadErr.text.trim().split("\n").pop() || "couldn't download it (exit " + code + ")");
            }
            // Last, so a tried picture is in use before its button stops saying Downloading.
            wpPage.installingId = "";
        }
    }

    property string errorMessage: ""
    // Something here is still being written or fetched: Settings waits for it before it exits.
    readonly property bool busy: setting || store.busy || trashing || trashQueue.length > 0 || downloadProc.running || preparing
    // Subprocess to open ~/Wallpapers folder in Nautilus
    Process {
        id: openFolderProc
        command: ["nautilus", Quickshell.env("HOME") + "/Wallpapers"]
    }

    function openFolder(): void {
        openFolderProc.running = false;
        openFolderProc.running = true;
    }

    // Shared with other computers through a folder (WallpaperSharing, in the shell, which copies).
    // The system's picker chooses it, for which Settings steps aside: it would open behind it.
    readonly property string sharedFolder: UserSettings.values.wallpaper_folder ?? ""
    property string sharedState: ""      // as shared.py left it: new, working, ok, partial or missing
    property int sharedFailed: 0
    property bool picking: false
    property bool preparing: false       // the folder is being made
    signal stepAside()
    signal comeBack()
    readonly property string shareSummary: sharedState === "ok" ? "Also in your drive, up to date"
        : sharedState === "missing" ? "Your drive isn't there now"
        : sharedState === "partial" ? "In your drive, " + sharedFailed + " not copied"
        : "Copying to your drive"

    function askToShare(): void {
        if (sharedFolder !== "") Quickshell.execDetached(["qs", "ipc", "call", "wallpaper", "share"]);
    }
    function chooseShared(): void {
        if (picking || preparing) return;
        shareCard.close();
        errorMessage = "";
        picking = true;
        pickProc.running = true;
        stepAside();
    }
    function stopSharing(): void {
        shareCard.close();
        UserSettings.set("wallpaper_folder", "");
    }
    Process {
        id: pickProc
        command: ["python3", Quickshell.env("HOME") + "/dotfiles/quickshell/.config/quickshell/scripts/pick-file.py",
                  "--folder", "Choose a folder in your drive", "Share here", Quickshell.env("HOME")]
        stdout: StdioCollector { id: pickOut }
        stderr: StdioCollector { id: pickErr }
        onExited: code => {
            const path = pickOut.text.replace(/\n$/, "");
            wpPage.comeBack();      // first: with nothing left to wait for, a closed Settings exits
            if (code !== 0) {
                wpPage.errorMessage = "Error: " + (pickErr.text.trim().split("\n").pop() || "couldn't choose a folder");
            } else if (path !== "") {
                wpPage.preparing = true;
                useProc.command = ["python3", Quickshell.env("HOME") + "/dotfiles/theme/shared.py", "use", path];
                useProc.running = true;
            }
            wpPage.picking = false;
        }
    }
    Process {
        id: useProc
        stdout: StdioCollector { id: useOut }
        stderr: StdioCollector { id: useErr }
        onExited: code => {
            const folder = useOut.text.replace(/\n$/, "");
            if (code !== 0 || folder === "") {
                wpPage.errorMessage = useErr.text.trim().split("\n").pop() || "Error: couldn't use that folder";
            } else {
                sharedFile.reload();    // there from now on, so it is watched
                if (folder === wpPage.sharedFolder) wpPage.askToShare();
                else UserSettings.set("wallpaper_folder", folder);      // the shell sees it, and starts
            }
            wpPage.preparing = false;
        }
    }
    FileView {
        id: sharedFile
        path: Quickshell.env("HOME") + "/.cache/theme/wallpaper-folder.json"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const said = JSON.parse(text());
                wpPage.sharedFailed = said.failed ?? 0;
                wpPage.sharedState = said.state ?? "";
                store.reload();     // its file may have been made by this
            } catch (e) {}
        }
    }

    // The downloaded ones and choosing one are the library's (WallpaperLibrary.qml)
    WallpaperLibrary {
        id: library
        themeData: wpPage.themeData
        onFailed: message => wpPage.errorMessage = message
    }
    property alias wallpapersList: library.wallpapersList
    property alias optimisticPath: library.optimisticPath
    property alias setting: library.setting
    readonly property alias changing: library.changing
    readonly property alias activePath: library.activePath
    property alias isRefreshing: library.isRefreshing
    property alias scanAgain: library.scanAgain
    property alias afterChange: library.afterChange
    readonly property alias folderSeen: library.folderSeen
    function selectWallpaper(path, fade): void {
        library.selectWallpaper(path, fade);
    }
    function refresh(): void {
        library.refresh();
    }
    function scan(): void {
        library.scan();
    }
    function show(list): void {
        library.show(list);
    }
    function parseWallpapers(): void {
        library.parseWallpapers();
    }

    onVisibleChanged: {
        if (visible) {
            library.reloadList();
            sharedFile.reload();
            askToShare();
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
                { id: "collections", name: "Collections", count: store.list.length }]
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
            description: wpPage.sharedFolder !== "" ? wpPage.shareSummary : "Images and GIFs from ~/Wallpapers"
            action: Row {
                spacing: 8
                SettingsButton {
                    id: shareButton
                    readonly property bool on: wpPage.sharedFolder !== ""
                    theme: wpPage.themeData
                    icon: "󰅣"
                    text: on ? "Shared" : "Share"
                    ink: on ? (wpPage.themeData.accent ?? Defaults.accent) : fg
                    onClicked: shareCard.openFor(shareButton)
                }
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

    CollectionsView {
        id: collectionsView
        page: wpPage // qmllint disable incompatible-type
        anchors.fill: downloadedView
        opacity: wpPage.tab === "collections" ? 1 : 0
        visible: opacity > 0.001
        Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
    }

    CollectionMenu {
        id: menu
        page: wpPage // qmllint disable incompatible-type
    }
    ShareCard {
        id: shareCard
        page: wpPage // qmllint disable incompatible-type
    }
    readonly property alias shareMenu: shareCard
    onTabChanged: {
        menu.close();
        shareCard.close();
    }
}
