pragma ComponentBehavior: Bound

import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import "."
import "settings"
import "appimages"

// AppImages, through the appimage command (~/.local/bin/appimage): those installed, and above
// them those waiting in Downloads. One from elsewhere is chosen in the desktop's file picker,
// for which Settings steps aside: it would open behind it.
Item {
    id: appImages

    property var themeData: ({})
    // Settings waits for this before it exits: a file may be half moved.
    property bool busy: false            // our own flag: Process.running turns true late
    property string working: ""          // the file being added
    property string leaving: ""          // the file whose card fades before the list without it comes
    property string confirming: ""       // the file whose removal waits for a yes
    property string statusMessage: ""
    property bool picking: false         // the file picker is open, and Settings isn't
    signal stepAside()
    signal comeBack()
    readonly property alias flickable: flick

    readonly property color surfaceColor: themeData.surface_variant ?? Defaults.surfaceVariant
    readonly property color borderColor: themeData.border ?? Defaults.border
    readonly property color urgentColor: themeData.urgent ?? Defaults.urgent
    readonly property int themeRadius: themeData.border_radius ?? 16
    readonly property int cardRadius: themeRadius === 0 ? 0 : Math.max(4, Math.round(themeRadius * 0.70))
    readonly property int iconRadius: themeRadius === 0 ? 0 : Math.max(3, Math.round(themeRadius * 0.45))

    property var installed: []
    property var downloads: []
    property string folder: ""
    property bool read: false            // the first list has come
    readonly property string tool: Quickshell.env("HOME") + "/.local/bin/appimage"

    function sizeText(bytes: real): string {
        return bytes >= 1e9 ? (bytes / 1e9).toFixed(1) + " GB" : Math.max(1, Math.round(bytes / 1e6)) + " MB";
    }

    property bool listing: false
    property bool again: false
    function refresh(): void {
        if (listing) {
            again = true;
            return;
        }
        listing = true;
        listProc.running = true;
    }
    Process {
        id: listProc
        command: [appImages.tool, "list", "--json"]
        stdout: StdioCollector { id: listOut }
        stderr: StdioCollector { id: listErr }
        onExited: code => {
            appImages.listing = false;
            try {
                if (code !== 0) throw new Error(listErr.text.trim().split("\n").pop());
                const found = JSON.parse(listOut.text);
                appImages.installed = found.installed;
                appImages.downloads = found.downloads;
                appImages.folder = found.folder;
                appImages.read = true;
                appImages.leaving = "";
            } catch (e) {
                appImages.say("Error: couldn't list the AppImages" + (e.message ? ": " + e.message.replace(/^appimage: /, "") : ""));
            }
            if (appImages.again) {
                appImages.again = false;
                Qt.callLater(appImages.refresh);
            }
        }
    }

    // A download that arrives, or finishes, while the page shows
    FolderListModel {
        folder: appImages.visible && appImages.folder !== "" ? "file://" + appImages.folder.split("/").map(encodeURIComponent).join("/") : ""
        nameFilters: ["*.appimage", "*.part"]
        showDirs: false
        onStatusChanged: if (status === FolderListModel.Ready && appImages.visible && appImages.folder !== "") appImages.refresh()
    }

    function run(args): void {
        confirming = "";
        busy = true;
        actionProc.command = [tool].concat(args);
        actionProc.running = true;
    }
    function addApp(path: string): void {
        if (busy) return;
        working = path;
        run(["install", path]);
    }
    function pickFile(): void {
        if (busy || picking) return;
        picking = true;
        pickProc.command = ["python3", Quickshell.env("HOME") + "/dotfiles/quickshell/.config/quickshell/scripts/pick-file.py",
            "Choose an AppImage", "Add", folder, "AppImages", "*.AppImage", "*.appimage", "*.Appimage"];
        pickProc.running = true;
        stepAside();
    }
    function addPicked(path: string): void {
        const have = installed.find(a => a.path === path);
        if (have?.launcher) say(have.title + " is already installed");
        else if (!/\.appimage$/i.test(path)) say("Error: that file isn't an AppImage");
        else addApp(path);
    }
    Process {
        id: pickProc
        stdout: StdioCollector { id: pickOut }
        stderr: StdioCollector { id: pickErr }
        onExited: code => {
            appImages.comeBack();        // first: with nothing left to wait for, a closed Settings exits
            appImages.picking = false;
            const path = pickOut.text.replace(/\n$/, "");
            if (code !== 0) appImages.fail(pickErr.text, code);
            else if (path !== "") appImages.addPicked(path);
        }
    }
    function removeApp(path: string): void {
        if (!busy) run(["remove", path, "--yes"]);
    }
    Process {
        id: actionProc
        stderr: StdioCollector { id: actionErr }
        onExited: code => {
            appImages.busy = false;
            appImages.working = "";
            if (code !== 0) {
                appImages.fail(actionErr.text, code);
                appImages.refresh();
                return;
            }
            // An app that only came into the launcher keeps its card
            const [what, path] = actionProc.command.slice(1);
            if (what === "remove" || appImages.downloads.some(a => a.path === path)) appImages.leaving = path;
            fadeFirst.restart();
        }
    }
    Timer { id: fadeFirst; interval: Motion.durFast; onTriggered: appImages.refresh() }

    function openApp(path: string): void {
        openProc.command = [tool, "open", path];
        openProc.running = true;
    }
    Process {
        id: openProc
        stderr: StdioCollector { id: openErr }
        onExited: code => { if (code !== 0) appImages.fail(openErr.text, code); }
    }

    function fail(text: string, code: int): void {
        say("Error: " + (text.trim().split("\n").pop().replace(/^appimage: /, "") || "it ended with code " + code));
    }
    function say(text: string): void {
        statusMessage = text;
        forget.restart();
    }
    Timer { id: forget; interval: 6000; onTriggered: appImages.statusMessage = "" }

    Component.onCompleted: refresh()
    onVisibleChanged: {
        confirming = "";
        if (visible) refresh();
    }

    component Cards: Column {
        id: cards
        property var apps: []
        property bool installed: true
        width: parent?.width ?? 0
        spacing: 8
        move: Transition { NumberAnimation { properties: "y"; duration: Motion.durNormal; easing.type: Motion.easeStandard } }
        add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Motion.durNormal; easing.type: Motion.easeStandard } }
        Repeater {
            // By path: a card that stays is the same one, so only what changed moves
            model: ScriptModel { values: cards.apps; objectProp: "path" }
            AppImageCard {
                width: cards.width
                page: appImages // qmllint disable incompatible-type
                installed: cards.installed
            }
        }
    }

    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: sections.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        layer.enabled: visibleArea.heightRatio < 1.0
        layer.effect: ScrollFade { view: flick }

        Column {
            id: sections
            width: parent.width

            Unfold {
                open: appImages.downloads.length > 0
                gap: 0
                Column {
                    width: parent?.width ?? 0
                    spacing: 10
                    bottomPadding: 24
                    SettingsSection {
                        theme: appImages.themeData
                        title: "In Downloads"
                        description: "Adding one moves it to Applications and puts it in the launcher"
                    }
                    Cards { apps: appImages.downloads; installed: false }
                }
            }
            Column {
                width: parent.width
                spacing: 10
                SettingsSection {
                    theme: appImages.themeData
                    title: "Installed"
                    action: SettingsButton {
                        theme: appImages.themeData
                        icon: "󰝰"
                        // One from Downloads says so on its own card
                        text: appImages.working !== "" && ![...appImages.downloads, ...appImages.installed].some(a => a.path === appImages.working) ? "Adding…" : "Choose file"
                        enabled: !appImages.busy && !appImages.picking
                        onClicked: appImages.pickFile()
                    }
                }
                Cards { apps: appImages.installed }
            }
        }
    }

    ScrollPill {
        anchors.right: parent.right
        anchors.rightMargin: -12   // in the dialog's gutter
        view: flick
        theme: appImages.themeData
    }

    Column {
        anchors.centerIn: parent
        spacing: 6
        visible: appImages.read && appImages.installed.length === 0 && appImages.downloads.length === 0

        Label { theme: appImages.themeData; role: "heading"; text: "No AppImages yet"; anchors.horizontalCenter: parent.horizontalCenter }
        Label { theme: appImages.themeData; role: "caption"; text: "Download one and it shows here, or choose a file"; anchors.horizontalCenter: parent.horizontalCenter }
    }
}
