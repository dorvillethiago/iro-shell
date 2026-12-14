import QtQuick
import Quickshell
import Quickshell.Io

// Settings runs as its own process (settings.qml), so what it builds goes when it exits. One
// waits hidden (standby), its window built and no page, so it shows at once when asked; once
// shown and closed it exits, and a new one is started to wait. Asked while none waits, this
// starts one with the screen and page to show. It has what shell.qml used of the dialog.
Scope {
    id: app

    readonly property var tabs: SettingsTabs.list
    readonly property string entry: Quickshell.shellDir + "/settings.qml"
    // Where Settings listens for what the shell passes on (settings.qml).
    readonly property string socketPath: Quickshell.env("XDG_RUNTIME_DIR") + "/iro-settings.sock"
    // Our own flags: Process.running turns true late.
    property bool running: false   // a Settings process is there, shown or waiting
    property bool shown: false     // asked to show, and not gone since
    readonly property bool visible: shown
    property var screen: null
    // How long after the shell starts, or Settings exits, the next one is started to wait.
    property int standbyDelay: 2000
    property int standbyFails: 0   // hidden ones that ended before being shown, in a row

    function open(scr, tab): void {
        [scr, tab] = args(scr, tab);
        running ? show("open", scr, tab, scr) : start(scr, tab, false, false);
    }

    function toggle(scr, tab): void {
        [scr, tab] = args(scr, tab);
        running ? show("toggle", scr, tab, scr) : start(scr, tab, false, false);
    }

    function openCreateWebApp(scr): void {
        running ? show("createWebApp", scr ?? null, scr?.name ?? "") : start(scr ?? null, "webapps", true, false);
    }

    function close(): void {
        if (running && shown)
            send("close");
    }

    function show(fn, scr, ...rest): void {
        if (!shown) {
            shown = true;
            screen = scr;
        }
        send(fn, ...rest);
    }

    // (screen, tab), (tab) or (): the dialog's own calls took all three.
    function args(scr, tab): var {
        if (typeof scr === "string")
            return [null, scr];
        return [scr ?? null, tab ?? ""];
    }

    function start(scr, tab, webApp, standby): void {
        standbyLater.stop();
        shown = !standby;
        screen = standby ? null : scr;
        proc.environment = {
            "IRO_SETTINGS_SCREEN": scr?.name ?? "",
            "IRO_SETTINGS_TAB": tab ?? "",
            "IRO_SETTINGS_WEBAPP": webApp ? "1" : "",
            "IRO_SETTINGS_STANDBY": standby ? "1" : "",
            "IRO_SETTINGS_SOCKET": socketPath
        };
        running = true;
        proc.running = true;
    }

    Timer {
        id: standbyLater
        running: true   // the first, a moment after the shell has started
        interval: app.standbyDelay
        onTriggered: if (!app.running) app.start(null, "", false, true)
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
    property bool socketTried: false   // since the last answer by `qs ipc`

    // Through the socket when Settings listens, which takes no new process; until it does (in
    // its first moments), through `qs ipc`, asked again until it answers.
    function sendNext(): void {
        if (sending || queue.length === 0)
            return;
        if (socket.connected) {
            for (const m of queue)
                socket.write(JSON.stringify(m) + "\n");
            socket.flush();
            queue = [];
            return;
        }
        sending = true;
        if (!socketTried) {
            socketTried = true;
            socket.connected = true;   // answered by connectionStateChanged or error
            return;
        }
        sender.command = ["sh", "-c", retry, entry, ...queue[0]];
        queue = queue.slice(1);
        sender.running = true;
    }

    // Asked in its first moments, it may not answer yet: ask again until it does.
    readonly property string retry: 'i=0; until qs ipc -p "$0" call settings "$@" >/dev/null 2>&1; do i=$((i+1)); [ $i -ge 40 ] && exit 1; sleep 0.05; done'

    Socket {
        id: socket
        path: app.socketPath
        onConnectionStateChanged: if (connected && app.sending) {
            app.sending = false;
            app.sendNext();
        }
        onError: if (!connected && app.sending && !sender.running) {
            app.sending = false;   // not listening yet: socketTried, so `qs ipc` next
            app.sendNext();
        }
    }

    Process {
        id: sender
        onExited: {
            app.socketTried = false;
            app.sending = false;
            app.sendNext();
        }
    }

    Process {
        id: proc
        // setpriv ends it with the shell, even after a crash: one waiting would stay otherwise.
        command: ["setpriv", "--pdeathsig", "TERM", "qs", "-p", app.entry]
        onExited: {
            // One that ends without being shown has failed; after three, none is started again.
            app.standbyFails = app.shown ? 0 : app.standbyFails + 1;
            app.running = false;
            app.shown = false;
            app.screen = null;
            app.queue = [];   // for an app that has gone
            socket.connected = false;
            app.socketTried = false;
            UserSettings.load();   // also a settings.json made just now, which wasn't watched yet
            if (app.standbyFails < 3)
                standbyLater.restart();
        }
    }
}
