    // For case_shell and case_island: run.py inserts this and then the suite into a copy of
    // shell.qml, so both see the real shell's ids.
    Harness { id: t; parent: islandWindows[0].contentItem; cases: root.testCases }
    function setTheme(json: string): void {
        t.run("sh", "-c", "printf %s '" + json + "' > $HOME/.cache/theme/t && mv $HOME/.cache/theme/t $HOME/.cache/theme/theme.json");
    }
    // Settings runs as its own process; tests/qml/run.py's `qs` stands in for it and logs this.
    function settingsStarts(): var { return t.calls("settings-app"); }
    // What the shell told Settings, through its socket or `qs ipc`, in order.
    function settingsCalls(): var {
        return t.calls("").filter(c => c.startsWith("settings-socket ") || (c.startsWith("qs ipc") && c.includes(" call settings ")))
            .map(c => c.startsWith("settings-socket ") ? c.slice("settings-socket ".length) : c.split(" call settings ")[1]);
    }
    function ipcSettingsCalls(): int { return t.calls("qs ipc").filter(c => c.includes(" call settings ")).length; }
    function socketReady(): int { return t.calls("settings-socket-ready").length; }
    function spectrumCalls(): var { return t.calls("python3").filter(c => c.includes("audio-spectrum")); }
    // The island for one case, optionally with temporary island settings, and a restore callback
    function islandTest(extra): var {
        const win = islandWindows[0], island = win.islandState;
        const saved = Object.assign({}, UserSettings.values);
        if (extra) {
            UserSettings.values = Object.assign({}, UserSettings.values, extra);
        }
        return { win: win, island: island, restore: () => {
            island.close();
            if (extra) UserSettings.values = saved;
        } };
    }
    // The names of Iro's sounds played so far
    function sounds(): var { return t.calls("pw-play").map(c => c.replace(/.*\/sounds\/(.*)\.flac$/, "$1")); }
    // Every item, shown or not (t.find walks only what is visible)
    function everything(item, out): var {
        out = out ?? [];
        out.push(item);
        for (const c of item.children) everything(c, out);
        return out;
    }
    // Stands in for askpass.py, as case_polkit's: listens, writes the line it gets to a file
    readonly property string askpassListener: "import os,socket,sys\n"
        + "p,ready,out=sys.argv[1:4]\n"
        + "os.makedirs(os.path.dirname(p),exist_ok=True)\n"
        + "s=socket.socket(socket.AF_UNIX); s.bind(p); s.listen(1)\n"
        + "open(ready,'w').write('ready')\n"
        + "c,_=s.accept()\n"
        + "d=b''\n"
        + "while b'\\n' not in d:\n"
        + "    x=c.recv(99)\n"
        + "    if not x: break\n"
        + "    d+=x\n"
        + "open(out,'w').write(d.decode())\n"
    readonly property string askpassDir: "/tmp/iro-shell-test-" + Date.now() + "/iro-askpass/"
    property int askpassCount: 0
    function askSudo(): string {
        askpassCount++;
        const sock = askpassDir + (2000 + askpassCount) + ".sock";
        t.run("/usr/bin/python3", "-c", askpassListener, sock, t.home + "/askready" + askpassCount, t.home + "/askanswer" + askpassCount);
        t.wait(() => t.read("askready" + askpassCount) === "ready");
        Passwords.ask(sock, "dnf upgrade", false);
        return "askanswer" + askpassCount;
    }
