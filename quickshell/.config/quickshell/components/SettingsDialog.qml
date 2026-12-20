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

    // Each page is built when it's first shown, so opening builds one page, not nine; the rest
    // are built in the background once the dialog is open (`warm`), so changing tabs stays quick.
    property bool warm: false
    readonly property ColorsPage colorsPage: colorsLoader.item as ColorsPage
    readonly property AppearancePage appearancePage: appearanceLoader.item as AppearancePage
    readonly property WallpaperPage wallpaperPage: wallpaperLoader.item as WallpaperPage
    readonly property WebAppsPage webappsPage: webappsLoader.item as WebAppsPage
    readonly property DefaultAppsPage defaultAppsPage: defaultAppsLoader.item as DefaultAppsPage
    readonly property DisplayPage displayPage: displayLoader.item as DisplayPage
    readonly property InputPage inputPage: inputLoader.item as InputPage
    readonly property WindowsPage windowsPage: windowsLoader.item as WindowsPage
    readonly property LayoutPage layoutPage: layoutLoader.item as LayoutPage
    readonly property GeneralPage generalPage: generalLoader.item as GeneralPage
    readonly property PreviewDialog wallpaperPreview: previewLoader.item as PreviewDialog
    property var wallpaperBack: null   // what the Wallpaper page's resume() gave when it was built
    readonly property int internalPad: themeData.internal_padding ?? 12

    onThemeDataChanged: {
        glassEpoch = Date.now();   // the glass is made again with the theme
        if (themeData && themeData.anim_speed !== undefined) {
            Motion.setSpeed(themeData.anim_speed);
        }
    }

    screen: targetScreen ?? (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "shell-settings-dialog"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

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

    // The pages lie on the shell's frame, which grows to hold them (SettingsSlot): only
    // they take the pointer, so the windows beside them stay in reach and a click there keeps
    // Settings open. The full-screen parts (a picture's peek, its preview, a new web app) take it all.
    readonly property bool fullInput: peeking || (wallpaperPreview?.isOpen ?? false) || createWebAppModal.isOpen
    mask: fullInput ? null : panelRegion
    Region {
        id: panelRegion
        item: dialogRoot.overFullscreen && !dialogRoot.ownCard ? ownFrame : card
    }
    // A fullscreen window covers the shell's frame (niri puts it over the frame's layer, under
    // this one): Settings then draws that part of the frame itself, the same glass and shade.
    readonly property alias pagesItem: card       // for the tests
    readonly property alias ownFrameItem: ownFrame
    readonly property bool overFullscreen: Niri.fullscreenOn(dialogRoot.screen)
    property real glassEpoch: Date.now()
    readonly property string glassSource: "file://" + Quickshell.env("HOME") + "/.cache/theme/wallpaper_glass.jpg?v=" + glassEpoch

    // Where the shell's frame makes room for the pages on each screen, by name, as [x, y, width,
    // height] (SettingsSlot.area), or { area, card: true } where the layout has no glass behind
    // them (ownCard): the shell passes them at start and sends each change.
    property var areas: ({})
    property var cards: ({})
    function setArea(name: string, json: string): void {
        let given;
        try {
            given = JSON.parse(json);
        } catch (e) {
            return;
        }
        const card = given?.card === true, area = card ? given.area : given;
        if (!Array.isArray(area) || area.length !== 4 || area.some(v => typeof v !== "number"))
            return;
        areas = Object.assign({}, areas, { [name]: area });
        cards = Object.assign({}, cards, { [name]: card });
    }
    // A narrow place (the island's): the tabs are icons down the side, each named on hover
    readonly property bool rail: area[2] < 640
    // The layout has nothing behind the pages: they get a card of their own
    readonly property bool ownCard: cards[screen?.name ?? ""] ?? false
    // The shell always says; Settings started on its own puts them at the screen's right side.
    readonly property var area: areas[screen?.name ?? ""] ?? (() => {
        const pad = themeData.outer_padding ?? 14, w = contentItem.width, h = contentItem.height;
        return [w - pad - SettingsTabs.panelWidth, pad, SettingsTabs.panelWidth, h - pad * 2];
    })()

    // Modal Entrance & Exit Animations (Fade in from Down)
    ParallelAnimation {
        id: openAnim
        onFinished: dialogRoot.warm = true

        NumberAnimation {
            target: card
            property: "opacity"
            from: 0.0
            to: 1.0
            duration: Motion.durFast
            easing.type: Motion.easeStandard
        }

        NumberAnimation {
            target: card
            property: "slide"
            from: 24
            to: 0
            duration: Motion.durNormal
            easing.type: Motion.easeStandard
        }
    }

    // A narrow card (rail, the island's): as the island's menus, no sideways motion. It fades
    // in with a small drop; leaving, it only fades.
    SequentialAnimation {
        id: islandOpenAnim
        PropertyAction { target: card; property: "opacity"; value: 0 }
        PropertyAction { target: card; property: "slide"; value: 0 }
        PropertyAction { target: card; property: "drop"; value: -4 }
        ParallelAnimation {
            NumberAnimation { target: card; property: "opacity"; to: 1; duration: Motion.durNormal; easing.type: Motion.easeStandard }
            NumberAnimation { target: card; property: "drop"; to: 0; duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }
        onFinished: dialogRoot.warm = true
    }

    ParallelAnimation {
        id: closeAnim

        // The pages go first and fast, mostly gone before the frame folds (Motion.settingsFoldWait)
        NumberAnimation {
            target: card
            property: "opacity"
            to: 0.0
            duration: Motion.settingsPagesOut
            easing.type: Motion.easeStandard
        }

        NumberAnimation {
            target: card
            property: "slide"
            to: dialogRoot.rail ? 0 : 24
            duration: Motion.settingsPagesOut
            easing.type: Motion.easeStandard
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

    function toggle(scr, tab): void {
        if (typeof scr === "string") {
            tab = scr;
            scr = null;
        }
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
        if (scr) targetScreen = scr;
        // Closed from the Wallpaper page within the hour: back to it, unless asked for another.
        // Not built yet, the page is built for it, and says so as it's built (wallpaperBack).
        const built = wallpaperPage !== null;
        let back = built ? wallpaperPage.resume() : null;
        const next = tab || ((back?.onPage || (!built && !currentTab && cameBackToWallpaper())) ? "wallpaper"
            : (currentTab || "colors"));
        // Pages built before: back to what's saved. A page built now does this as it's built.
        colorsPage?.resetDraft();
        appearancePage?.resetDraft();
        inputPage?.refresh();
        windowsPage?.refresh();
        layoutPage?.refresh();
        generalPage?.refresh();
        if (next === "apps") defaultAppsPage?.refresh();
        currentTab = next;
        if (!built && wallpaperPage !== null) back = wallpaperBack;
        closeAnim.stop();
        peeking = false;
        dialogState.isOpen = true;
        opening();
        if (currentTab === "wallpaper" && back?.onPage && back.preview) wallpaperPreview?.open(back.preview);
        if (Motion.speedFactor === 0) {
            card.opacity = 1.0;
            card.slide = 0;
            card.drop = 0;
            warm = true;
        } else if (rail) {
            openAnim.stop();
            islandOpenAnim.restart();
        } else {
            islandOpenAnim.stop();
            card.drop = 0;
            openAnim.restart();
        }
    }

    function close(): void {
        if (!dialogState.isOpen && !openAnim.running && !islandOpenAnim.running) return;
        wallpaperPage?.remember(currentTab === "wallpaper", wallpaperPreview?.isOpen ? wallpaperPreview.item : null);
        openAnim.stop();
        islandOpenAnim.stop();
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
    readonly property bool busy: applying || (wallpaperPage?.busy ?? false) || UserSettings.saving
        || (defaultAppsPage?.saving ?? false) || (displayPage?.isApplying ?? false) || (webappsPage?.busy ?? false)
        || createWebAppModal.busy

    Process {
        id: applyProc
        stderr: StdioCollector {
            id: applyErr
        }
        onExited: (code) => {
            dialogRoot.applying = false;
            dialogRoot.applyError = code === 0 ? ""
                : "Error: " + (applyErr.text.trim().split("\n").pop() || "theme update failed (exit " + code + ")");
            dialogRoot.themeReloadRequested();
        }
    }

    function runApply(args): void {
        applying = true;
        applyError = "";
        applyProc.command = ["python3", Quickshell.env("HOME") + "/dotfiles/theme/apply.py"].concat(args);
        applyProc.running = false;
        applyProc.running = true;
    }

    // Line under the tab title: the current page's status or error, else what the page is for.
    readonly property string tabStatus: ({
        colors: dialogRoot.applyError,
        appearance: dialogRoot.applyError,
        wallpaper: dialogRoot.wallpaperPage?.errorMessage,
        webapps: dialogRoot.webappsPage?.statusMessage,
        apps: dialogRoot.defaultAppsPage?.statusMessage,
        display: dialogRoot.displayPage?.statusMessage,
        input: dialogRoot.inputPage?.statusMessage,
        windows: dialogRoot.windowsPage?.statusMessage,
        layout: dialogRoot.layoutPage?.statusMessage,
        general: dialogRoot.generalPage?.statusMessage
    })[dialogRoot.currentTab] ?? ""
    readonly property string tabSubtitle: tabStatus !== "" ? tabStatus
        : (dialogRoot.tabs.find(t => t.id === dialogRoot.currentTab)?.about ?? "")

    // Dismiss on Escape key. A Shortcut works whatever has keyboard focus; a Keys
    // handler here never saw the key once a text input had been focused.
    Item {
        anchors.fill: parent
        focus: dialogState.isOpen

        Shortcut {
            sequence: "Escape"
            enabled: dialogState.isOpen
            onActivated: {
                if (dialogRoot.peeking) {
                    dialogRoot.unpeek();
                } else if (createWebAppModal.isOpen) {
                    createWebAppModal.close();
                } else if (dialogRoot.wallpaperPreview?.isOpen) {
                    dialogRoot.wallpaperPreview.close();
                } else if (dialogRoot.currentTab === "wallpaper" && dialogRoot.wallpaperPage?.dismiss()) {
                    // a filter menu closed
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

    Item {
        id: veil
        anchors.fill: parent
        opacity: dialogRoot.peeking ? 0 : 1
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }

        // The frame's right part, over a fullscreen window only (overFullscreen).
        CardShadow { target: ownFrame }
        WallpaperGlass { target: ownFrame; source: dialogRoot.glassSource }
        Rectangle {
            id: ownFrame
            objectName: "settingsOwnFrame"
            x: dialogRoot.area[0]
            width: parent.width - x
            height: parent.height
            readonly property color base: dialogRoot.themeData.background ?? Defaults.background
            color: Qt.rgba(base.r, base.g, base.b, Glass.opacity(dialogRoot.themeData.chassis_opacity ?? 0.92, base, false))
            opacity: dialogRoot.overFullscreen && !dialogRoot.ownCard ? card.opacity : 0
            visible: opacity > 0.001
        }

        // A card of their own, where the layout has no glass behind the pages (ownCard)
        Item {
            anchors.fill: parent
            visible: dialogRoot.ownCard
            CardShadow { target: card }
            WallpaperGlass { target: card; source: dialogRoot.glassSource }
        }

        // The pages, in the frame's right side, which widens for them. The frame (shell.qml) is their
        // background: no card of their own, unless the layout has none (ownCard). They come in
        // from the right as the frame grows.
        Rectangle {
            id: card
            objectName: "settingsPages"
            property real slide: 0
            property real drop: 0
            readonly property color base: dialogRoot.themeData.background ?? Defaults.background

            x: Math.round(dialogRoot.area[0] + slide)
            y: Math.round(dialogRoot.area[1] + drop)
            width: dialogRoot.area[2]
            height: dialogRoot.area[3]
            radius: dialogRoot.ownCard ? (dialogRoot.themeData.container_radius ?? 16) : 0
            color: dialogRoot.ownCard ? Qt.rgba(base.r, base.g, base.b, Glass.opacity(dialogRoot.themeData.chassis_opacity ?? 0.92, base, false)) : "transparent"
            border.width: dialogRoot.ownCard ? 1 : 0
            border.color: dialogRoot.themeData.border ?? Defaults.border
            clip: true
            opacity: 0.0

            Behavior on color {
                ColorAnimation { duration: Motion.durFast }
            }
            Behavior on border.color {
                ColorAnimation { duration: Motion.durFast }
            }
            Behavior on radius {
                NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: (mouse) => { mouse.accepted = true; }
            }

            Row {
                anchors.fill: parent
                anchors.margins: 1

                // ---------------------------------------------------------
                // Left Pane: Navigation Sidebar (~180px)
                // ---------------------------------------------------------
                SettingsSidebar {
                    id: sidebarPane
                    z: 1            // a tab's name, on hover, shows over the page
                    page: dialogRoot // qmllint disable incompatible-type
                    cardRadius: card.radius
                    rail: dialogRoot.rail
                    width: rail ? 72 : 200
                    height: parent.height
                }

                // ---------------------------------------------------------
                // Center Divider (1px)
                // ---------------------------------------------------------
                Rectangle {
                    width: 1
                    height: parent.height
                    color: dialogRoot.themeData.border ?? Defaults.border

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
                        color: dialogRoot.themeData.border ?? Defaults.border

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
                        clip: true

                        // =========================================================
                        // Colors Page Wrapper
                        // =========================================================
                        Item {
                            id: colorsPageWrapper
                            anchors.fill: parent
                            readonly property bool isCurrent: dialogRoot.currentTab === "colors"
                            visible: opacity > 0.001
                            enabled: isCurrent
                            opacity: isCurrent ? 1.0 : 0.0

                            property real yShift: isCurrent ? 0 : 8
                            transform: Translate { y: colorsPageWrapper.yShift }

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: colorsPageWrapper.isCurrent ? Motion.durNormal : Motion.durFast
                                    easing.type: Motion.easeStandard
                                }
                            }
                            Behavior on yShift {
                                NumberAnimation {
                                    duration: Motion.durNormal
                                    easing.type: Motion.easeStandard
                                }
                            }

                            Loader {
                                id: colorsLoader
                                anchors.fill: parent
                                // Built when first shown, or in the background once the dialog is open.
                                property bool built: false
                                active: built || colorsPageWrapper.isCurrent || dialogRoot.warm
                                asynchronous: !colorsPageWrapper.isCurrent
                                onLoaded: {
                                    built = true;
                                    (item as ColorsPage).resetDraft();
                                }
                                sourceComponent: Component {
                                    ColorsPage {
                                        themeData: dialogRoot.themeData
                                        isApplying: applyProc.running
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
                            visible: opacity > 0.001
                            enabled: isCurrent
                            opacity: isCurrent ? 1.0 : 0.0

                            property real yShift: isCurrent ? 0 : 8
                            transform: Translate { y: appearancePageWrapper.yShift }

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: appearancePageWrapper.isCurrent ? Motion.durNormal : Motion.durFast
                                    easing.type: Motion.easeStandard
                                }
                            }
                            Behavior on yShift {
                                NumberAnimation {
                                    duration: Motion.durNormal
                                    easing.type: Motion.easeStandard
                                }
                            }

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
                                        isApplying: applyProc.running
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
                            visible: opacity > 0.001
                            enabled: isCurrent
                            opacity: isCurrent ? 1.0 : 0.0

                            property real yShift: isCurrent ? 0 : 8
                            transform: Translate { y: wallpaperPageWrapper.yShift }

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: wallpaperPageWrapper.isCurrent ? Motion.durNormal : Motion.durFast
                                    easing.type: Motion.easeStandard
                                }
                            }
                            Behavior on yShift {
                                NumberAnimation {
                                    duration: Motion.durNormal
                                    easing.type: Motion.easeStandard
                                }
                            }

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
                            visible: opacity > 0.001
                            enabled: isCurrent
                            opacity: isCurrent ? 1.0 : 0.0

                            property real yShift: isCurrent ? 0 : 8
                            transform: Translate { y: webappsPageWrapper.yShift }

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: webappsPageWrapper.isCurrent ? Motion.durNormal : Motion.durFast
                                    easing.type: Motion.easeStandard
                                }
                            }
                            Behavior on yShift {
                                NumberAnimation {
                                    duration: Motion.durNormal
                                    easing.type: Motion.easeStandard
                                }
                            }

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
                        // Tab 4: Default Apps Page Wrapper
                        // =========================================================
                        Item {
                            id: defaultAppsPageWrapper
                            anchors.fill: parent
                            readonly property bool isCurrent: dialogRoot.currentTab === "apps"
                            visible: opacity > 0.001
                            enabled: isCurrent
                            opacity: isCurrent ? 1.0 : 0.0

                            property real yShift: isCurrent ? 0 : 8
                            transform: Translate { y: defaultAppsPageWrapper.yShift }

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: defaultAppsPageWrapper.isCurrent ? Motion.durNormal : Motion.durFast
                                    easing.type: Motion.easeStandard
                                }
                            }
                            Behavior on yShift {
                                NumberAnimation {
                                    duration: Motion.durNormal
                                    easing.type: Motion.easeStandard
                                }
                            }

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
                            visible: opacity > 0.001
                            enabled: isCurrent
                            opacity: isCurrent ? 1.0 : 0.0

                            property real yShift: isCurrent ? 0 : 8
                            transform: Translate { y: displayPageWrapper.yShift }

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: displayPageWrapper.isCurrent ? Motion.durNormal : Motion.durFast
                                    easing.type: Motion.easeStandard
                                }
                            }
                            Behavior on yShift {
                                NumberAnimation {
                                    duration: Motion.durNormal
                                    easing.type: Motion.easeStandard
                                }
                            }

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
                            visible: opacity > 0.001
                            enabled: isCurrent
                            opacity: isCurrent ? 1.0 : 0.0

                            property real yShift: isCurrent ? 0 : 8
                            transform: Translate { y: inputPageWrapper.yShift }

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: inputPageWrapper.isCurrent ? Motion.durNormal : Motion.durFast
                                    easing.type: Motion.easeStandard
                                }
                            }
                            Behavior on yShift {
                                NumberAnimation {
                                    duration: Motion.durNormal
                                    easing.type: Motion.easeStandard
                                }
                            }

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
                            visible: opacity > 0.001
                            enabled: isCurrent
                            opacity: isCurrent ? 1.0 : 0.0

                            property real yShift: isCurrent ? 0 : 8
                            transform: Translate { y: windowsPageWrapper.yShift }

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: windowsPageWrapper.isCurrent ? Motion.durNormal : Motion.durFast
                                    easing.type: Motion.easeStandard
                                }
                            }
                            Behavior on yShift {
                                NumberAnimation {
                                    duration: Motion.durNormal
                                    easing.type: Motion.easeStandard
                                }
                            }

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
                        // Layout Page Wrapper
                        // =========================================================
                        Item {
                            id: layoutPageWrapper
                            anchors.fill: parent
                            readonly property bool isCurrent: dialogRoot.currentTab === "layout"
                            visible: opacity > 0.001
                            enabled: isCurrent
                            opacity: isCurrent ? 1.0 : 0.0

                            property real yShift: isCurrent ? 0 : 8
                            transform: Translate { y: layoutPageWrapper.yShift }

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: layoutPageWrapper.isCurrent ? Motion.durNormal : Motion.durFast
                                    easing.type: Motion.easeStandard
                                }
                            }
                            Behavior on yShift {
                                NumberAnimation {
                                    duration: Motion.durNormal
                                    easing.type: Motion.easeStandard
                                }
                            }

                            Loader {
                                id: layoutLoader
                                anchors.fill: parent
                                // Built when first shown, or in the background once the dialog is open.
                                property bool built: false
                                active: built || layoutPageWrapper.isCurrent || dialogRoot.warm
                                asynchronous: !layoutPageWrapper.isCurrent
                                onLoaded: {
                                    built = true;
                                    (item as LayoutPage).refresh();
                                }
                                sourceComponent: Component {
                                    LayoutPage {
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
                            visible: opacity > 0.001
                            enabled: isCurrent
                            opacity: isCurrent ? 1.0 : 0.0

                            property real yShift: isCurrent ? 0 : 8
                            transform: Translate { y: generalPageWrapper.yShift }

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: generalPageWrapper.isCurrent ? Motion.durNormal : Motion.durFast
                                    easing.type: Motion.easeStandard
                                }
                            }
                            Behavior on yShift {
                                NumberAnimation {
                                    duration: Motion.durNormal
                                    easing.type: Motion.easeStandard
                                }
                            }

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
