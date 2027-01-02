import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "."
import "settings"
import "wallpaper"

// Appearance & Settings Dialog with Two-Pane Sidebar Navigation
PanelWindow {
    id: dialogRoot

    property var themeData: ({})
    property var targetScreen: null

    readonly property var tabs: SettingsTabs.list
    property string currentTab: ""   // set by open(): a tab's page is built when it's first current
    // From one page to another: the old one goes, then the next one's sections come (PageClock)
    property string shownTab: ""
    onCurrentTabChanged: {
        if (dialogState.isOpen && Motion.speedFactor > 0) {
            turn.restart();
            return;
        }
        turn.stop();
        shownTab = currentTab;
        pageContainer.opacity = 1;
    }
    SequentialAnimation {
        id: turn
        NumberAnimation { target: pageContainer; property: "opacity"; to: 0; duration: Motion.durInstant; easing.type: Motion.easeExit }
        ScriptAction {
            script: {
                if (dialogRoot.shownTab === dialogRoot.currentTab) return;     // back to it before it had gone
                dialogRoot.shownTab = dialogRoot.currentTab;
                PageClock.start(pageContainer.mapToItem(null, 0, 0).y);
            }
        }
        NumberAnimation { target: pageContainer; property: "opacity"; to: 1; duration: Motion.durNormal; easing.type: Motion.easeStandard }
    }

    // Each page is built when it's first shown, so opening builds one page, not nine; the rest
    // are built in the background once the dialog is open (`warm`), so changing tabs stays quick.
    property bool warm: false
    readonly property ThemesPage themesPage: themesLoader.item as ThemesPage
    readonly property AppearancePage appearancePage: appearanceLoader.item as AppearancePage
    readonly property WallpaperPage wallpaperPage: wallpaperLoader.item as WallpaperPage
    readonly property WebAppsPage webappsPage: webappsLoader.item as WebAppsPage
    readonly property AppImagesPage appImagesPage: appImagesLoader.item as AppImagesPage
    readonly property DefaultAppsPage defaultAppsPage: defaultAppsLoader.item as DefaultAppsPage
    readonly property DisplayPage displayPage: displayLoader.item as DisplayPage
    readonly property InputPage inputPage: inputLoader.item as InputPage
    readonly property WindowsPage windowsPage: windowsLoader.item as WindowsPage
    readonly property IslandPage islandPage: islandLoader.item as IslandPage
    readonly property GeneralPage generalPage: generalLoader.item as GeneralPage
    readonly property PreviewDialog wallpaperPreview: previewLoader.item as PreviewDialog
    property var wallpaperBack: null   // what the Wallpaper page's resume() gave when it was built
    readonly property int internalPad: 16

    screen: targetScreen ?? (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "shell-settings-dialog"
    WlrLayershell.layer: WlrLayer.Overlay
    // All keys while open, so Escape always closes it. OnDemand isn't enough: niri takes the focus away
    // when a window is clicked, opens or is moved to by a key, and gives it back only for a click on the
    // card. Until it closes nothing else can be typed in; niri's own shortcuts still work.
    WlrLayershell.keyboardFocus: dialogState.isOpen && !closeAnim.running ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    visible: dialogState.isOpen || openAnim.running || closeAnim.running

    PersistentProperties {
        id: dialogState
        property bool isOpen: false
    }

    // Only the card takes the pointer, so windows beside it stay in reach. Full-screen overlays
    // (a wallpaper's full-screen peek, its preview, adding a web app) take the whole window.
    readonly property bool fullInput: peeking || (wallpaperPreview?.isOpen ?? false) || createWebAppModal.isOpen
    mask: fullInput ? null : panelRegion
    Region {
        id: panelRegion
        item: card
    }
    readonly property alias pagesItem: card       // for the tests
    readonly property var keyStop: KeyStop         // for the tests

    // Where the card opens on each screen (IslandWindow.settingsArea), by screen name, as
    // [x, y, width, height]. The shell passes them at start and sends each change.
    property var areas: ({})
    function setArea(name: string, json: string): void {
        let area;
        try {
            area = JSON.parse(json);
        } catch (e) {
            return;
        }
        if (!Array.isArray(area) || area.length !== 4 || area.some(v => typeof v !== "number"))
            return;
        areas = Object.assign({}, areas, { [name]: area });
    }
    readonly property var area: areas[screen?.name ?? ""] ?? [Math.round(contentItem.width / 2 - 300), 13, 600, 500]

    // Fades in with a small drop, like the island's menus; leaving, it only fades: the island is under it,
    // as the same empty card, and goes home from there (IslandWindow.takeOver).
    SequentialAnimation {
        id: openAnim
        PropertyAction { target: card; property: "opacity"; value: 0 }
        PropertyAction { target: card; property: "drop"; value: -4 }
        ParallelAnimation {
            NumberAnimation { target: card; property: "opacity"; to: 1; duration: Motion.durNormal; easing.type: Motion.easeStandard }
            NumberAnimation { target: card; property: "drop"; to: 0; duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }
        onFinished: dialogRoot.warm = true
    }

    ParallelAnimation {
        id: closeAnim

        NumberAnimation {
            target: card
            property: "opacity"
            to: 0.0
            duration: Motion.settingsPagesOut
            easing.type: Motion.easeExit
        }

        onFinished: {
            dialogState.isOpen = false;
            dialogRoot.dismissed();
        }
    }

    function openCreateWebApp(scr): void {
        open(scr, "webapps");
        createWebAppModal.open();
    }

    function normalizeTab(tab): string {
        return tab === "colors" ? "themes" : (tab ?? "");
    }

    function toggle(scr, tab): void {
        if (typeof scr === "string") {
            tab = scr;
            scr = null;
        }
        tab = normalizeTab(tab);
        if (dialogState.isOpen && !closeAnim.running) {
            if (tab && currentTab !== tab) {
                currentTab = tab;
            } else {
                close();
            }
        } else {
            open(scr, tab);
        }
    }

    function open(scr, tab): void {
        if (typeof scr === "string") {
            tab = scr;
            scr = null;
        }
        // "wallpaper/find": the Wallpaper page on Find, wherever it was left
        const find = tab === "wallpaper/find";
        tab = find ? "wallpaper" : normalizeTab(tab);
        if (scr) targetScreen = scr;
        // Closed from the Wallpaper page within the hour: back to it, unless asked for another.
        // Not built yet, the page is built for it, and says so as it's built (wallpaperBack).
        const built = wallpaperPage !== null;
        let back = built ? wallpaperPage.resume() : null;
        const next = tab || ((back?.onPage || (!built && !currentTab && cameBackToWallpaper())) ? "wallpaper"
            : (currentTab || "themes"));
        // Pages built before: back to what's saved. A page built now does this as it's built.
        themesPage?.resetDraft();
        appearancePage?.resetDraft();
        inputPage?.refresh();
        windowsPage?.refresh();
        islandPage?.refresh();
        generalPage?.refresh();
        if (next === "apps") defaultAppsPage?.refresh();
        currentTab = next;
        if (!built && wallpaperPage !== null) back = wallpaperBack;
        if (find && wallpaperPage !== null) {
            wallpaperPage.tab = "find";
            back = null;   // nor its open preview
        }
        closeAnim.stop();
        peeking = false;
        if (!dialogState.isOpen) veil.leave();
        dialogState.isOpen = true;
        opening();
        if (currentTab === "wallpaper" && back?.onPage && back.preview) wallpaperPreview?.open(back.preview);
        if (Motion.speedFactor === 0) {
            card.opacity = 1.0;
            card.drop = 0;
            warm = true;
        } else {
            openAnim.restart();
        }
    }

    function close(): void {
        if (!dialogState.isOpen && !openAnim.running) return;
        wallpaperPage?.remember(currentTab === "wallpaper", wallpaperPreview?.isOpen ? wallpaperPreview.item : null);
        openAnim.stop();
        closing();
        if (Motion.speedFactor === 0) {
            card.opacity = 0.0;
            dialogState.isOpen = false;
            dialogRoot.dismissed();
        } else {
            closeAnim.restart();
        }
    }

    // Whether Settings was closed on the Wallpaper page within the hour (its resumeFor), read
    // before that page is built, to know whether to build it now.
    FileView {
        id: wallpaperResume
        path: Quickshell.env("HOME") + "/.cache/theme/wallpaper-page.json"
        blockLoading: true
        printErrors: false
    }
    function cameBackToWallpaper(): bool {
        try {
            const saved = JSON.parse(wallpaperResume.text());
            const age = Date.now() - saved.at;
            return saved.onPage === true && age >= 0 && age <= 60 * 60 * 1000;
        } catch (e) {
            return false;
        }
    }

    // Closed and gone from the screen: settings.qml exits then. (Windows have their own `closed`.)
    signal dismissed()
    // Starting to show and to go: the shell's frame grows and folds with the pages.
    signal opening()
    signal closing()

    signal themeReloadRequested()

    property string applyError: ""
    property bool applying: false   // our own flag: Process.running turns true late

    // Something a page started is still writing. Settings is its own process and its children
    // die with it, so settings.qml waits for this before it exits: closing it fast once left a
    // new wallpaper on screen with the old theme, an old blur for Ctrl+O and an old lock screen.
    readonly property bool picking: (appImagesPage?.picking ?? false) || (wallpaperPage?.picking ?? false)     // closed while a file is chosen, to come back
    readonly property bool busy: applying || (themesPage?.waiting ?? false) || (wallpaperPage?.busy ?? false) || UserSettings.saving
        || (defaultAppsPage?.saving ?? false) || (displayPage?.isApplying ?? false) || (webappsPage?.busy ?? false) || (appImagesPage?.busy ?? false) || picking
        || createWebAppModal.busy

    Process {
        id: applyProc
        stderr: StdioCollector {
            id: applyErr
        }
        onExited: (code) => {
            dialogRoot.applyError = code === 0 ? ""
                : "Error: " + (applyErr.text.trim().split("\n").pop() || "theme update failed (exit " + code + ")");
            // A change asked for meanwhile goes next; stay busy so pages don't fall back to an older theme.
            if (dialogRoot.queuedApply !== null) {
                const next = dialogRoot.queuedApply;
                dialogRoot.queuedApply = null;
                Qt.callLater(() => dialogRoot.startApply(next));
                return;
            }
            dialogRoot.applying = false;
            dialogRoot.themeReloadRequested();
        }
    }

    // A running apply is never killed: its exit came in after the new one had started and read as
    // that one's, and a half-written theme could be left behind. The newest request waits instead.
    property var queuedApply: null

    function runApply(args): void {
        if (applying) {
            queuedApply = args;
            return;
        }
        startApply(args);
    }

    function startApply(args): void {
        applying = true;
        applyError = "";
        applyProc.command = ["python3", Quickshell.env("HOME") + "/dotfiles/theme/apply.py"].concat(args);
        applyProc.running = true;
    }

    // Line under the tab title: the current page's status or error, else what the page is for.
    readonly property string tabStatus: ({
        themes: dialogRoot.applyError,
        appearance: dialogRoot.applyError,
        wallpaper: dialogRoot.wallpaperPage?.errorMessage,
        webapps: dialogRoot.webappsPage?.statusMessage,
        appimages: dialogRoot.appImagesPage?.statusMessage,
        apps: dialogRoot.defaultAppsPage?.statusMessage,
        display: dialogRoot.displayPage?.statusMessage,
        input: dialogRoot.inputPage?.statusMessage,
        windows: dialogRoot.windowsPage?.statusMessage,
        island: dialogRoot.islandPage?.statusMessage,
        general: dialogRoot.generalPage?.statusMessage
    })[dialogRoot.currentTab] ?? ""
    readonly property string tabSubtitle: tabStatus !== "" ? tabStatus
        : (dialogRoot.tabs.find(t => t.id === dialogRoot.currentTab)?.about ?? "")

    // Dismiss on Escape key. A Shortcut works whatever has the focus inside; a Keys
    // handler here never saw the key once a text input had been focused.
    Item {
        Shortcut {
            sequence: "Escape"
            enabled: dialogState.isOpen
            onActivated: {
                if (dialogRoot.peeking) {
                    dialogRoot.unpeek();
                } else if (createWebAppModal.isOpen) {
                    createWebAppModal.close();
                } else if (dialogRoot.wallpaperPreview?.isOpen && !dialogRoot.wallpaperPreview.installing) {
                    // (one downloading stays: Settings closes, and exits once it has come)
                    dialogRoot.wallpaperPreview.dismiss();
                } else if (dialogRoot.currentTab === "wallpaper" && dialogRoot.wallpaperPage?.dismiss()) {
                    // a menu closed, or back to the collections
                } else {
                    dialogRoot.close();
                }
            }
        }
    }

    // Full screen: a wallpaper's picture over the whole screen, cropped as the desktop would show
    // it, with one quiet line; a click or Escape brings Settings back. It covers everything, so
    // it works before the picture is tried, and windows and blur don't get in the way.
    property bool peeking: false
    property var peekItem: null
    function peek(item): void { peekItem = item; peeking = true; }
    function unpeek(): void { peeking = false; }

    function stepPage(by: int): void {
        const i = tabs.findIndex(t => t.id === currentTab);
        currentTab = tabs[Math.max(0, Math.min(tabs.length - 1, i + by))].id;
    }

    KeyNav {
        id: veil
        anchors.fill: parent
        focus: true
        theme: dialogRoot.themeData
        readonly property Item page: Array.from(pageContainer.children).find(c => c.isCurrent) ?? null
        readonly property Item over: createWebAppModal.isOpen ? createWebAppModal
            : dialogRoot.wallpaperPreview?.isOpen ? dialogRoot.wallpaperPreview.menuShown ?? dialogRoot.wallpaperPreview
            : dialogRoot.currentTab === "wallpaper" ? (dialogRoot.wallpaperPage?.menuShown ?? null) : null
        area: dialogRoot.peeking ? null : over ?? page
        modal: dialogRoot.peeking || over !== null
        onPageAsked: by => dialogRoot.stepPage(by)
        // What held the focus has gone or folded away: the keys come back here, not to nobody
        readonly property Item holder: Window.activeFocusItem
        onHolderChanged: Qt.callLater(veil.takeBack)
        function takeBack(): void {
            for (let i = holder; i; i = i.parent)
                if (i === veil) return;
            if (dialogState.isOpen && Window.active) forceActiveFocus();
        }
        opacity: dialogRoot.peeking ? 0 : 1
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }

        CardShadow { target: card }

        // Floating card in the island's place
        Rectangle {
            id: card
            objectName: "settingsPages"
            property real drop: 0

            x: Math.round(dialogRoot.area[0])
            y: Math.round(dialogRoot.area[1] + drop)
            width: dialogRoot.area[2]
            height: dialogRoot.area[3]
            radius: dialogRoot.themeData.container_radius ?? 16
            color: dialogRoot.themeData.background ?? Defaults.background
            border.width: 1
            border.color: dialogRoot.themeData.border ?? Defaults.border
            clip: true
            opacity: 0.0
            layer.enabled: opacity > 0 && opacity < 1     // fades as one: LitCard

            Behavior on color {
                ColorAnimation { duration: Motion.durFast }
            }
            Behavior on border.color {
                ColorAnimation { duration: Motion.durFast }
            }
            Behavior on radius {
                NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
            }

            LitCard {
                theme: dialogRoot.themeData
                anchors.fill: parent
                radius: parent.radius
            }

            MouseArea {
                anchors.fill: parent
                onClicked: (mouse) => { mouse.accepted = true; }
            }

            Row {
                anchors.fill: parent
                anchors.margins: 1

                // Left Pane: Icon Rail (72px)
                SettingsSidebar {
                    id: sidebarPane
                    z: 1            // a tab's name, on hover, shows over the page
                    page: dialogRoot // qmllint disable incompatible-type
                    cardRadius: card.radius
                    width: 72
                    height: parent.height
                }

                // ---------------------------------------------------------
                // Center Divider (1px)
                // ---------------------------------------------------------
                Rectangle {
                    width: 1
                    height: parent.height
                    color: Lit.filmEdge(dialogRoot.themeData)

                    Behavior on color {
                        ColorAnimation { duration: Motion.durFast }
                    }
                }

                // ---------------------------------------------------------
                // Right Pane: Active Content Area
                // ---------------------------------------------------------
                Item {
                    id: contentPane
                    width: parent.width - sidebarPane.width - 1
                    height: parent.height

                    // Top Header Bar with Integrated Title, Subtitle, and Contextual Actions
                    SettingsHeader {
                        id: contentHeader
                        page: dialogRoot // qmllint disable incompatible-type
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.margins: dialogRoot.internalPad + 4
                    }

                    // Header Divider
                    Rectangle {
                        id: headerDivider
                        anchors.top: contentHeader.bottom
                        anchors.topMargin: 10
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: dialogRoot.internalPad + 4
                        anchors.rightMargin: dialogRoot.internalPad + 4
                        height: 1
                        color: Lit.filmEdge(dialogRoot.themeData)

                        Behavior on color {
                            ColorAnimation { duration: Motion.durFast }
                        }
                    }

                    // Child Page Container with Smooth Cross-Fade & Vertical Lift Transition
                    Item {
                        id: pageContainer
                        anchors.top: headerDivider.bottom
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.margins: dialogRoot.internalPad + 4
                        anchors.rightMargin: dialogRoot.internalPad - 8

                        // =========================================================
                        // Colors Page Wrapper
                        // =========================================================
                        Item {
                            id: themesPageWrapper
                            anchors.fill: parent
                            readonly property bool isCurrent: dialogRoot.currentTab === "themes"
                            readonly property bool isShown: dialogRoot.shownTab === "themes"
                            visible: opacity > 0.001
                            enabled: isCurrent
                            opacity: isShown ? 1 : 0

                            Loader {
                                id: themesLoader
                                anchors.fill: parent
                                // Built when first shown, or in the background once the dialog is open.
                                property bool built: false
                                active: built || themesPageWrapper.isCurrent || dialogRoot.warm
                                asynchronous: !themesPageWrapper.isCurrent
                                onLoaded: {
                                    built = true;
                                    (item as ThemesPage).resetDraft();
                                }
                                sourceComponent: Component {
                                    ThemesPage {
                                        themeData: dialogRoot.themeData
                                        isApplying: dialogRoot.applying
                                        onApplyRequested: (args) => dialogRoot.runApply(args)
                                    }
                                }
                            }
                        }

                        // =========================================================
                        // Tab 1: Appearance Page Wrapper
                        // =========================================================
                        Item {
                            id: appearancePageWrapper
                            anchors.fill: parent
                            readonly property bool isCurrent: dialogRoot.currentTab === "appearance"
                            readonly property bool isShown: dialogRoot.shownTab === "appearance"
                            visible: opacity > 0.001
                            enabled: isCurrent
                            opacity: isShown ? 1 : 0

                            Loader {
                                id: appearanceLoader
                                anchors.fill: parent
                                // Built when first shown, or in the background once the dialog is open.
                                property bool built: false
                                active: built || appearancePageWrapper.isCurrent || dialogRoot.warm
                                asynchronous: !appearancePageWrapper.isCurrent
                                onLoaded: {
                                    built = true;
                                    (item as AppearancePage).resetDraft();
                                }
                                sourceComponent: Component {
                                    AppearancePage {
                                        themeData: dialogRoot.themeData
                                        isApplying: dialogRoot.applying
                                        onApplyRequested: (args) => dialogRoot.runApply(args)
                                    }
                                }
                            }
                        }

                        // =========================================================
                        // Tab 2: Wallpaper Page Wrapper
                        // =========================================================
                        Item {
                            id: wallpaperPageWrapper
                            anchors.fill: parent
                            readonly property bool isCurrent: dialogRoot.currentTab === "wallpaper"
                            readonly property bool isShown: dialogRoot.shownTab === "wallpaper"
                            visible: opacity > 0.001
                            enabled: isCurrent
                            opacity: isShown ? 1 : 0

                            Loader {
                                id: wallpaperLoader
                                anchors.fill: parent
                                anchors.rightMargin: 12
                                // Built when first shown, or in the background once the dialog is open.
                                property bool built: false
                                active: built || wallpaperPageWrapper.isCurrent || dialogRoot.warm
                                asynchronous: !wallpaperPageWrapper.isCurrent
                                onLoaded: {
                                    built = true;
                                    dialogRoot.wallpaperBack = (item as WallpaperPage).resume();
                                }
                                sourceComponent: Component {
                                    WallpaperPage {
                                        themeData: dialogRoot.themeData
                                        onPreviewRequested: (item) => dialogRoot.wallpaperPreview?.open(item)
                                        onStepAside: dialogRoot.close()
                                        onComeBack: dialogRoot.open(null, "wallpaper")
                                    }
                                }
                            }
                        }

                        // =========================================================
                        // Tab 3: Web Apps Page Wrapper
                        // =========================================================
                        Item {
                            id: webappsPageWrapper
                            anchors.fill: parent
                            readonly property bool isCurrent: dialogRoot.currentTab === "webapps"
                            readonly property bool isShown: dialogRoot.shownTab === "webapps"
                            visible: opacity > 0.001
                            enabled: isCurrent
                            opacity: isShown ? 1 : 0

                            Loader {
                                id: webappsLoader
                                anchors.fill: parent
                                anchors.rightMargin: 12
                                // Built when first shown, or in the background once the dialog is open.
                                property bool built: false
                                active: built || webappsPageWrapper.isCurrent || dialogRoot.warm
                                asynchronous: !webappsPageWrapper.isCurrent
                                onLoaded: {
                                    built = true;
                                }
                                sourceComponent: Component {
                                    WebAppsPage {
                                        themeData: dialogRoot.themeData
                                        onRequestCreate: createWebAppModal.open()
                                    }
                                }
                            }
                        }

                        // =========================================================
                        // AppImages Page Wrapper
                        // =========================================================
                        Item {
                            id: appImagesPageWrapper
                            anchors.fill: parent
                            readonly property bool isCurrent: dialogRoot.currentTab === "appimages"
                            readonly property bool isShown: dialogRoot.shownTab === "appimages"
                            visible: opacity > 0.001
                            enabled: isCurrent
                            opacity: isShown ? 1 : 0

                            Loader {
                                id: appImagesLoader
                                anchors.fill: parent
                                anchors.rightMargin: 12
                                // Built when first shown, or in the background once the dialog is open.
                                property bool built: false
                                active: built || appImagesPageWrapper.isCurrent || dialogRoot.warm
                                asynchronous: !appImagesPageWrapper.isCurrent
                                onLoaded: {
                                    built = true;
                                }
                                sourceComponent: Component {
                                    AppImagesPage {
                                        themeData: dialogRoot.themeData
                                        onStepAside: dialogRoot.close()
                                        onComeBack: dialogRoot.open(null, "appimages")
                                    }
                                }
                            }
                        }

                        // =========================================================
                        // Tab 4: Default Apps Page Wrapper
                        // =========================================================
                        Item {
                            id: defaultAppsPageWrapper
                            anchors.fill: parent
                            readonly property bool isCurrent: dialogRoot.currentTab === "apps"
                            readonly property bool isShown: dialogRoot.shownTab === "apps"
                            visible: opacity > 0.001
                            enabled: isCurrent
                            opacity: isShown ? 1 : 0

                            Loader {
                                id: defaultAppsLoader
                                anchors.fill: parent
                                // Built when first shown, or in the background once the dialog is open.
                                property bool built: false
                                active: built || defaultAppsPageWrapper.isCurrent || dialogRoot.warm
                                asynchronous: !defaultAppsPageWrapper.isCurrent
                                onLoaded: {
                                    built = true;
                                }
                                sourceComponent: Component {
                                    DefaultAppsPage {
                                        themeData: dialogRoot.themeData
                                    }
                                }
                            }
                        }

                        // =========================================================
                        // Tab 5: Display Page Wrapper
                        // =========================================================
                        Item {
                            id: displayPageWrapper
                            anchors.fill: parent
                            readonly property bool isCurrent: dialogRoot.currentTab === "display"
                            readonly property bool isShown: dialogRoot.shownTab === "display"
                            visible: opacity > 0.001
                            enabled: isCurrent
                            opacity: isShown ? 1 : 0

                            Loader {
                                id: displayLoader
                                anchors.fill: parent
                                // Built when first shown, or in the background once the dialog is open.
                                property bool built: false
                                active: built || displayPageWrapper.isCurrent || dialogRoot.warm
                                asynchronous: !displayPageWrapper.isCurrent
                                onLoaded: {
                                    built = true;
                                }
                                sourceComponent: Component {
                                    DisplayPage {
                                        themeData: dialogRoot.themeData
                                    }
                                }
                            }
                        }

                        // =========================================================
                        // Tab 6: Input Page Wrapper
                        // =========================================================
                        Item {
                            id: inputPageWrapper
                            anchors.fill: parent
                            readonly property bool isCurrent: dialogRoot.currentTab === "input"
                            readonly property bool isShown: dialogRoot.shownTab === "input"
                            visible: opacity > 0.001
                            enabled: isCurrent
                            opacity: isShown ? 1 : 0

                            Loader {
                                id: inputLoader
                                anchors.fill: parent
                                // Built when first shown, or in the background once the dialog is open.
                                property bool built: false
                                active: built || inputPageWrapper.isCurrent || dialogRoot.warm
                                asynchronous: !inputPageWrapper.isCurrent
                                onLoaded: {
                                    built = true;
                                    (item as InputPage).refresh();
                                }
                                sourceComponent: Component {
                                    InputPage {
                                        themeData: dialogRoot.themeData
                                    }
                                }
                            }
                        }

                        // =========================================================
                        // Tab 7: Windows Page Wrapper
                        // =========================================================
                        Item {
                            id: windowsPageWrapper
                            anchors.fill: parent
                            readonly property bool isCurrent: dialogRoot.currentTab === "windows"
                            readonly property bool isShown: dialogRoot.shownTab === "windows"
                            visible: opacity > 0.001
                            enabled: isCurrent
                            opacity: isShown ? 1 : 0

                            Loader {
                                id: windowsLoader
                                anchors.fill: parent
                                // Built when first shown, or in the background once the dialog is open.
                                property bool built: false
                                active: built || windowsPageWrapper.isCurrent || dialogRoot.warm
                                asynchronous: !windowsPageWrapper.isCurrent
                                onLoaded: {
                                    built = true;
                                    (item as WindowsPage).refresh();
                                }
                                sourceComponent: Component {
                                    WindowsPage {
                                        themeData: dialogRoot.themeData
                                    }
                                }
                            }
                        }

                        // =========================================================
                        // Island Page Wrapper
                        // =========================================================
                        Item {
                            id: islandPageWrapper
                            anchors.fill: parent
                            readonly property bool isCurrent: dialogRoot.currentTab === "island"
                            readonly property bool isShown: dialogRoot.shownTab === "island"
                            visible: opacity > 0.001
                            enabled: isCurrent
                            opacity: isShown ? 1 : 0

                            Loader {
                                id: islandLoader
                                anchors.fill: parent
                                // Built when first shown, or in the background once the dialog is open.
                                property bool built: false
                                active: built || islandPageWrapper.isCurrent || dialogRoot.warm
                                asynchronous: !islandPageWrapper.isCurrent
                                onLoaded: {
                                    built = true;
                                    (item as IslandPage).refresh();
                                }
                                sourceComponent: Component {
                                    IslandPage {
                                        themeData: dialogRoot.themeData
                                    }
                                }
                            }
                        }

                        // =========================================================
                        // Tab 8: General Page Wrapper
                        // =========================================================
                        Item {
                            id: generalPageWrapper
                            anchors.fill: parent
                            readonly property bool isCurrent: dialogRoot.currentTab === "general"
                            readonly property bool isShown: dialogRoot.shownTab === "general"
                            visible: opacity > 0.001
                            enabled: isCurrent
                            opacity: isShown ? 1 : 0

                            Loader {
                                id: generalLoader
                                anchors.fill: parent
                                // Built when first shown, or in the background once the dialog is open.
                                property bool built: false
                                active: built || generalPageWrapper.isCurrent || dialogRoot.warm
                                asynchronous: !generalPageWrapper.isCurrent
                                onLoaded: {
                                    built = true;
                                    (item as GeneralPage).refresh();
                                }
                                sourceComponent: Component {
                                    GeneralPage {
                                        themeData: dialogRoot.themeData
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // A Wallhaven picture before it's downloaded (the Wallpaper page's Find tab)
        Loader {
            id: previewLoader
            anchors.fill: parent
            active: dialogRoot.wallpaperPage !== null
            sourceComponent: Component {
                PreviewDialog {
                    page: dialogRoot.wallpaperPage // qmllint disable incompatible-type
                    onPeekRequested: (item) => dialogRoot.peek(item)
                }
            }
        }

        // Nested Modal: Create Web Application Dialog
        CreateWebAppDialog {
            id: createWebAppModal
            anchors.fill: parent
            themeData: dialogRoot.themeData
            onAppCreated: (name) => dialogRoot.webappsPage?.refresh()
        }
    }

    // The small picture at once, the full one over it once it has come.
    Item {
        id: peekView
        anchors.fill: parent
        opacity: dialogRoot.peeking ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
        Rectangle { anchors.fill: parent; color: "black" }
        Image {
            anchors.fill: parent
            source: dialogRoot.peekItem?.thumb ?? ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
        Image {
            id: peekFull
            anchors.fill: parent
            source: peekView.visible ? (dialogRoot.peekItem?.picture ?? "") : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: width * (dialogRoot.screen?.devicePixelRatio ?? 1)
            opacity: status === Image.Ready ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
        }
    }

    Rectangle {
        id: peekLine
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 48
        width: peekText.implicitWidth + 28
        height: 34
        radius: height / 2
        color: Qt.rgba(0, 0, 0, 0.55)
        opacity: dialogRoot.peeking ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
        Label { id: peekText; anchors.centerIn: parent; theme: dialogRoot.themeData; color: Defaults.white; text: "Click or press Esc to come back" }
    }

    MouseArea {
        anchors.fill: parent
        visible: dialogRoot.peeking
        onClicked: dialogRoot.unpeek()
    }
}
