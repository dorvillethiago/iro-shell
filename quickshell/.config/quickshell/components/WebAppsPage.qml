pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "."
import "settings"
import "webapps"

// Web Apps Management Page for Settings Dialog
// Integrates with the webapp command (~/.local/bin/webapp)
Item {
    id: webappsRoot

    property var themeData: ({})
    // A sync, icon or removal is still running: Settings waits for it before it exits.
    readonly property bool busy: actionProc.running

    readonly property color surfaceColor: themeData.surface_variant ?? Defaults.surfaceVariant
    readonly property color borderColor: themeData.border ?? Defaults.border
    readonly property color urgentColor: themeData.urgent ?? Defaults.urgent

    // -------------------------------------------------------------
    // Dynamic Theme Geometry & Radius Tokens
    // -------------------------------------------------------------
    readonly property int themeRadius: webappsRoot.themeData.border_radius ?? 16
    readonly property int cardRadius: themeRadius === 0 ? 0 : Math.max(4, Math.round(themeRadius * 0.70))
    readonly property int iconRadius: themeRadius === 0 ? 0 : Math.max(3, Math.round(themeRadius * 0.45))

    property var webappsList: []
    property bool isRefreshing: false
    property bool isExecuting: false
    property string statusMessage: ""

    signal requestCreate()

    // -------------------------------------------------------------
    // CLI Integration: list, open, add, remove, icon, sync
    // -------------------------------------------------------------
    readonly property string webappBin: Quickshell.env("HOME") + "/.local/bin/webapp"

    Process {
        id: listProc
        command: [webappsRoot.webappBin, "list", "--json"]
        stdout: StdioCollector {
            id: listOut
        }
        onExited: (code) => {
            webappsRoot.isRefreshing = false;
            if (code === 0 && listOut.text.trim().length > 0) {
                try {
                    let parsed = JSON.parse(listOut.text.trim());
                    webappsRoot.webappsList = parsed || [];
                    webappsRoot.leaving = "";
                } catch (e) {
                    console.warn("[WebAppsPage] Failed to parse webapp list:", e);
                }
            }
        }
    }

    Process {
        id: actionProc
        stderr: StdioCollector {
            id: actionErr
        }
        onExited: (code) => {
            webappsRoot.isExecuting = false;
            if (code === 0 && actionProc.command[1] === "remove") {
                webappsRoot.leaving = actionProc.command[2];
                fadeFirst.restart();
            } else {
                webappsRoot.refresh();
            }
            if (code === 0) {
                webappsRoot.statusMessage = "Operation completed successfully";
            } else {
                webappsRoot.statusMessage = "Error: " + (actionErr.text.trim().split("\n").pop() || "operation finished with code " + code);
            }
            statusClearTimer.restart();
        }
    }

    Timer { id: fadeFirst; interval: Motion.durFast; onTriggered: webappsRoot.refresh() }

    // Separate from actionProc, so opening an app can't kill a running sync or removal.
    Process {
        id: openProc
        stderr: StdioCollector {
            id: openErr
        }
        onExited: (code) => {
            if (code !== 0) {
                webappsRoot.statusMessage = "Error: " + (openErr.text.trim().split("\n").pop() || "couldn't open the app (exit " + code + ")");
                statusClearTimer.restart();
            }
            webappsRoot.refresh();
        }
    }

    Timer {
        id: statusClearTimer
        interval: 3500
        onTriggered: webappsRoot.statusMessage = ""
    }

    function refresh(): void {
        if (isRefreshing) return;
        isRefreshing = true;
        listProc.running = false;
        listProc.running = true;
    }

    function openApp(name): void {
        openProc.command = [webappBin, "open", name];
        openProc.running = true;
    }

    function syncAll(): void {
        if (isExecuting) return;
        isExecuting = true;
        statusMessage = "Syncing web applications...";
        actionProc.command = [webappBin, "sync"];
        actionProc.running = false;
        actionProc.running = true;
    }

    function refreshIcon(name): void {
        if (isExecuting) return;
        isExecuting = true;
        statusMessage = "Re-fetching icon for " + name + "...";
        actionProc.command = [webappBin, "icon", name];
        actionProc.running = false;
        actionProc.running = true;
    }

    function removeApp(name): void {
        confirming = "";
        if (isExecuting) return;
        isExecuting = true;
        statusMessage = "Removing " + name + "...";
        actionProc.command = [webappBin, "remove", name];
        actionProc.running = false;
        actionProc.running = true;
    }

    Component.onCompleted: refresh()

    onVisibleChanged: {
        confirming = "";
        if (visible) refresh();
    }

    // -------------------------------------------------------------
    // Page Content Layout
    // -------------------------------------------------------------

    // Name of the app whose removal is waiting for a yes, or "".
    property string confirming: ""
    property string leaving: ""     // and of one removed, whose card fades before the list without it comes

    SettingsSection {
        id: pageHeader
        theme: webappsRoot.themeData
        title: "Installed"
        action: Row {
            spacing: 8
            SettingsButton { theme: webappsRoot.themeData; icon: "󰑐"; text: "Sync"; onClicked: webappsRoot.syncAll() }
            SettingsButton { theme: webappsRoot.themeData; kind: "primary"; icon: "󰐕"; text: "Add app"; onClicked: webappsRoot.requestCreate() }
        }
    }

    ListView {
        id: appsListView
        layer.enabled: visibleArea.heightRatio < 1.0
        layer.effect: ScrollFade { view: appsListView }
        anchors.top: pageHeader.bottom
        anchors.topMargin: 10
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 8
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        // By name: a card that stays is the same one, so only what changed moves
        model: ScriptModel { values: webappsRoot.webappsList; objectProp: "name" }
        displaced: Transition { NumberAnimation { property: "y"; duration: Motion.durNormal; easing.type: Motion.easeStandard } }

        delegate: WebAppCard {
            width: appsListView.width
            page: webappsRoot // qmllint disable incompatible-type
        }
    }

    ScrollPill {
        anchors.right: parent.right
        anchors.rightMargin: -12   // in the dialog's gutter
        view: appsListView
        theme: webappsRoot.themeData
    }

    Column {
        anchors.centerIn: parent
        spacing: 6
        visible: webappsRoot.webappsList.length === 0 && !webappsRoot.isRefreshing

        Label { theme: webappsRoot.themeData; role: "heading"; text: "No web apps yet"; anchors.horizontalCenter: parent.horizontalCenter }
        Label { theme: webappsRoot.themeData; role: "caption"; text: "Add a website and it opens in its own window"; anchors.horizontalCenter: parent.horizontalCenter }
    }
}
