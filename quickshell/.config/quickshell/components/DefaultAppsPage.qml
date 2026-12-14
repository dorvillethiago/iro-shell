pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "."
import "defaultapps"
import "settings"

// Which app opens what. Every choice applies at once (scripts/default-apps.py).
Item {
    id: appsPage
    property var themeData: ({})
    property var kinds: []
    property string statusMessage: ""
    property string openKind: ""    // the row that is unfolded
    property bool listing: false    // Process.running turns true too late to tell
    property bool saving: false
    property int changes: 0         // a list asked for before a change is old news

    readonly property string script: Quickshell.env("HOME") + "/dotfiles/quickshell/.config/quickshell/scripts/default-apps.py"
    readonly property var shortcuts: ({ browser: "Super+B", files: "Super+E", terminal: "Super+Return" })
    // Without any app there is nothing to choose, unless a shortcut opens it.
    readonly property var shown: kinds.filter(k => k.apps.length > 0 || shortcuts[k.kind] !== undefined)
    readonly property alias flickable: flick

    function refresh(): void {
        openKind = "";
        statusMessage = "";
        if (listing || saving) return;
        listing = true;
        listProc.asked = changes;
        listProc.running = true;
    }

    function choose(kind: string, id: string): void {
        if (saving) return;
        openKind = "";
        if (kinds.find(k => k.kind === kind)?.current === id) return;
        saving = true;
        statusMessage = "";
        changes++;
        setProc.command = ["python3", script, "set", kind, id];
        setProc.running = true;
    }

    function show(text: string): void {
        try {
            kinds = JSON.parse(text);
        } catch (e) {
            statusMessage = "Error: couldn't read the default apps";
        }
    }
    function fail(text: string): void {
        statusMessage = text.trim().split("\n").pop() || "Error: the default apps script failed";
    }

    Component.onCompleted: if (visible) refresh()
    onVisibleChanged: if (visible) refresh()

    Process {
        id: listProc
        property int asked: 0
        command: ["python3", appsPage.script, "list"]
        stdout: StdioCollector { id: listOut }
        stderr: StdioCollector { id: listErr }
        onExited: code => {
            appsPage.listing = false;
            if (asked !== appsPage.changes) return;
            if (code === 0) appsPage.show(listOut.text);
            else appsPage.fail(listErr.text);
        }
    }
    Process {
        id: setProc
        stdout: StdioCollector { id: setOut }
        stderr: StdioCollector { id: setErr }
        onExited: code => {
            appsPage.saving = false;
            if (code === 0) appsPage.show(setOut.text);
            else appsPage.fail(setErr.text);
        }
    }

    Flickable {
        id: flick
        layer.enabled: visibleArea.heightRatio < 1.0
        layer.effect: ScrollFade { view: flick }
        anchors.fill: parent
        contentWidth: width
        contentHeight: rows.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Column {
            id: rows
            width: parent.width - 12

            Repeater {
                model: appsPage.shown
                KindRow {
                    page: appsPage // qmllint disable incompatible-type
                }
            }
        }
    }

    ScrollPill {
        anchors.right: parent.right
        view: flick
        theme: appsPage.themeData
    }
}
