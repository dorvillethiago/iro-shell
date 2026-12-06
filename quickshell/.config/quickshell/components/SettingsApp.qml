import QtQuick
import Quickshell
import Quickshell.Io

// Settings runs as its own process (settings.qml), so the shell keeps none of its memory
// while it's closed. This starts it with the screen and page to show, or, while it runs,
// passes the request on. It has what shell.qml used of the dialog that lived here before.
Scope {
    id: app

    readonly property var tabs: SettingsTabs.list
    readonly property string entry: Quickshell.shellDir + "/settings.qml"
    // Our own flag: Process.running turns true late.
    property bool running: false
    readonly property bool visible: running
    property var screen: null

    function open(scr, tab): void {
        [scr, tab] = args(scr, tab);
        running ? send("open", tab, scr) : start(scr, tab, false);
    }

    function toggle(scr, tab): void {
        [scr, tab] = args(scr, tab);
        running ? send("toggle", tab, scr) : start(scr, tab, false);
    }

    function openCreateWebApp(scr): void {
        running ? send("createWebApp", scr?.name ?? "") : start(scr ?? null, "webapps", true);
    }

    function close(): void {
        if (running)
            send("close");
    }

    // (screen, tab), (tab) or (): the dialog's own calls took all three.
    function args(scr, tab): var {
        if (typeof scr === "string")
            return [null, scr];
        return [scr ?? null, tab ?? ""];
    }

    function start(scr, tab, webApp): void {
        screen = scr;
        proc.environment = {
            "IRO_SETTINGS_SCREEN": scr?.name ?? "",
            "IRO_SETTINGS_TAB": tab ?? "",
            "IRO_SETTINGS_WEBAPP": webApp ? "1" : ""
        };
        running = true;
        proc.running = true;
    }

    function send(fn, ...rest): void {
        const values = rest.map(v => typeof v === "object" ? (v?.name ?? "") : String(v ?? ""));
        if (fn === "open" || fn === "toggle")
            values.length = 2;
        queue = queue.concat([[fn, ...values.map(v => v ?? "")]]);
        sendNext();
    }

    // One at a time, in the order asked: a toggle must not overtake the open before it.
    property var queue: []
    property bool sending: false   // our own flag: Process.running turns true late

    function sendNext(): void {
        if (sending || queue.length === 0)
            return;
        sending = true;
        sender.command = ["sh", "-c", retry, entry, ...queue[0]];
        queue = queue.slice(1);
        sender.running = true;
    }

    // Asked in its first moments, it may not answer yet: ask again until it does.
    readonly property string retry: 'i=0; until qs ipc -p "$0" call settings "$@" >/dev/null 2>&1; do i=$((i+1)); [ $i -ge 40 ] && exit 1; sleep 0.05; done'

    Process {
        id: sender
        onExited: {
            app.sending = false;
            app.sendNext();
        }
    }

    Process {
        id: proc
        command: ["qs", "-p", app.entry]
        onExited: {
            app.running = false;
            app.screen = null;
            app.queue = [];   // for an app that has gone
            UserSettings.load();   // also a settings.json made just now, which wasn't watched yet
        }
    }
}
