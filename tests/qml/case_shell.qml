    // Inserted into a copy of shell.qml, so it sees the real shell's ids.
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

    property var testCases: ({
        "theme.json is applied on start": function () {
            t.wait(() => root.themeData.accent === "#000001");
        },
        "the settings are read when the shell starts": function () {
            t.wait(() => UserSettings.ready);
            t.eq([UserSettings.values.lock_minutes, UserSettings.values.night_mode], [5, "off"]);
            t.eq(t.calls("setpriv").filter(c => !c.includes(" qs -p ") && !c.includes(" swayidle -w timeout 300 ") && !c.includes(" wl-paste --watch ")), [], "by default only the idle lock and the clipboard's history run, and Settings waiting");
        },
        "every theme change reaches the shell, including the last; a speed in it changes nothing": function () {
            const pace = Motion.speedFactor;
            for (const accent of ["#000002", "#000003", "#000004"]) {
                root.setTheme('{"accent":"' + accent + '","anim_speed":1.4}');
                t.wait(() => root.themeData.accent === accent);
                t.eq(Motion.speedFactor, pace, "the shell's pace isn't a theme's");
            }
        },
        "a damaged theme file keeps the current theme": function () {
            root.setTheme('{"accent":');
            t.wait(400);
            t.eq(root.themeData.accent, "#000004");
        },
        "niri state is mirrored": function () {
            t.wait(() => Object.keys(Niri.workspaces).length === 2);
            t.eq(Object.values(Niri.workspaces).map(w => w.idx), [1, 2]);
        },
        "urgent workspaces are tracked": function () {
            t.wait(() => Niri.workspaces[2]?.is_urgent === true);
        },
        "the shell reconnects when niri's event stream ends": function () {
            t.run("sh", "-c", "touch $HOME/stop-niri");
            t.wait(() => Object.keys(Niri.workspaces).length === 3);
            t.eq(t.calls("niri msg --json event-stream").length, 2, "one stream per shell, restarted once");
        },
        "the audio analyzer is restarted when it dies": function () {
            t.eq(root.spectrumCalls().length, 0, "nothing plays, so nothing listens");
            AudioSpectrum.playing = true;
            t.wait(() => root.spectrumCalls().length >= 2);
            AudioSpectrum.playing = false;
        },
        "notification markup keeps only the safe tags": function () {
            t.eq(Notifications.safeMarkup("<b>a</b> <i>b</i><br>c\nd"), "<b>a</b> <i>b</i><br>c<br>d");
            t.eq(Notifications.safeMarkup("1 < 2 & 3 &amp; 4"), "1 &lt; 2 &amp; 3 &amp; 4");
            for (const bad of ["<img src=x>", "<IMG SRC=x>", "<img\nsrc=x>", "<<img>img src=x>", "<a href=x>t</a>", "<table><img/src=x>"])
                t.ok(!/<(?!\/?[biu]>|br>)/i.test(Notifications.safeMarkup(bad)), bad + " -> " + Notifications.safeMarkup(bad));
        },
        "notification icons are never web addresses": function () {
            t.eq(["http://x/i.png", "HTTPS://x", "/p/i.png"].map(p => Notifications.resolveIcon("", p)), ["", "", "file:///p/i.png"]);
        },
        "brightness has a slider for each screen, and says which ones dim the picture": function () {
            const { win, island, restore } = root.islandTest();
            BrightnessState.outputs = [{ name: "HDMI-A-1", model: "Wide <b>One</b>" }, { name: "eDP-1", model: "Panel" }, { name: "DP-2", model: "TV" }];
            t.wait(() => BrightnessState.looked && !BrightnessState.looking);
            island.open("panel", "brightness");
            t.wait(100);
            t.wait(() => !BrightnessState.looking);
            t.eq(BrightnessState.screens.map(s => [s.value, s.dims]), [[40, false], [80, false], [100, true]]);
            t.textItem(win.contentItem, "Wide <b>One</b>");
            t.eq(t.find(win.contentItem, i => i.text === "Dims the picture").length, 1);
            restore();
        },
        "dragging sends the first and the last value, to the hardware only": function () {
            const sent = () => t.calls("python3").filter(c => c.includes("brightness.py set")).map(c => c.split(" set ")[1]);
            for (const v of [50, 55, 60, 0]) BrightnessState.set("HDMI-A-1", v);
            t.eq(BrightnessState.pending, { "ddc:4:100": 5 }, "held back while the first is sent");
            BrightnessState.set("DP-2", 0);
            t.eq([BrightnessState.dimOf("DP-2"), BrightnessState.dimOf("HDMI-A-1")], [0.8, 0]);
            t.wait(() => !BrightnessState.saving);
            t.eq(sent(), ["ddc:4:100 50", "ddc:4:100 5"]);
            t.eq(BrightnessState.error, "");
        },
        "a refused change is shown, and the real value comes back": function () {
            const { win, island, restore } = root.islandTest();
            island.open("panel", "brightness");
            t.wait(() => !BrightnessState.looking);
            t.run("touch", t.home + "/brightness.fail");
            t.wait(100);
            BrightnessState.set("eDP-1", 20);
            t.wait(() => BrightnessState.error !== "" && !BrightnessState.looking && BrightnessState.screens[1].value === 80);
            t.textItem(win.contentItem, "Error: DDC failed");
            t.run("rm", "-f", t.home + "/brightness.fail");
            restore();
        },
        "the launcher finds Settings and its pages, only by searching": function () {
            const { win, island, restore } = root.islandTest();
            launcherIpc.open();
            t.eq(island.opened, "launcher");
            const view = t.find(win.contentItem, i => t.isType(i, "LauncherView"))[0];
            t.wait(() => view.results.length === 3);
            view.query = "settings";
            t.eq([view.results[0].name, view.results.length], ["Settings", 1 + settingsDialog.tabs.length]);
            view.query = "trackpad";
            t.eq(view.results.map(a => a.name), ["Input"]);
            const beforeStarts = root.settingsStarts().length, beforeCalls = root.settingsCalls().length;
            view.launch(view.results[0]);
            t.wait(() => settingsDialog.visible && island.opened === "");
            t.wait(() => root.settingsStarts().length > beforeStarts || root.settingsCalls().length > beforeCalls);
            if (root.settingsStarts().length > beforeStarts)
                t.eq(root.settingsStarts()[beforeStarts].split(" ")[1], "tab=input");
            else
                t.ok(root.settingsCalls()[beforeCalls].startsWith("open input "), root.settingsCalls()[beforeCalls]);
            t.wait(() => root.socketReady() === root.settingsStarts().length);
            settingsDialog.close();
            t.wait(() => !settingsDialog.visible && !settingsDialog.running);
            restore();
        },
        "the audio analyzer listens only while sound plays": function () {
            t.wait(1200);   // a restart left from the case above would land here
            const n = root.spectrumCalls().length;
            t.run("sh", "-c", "touch $HOME/spectrum.live");
            t.wait(1200);
            t.eq(root.spectrumCalls().length, n, "not started while quiet");
            AudioSpectrum.playing = true;
            t.wait(() => AudioSpectrum.running && AudioSpectrum.bass > 0);
            t.eq(root.spectrumCalls().length, n + 1, "started once");
            AudioSpectrum.playing = false;
            t.wait(() => !AudioSpectrum.running);
            t.eq([AudioSpectrum.bass, AudioSpectrum.mids, AudioSpectrum.snare], [0, 0, 0]);
            t.wait(1200);
            t.eq(root.spectrumCalls().length, n + 1, "and not started again");
        },
        "Settings waits hidden in a process of its own, shows when asked, and a new one waits once it has closed": function () {
            const screen = Quickshell.screens[0];
            t.wait(() => settingsDialog.running && !settingsDialog.visible);   // started a moment after the shell
            t.wait(() => root.socketReady() === root.settingsStarts().length);   // and listening
            const starts = root.settingsStarts().length, calls = root.settingsCalls().length, ipc = root.ipcSettingsCalls();
            t.eq(root.settingsStarts()[starts - 1], "settings-app tab= screen= webapp= standby=1");
            settingsDialog.open(screen, "display");
            t.eq(settingsDialog.visible, true, "counts as open at once, for the dimming");
            t.eq(settingsDialog.screen, screen);
            settingsDialog.open(screen, "input");
            settingsDialog.toggle("general");
            settingsDialog.openCreateWebApp(screen);
            t.wait(() => root.settingsCalls().length === calls + 4);
            t.eq(root.settingsCalls().slice(calls), ["open display " + screen.name, "open input " + screen.name, "toggle general ", "createWebApp " + screen.name]);
            t.eq(root.settingsStarts().length, starts, "the one waiting, not another");
            t.eq(root.ipcSettingsCalls(), ipc, "told through its socket, not qs ipc");
            settingsDialog.standbyDelay = 600000;   // none waits for what follows
            settingsDialog.close();
            t.wait(() => !settingsDialog.visible && !settingsDialog.running);
            t.eq(root.settingsCalls().slice(-1), ["close"]);
            settingsDialog.close();
            t.wait(200);
            t.eq(root.settingsCalls().length, calls + 5, "nothing to tell once it has gone");
            // Asked while none waits: started with the screen and page, as it shows.
            settingsDialog.toggle(screen, "windows");
            t.eq(settingsDialog.visible, true);
            t.wait(() => root.settingsStarts().length === starts + 1);
            t.eq(root.settingsStarts()[starts], "settings-app tab=windows screen=" + screen.name + " webapp= standby=");
            settingsDialog.close();
            t.wait(() => !settingsDialog.running);
            settingsDialog.openCreateWebApp(null);
            t.wait(() => root.settingsStarts().length === starts + 2);
            t.eq(root.settingsStarts()[starts + 1], "settings-app tab=webapps screen= webapp=1 standby=");
            settingsDialog.close();
            t.wait(() => !settingsDialog.running);
            // A new one waits again, hidden.
            settingsDialog.standbyDelay = 50;
            t.wait(() => root.settingsStarts().length === starts + 3);
            t.eq(root.settingsStarts()[starts + 2], "settings-app tab= screen= webapp= standby=1");
            t.wait(() => settingsDialog.running);
            t.eq(settingsDialog.visible, false);
            settingsDialog.standbyDelay = 2000;
        },
        "a Settings that doesn't listen yet is told through qs ipc, in order": function () {
            const screen = Quickshell.screens[0];
            t.wait(() => settingsDialog.running && !settingsDialog.visible);
            t.run("touch", t.home + "/settings.nosocket");
            settingsDialog.standbyDelay = 50;
            const starts = root.settingsStarts().length;
            t.run("touch", t.home + "/settings.closed");   // the next one waits without a socket
            t.wait(() => root.settingsStarts().length === starts + 1 && settingsDialog.running);
            const calls = root.settingsCalls().length, ipc = root.ipcSettingsCalls();
            settingsDialog.open(screen, "display");
            settingsDialog.toggle("general");
            t.wait(() => root.settingsCalls().length === calls + 2);
            t.eq(root.settingsCalls().slice(calls), ["open display " + screen.name, "toggle general "]);
            t.eq(root.ipcSettingsCalls(), ipc + 2);
            t.run("rm", "-f", t.home + "/settings.nosocket");
            settingsDialog.close();
            t.wait(() => !settingsDialog.running);
            t.wait(() => settingsDialog.running);
            settingsDialog.standbyDelay = 2000;
        },
        "a hidden Settings that keeps ending is started three times, then no more": function () {
            t.wait(() => settingsDialog.running && !settingsDialog.visible);
            const starts = root.settingsStarts().length;
            settingsDialog.standbyDelay = 50;
            for (let i = 0; i < 3; i++) {
                t.run("touch", t.home + "/settings.closed");   // the stand-in ends as if it had failed
                t.wait(() => !settingsDialog.running);
                if (i < 2) t.wait(() => settingsDialog.running);
            }
            t.wait(500);
            t.eq([settingsDialog.running, root.settingsStarts().length], [false, starts + 2]);
            settingsDialog.open(Quickshell.screens[0], "general");   // still opens, started as it shows
            t.wait(() => root.settingsStarts().length === starts + 3);
            settingsDialog.close();
            t.wait(() => !settingsDialog.running);
            t.wait(() => settingsDialog.running);   // shown and closed: one waits again
            settingsDialog.standbyDelay = 2000;
        },
        "a settings change saved by the Settings app reaches the shell": function () {
            t.wait(() => UserSettings.ready);
            const now = UserSettings.values.clock_24h;
            // The first save ever makes settings.json; the shell reads it when Settings exits.
            t.run("python3", Quickshell.env("SETTINGS_PY"), "set", "clock_24h=" + (now ? "true" : "false"));
            t.wait(() => t.read(".config/dotfiles/settings.json") !== "");
            settingsDialog.open(Quickshell.screens[0], "general");
            t.wait(() => settingsDialog.visible);
            settingsDialog.close();
            t.wait(() => !settingsDialog.visible);
            t.wait(500);
            t.run("python3", Quickshell.env("SETTINGS_PY"), "set", "clock_24h=" + (now ? "false" : "true"));
            t.wait(() => UserSettings.values.clock_24h === !now);
            t.run("python3", Quickshell.env("SETTINGS_PY"), "set", "clock_24h=" + (now ? "true" : "false"));
            t.wait(() => UserSettings.values.clock_24h === now);
        },
        "reloading the overview backdrop never leaves it blank, and ends on the newest picture": function () {
            // A one-pixel picture under the name the shell reads (Qt finds the format by content).
            t.run("sh", "-c", "printf 'P3 1 1 255 0 0 0' > $HOME/.cache/theme/wallpaper_blur.jpg");
            t.wait(300);
            const images = t.find(backdrops.instances[0].contentItem, i => t.isType(i, "QQuickImage"));
            const onScreen = () => images.filter(i => i.status === Image.Ready && i.opacity === 1 && i.visible);
            root.reloadBackdrop();
            t.wait(() => onScreen().length === 1);
            const speed = Motion.speedFactor;
            Motion.setSpeed(1.4);
            for (let n = 0; n < 3; n++) {
                root.reloadBackdrop();   // what state.json, wallpaper.py and theme.json each do
                t.ok(onScreen().length === 1, "something shown right after reload " + (n + 1));
                t.wait(30);
                t.ok(onScreen().length >= 1, "something shown while it loads, reload " + (n + 1));
            }
            t.wait(() => onScreen().length === 1 && String(onScreen()[0].source) === root.backdropSource
                         && images.filter(i => String(i.source) !== "").length === 1);
            Motion.setSpeed(speed);
        },
        "the island casts a card shadow, and loses it when shadows are off": function () {
            const win = islandWindows[0];
            const before = root.themeData;
            const shadow = v => root.themeData = Object.assign({}, before, { frame_shadow: v });
            const casts = () => t.find(win.contentItem, i => i.objectName === "cardShadow");
            t.eq(casts().length, 0, "none while shadows are off");
            shadow("deep");
            t.wait(() => casts().length === 1);
            const s = casts()[0], card = win.main.body;
            t.wait(() => Math.abs(s.color.a - 0.7) < 0.01);
            t.eq([s.x, s.y, s.width, s.height, s.radius], [card.x, card.y, card.width, card.height, card.radius], "under the island");
            t.eq([s.blur, s.offset.y], [64, 13]);
            shadow("faint");
            t.wait(() => Math.abs(s.color.a - 0.35) < 0.01 && s.blur === 52);
            shadow("off");
            t.wait(() => casts().length === 0);
            root.themeData = before;
        },
        "the island shell takes the theme's background, dark or light": function () {
            const win = islandWindows[0];
            const before = root.themeData;
            root.themeData = Object.assign({}, before, { light: false, background: "#090c0e" });
            t.wait(() => win.islandColor === Qt.color("#090c0e"));
            t.eq(win.islandColor.a, 1.0, "solid opaque shell");
            root.themeData = Object.assign({}, before, { light: true, background: "#ffffff" });
            t.wait(() => win.islandColor === Qt.color("#ffffff"));
            root.themeData = before;
        },
        "launcher icons: a web app's file gives way to the theme's icon of its name; only the selected one in color": function () {
            const { win, island, restore } = root.islandTest();
            launcherIpc.open();
            t.eq(island.opened, "launcher");
            const view = t.find(win.contentItem, i => t.isType(i, "LauncherView"))[0];
            t.wait(() => view.results.length === 3);
            const tiles = () => t.find(view, i => i.glyph !== undefined && i.selected !== undefined && i.icon !== undefined);
            const tile = name => tiles().find(i => i.name === name);
            t.wait(() => tile("Editor") && tile("Terminal") && tile("Files"));
            t.eq(tile("Editor").source, "file:///nowhere/webapps/icons/iro-site.png", "no theme icon of its name");
            t.eq(tile("Files").source, "");
            const editor = tile("Editor");
            editor.lookup = name => name === "iro-site" ? "image://icon/iro-site" : "";
            t.eq(editor.source, "image://icon/iro-site");
            editor.lookup = name => "";
            t.eq(editor.source, "file:///nowhere/webapps/icons/iro-site.png");
            const image = i => i.children.find(c => t.isType(c, "QQuickImage"));
            const gray = i => i.children.find(c => String(c).includes("MultiEffect"));
            for (let step = 0; step < 3; step++) {
                t.wait(() => tiles().every(i => image(i).opacity === (i.selected ? 1 : 0) && gray(i).opacity === (i.selected ? 0 : 1)));
                t.eq(tiles().filter(i => i.selected).length, 1);
                view.move(1);
            }
            restore();
        },
        "the shell tells Settings where the island makes room for it: at start, and when it changes": function () {
            const { win, restore } = root.islandTest();
            const name = win.screen.name;
            t.eq(settingsDialog.areas[name], JSON.stringify(win.settingsArea));
            t.wait(() => settingsDialog.running);
            const started = t.calls("settings-areas ");
            t.ok(started.length > 0 && JSON.parse(started[started.length - 1].slice("settings-areas ".length))[name] === JSON.stringify(win.settingsArea),
                 "a Settings starting gets them all: " + started[started.length - 1]);
            const calls = root.settingsCalls().length;
            const before = Object.assign({}, UserSettings.values);
            UserSettings.values = Object.assign({}, before, { island_edge: "bottom" });
            t.wait(() => root.settingsCalls().slice(calls).includes("area " + name + " " + JSON.stringify(win.settingsArea)), "one running gets the change");
            UserSettings.values = before;
            t.wait(() => settingsDialog.areas[name] === JSON.stringify(win.settingsArea));
            restore();
        },
        "the island: at rest it keeps windows clear, moments come and go, and it opens the panel, the launcher and the wallpapers": function () {
            const { win, island, restore } = root.islandTest();
            const spacers = spacerSets.instances[0];

            t.wait(() => win.insets.top === win.restReach && win.restReach > 20, "windows keep clear of the island at rest");
            t.eq([win.insets.left, win.insets.bottom], [0, 0], "and nothing else: no side bar, no frame");
            t.wait(() => spacers.zones[1] === win.restReach);
            t.eq(island.view, "rest");
            const rest = t.find(win.contentItem, i => t.isType(i, "RestView"))[0];
            t.ok(rest.visible && t.find(rest, i => t.isType(i, "IslandDots")).length === 0, "at rest only the time, no workspaces");
            const restTime = rest.children.find(c => c.objectName === "restTime");
            const line = t.find(rest, i => i.objectName === "restLine")[0] ?? root.everything(rest).find(i => i.objectName === "restLine");
            const ring = root.everything(rest).find(i => i.objectName === "restMap");
            const hours = root.everything(rest).find(i => i.text === UserSettings.clockTime(new Date()).split(":")[0]);
            const at = i => i.mapToItem(restTime, 0, 0).x;
            rest.playing = false;
            t.wait(() => !line.visible && rest.room === 0, "without music, the time alone");
            const alone = rest.implicitWidth;
            t.ok(Math.abs(restTime.width - alone) < 0.01, "and the island takes its size");
            rest.playing = true;
            t.wait(() => line.visible && rest.room === 1, "music adds its line");
            t.ok(restTime.visible && restTime.opacity === 1, "and the time stays");
            t.ok(at(line) >= at(ring) + ring.width + 8 && at(line) + line.width + 8 <= at(hours), "between the ring and the time, clear of both");
            t.ok(rest.implicitWidth > alone && Math.abs(restTime.width - rest.implicitWidth) < 0.01, "the island as wide as both");
            // On the way, the ring and the time keep their distance to the island's edges
            const paceWas = Motion.speedFactor;
            Motion.setSpeed(1.4);
            try {
                for (const on of [false, true]) {
                    rest.playing = on;
                    let most = 0, over = 0, between = 0;
                    t.wait(() => {
                        const w = win.main.body.width - 2 * win.main.padding;
                        most = Math.max(most, Math.abs(w - alone - rest.room * rest.roomWidth));    // not the row's width: laid out a frame later
                        if (rest.room > 0.05 && rest.room < 0.95) between++;
                        if (rest.room < 0.6) over = Math.max(over, on ? 0 : line.opacity);
                        return rest.room === (on ? 1 : 0) && !win.main.resizing;
                    });
                    t.ok(between > 2, "it takes its time: " + between);
                    t.ok(most < 6, "the island and what it holds move as one: " + most.toFixed(1));
                    t.ok(over < 0.05, "the line is gone before the time closes in: " + over.toFixed(2));
                }
            } finally {
                Motion.setSpeed(paceWas);
            }
            rest.playing = Qt.binding(() => MediaState.isPlaying);

            Moments.happened("volume", { value: 0.4, muted: false });
            t.eq(island.view, "moment", "something happens: a moment");
            t.wait(() => win.main.contentWidth > 150, "the island grows to it");
            Moments.happened("notification", { notification: { summary: "Hello", body: "There", appName: "Test" } });
            Moments.happened("volume", { value: 0.5, muted: false });
            t.eq(island.moment.kind, "volume", "a level shows at once over a notification");
            t.wait(() => island.moment?.kind === "notification" && island.moment.data.notification.summary === "Hello",
                   "and the notification comes back for the rest of its time");
            const moments = t.find(win.contentItem, i => t.isType(i, "MomentView"))[0];
            const momentBody = moments.children.find(c => c.objectName === "momentBody");
            const pace = Motion.speedFactor;
            Motion.setSpeed(1.4);
            t.wait(() => momentBody.opacity === 1);
            Moments.happened("notification", { notification: { summary: "Again", body: "", appName: "Test" } });
            t.eq(moments.shown.data.notification.summary, "Hello", "the next notification waits for the first to fade");
            t.wait(() => momentBody.opacity < 0.5, "the first fades out");
            t.wait(() => moments.shown.data.notification.summary === "Again" && momentBody.opacity === 1, "then the next comes in");
            Motion.setSpeed(pace);
            island.endMoment();
            t.eq(island.view, "rest");

            island.hovered = true;
            t.wait(() => island.view === "hover", "resting the pointer shows the hover card");
            t.wait(() => win.main.body.height > win.restReach + 20, "grown over the windows");
            t.eq(win.insets.top, win.restReach, "which keep their place");
            island.hovered = false;
            t.wait(() => island.view === "rest");

            win.main.clicked(Qt.LeftButton);
            t.eq(island.view, "panel", "a click opens the panel");
            Moments.happened("volume", { value: 0.6, muted: false });
            t.eq(island.view, "panel", "moments don't show while it is open");
            island.close();
            t.eq(island.view, "rest", "nor after: what was open showed the same");
            island.open("panel", "");
            Moments.happened("notification", { notification: { summary: "Later", body: "", appName: "Test" } });
            t.eq(island.view, "panel", "a notification doesn't show over what is open");
            island.close();
            t.ok(island.view === "moment" && island.moment.data.notification.summary === "Later", "but once it closes");
            island.endMoment();
            island.open("panel", "notifications");
            Moments.happened("notification", { notification: { summary: "Seen", body: "", appName: "Test" } });
            island.close();
            t.eq(island.view, "rest", "unless the notifications were what showed");
            island.open("panel", "");
            audioIpc.open();
            t.eq([island.opened, island.page], ["panel", "audio"], "the sound key opens its details in the panel");
            t.wait(() => t.find(win.contentItem, i => t.isType(i, "SoundPage")).length === 1, "its own sound page");
            audioIpc.close();
            t.eq(island.opened, "", "and closes it");
            const btWas = { adapter: BluetoothState.adapter, devices: BluetoothState.devices, hardware: BluetoothState.hardware };
            const adapter = Qt.createQmlObject('import QtQuick; QtObject { property bool enabled: false; property bool discovering: false; property int state: 0 }', win);
            const device = name => Qt.createQmlObject('import QtQuick; QtObject { property string dbusPath: "/' + name + '"; property string name: "' + name + '"; property string deviceName: name; property string icon: ""; property bool paired: true; property bool pairing: false; property bool trusted: false; property bool connected: false; property int state: 0; property bool batteryAvailable: false; property real battery: 0 }', win);
            BluetoothState.hardware = "yes";
            BluetoothState.adapter = adapter;
            BluetoothState.devices = [device("One"), device("Two"), device("Three")];
            island.open("panel", "bluetooth");
            t.wait(() => BluetoothState.open, "Bluetooth's page looks for devices");
            t.wait(() => win.main.body.height === win.main.visibleHeight + win.main.liftNow);
            const offHeight = win.main.body.height;
            adapter.enabled = true;
            t.wait(() => win.main.body.height > offHeight + 60 && win.main.body.height === win.main.visibleHeight + win.main.liftNow,
                   "switched on, the page grows to its devices, and the island with it");
            island.close();
            t.wait(() => !BluetoothState.open, "and stops when it goes");
            BluetoothState.adapter = btWas.adapter;
            BluetoothState.devices = btWas.devices;
            BluetoothState.hardware = btWas.hardware;

            island.open("panel", "");
            const panel = t.find(win.contentItem, i => t.isType(i, "ControlPanel"))[0];
            const dndTile = () => t.find(panel, i => i.modelData === "dnd" && i.info !== undefined)[0];
            const tileBefore = dndTile(), dndBefore = Notifications.dnd;
            Notifications.setDnd(!dndBefore);
            t.ok(dndTile() === tileBefore && tileBefore.on === !dndBefore, "a tile switches in place, so it can animate");
            Notifications.setDnd(dndBefore);
            const levels = t.find(panel, i => i.shown !== undefined && i.sound !== undefined);
            t.eq(levels.length, 2, "the screen's brightness and the sound");
            panel.theme = Object.assign({}, win.themeData, { accent: "#00aaff", support_color: "#ff00aa" });
            for (const level of levels)
                t.wait(() => t.find(level, i => t.isType(i, "QQuickRectangle") && Qt.colorEqual(i.color, level.muted ? panel.idle : "#ff00aa")).length === 1,
                       level.modelData + " in the support color, gray when muted");
            panel.theme = Qt.binding(() => win.themeData);   // as IslandWindow binds it
            const soundArea = t.find(levels[1], i => t.isType(i, "QQuickMouseArea") && i.cursorShape === Qt.PointingHandCursor && i.parent.text !== undefined)[0];
            t.wait(() => Math.abs(win.main.body.height - (win.main.visibleHeight + win.main.liftNow)) < 0.5, "grown into the panel");
            t.input.mouseClick(soundArea, soundArea.width / 2, soundArea.height / 2);
            t.eq(island.page, "audio", "a level's icon opens its details");
            panel.Window.window.requestActivate();
            t.wait(() => panel.Window.window.active, "the island has the keys");
            t.input.keyClick(Qt.Key_Escape);
            t.eq([island.opened, island.page], ["panel", ""], "Escape goes back from a detail");
            t.input.keyClick(Qt.Key_Escape);
            t.eq(island.opened, "", "then closes the panel");

            launcherIpc.toggle();
            t.eq(island.opened, "launcher", "the launcher key opens the launcher in the island");
            const view = t.find(win.contentItem, i => t.isType(i, "LauncherView"))[0];
            view.query = "zzzz-nothing";
            t.eq(view.results.length, 0);
            view.query = "";
            t.ok(view.results.length === LauncherModel.apps.length, "its results are LauncherModel's");
            launcherIpc.toggle();
            t.eq(island.opened, "");

            win.main.clicked(Qt.RightButton);
            t.eq(island.opened, "", "a right click opens nothing: the wallpapers are a tab of the panel");
            wallpapersIpc.toggle();
            t.eq([island.opened, island.tab], ["panel", "wallpaper"], "Mod+Shift+W opens the panel on them");
            const strip = t.find(win.contentItem, i => t.isType(i, "WallpaperStrip"))[0];
            t.wait(() => strip.library.wallpapersList.length > 0 && !strip.library.isRefreshing, "the library has read its list");
            t.wait(300);
            const listWas = strip.library.wallpapersList;
            const many = n => Array.from({ length: 12 }, (_, i) => ({ path: "/w/" + i + ".jpg", name: "w" + i + n, thumb: "" }));
            strip.library.wallpapersList = many("");
            const row = t.find(strip, i => t.isType(i, "QQuickListView"))[0];
            t.wait(() => row.count === 13, "the pictures, and Find New");
            row.contentX = row.originX + 600;
            strip.library.wallpapersList = many(" again");
            t.wait(50);
            t.eq(row.contentX, row.originX + 600, "a new list after a pick leaves the row where it was");
            strip.library.wallpapersList = listWas;
            wallpapersIpc.toggle();
            t.eq(island.opened, "", "and Mod+Shift+W closes them");

            const savedVals = Object.assign({}, UserSettings.values);
            UserSettings.values = Object.assign({}, savedVals, { island_moment_volume: false, island_edge: "bottom" });
            t.wait(() => win.shows.volume === false);
            Moments.happened("volume", { value: 0.3, muted: false });
            t.eq(island.view, "rest", "a moment switched off in Settings doesn't show");
            t.wait(() => win.insets.bottom === win.restReach && win.insets.top === 0, "at the bottom edge, windows keep clear below");
            t.wait(() => Math.abs(win.main.body.height - (win.main.visibleHeight + win.main.liftNow)) < 0.5);
            t.wait(200);
            t.eq(Math.round(win.main.body.height - win.main.liftNow), win.restReach, "at rest the island keeps its height");
            UserSettings.values = savedVals;
            restore();
        },
        "a track's moment waits for its cover, but not long": function () {
            const file = Quickshell.env("HOME") + "/next-cover.png", file2 = Quickshell.env("HOME") + "/next-cover2.png";
            const png = 'printf %s iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg== | base64 -d >"$1"';
            const { win, island, restore } = root.islandTest();
            const wait = root.everything(win.contentItem).find(i => i.objectName === "coverWait");
            wait.art = "";
            Moments.happened("track", { title: "Next", artist: "Someone", artUrl: "" });
            t.eq(island.view, "rest", "a new track waits for its cover");
            t.wait(() => island.view === "moment" && island.moment.kind === "track", "but shows without one after half a second");
            island.endMoment();
            t.run("sh", "-c", png, "sh", file);
            t.wait(() => t.read("next-cover.png") !== "");
            wait.limit = 3000;
            const started = Date.now();
            Moments.happened("track", { title: "Then", artist: "Someone", artUrl: "" });
            wait.art = "file://" + file;
            t.wait(() => island.view === "moment" && island.moment.data.title === "Then", "it shows once the cover is in");
            t.ok(Date.now() - started < 2500, "as soon as it is, not at the limit");
            island.endMoment();
            const started2 = Date.now();
            Moments.happened("track", { title: "Late", artist: "Someone", artUrl: "" });
            wait.art = "file://" + file2;
            t.wait(300);
            t.eq(island.view, "rest", "a cover named before it is written: still waiting");
            t.run("sh", "-c", png, "sh", file2);
            t.wait(() => island.view === "moment" && island.moment.data.title === "Late", "until it is written");
            t.ok(Date.now() - started2 < 2500);
            island.endMoment();
            Moments.happened("track", { title: "Skipped to", artist: "Someone", artUrl: "", asked: true });
            wait.art = "file://" + file;
            t.wait(() => wait.pending === null && wait.lastArt === "file://" + file, "a skip from the island's own buttons: its cover is remembered");
            t.eq([island.view, island.moment], ["rest", null], "but it is no moment");
            wait.limit = 500;
            wait.art = Qt.binding(() => MediaState.artUrl);
            t.run("rm", "-f", file, file2);
            restore();
        },
        "a cover whose file comes after its name still shows": function () {
            const file = Quickshell.env("HOME") + "/late-cover.png";
            t.run("rm", "-f", file);
            const pic = Qt.createQmlObject('import QtQuick; import "file://' + Quickshell.shellDir + '/components/pages"; RoundedPicture { width: 20; height: 20 }', root);
            pic.source = "file://" + file;
            t.wait(() => pic.status === Image.Error, "not there yet");
            t.run("sh", "-c", 'printf %s iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg== | base64 -d >"$1"', "sh", file);
            t.wait(() => pic.status === Image.Ready, "tried again once it is written");
            pic.destroy();
            t.run("rm", "-f", file);
        },
        "the island's power: the power key opens it in the island, and what loses work asks first": function () {
            const { win, island, restore } = root.islandTest();
            const count = what => t.calls(what).length;
            const reboots = count("systemctl reboot"), locks = count("lock");

            root.handle("power", "toggle");
            t.wait(() => island.view === "power", "opens in the island");
            t.wait(() => t.find(win.contentItem, i => t.isType(i, "PowerView")).length === 1);
            const view = t.find(win.contentItem, i => t.isType(i, "PowerView"))[0];
            t.eq(view.choices.map(c => c.id), ["lock", "logout", "restart", "shutdown"]);
            root.handle("power", "toggle");
            t.wait(() => island.opened === "", "the key again closes it");

            root.handle("power", "open");
            t.wait(() => island.view === "power");
            view.choose(2);
            t.eq([view.armed, count("systemctl reboot")], ["restart", reboots], "Restart asks first");
            view.choose(2);
            t.eq(count("systemctl reboot"), reboots, "a double click isn't an answer");
            t.wait(600);
            view.choose(2);
            t.wait(() => count("systemctl reboot") === reboots + 1, "chosen again, it restarts");
            t.wait(() => island.opened === "", "and closes");

            root.handle("power", "open");
            t.wait(() => island.view === "power");
            t.eq([view.selected, view.armed], [0, ""], "each opening starts afresh");
            view.choose(0);
            t.wait(() => count("lock") === locks + 1, "Lock locks at once");

            island.open("panel", "");
            t.wait(() => island.view === "panel");
            const panel = t.find(win.contentItem, i => t.isType(i, "ControlPanel"))[0];
            panel.powerRequested();
            t.wait(() => island.view === "power", "the panel's power button opens it too");
            restore();
        },
        "the island's panel: the wheel slides through its tabs, which open where asked and stay while it fades out": function () {
            const { win, island, restore } = root.islandTest();
            island.open("panel", "");
            const panel = t.find(win.contentItem, i => t.isType(i, "ControlPanel"))[0];
            t.eq(panel.tabs, ["theme", "wallpaper", "media", "panel", "inbox"]);
            t.eq(island.tab, "panel", "it opens on the control center");
            t.wait(() => Math.abs(win.main.body.height - (win.main.visibleHeight + win.main.liftNow)) < 0.5);
            t.input.mouseWheel(panel, 40, 12, 0, -120);
            t.ok(panel.scrubbing && panel.scrubIndex === 4, "a slide down picks the next tab at once");
            t.eq(island.tab, "panel", "but shows it only once the slide rests");
            t.wait(() => island.tab === "inbox", "then it shows");
            t.wait(() => panel.shownTab === "inbox");
            t.input.mouseWheel(panel, 40, 12, 0, 60);
            t.input.mouseWheel(panel, 40, 12, 0, 120);
            t.eq([panel.scrubbing, panel.scrubIndex], [true, 2], "sliding on chooses on, past the control center");
            t.wait(() => island.tab === "media", "where it rests");
            t.input.mouseWheel(panel, 40, 12, 0, 120);
            t.input.mouseWheel(panel, 40, 12, 0, 120);
            t.input.mouseWheel(panel, 40, 12, 0, 120);
            t.input.mouseWheel(panel, 40, 12, 0, 120);
            t.wait(() => island.tab === "theme", "and never past the first");
            island.tab = "panel";
            island.page = "audio";
            t.wait(() => panel.shownTab === "panel");
            t.input.mouseWheel(panel, 40, 12, 0, -120);
            t.eq(panel.scrubbing, false, "a detail page keeps the wheel");
            island.page = "";

            island.close();
            t.eq(island.tab, "panel", "closing keeps the tab while it fades");
            island.open("panel", "media");
            t.eq([island.tab, panel.shownTab], ["media", "media"], "opened onto a tab, it shows that tab at once");
            island.close();
            island.open("panel", "notifications");
            t.eq(island.tab, "inbox", "the notifications are the inbox tab");
            island.close();
            island.open("panel", "");
            t.eq(island.tab, "panel", "and a plain opening is the control center again");
            restore();
        },
        "the island's inbox: a card per notification, Do Not Disturb, and an empty inbox says so": function () {
            const { win, island, restore } = root.islandTest();
            island.open("panel", "notifications");
            t.wait(() => t.find(win.contentItem, i => t.isType(i, "InboxPage")).length === 1);
            const inbox = t.find(win.contentItem, i => t.isType(i, "InboxPage"))[0];
            const note = (summary, extra) => Object.assign({ id: summary, summary: summary, body: "Body of " + summary, appName: "Test",
                                                              appIcon: "", image: "", actions: [], urgency: 1 }, extra ?? {});
            inbox.notes = [note("First"), note("Second", { actions: [{ identifier: "reply", text: "Reply" }, { identifier: "default", text: "Open" }] })];
            t.wait(() => inbox.noteList.count === 2, "a card each");
            t.wait(() => t.find(inbox, i => i.text === "Reply").length === 1, "its actions, as pills");
            t.eq(t.find(inbox, i => i.text === "Open").length, 0, "but not the default one, which a click on the card runs");
            t.ok(t.find(inbox, i => i.text === "Clear All").length === 1);
            const dnd = Notifications.dnd;
            inbox.notes = [];
            t.wait(() => t.find(inbox, i => i.text === (dnd ? "Do Not Disturb is on" : "No notifications")).length === 1, "an empty inbox says so");
            t.eq(t.find(inbox, i => i.text === "Clear All").length, 0, "with nothing to clear");
            Notifications.setDnd(!dnd);
            t.wait(() => t.find(inbox, i => i.text === (!dnd ? "Do Not Disturb is on" : "No notifications")).length === 1, "and says when Do Not Disturb is on");
            Notifications.setDnd(dnd);
            inbox.notes = Qt.binding(() => Notifications.notificationList);
            restore();
        },
        "the island's launcher: the search waits for a pause": function () {
            const { win, island, restore } = root.islandTest();
            launcherIpc.toggle();
            t.eq(island.opened, "launcher");
            const view = t.find(win.contentItem, i => t.isType(i, "LauncherView"))[0];
            const search = t.inputs(view)[0];
            search.text = "zzzz-nothing";
            t.eq(view.query, "", "typing doesn't search at once");
            t.wait(() => view.query === "zzzz-nothing", "but once it pauses");
            t.eq(view.results.length, 0);
            t.wait(() => t.find(view, i => String(i.text ?? "").startsWith("No apps match")).length === 1, "and says nothing matches");
            search.text = "abc";
            search.settleNow();
            t.eq(view.query, "abc", "Enter, the arrows and Tab search first");
            search.text = "";
            t.eq(view.query, "", "clearing is at once");
            launcherIpc.toggle();
            restore();
        },
        "the island at rest: the time, the short date, and a ring that maps this screen's workspaces": function () {
            const { win, island, restore } = root.islandTest();
            const workspaces = Niri.workspaces, apps = Niri.apps, places = Niri.places;
            try {
                t.wait(() => island.view === "rest");
                const rest = t.find(win.contentItem, i => t.isType(i, "RestView"))[0];
                const map = root.everything(rest).find(i => i.objectName === "restMap");
                t.ok(t.find(rest, i => i.text === Qt.formatDate(new Date(), "ddd d")).length === 1, "the date, short");
                const turn = 2 * Math.PI, px = a => a * map.ringRadius;
                const ws = (n, you, more) => Niri._handle({ WorkspacesChanged: { workspaces: Array.from({ length: n }, (_, k) => (
                    { id: 10 + k, idx: k + 1, name: null, output: map.screenName, is_active: k === you, is_focused: k === you,
                      is_urgent: false, active_window_id: 100 + k })).concat(more ?? []) } });
                const none = { id: 90, idx: 40, name: null, output: map.screenName, is_active: false, is_focused: false, active_window_id: null };
                const other = { id: 91, idx: 1, name: null, output: "ELSEWHERE", is_active: true, is_focused: false, active_window_id: 5 };
                ws(1, 0, [none, other]);
                t.eq([map.count, map.yours, map.drawn.yours.length], [1, 0, turn], "alone, a whole ring: not the empty one niri keeps, nor another screen's");
                ws(0, -1, [Object.assign({}, none, { is_active: true })]);
                t.eq([map.count, map.yours], [1, 0], "but an empty one counts while you are on it");
                for (let n = 2; n <= 12; n++) {
                    for (const you of [0, n - 1]) {
                        ws(n, you);
                        const { each, yours } = map.drawn;
                        t.eq(each.length, n, "an arc each");
                        t.ok(px(yours.length) >= map.yourLength - 0.01, n + " of them, yours never short: " + px(yours.length));
                        t.ok(each.every((a, k) => k === you || a.length <= yours.length + 0.001), "nor shorter than another");
                        t.ok(each.every((a, k) => k === 0 || a.start > each[k - 1].start + each[k - 1].length), "one after the other");
                        t.ok(each[n - 1].start + each[n - 1].length < turn + each[0].start, "once round at most");
                        t.eq(map.whole, n >= 9 ? 1 : 0, "many join into one ring: " + n);
                    }
                }
                const side = a => Math.cos(map.origin + a.start + a.length / 2);      // below 0: on the left
                for (let n = 2; n <= 8; n++) {
                    ws(n, 0);
                    t.ok(side(map.drawn.each[0]) < 0 && side(map.drawn.each[n - 1]) > 0, "the first on the left, the last on the right: " + n);
                }
                // Going to another, yours glides there over those between, without a jump
                ws(5, 0);
                Motion.setSpeed(1.4);
                const seen = [];
                ws(5, 3);
                t.wait(() => { seen.push(map.drawn.yours.start); return map.at === 3; });
                t.ok(new Set(seen).size > 4 && seen.every((x, k) => k === 0 || x >= seen[k - 1]), "gliding one way: " + new Set(seen).size);
            } finally {
                Motion.setSpeed(0);
                Niri.workspaces = workspaces;
                Niri.apps = apps;
                Niri.places = places;
                restore();
            }
        },
        "what wants you and wasn't seen: a dot in the ring at rest, the arc of where it comes from, and what ends it": function () {
            const { win, island, restore } = root.islandTest();
            const workspaces = Niri.workspaces, apps = Niri.apps, places = Niri.places, dnd = Notifications.dnd;
            try {
                t.wait(() => island.view === "rest");
                const rest = t.find(win.contentItem, i => t.isType(i, "RestView"))[0];
                const map = root.everything(rest).find(i => i.objectName === "restMap");
                const dot = root.everything(map).find(i => i.objectName === "callDot");
                const lit = () => root.everything(map).filter(i => i.lit !== undefined).map(i => i.lit);
                Notifications.setDnd(false);
                Calls.seen();
                const go = you => Niri._handle({ WorkspacesChanged: { workspaces: [1, 2, 3].map(k => (
                    { id: k, idx: k, name: null, output: map.screenName, is_active: k === you, is_focused: k === you, is_urgent: false, active_window_id: k * 10 })) } });
                go(1);
                Niri._handle({ WindowsChanged: { windows: [{ id: 10, app_id: "kitty", workspace_id: 1 },
                    { id: 20, app_id: "chrome-chat.example.com__-Default", workspace_id: 2 }, { id: 21, app_id: "org.test.Mail", workspace_id: 2 },
                    { id: 30, app_id: "chromium-browser", workspace_id: 3 }, { id: 31, app_id: "org.test.Twice", workspace_id: 3 }, { id: 22, app_id: "org.test.Twice", workspace_id: 2 }] } });
                const note = more => Object.assign({ appName: "", desktopEntry: "", summary: "Hi", body: "", urgency: 1, transient: false, lastGeneration: false }, more);
                const shows = () => [dot.visible, lit()];
                const quiet = [false, [0, 0, 0]];
                t.eq([dot.x + dot.width / 2, dot.y + dot.height / 2], [map.width / 2, map.height / 2], "the dot right in the middle");
                t.eq(shows(), quiet, "nothing at first");

                Calls.add(note({ desktopEntry: "org.test.Mail" }));
                t.eq(shows(), [true, [0, 1, 0]], "from an app on another workspace: the dot and its arc");
                go(3);
                t.eq(shows(), [true, [0, 1, 0]], "still, on a third one");
                Niri._handle({ WindowOpenedOrChanged: { window: { id: 21, app_id: "org.test.Mail", workspace_id: 1 } } });
                t.eq(shows(), [true, [1, 0, 0]], "its window moves: the arc goes along");
                go(1);
                t.eq(shows(), quiet, "visited, it is over");
                Niri._handle({ WindowOpenedOrChanged: { window: { id: 21, app_id: "org.test.Mail", workspace_id: 2 } } });

                Calls.add(note({ appName: "Chromium", desktopEntry: "chromium-browser", body: "chat.example.com\n\nHello" }));
                t.eq(shows(), [true, [0, 1, 0]], "a web app's, sent by its browser: the web app's window");
                Calls.seen();
                Calls.add(note({ appName: "Chromium", desktopEntry: "chromium-browser", body: "other.example.com\n\nHello" }));
                t.eq(shows(), [true, [0, 0, 1]], "another page's: the browser");
                Calls.seen();
                Calls.add(note({ appName: "org.test.Twice" }));
                t.eq(shows(), [true, [0, 0, 0]], "from an app on two workspaces: only the dot");
                island.open("panel", "notifications");
                t.wait(() => !Calls.any, "the inbox opens: seen");
                Calls.add(note({ appName: "nobody" }));
                island.close();
                t.wait(() => !Calls.any, "and what came meanwhile too");
                t.wait(() => island.view === "rest");

                Calls.add(note({ appName: "nobody" }));
                t.eq(shows(), [true, [0, 0, 0]], "from no window: only the dot");
                Notifications.setDnd(true);
                t.eq(shows(), quiet, "not with Do Not Disturb");
                Notifications.setDnd(false);
                Calls.seen();
                Calls.add(note({ desktopEntry: "kitty" }));
                Calls.add(note({ desktopEntry: "org.test.Mail", transient: true }));
                Calls.add(note({ desktopEntry: "org.test.Mail", urgency: 0 }));
                Calls.add(note({ desktopEntry: "org.test.Mail", lastGeneration: true }));
                t.eq(shows(), quiet, "nor for the app in front, what matters only in passing, or what a reload kept");

                Niri._handle({ WorkspaceUrgencyChanged: { id: 3, urgent: true } });
                t.eq(shows(), [true, [0, 0, 1]], "a window asking for attention calls as well");
                Niri._handle({ WorkspaceUrgencyChanged: { id: 3, urgent: false } });
                t.eq(shows(), quiet);

                // A real one, dismissed
                t.run("gdbus", "call", "--session", "--dest", "org.freedesktop.Notifications", "--object-path", "/org/freedesktop/Notifications",
                      "--method", "org.freedesktop.Notifications.Notify", "org.test.Mail", "0", "", "Real", "", "[]", "{}", "5000");
                t.wait(() => Calls.list.length === 1 && lit()[1] === 1, "a real one arrives and calls");
                Notifications.dismissAll();
                t.wait(() => !Calls.any, "dismissed, it is over");
            } finally {
                Calls.seen();
                island.endMoment();
                Notifications.setDnd(dnd);
                Niri.workspaces = workspaces;
                Niri.apps = apps;
                Niri.places = places;
                restore();
            }
        },
        "a theme with square corners makes the whole island square": function () {
            const theme = JSON.stringify(root.themeData);
            const { win, island, restore } = root.islandTest();
            island.open("panel", "");
            const panel = t.find(win.contentItem, i => t.isType(i, "ControlPanel"))[0];
            t.ok(win.islandRadius > 0 && panel.tileRadius > 0 && panel.rr(12) === 12, "rounded with the usual theme");
            const square = Object.assign({}, root.themeData, { container_radius: 0 });
            root.setTheme(JSON.stringify(square));
            t.wait(() => win.islandRadius === 0, "the island square");
            t.eq([panel.tileRadius, panel.rr(12), win.main.radius], [0, 0, 0], "its tiles and every corner in it");
            const moments = t.find(win.contentItem, i => t.isType(i, "MomentView"))[0] ?? root.everything(win.contentItem).find(i => t.isType(i, "MomentView"));
            t.eq([moments.rr(14), moments.innerRadius], [0, 0], "its moments too");
            island.close();
            root.setTheme(theme);
            t.wait(() => win.islandRadius > 0);
            restore();
        },
        "a moment's room grows with the theme's corners": function () {
            const theme = JSON.stringify(root.themeData);
            const { win, island, restore } = root.islandTest();
            const at = radius => {
                root.setTheme(JSON.stringify(Object.assign({}, root.themeData, { container_radius: radius })));
                t.wait(() => win.cornerR === radius);
                Moments.happened("notification", { notification: { summary: "Hello", body: "There", appName: "Test" } });
                t.wait(() => island.moment?.kind === "notification");
                const card = [win.main.padding, win.main.verticalPadding];
                island.endMoment();
                Moments.happened("volume", { value: 0.4, muted: false });
                t.wait(() => island.moment?.kind === "volume");
                const pill = [win.main.padding, win.main.verticalPadding];
                island.endMoment();
                return [card, pill];
            };
            t.eq(at(24), [[20, 20], [18, 7]], "round corners");
            t.eq(at(16), [[17, 17], [18, 7]], "the usual ones");
            t.eq(at(8), [[14, 14], [14, 7]], "small ones");
            t.eq(at(0), [[14, 14], [14, 7]], "square ones");
            root.setTheme(theme);
            t.wait(() => win.islandRadius > 0);
            restore();
        },
        "Caps Lock's key lights and darkens through its animation, never jumping to its end first": function () {
            const { win, island, restore } = root.islandTest();
            const pace = Motion.speedFactor;
            Motion.setSpeed(1.4);
            Moments.happened("capslock", { on: true });
            t.eq(island.moment.kind, "capslock");
            const caps = root.everything(win.contentItem).find(i => i.lit !== undefined && i.play !== undefined);
            t.ok(caps.lit < 0.5, "it starts dark: " + caps.lit);
            t.wait(() => caps.lit === 1, "and lights");
            Moments.happened("capslock", { on: false });
            t.ok(caps.lit > 0.5, "turned off, it starts from lit: " + caps.lit);
            t.wait(() => caps.lit === 0, "and darkens");
            Motion.setSpeed(pace);
            island.endMoment();
            restore();
        },
        "a password asked in the island: nothing opens over it, a click beside it cancels, and notifications wait after an answer": function () {
            const { win, island, restore } = root.islandTest();
            const name = win.screen.name;
            let answer = root.askSudo();
            Passwords.screenName = name;
            t.wait(() => island.view === "password", "a sudo password opens the island onto it");
            island.open("launcher", "");
            win.closePanels();
            t.eq(island.view, "password", "nothing opens over it, or puts it away");
            const canvasArea = t.find(win.contentItem, i => t.isType(i, "QQuickMouseArea") && i.width === win.width && i.enabled)[0];
            t.input.mouseClick(canvasArea, 4, win.height - 4);
            t.wait(() => t.read(answer) === "cancel\n", "a click beside it cancels");
            t.wait(() => island.opened === "", "and it closes");

            answer = root.askSudo();
            Passwords.screenName = name;
            t.wait(() => island.view === "password");
            Passwords.typing.password = "hunter2";
            Passwords.typing.submit();
            t.wait(() => t.read(answer) === "ok hunter2\n", "Enter answers");
            t.wait(() => island.opened === "");
            t.ok(island.holding, "then, in case sudo asks again, notifications wait");
            Moments.happened("notification", { notification: { summary: "Meanwhile", body: "", appName: "Test" } });
            t.eq(island.view, "rest", "one that comes waits");
            t.wait(() => island.view === "moment" && island.moment.data.notification.summary === "Meanwhile", "and shows after a few seconds");
            island.endMoment();
            t.run("rm", "-rf", root.askpassDir.replace(/iro-askpass\/$/, ""));
            restore();
        },
        "the island's Wi-Fi page looks for networks only while it shows, and pictures take the music's tint": function () {
            const { win, island, restore } = root.islandTest();
            island.open("panel", "network");
            t.wait(() => NetworkState.open, "open, it looks");
            island.close();
            t.wait(() => !NetworkState.open, "closed, it stops, though the page stays for the next opening");
            const pic = Qt.createQmlObject('import QtQuick; import "file://' + Quickshell.shellDir + '/components/pages"; RoundedPicture { width: 20; height: 20 }', root);
            t.eq(pic.tintAmount, 0, "no tint, none");
            pic.tint = "#ff0000";
            t.ok(pic.tintAmount > 0, "a tint colours it a little");
            pic.destroy();
            t.eq([MediaState.timed({ lengthSupported: true, positionSupported: true, length: 10 }),
                  MediaState.timed({ lengthSupported: true, positionSupported: true, length: 0 }),
                  MediaState.timed({ lengthSupported: false, positionSupported: true, length: 10 })], [true, false, false],
                 "a seek bar only for a player that says how long and where");
            restore();
        },
        "the island's line at rest: a beat comes out of the ring, runs to the time and is gone; its ends stay on the middle": function () {
            const { win, island, restore } = root.islandTest();
            t.wait(() => island.view === "rest");
            const rest = t.find(win.contentItem, i => t.isType(i, "RestView"))[0];
            AudioSpectrum.bass = 0;
            AudioSpectrum.mids = 0;
            AudioSpectrum.snare = 0;
            rest.playing = true;
            const mid = rest.waveHeight / 2, w = rest.waveWidth, full = (mid - 2) * rest.maxHeight;
            const away = (from, to) => Math.max(0, ...rest.wave.filter(p => p.x >= from * w && p.x <= to * w).map(p => Math.abs(p.y - mid)));
            const ripple = rest.silentRipple * full;
            t.wait(() => rest.wave.length > 0 && away(0, 1) > ripple * 0.7 && away(0, 1) < ripple + 0.1,
                   "playing in silence (a song's first second), a small ripple: never a flat bar");
            AudioSpectrum.bass = 0.05;
            t.wait(120);
            AudioSpectrum.bass = 0;
            t.wait(() => away(0, 0.45) > full * 0.6, "a beat comes in at the ring");
            t.ok(away(0.7, 1) < ripple + 0.2, "and isn't at the time yet: " + away(0.7, 1));
            t.wait(() => away(0.55, 1) > full * 0.6 && away(0, 0.3) < full * 0.4, "it runs right, leaving the ring");
            rest.playing = false;
            t.wait(() => away(0, 1) < 0.05, "paused, it settles flat");

            rest.playing = true;
            AudioSpectrum.bass = 0.05;
            let ends = 0;
            let seen = "";
            try {
                t.wait(() => {
                    ends = Math.max(ends, Math.abs(rest.wave[0].y - mid), Math.abs(rest.wave[rest.wave.length - 1].y - mid));
                    seen = "away " + away(0, 1).toFixed(2) + " beat " + rest.beat.toFixed(2) + " height " + rest.lineHeight.toFixed(2)
                         + " lately " + rest.lately.toFixed(4) + " peak " + rest.peak.toFixed(4) + " drop " + rest.drop.toFixed(2);
                    return away(0, 1) > full * 0.6;
                });
            } catch (e) { throw new Error("the bass coming in moves it: " + seen); }
            t.ok(ends < 0.01, "its ends never leave the middle: " + ends);
            t.wait(3000);
            t.wait(() => rest.beat < 0.1 && rest.lineHeight <= rest.rippleFloor + 0.02,
                   "a held bass becomes the normal: the line settles to its ripple (" + rest.beat.toFixed(2) + ")");
            AudioSpectrum.snare = 0.01;
            t.wait(() => rest.snare > 0.5 && rest.lineHeight > rest.rippleFloor + 0.2, "a snare over it adds to the wiggle");
            AudioSpectrum.snare = 0;
            t.wait(() => rest.snare < 0.05, "and goes");
            AudioSpectrum.bass = 0;
            rest.playing = Qt.binding(() => MediaState.isPlaying);
            restore();
        },
        "the island's line slows without bass, and the bass coming back after a while gives it a push; kicks don't": function () {
            const { win, island, restore } = root.islandTest();
            t.wait(() => island.view === "rest");
            const rest = t.find(win.contentItem, i => t.isType(i, "RestView"))[0];
            AudioSpectrum.bass = 0;
            AudioSpectrum.snare = 0;
            rest.playing = true;
            t.wait(() => rest.speed < rest.slowest + 0.03, "no bass: it winds down");
            const clockFrom = rest.flowed, timeFrom = Date.now();
            t.wait(1000);
            const rate = (rest.flowed - clockFrom) / ((Date.now() - timeFrom) / 1000);
            t.ok(Math.abs(rate - rest.speed) < 0.12, "and the whole line runs at that pace: " + rate.toFixed(2) + "x");
            t.wait(1500);
            AudioSpectrum.bass = 0.05;
            let seen = "";
            try {
                t.wait(() => {
                    seen = "drop " + rest.drop.toFixed(2) + " speed " + rest.speed.toFixed(2) + " there " + rest.bassThere.toFixed(2)
                         + " gone " + rest.absence.toFixed(2) + " peak " + rest.bassPeak.toFixed(4) + " bass " + AudioSpectrum.bass;
                    return rest.drop > 0.5 && rest.speed > rest.fastest + 0.1;
                });
            } catch (e) { throw new Error("the bass back after a while: a push past its pace: " + seen); }
            t.wait(() => rest.drop < 0.05 && Math.abs(rest.speed - rest.fastest) < 0.03, "then its own pace while it holds");
            let most = 0;
            for (let i = 0; i < 10; i++) {
                AudioSpectrum.bass = 0.05;
                t.wait(100);
                most = Math.max(most, rest.drop);
                AudioSpectrum.bass = 0;
                t.wait(250);
                most = Math.max(most, rest.drop);
            }
            t.ok(most < 0.1, "the gaps between kicks are no absence: no push (" + most.toFixed(2) + ")");
            rest.playing = Qt.binding(() => MediaState.isPlaying);
            restore();
        },
        "what the island holds stays put while the island changes shape": function () {
            const pace = Motion.speedFactor;
            Motion.setSpeed(1.4);
            const { win, island, restore } = root.islandTest();
            t.wait(() => island.view === "rest");
            t.wait(400);
            island.open("panel", "");
            const view = win.main.current, card = win.main.body;
            const middles = new Set(), widths = new Set();
            t.wait(() => {
                middles.add(view.mapToItem(win.contentItem, view.width / 2, 0).x.toFixed(2));
                widths.add(card.width.toFixed(1));
                return widths.size > 4 && Math.abs(card.width - (win.main.contentWidth + 2 * win.main.padding)) < 0.01;
            }, "the panel opens, the card growing around it");
            t.eq([...middles], [middles.values().next().value], "its middle never moved, over " + widths.size + " widths");
            Motion.setSpeed(pace);
            restore();
        },
        "a slide back to the tab that still shows, while it was leaving, shows it again": function () {
            const pace = Motion.speedFactor;
            const { win, island, restore } = root.islandTest();
            Motion.setSpeed(6);
            island.open("panel", "");
            const panel = root.everything(win.contentItem).find(i => t.isType(i, "ControlPanel"));
            const body = root.everything(panel).find(i => i.objectName === "tabBody");
            t.wait(() => panel.opacity === 1 && body.opacity === 1 && win.main.body.height > 200 && !win.main.resizing);    // open: the wheel lands on it
            t.input.mouseWheel(panel, 40, 12, 0, -120);
            t.wait(() => island.tab === "inbox", "a slide down chooses the inbox");
            t.eq(panel.shownTab, "panel", "the control center is still leaving");
            t.input.mouseWheel(panel, 40, 12, 0, 120);
            t.ok(panel.scrubbing, "and a slide back up begins before it has gone");
            t.wait(() => island.tab === "panel", "back on the control center");
            t.wait(() => panel.shownTab === "panel" && body.opacity === 1, "which shows again, not left faded out");
            Motion.setSpeed(pace);
            restore();
        },
        "on a notch, a moment pops out like the launcher and the panel, and goes back in after": function () {
            const { win, island, restore } = root.islandTest({ island_shape: "notch" });
            t.wait(() => island.view === "rest");
            t.eq(win.main.notch, true, "at rest it sits in the notch");
            Moments.happened("volume", { value: 0.4, muted: false });
            t.eq(island.view, "moment");
            t.eq(win.main.notch, false, "a moment comes away from the edge");
            island.endMoment();
            t.wait(() => island.view === "rest");
            t.eq(win.main.notch, true, "and goes back into it");
            restore();
        },
        "a wallpaper clicked in the island slides to the middle of the row, the first and last too": function () {
            const { win, island, restore } = root.islandTest();
            island.open("panel", "wallpaper");
            const strip = root.everything(win.contentItem).find(i => t.isType(i, "WallpaperStrip"));
            t.wait(() => !strip.library.isRefreshing);
            const listWas = strip.library.wallpapersList;
            strip.library.wallpapersList = Array.from({ length: 12 }, (_, i) => ({ path: "/w/" + i + ".jpg", name: "w" + i, thumb: "" }));
            const row = root.everything(strip).find(i => t.isType(i, "QQuickListView"));
            t.wait(() => row.count === 13 && row.width > 0);
            const cardMiddle = i => row.originX + i * (strip.cardWidth + row.spacing) + strip.cardWidth / 2 - row.contentX;
            strip.centre(6);
            t.wait(() => Math.abs(cardMiddle(6) - row.width / 2) < 1, "the one clicked ends in the middle");
            t.eq(row.currentIndex, 6, "and is the keys' choice");
            strip.centre(0);
            t.wait(() => Math.abs(cardMiddle(0) - row.width / 2) < 1, "the first ends in the middle");
            strip.centre(11);
            t.wait(() => Math.abs(cardMiddle(11) - row.width / 2) < 1, "and so does the last");
            strip.centre(12);
            t.wait(() => Math.abs(cardMiddle(12) - row.width / 2) < 1, "and Find New after it");
            strip.library.wallpapersList = listWas;
            restore();
        },
        "the island's inbox: an empty inbox's words and its Do Not Disturb bell change with a fade, never at once": function () {
            const pace = Motion.speedFactor;
            const { win, island, restore } = root.islandTest();
            Motion.setSpeed(1.4);
            island.open("panel", "notifications");
            t.wait(() => t.find(win.contentItem, i => t.isType(i, "InboxPage")).length === 1);
            const inbox = t.find(win.contentItem, i => t.isType(i, "InboxPage"))[0];
            const dnd = Notifications.dnd;
            inbox.notes = [];
            const quiet = root.everything(inbox).find(i => i.objectName === "inboxQuiet");
            t.wait(() => quiet.opacity === 1, "the empty inbox says so");
            const words = quiet.children[0];
            const bell = root.everything(inbox).find(i => t.isType(i, "SwapText") && i !== words);
            const swapped = (item, to) => {
                let least = 1;
                t.wait(() => { least = Math.min(least, item.opacity); return item.text === to && item.opacity === 1; });
                return least;
            };
            Notifications.setDnd(!dnd);
            t.ok(swapped(words, !dnd ? "Do Not Disturb is on" : "No notifications") < 0.5, "its words fade out, and the new ones in");
            Notifications.setDnd(dnd);
            t.ok(swapped(bell, dnd ? "󰂛" : "󰂚") < 0.5, "the bell too");
            inbox.notes = [{ id: "n", summary: "One", body: "", appName: "Test", appIcon: "", image: "", actions: [], urgency: 1 }];
            let seen = [];
            t.wait(() => { seen.push(quiet.opacity); return !quiet.visible; });
            t.ok(seen.some(o => o > 0.05 && o < 0.95), "a notification coming in fades it out");
            inbox.notes = Qt.binding(() => Notifications.notificationList);
            Motion.setSpeed(pace);
            restore();
        },
        "on a laptop the island at rest has its battery: plain, the warning color running low, red when low, the accent and a bolt on the charger": function () {
            const device = BatteryState.device;
            const battery = (fraction, state) => ({ ready: true, isLaptopBattery: true, isPresent: true, percentage: fraction,
                                                    state: state, timeToEmpty: 0, timeToFull: 0 });
            const { win, island, restore } = root.islandTest();
            try {
                t.wait(() => island.view === "rest");
                const rest = t.find(win.contentItem, i => t.isType(i, "RestView"))[0];
                const icon = root.everything(rest).find(i => i.objectName === "restBattery"), bolt = root.everything(icon).find(i => i.objectName === "batteryBolt");
                BatteryState.device = null;
                t.ok(!icon.visible, "none without a battery");
                const without = rest.implicitWidth;
                BatteryState.device = battery(0.64, 2);
                t.ok(icon.visible && rest.implicitWidth > without + icon.width, "with one, the island makes room for it");
                t.wait(() => Math.abs(icon.fill - 0.64 * icon.room) < 0.1, "filled as far as the charge");
                t.ok(Qt.colorEqual(icon.tone, rest.fg) && !bolt.visible, "plain on battery");
                BatteryState.device = battery(0.25, 2);
                t.ok(Qt.colorEqual(icon.tone, rest.warning), "the warning color, running low");
                t.ok(!Qt.colorEqual(rest.warning, rest.urgent), "not yet red");
                BatteryState.device = battery(0.1, 2);
                t.ok(Qt.colorEqual(icon.tone, rest.urgent), "red when low");
                for (const state of [1, 4]) {
                    BatteryState.device = battery(0.5, state);
                    t.ok(Qt.colorEqual(icon.tone, rest.accent), "the accent on the charger, charging or full");
                    t.wait(() => bolt.visible, "with a bolt");
                }
            } finally {
                BatteryState.device = device;
                restore();
            }
        },
        "on a laptop the hover card has its battery beside the time": function () {
            const device = BatteryState.device;
            const battery = (fraction, state) => ({ ready: true, isLaptopBattery: true, isPresent: true, percentage: fraction,
                                                    state: state, timeToEmpty: 0, timeToFull: 0 });
            const { win, island, restore } = root.islandTest();
            t.wait(() => island.view === "rest");
            BatteryState.device = null;
            const card = root.everything(win.contentItem).find(i => t.isType(i, "HoverCard"));
            const row = root.everything(card).find(i => i.objectName === "hoverBattery");
            t.ok(!BatteryState.present && row.visible === false, "nothing beside the time without a battery");
            BatteryState.device = battery(0.64, 2);
            island.hovered = true;
            t.wait(() => island.view === "hover" && row.visible, "on a laptop, the battery beside the time");
            t.eq([row.children[0].text, row.children[1].text], ["󰁿", "64%"]);
            t.ok(row.children[1].font.pixelSize < 12, "small");
            BatteryState.device = battery(0.64, 1);
            t.wait(() => row.children[0].text === "󰂄" && Qt.colorEqual(row.children[0].color, card.accent), "a bolt on the charger");
            island.hovered = false;
            BatteryState.device = device;
            restore();
        },
        "the island never loads remote images a notification names: not as a moment, not in the inbox": function () {
            const { win, island, restore } = root.islandTest();
            t.wait(() => island.view === "rest");
            const u = Quickshell.env("HTTP");
            const img = n => "x <img src='" + u + "/" + n + ".png'>";
            t.run("gdbus", "call", "--session", "--dest", "org.freedesktop.Notifications", "--object-path", "/org/freedesktop/Notifications",
                  "--method", "org.freedesktop.Notifications.Notify", img("isle-app"), "0", u + "/isle-icon.png", img("isle-summary"),
                  "<b>bold</b> " + img("isle-body"), "['a', \"" + img("isle-action") + "\"]", "{'image-path': <'" + u + "/isle-hint.png'>}", "0");
            t.wait(() => island.moment !== null, "it comes as a moment");
            t.wait(700);
            island.open("panel", "notifications");
            t.wait(() => t.find(win.contentItem, i => t.isType(i, "InboxPage")).length === 1);
            t.wait(700);
            t.eq(t.read("http.log").split("\n").filter(l => l.includes("isle-")), [], "nothing fetched");
            Notifications.dismissAll();
            restore();
        },
        "the island's panel: a sideways slide goes through the tabs too, also over the wallpapers, which keep the up and down": function () {
            const { win, island, restore } = root.islandTest();
            let step = "opening";
            try {
                island.open("panel", "");
                const panel = t.find(win.contentItem, i => t.isType(i, "ControlPanel"))[0];
                t.wait(() => panel.shownTab === "panel");
                step = "first slide";
                const sideways = (x, y, dx) => panel.slide({ x: x, y: y, angleDelta: Qt.point(dx, 0) }, true);
                t.eq(Array.from(panel.data).filter(i => t.isType(i, "QQuickWheelHandler") && i.orientation === Qt.Horizontal && i.enabled).length, 1, "a handler for sideways slides");
                sideways(40, 12, -120);
                t.eq([panel.scrubbing, panel.scrubIndex], [true, 4], "a slide to the left picks the next tab");
                t.wait(() => island.tab === "inbox" && panel.shownTab === "inbox");
                step = "back";
                sideways(40, 12, 120);
                sideways(40, 12, 120);
                sideways(40, 12, 120);
                t.wait(() => island.tab === "wallpaper", "to the right, back to the wallpapers");
                t.wait(() => panel.shownTab === "wallpaper");
                step = "finding the row";
                t.wait(400);
                const row = t.find(panel, i => t.isType(i, "QQuickListView") && i.orientation === ListView.Horizontal)[0];
                if (!row) throw new Error("no wallpaper row");
                const middle = row.mapToItem(panel, row.width / 2, row.height / 2);
                const x = row.contentX;
                step = "up and down over the row";
                t.input.mouseWheel(panel, middle.x, middle.y, 0, -120);
                t.wait(500);
                t.eq([panel.scrubbing, island.tab], [false, "wallpaper"], "up and down over the pictures stay theirs");
                t.ok(row.contentX !== x || row.contentWidth <= row.width, "and scroll them");
                step = "sideways over the row";
                sideways(middle.x, middle.y, -120);
                t.ok(panel.scrubbing, "a sideways slide over them goes through the tabs");
                t.wait(() => island.tab === "media", "on to the music");
                island.close();
            } catch (e) {
                throw new Error(step + ": " + (e.message ?? e));
            } finally {
                restore();
            }
        },
        "the island's keys: Ctrl+Tab and Left and Right go through the tabs; on the control center the arrows bring a ring and move it, Space and Enter act, Escape steps back": function () {
            const { win, island, restore } = root.islandTest();
            const dndWas = Notifications.dnd;
            let step = "opening";
            try {
                island.open("panel", "");
                const panel = t.find(win.contentItem, i => t.isType(i, "ControlPanel"))[0];
                t.wait(() => panel.shownTab === "panel");
                t.wait(() => panel.Window.window !== null, "the panel in its window");
                panel.Window.window.requestActivate();
                t.wait(() => panel.Window.window.active, "the island has the keys");
                t.wait(() => panel.activeFocus, "the panel has them");
                const key = (k, mods) => t.input.keyClick(k, mods ?? Qt.NoModifier);
                step = "tabs";
                key(Qt.Key_Tab, Qt.ControlModifier);
                t.wait(() => island.tab === "inbox", "Ctrl+Tab: the next tab");
                key(Qt.Key_Left);
                t.wait(() => island.tab === "panel" && panel.shownTab === "panel", "Left: back");
                key(Qt.Key_Backtab, Qt.ControlModifier | Qt.ShiftModifier);
                t.wait(() => island.tab === "media", "Ctrl+Shift+Tab: the one before");
                key(Qt.Key_Right);
                t.wait(() => island.tab === "panel" && panel.shownTab === "panel", "Right: on");
                step = "the ring";
                t.eq(panel.keyStop, "", "no ring until asked");
                key(Qt.Key_Down);
                t.eq(panel.keyStop, "network", "Down brings it to the first tile");
                key(Qt.Key_Right);
                t.eq(panel.keyStop, "dnd", "the arrows move it");
                key(Qt.Key_Space);
                t.eq(Notifications.dnd, !dndWas, "Space switches");
                key(Qt.Key_Space);
                t.eq(Notifications.dnd, dndWas);
                key(Qt.Key_Down);
                key(Qt.Key_Down);
                t.eq(panel.keyStop, "brightness", "from a pair down to a level");
                key(Qt.Key_Down);
                t.eq(panel.keyStop, "audio");
                key(Qt.Key_Right);
                t.eq(panel.keyStop, "audio", "on a level Left and Right change it, the ring stays");
                key(Qt.Key_Up);
                key(Qt.Key_Up);
                key(Qt.Key_Up);
                key(Qt.Key_Up);
                t.eq(panel.keyStop, "settings", "up to Settings and Power");
                key(Qt.Key_Down);
                key(Qt.Key_Return);
                t.eq(island.page, "network", "Enter opens a tile's details");
                t.eq(panel.keyStop, "", "a detail has no ring");
                key(Qt.Key_Escape);
                t.eq([island.opened, island.page], ["panel", ""], "Escape goes back");
                key(Qt.Key_Down);
                t.eq(panel.keyStop, "network", "the keys still reach the panel");
                key(Qt.Key_Escape);
                t.eq([panel.keyStop, island.opened], ["", "panel"], "Escape takes the ring away first");
                step = "down past the last";
                key(Qt.Key_Up);
                const lowest = panel.stopRows[panel.stopRows.length - 1][0];
                t.eq(panel.keyStop, lowest, "Up brings the ring to the last control");
                key(Qt.Key_Down);
                t.eq([panel.keyStop, island.opened], ["", "panel"], "Down from it takes the ring away");
                key(Qt.Key_Left);
                t.wait(() => island.tab === "media" && panel.shownTab === "media", "and Left changes tabs again");
                key(Qt.Key_Right);
                t.wait(() => island.tab === "panel" && panel.shownTab === "panel");
                key(Qt.Key_Escape);
                t.eq(island.opened, "", "then closes");
            } catch (e) {
                throw new Error(step + ": " + (e.message ?? e));
            } finally {
                Notifications.setDnd(dndWas);
                island.close();
                restore();
            }
        },
        "the island's keys in the inbox and the music: a ring of their own, actions and dismissing, an app's menu, play and seek": function () {
            const { win, island, restore } = root.islandTest();
            let step = "opening";
            let inbox = null;
            try {
                island.open("panel", "notifications");
                const panel = t.find(win.contentItem, i => t.isType(i, "ControlPanel"))[0];
                t.wait(() => panel.shownTab === "inbox");
                inbox = t.find(win.contentItem, i => t.isType(i, "InboxPage"))[0];
                const did = [];
                const note = (summary, actions) => {
                    const n = { id: summary, summary: summary, body: "", appName: "Test", appIcon: "", image: "", urgency: 1, resident: true,
                                actions: (actions ?? []).map(a => ({ identifier: a, text: a === "default" ? "Open" : a, invoke: () => did.push(summary + " " + a) })),
                                dismiss: () => { did.push(summary + " dismissed"); inbox.notes = inbox.notes.filter(x => x !== n); } };
                    return n;
                };
                inbox.notes = [note("First", ["default"]), note("Second", ["Reply", "Later"])];
                t.wait(() => inbox.noteList.count === 2);
                t.wait(() => panel.Window.window !== null);
                panel.Window.window.requestActivate();
                t.wait(() => panel.Window.window.active && panel.activeFocus, "the island has the keys");
                const key = (k, mods) => t.input.keyClick(k, mods ?? Qt.NoModifier);
                step = "the inbox";
                key(Qt.Key_Down);
                t.eq(inbox.keyId, "note:0", "Down brings the ring to the first notification");
                key(Qt.Key_Return);
                t.eq(did, ["First default"], "Enter runs its own action");
                key(Qt.Key_Down);
                key(Qt.Key_Right);
                t.eq(inbox.keyId, "note:1:0", "Right goes to its actions");
                key(Qt.Key_Right);
                key(Qt.Key_Space);
                t.eq(did.slice(-1), ["Second Later"]);
                t.eq(island.tab, "inbox", "with a ring, Left and Right stay in the tab");
                key(Qt.Key_Up);
                key(Qt.Key_Delete);
                t.eq(did.slice(-1), ["First dismissed"], "Delete dismisses");
                t.wait(() => inbox.keyId === "note:0", "the ring stays where it was: " + inbox.keyId);
                key(Qt.Key_Up);
                t.eq(inbox.keyId, "clear", "up to the header");
                key(Qt.Key_Escape);
                t.eq([inbox.keyId, island.opened], ["", "panel"], "Escape takes the ring away first");
                key(Qt.Key_Up);
                t.eq(inbox.keyRow, inbox.keyRows.length - 1, "Up brings the ring to the last row");
                key(Qt.Key_Down);
                t.eq([inbox.keyId, island.tab], ["", "inbox"], "Down from it takes the ring away");
                key(Qt.Key_Left);
                t.wait(() => island.tab === "panel", "without one, Left goes to the tab before");
                step = "the tray's apps";
                island.tab = "inbox";
                t.wait(() => panel.shownTab === "inbox");
                inbox.host.trayApps = ["a", "b", "c"].map(n => ({ id: n, title: n, icon: "" }));
                key(Qt.Key_Up);
                key(Qt.Key_Right);
                t.eq(inbox.keyId, "app:1", "Right goes along the apps");
                const apps = root.everything(inbox).filter(i => i.keyed !== undefined && i.modelData?.title?.length === 1);
                t.eq([apps.length, apps.filter(a => a.keyed).length], [3, 1]);
                t.ok(apps.every(a => a.keyed || a.z < apps.find(b => b.keyed).z), "the ring lies over the apps beside it, which would cut its edge");
                inbox.host.trayApps = [];
                key(Qt.Key_Escape);
                step = "the tray's menu";
                island.tab = "inbox";
                t.wait(() => panel.shownTab === "inbox");
                let ran = 0;
                const app = { id: "an-app", title: "An app", icon: "", hasMenu: true,
                              menu: { children: [{ text: "Hide", enabled: false }, { text: "Quit", enabled: true, triggered: () => ran++ }] } };
                panel.trayItem = app;
                panel.trayMenu = true;
                t.wait(800);
                const menus = root.everything(inbox).filter(i => t.isType(i, "TrayMenu"));
                t.eq([panel.trayMenu, inbox.menuShown, inbox.visible, panel.shownTab, menus.length, menus.map(m => m.held.length + "/" + m.visible)],
                     [true, true, true, "inbox", 1, ["2/true"]], "an app's menu, in the inbox");
                const menu = t.find(inbox, i => t.isType(i, "TrayMenu"))[0];
                key(Qt.Key_Down);
                t.eq(menu.keyIndex, 1, "Down: the first entry that can be chosen");
                key(Qt.Key_Escape);
                t.wait(300);
                t.eq([panel.trayMenu, inbox.menuShown, island.opened, panel.page, panel.shownTab], [false, false, "panel", "", "inbox"], "Escape: back to the notifications");
                t.eq(island.opened, "panel", "not closed");
                panel.trayMenu = true;
                t.wait(800);
                const again = root.everything(inbox).filter(i => t.isType(i, "TrayMenu"));
                t.eq([panel.trayMenu, inbox.menuShown, again.length, again.map(m => m.held.length + "/" + m.keyIndex)], [true, true, 1, ["2/-1"]], "the menu again");
                key(Qt.Key_Down);
                key(Qt.Key_Return);
                t.eq(ran, 1, "Enter chooses it");
                t.wait(500);
                t.eq(island.opened, "", "and the island closes, as after a click");
                step = "music";
                island.open("panel", "media");
                t.wait(() => panel.shownTab === "media" && panel.opacity === 1);
                panel.Window.window.requestActivate();
                t.wait(() => panel.activeFocus, "the keys back");
                const media = t.find(win.contentItem, i => t.isType(i, "MediaCenter"))[0];
                key(Qt.Key_Down);
                t.eq(media.keyId, "toggle", "Down: the ring on play");
                key(Qt.Key_Right);
                t.eq(media.keyId, "next");
                key(Qt.Key_Left);
                key(Qt.Key_Left);
                t.eq(media.keyId, "previous");
                key(Qt.Key_Down);
                t.eq([media.keyId, island.opened], ["", "panel"], "Down from the buttons takes the ring away");
                key(Qt.Key_Down);
                t.eq(media.keyId, "toggle", "and brings it back");
                key(Qt.Key_Escape);
                t.eq(media.keyId, "");
                key(Qt.Key_Escape);
                t.eq(island.opened, "", "then closes");
            } catch (e) {
                throw new Error(step + ": " + (e.message ?? e));
            } finally {
                if (inbox) inbox.notes = Qt.binding(() => Notifications.notificationList);
                island.close();
                restore();
            }
        },
        "a track counts as new only once: not on pausing and playing again, not when its artist comes after its title": function () {
            let told = 0;
            let asked = null;
            const count = a => { told++; asked = a; };
            MediaState.trackChanged.connect(count);
            const was = [MediaState.lastTitle, MediaState.lastArtist];
            try {
                MediaState.lastTitle = "";
                MediaState.lastArtist = "";
                MediaState.heard("Song", "Band", true);
                t.eq(told, 1, "a new track");
                MediaState.heard("Song", "Band", false);
                MediaState.heard("Song", "", true);
                MediaState.heard("Song", "Band", true);
                t.eq(told, 1, "paused, and played again a piece at a time: the same track");
                MediaState.heard("Other", "", true);
                t.eq(told, 2, "another title is another track");
                MediaState.heard("Other", "Band", true);
                t.eq(told, 2, "its artist coming after: still the same");
                MediaState.heard("Other", "Choir", true);
                t.eq(told, 3, "the same title by someone else is new");
                MediaState.heard("", "", true);
                t.eq(told, 3, "nothing named, nothing told");
                for (const press of ["next", "previous", "togglePlaying"]) {
                    MediaState.askedAt = 0;
                    MediaState.heard("Before " + press, "Band", true);
                    t.eq(asked, false, "a track that comes by itself");
                    MediaState[press]();
                    MediaState.heard("After " + press, "Band", true);
                    t.eq(asked, true, press + ", pressed here");
                }
                MediaState.askedAt = Date.now() - 6000;
                MediaState.heard("Much later", "Band", true);
                t.eq(asked, false, "a while after, the next one is news again");
            } finally {
                MediaState.askedAt = 0;
                MediaState.trackChanged.disconnect(count);
                MediaState.lastTitle = was[0];
                MediaState.lastArtist = was[1];
            }
        },
        "closing, what it held stays where it was while it fades, on either edge": function () {
            for (const edge of ["top", "bottom"]) {
                const { win, island, restore } = root.islandTest({ island_edge: edge });
                const pace = Motion.speedFactor;
                try {
                    island.endMoment();
                    const all = root.everything(win.contentItem);
                    const kinds = { panel: "ControlPanel", launcher: "LauncherView", hover: "HoverCard" };
                    for (const what in kinds) {
                        const view = all.find(i => t.isType(i, kinds[what])), rest = all.find(i => t.isType(i, "RestView"));
                        const at = i => i.mapToItem(win.contentItem, 0, 0).y;
                        Motion.setSpeed(0);
                        if (what === "hover") island.hoverShown = true;
                        else island.open(what, "");
                        t.wait(() => !win.main.resizing && win.main.detach === win.main.detachTo && win.main.body.height > 60);
                        t.wait(100);
                        const before = at(view), out = edge === "top" ? -1 : 1;
                        Motion.setSpeed(1);
                        if (what === "hover") island.hoverShown = false;
                        else island.close();
                        t.ok(Math.abs(at(view) - before) < 0.5, edge + ", " + what + ": no jump as it starts: " + (at(view) - before));
                        let far = 0, back = 0, seen = [];
                        t.wait(() => {
                            if (view.visible && (what !== "hover" || !win.main.resizing || rest.opacity === 0)) {
                                const d = (at(view) - before) * out;
                                far = Math.max(far, d);
                                back = Math.min(back, d);
                            }
                            if (rest.opacity > 0.02) seen.push(at(rest));
                            return !win.main.resizing && rest.opacity === 1;
                        });
                        t.ok(back > -0.5 && far < 32, edge + ", " + what + ": it only leans toward the edge: " + back + ", " + far);
                        t.ok(Math.max(...seen) - Math.min(...seen) < 20, edge + ", " + what + ": the time comes in at its place: " + (Math.max(...seen) - Math.min(...seen)));
                    }
                } finally {
                    Motion.setSpeed(pace);
                    island.hoverShown = false;
                    restore();
                }
            }
        },
        "opened from the hover card, its clock goes on into the panel's, on either edge, and the header keeps to the edge as tabs change": function () {
            const pace = Motion.speedFactor;
            for (const edge of ["top", "bottom"]) {
                const { win, island, restore } = root.islandTest({ island_edge: edge });
                try {
                    island.endMoment();
                    Motion.setSpeed(0);
                    const all = root.everything(win.contentItem);
                    const panel = all.find(i => t.isType(i, "ControlPanel")), hover = all.find(i => t.isType(i, "HoverCard"));
                    const clock = root.everything(panel).find(i => i.objectName === "panelClock");
                    const header = root.everything(panel).find(i => i.objectName === "panelHeader");
                    const old = root.everything(hover).find(i => i.font?.pixelSize === hover.clock.size);
                    const spot = i => { const p = i.mapToItem(win.contentItem, 0, 0), q = i.mapToItem(win.contentItem, i.width, i.height); return [p.x, p.y, q.y - p.y]; };
                    const near = (a, b, by) => a.every((v, n) => Math.abs(v - b[n]) <= by);
                    island.hoverShown = true;
                    t.wait(() => !win.main.resizing && old.opacity === 1);
                    t.wait(100);
                    const from = spot(old);
                    Motion.setSpeed(2);
                    island.open("panel", "");
                    t.eq([clock.opacity, old.opacity], [1, 0], edge + ": one clock, not two");
                    t.ok(near(spot(clock), from, 1.5), edge + ": it starts where the hover card's was: " + from + " / " + spot(clock));
                    let faint = false, turned = 0, last = from[1], out = 0;
                    const card = win.main.body;
                    t.wait(() => {
                        const [, y, h] = spot(clock), top = card.mapToItem(win.contentItem, 0, 0).y;
                        if (clock.opacity < 1) faint = true;
                        if (y < top - 0.5 || y + h > top + card.height) out++;
                        if (edge === "bottom" && y > last + 0.5 && panel.ride < 1) turned++;
                        last = y;
                        return !win.main.resizing && panel.ride === 1;
                    });
                    t.eq([faint, out, turned], [false, 0, 0], edge + ": it never fades, leaves the island or turns back");
                    t.eq([panel.headerY, clock.scale, spot(clock)[0]], [0, 1, spot(header)[0]], edge + ": at home in the header");

                    for (const tab of ["media", "panel"]) {
                        island.tab = tab;
                        let off = 0;
                        t.wait(() => {
                            const inner = card.mapToItem(win.contentItem, 0, 0).y + (edge === "top" ? win.main.liftNow : 0);
                            off = Math.max(off, Math.abs(spot(header)[1] - inner - win.main.padding));
                            return panel.shownTab === tab && !win.main.resizing;
                        });
                        t.ok(off < 1.5, edge + ", to " + tab + ": the header stays with the edge: " + off);
                    }
                    // A wider tab chosen while it still opens: the header isn't outside the island
                    island.close();
                    t.wait(() => !win.main.resizing && win.main.body.height < 60);
                    island.open("panel", "");
                    t.wait(() => win.main.resizing);
                    island.tab = "wallpaper";
                    // from when that tab shows: before, the island is still growing to its first width
                    let outside = -999;
                    t.wait(() => {
                        if (panel.shownTab === "wallpaper") outside = Math.max(outside, card.mapToItem(win.contentItem, 0, 0).x - spot(clock)[0]);
                        return panel.shownTab === "wallpaper" && !win.main.resizing;
                    });
                    t.ok(outside <= 0, edge + ": inside the island on a tab chosen early: " + outside);
                } finally {
                    Motion.setSpeed(pace);
                    island.hoverShown = false;
                    restore();
                    t.wait(() => !win.main.resizing);
                }
            }
        },
        "each page of the open island arrives part by part and is whole after": function () {
            const { win, island, restore } = root.islandTest();
            const pace = Motion.speedFactor;
            const all = root.everything(win.contentItem);
            const panel = all.find(i => t.isType(i, "ControlPanel")), inbox = all.find(i => t.isType(i, "InboxPage"));
            const clockOf = i => Array.from(i.resources ?? []).concat(Array.from(i.children)).find(c => t.isType(c, "Arrival") && c.shown);
            const note = n => ({ id: "n" + n, summary: "N" + n, body: "b", appName: "T", appIcon: "", image: "", actions: [], urgency: 1 });
            try {
                island.endMoment();
                inbox.notes = [note(1), note(2), note(3)];
                Motion.setSpeed(1);
                for (const [what, detail, type] of [["panel", "", "ControlPanel"], ["wallpaper", "", "WallpaperStrip"], ["panel", "media", "MediaCenter"],
                                                    ["panel", "notifications", "InboxPage"], ["launcher", "", "LauncherView"]]) {
                    island.open(what, detail);
                    const page = all.find(i => t.isType(i, type)), clock = clockOf(page);
                    t.ok(clock && clock.t < 60, type + " starts from its beginning");
                    t.wait(() => clock.t > 60 && clock.t < 400);
                    t.wait(() => clock.t === clock.length, type + " ends");
                    island.close();
                    t.wait(() => !win.main.resizing);
                    t.eq(clock.t, clock.length, type + ": leaving, its parts stay");
                }
                island.open("panel", "notifications");
                const list = inbox.noteList, notes = [0, 1, 2].map(i => list.itemAtIndex(i)), down = i => notes[i].mapToItem(inbox, 0, 0).y;
                const inClock = clockOf(inbox);
                let first = false, under = false;
                t.wait(() => {
                    if (notes[0].opacity > notes[2].opacity + 0.2) first = true;
                    if (notes[2].opacity > 0.02 && down(2) < notes[2].y + list.mapToItem(inbox, 0, 0).y - 10) under = true;
                    return inClock.t === inClock.length;
                });
                t.ok(first && under, "the newest first, the others out from under it: " + first + " " + under);
                t.ok(notes.every((n, i) => n.opacity === 1 && n.scale === 1 && Math.abs(down(i) - n.y - list.mapToItem(inbox, 0, 0).y) < 0.5), "all in their places");
                island.tab = "theme";
                const themes = all.find(i => t.isType(i, "ThemeStrip"));
                t.wait(() => panel.shownTab === "theme");
                t.eq(clockOf(themes).led, 25, "another tab waits for nothing");
                t.wait(() => clockOf(themes).t === clockOf(themes).length);
            } finally {
                Motion.setSpeed(pace);
                inbox.notes = Qt.binding(() => Notifications.notificationList);
                restore();
            }
        },
        "dismissing a real notification: it goes under the one above with its words, the others and the island close the gap, and Clear All gathers them": function () {
            const pace = Motion.speedFactor;
            const { win, island, restore } = root.islandTest({ island_edge: "bottom" });
            const all = root.everything(win.contentItem), inbox = all.find(i => t.isType(i, "InboxPage"));
            const card = win.main.body, list = inbox.noteList;
            try {
                Motion.setSpeed(0);
                Notifications.dismissAll();
                for (const n of ["One", "Two", "Three"]) {
                    t.run("gdbus", "call", "--session", "--dest", "org.freedesktop.Notifications", "--object-path", "/org/freedesktop/Notifications",
                          "--method", "org.freedesktop.Notifications.Notify", "Test", "0", "", n, "Body of " + n, "[]", "{}", "0");
                    t.wait(() => Notifications.notificationList[0]?.summary === n, "sent: " + n);
                }
                island.endMoment();
                island.open("panel", "notifications");
                Motion.setSpeed(2);
                t.wait(() => inbox.folds && !win.main.resizing && list.count === 3, "open and still");
                const [newest, middle, oldest] = [0, 1, 2].map(i => list.itemAtIndex(i));
                const y = i => i.mapToItem(win.contentItem, 0, 0).y, full = card.height, stood = y(oldest);
                t.eq([middle.y - newest.y - newest.height, oldest.y - middle.y - middle.height], [8, 8], "a gap between the cards");
                t.eq([list.interactive, list.boundsBehavior], [false, Flickable.StopAtBounds], "a short list doesn't scroll, a long one stops at its ends");
                Notifications.dismiss(Notifications.notificationList[1]);
                let under = false, words = true, off = 0, heights = new Set(), moved = 0;
                t.wait(() => {
                    if (list.count === 2 && middle?.leaving) {
                        if (middle.there > 0.2 && middle.gone > 0.3 && middle.z < newest.z) under = true;
                        if (middle.there > 0.05 && !t.find(middle, i => i.text === "Two").length) words = false;
                    }
                    heights.add(Math.round(card.height));
                    moved = Math.max(moved, Math.abs(y(oldest) - stood));
                    off = Math.max(off, Math.abs(card.height - 2 * win.main.padding - win.main.contentHeight));
                    return card.height < full - 60 && !inbox.folding && !win.main.resizing;
                });
                t.eq([under, words, inbox.noteList.count], [true, true, 2], "under the newest, saying what it said");
                t.ok(heights.size > 5, "over several heights: " + heights.size);
                t.ok(moved < 2 && off < 1, "on the bottom edge the one below stands still, the island keeps to the list: " + moved + ", " + off);
                t.ok(list.itemAtIndex(0) === newest && list.itemAtIndex(1) === oldest, "the others are the same cards");

                Notifications.dismissAll();
                let gathered = false;
                const quiet = all.find(i => i.objectName === "inboxQuiet");
                let early = false;
                t.wait(() => {
                    if (oldest?.together && oldest.gone > 0.5 && oldest.there > 0) gathered = true;
                    if (quiet.opacity > 0.05 && newest?.there > 0.5) early = true;
                    return quiet.opacity === 1 && !inbox.folding && !win.main.resizing;
                });
                t.eq([gathered, early, list.count], [true, false, 0], "all gather first, then the empty inbox says so");
            } finally {
                Motion.setSpeed(pace);
                Notifications.dismissAll();
                restore();
            }
        },
        "a detail of the control center comes once the tiles have gone, and the tiles once it has": function () {
            const pace = Motion.speedFactor;
            const { win, island, restore } = root.islandTest();
            try {
                const panel = root.everything(win.contentItem).find(i => t.isType(i, "ControlPanel"));
                const body = root.everything(panel).find(i => i.objectName === "tabBody");
                Motion.setSpeed(0);
                island.open("panel", "");
                t.wait(() => !win.main.resizing && win.main.body.height > 200);
                Motion.setSpeed(2);
                for (const [from, to] of [["", "audio"], ["audio", "brightness"], ["brightness", ""]]) {
                    island.page = to;
                    t.eq(panel.shownPage, from, "not at once");
                    let low = 1;
                    t.wait(() => { low = Math.min(low, body.opacity); return panel.shownPage === to; });
                    t.ok(low < 0.4, from + " has gone first: " + low);
                    t.wait(() => body.opacity === 1 && !win.main.resizing);
                }
                island.page = "audio";
                t.wait(() => body.opacity < 0.8);
                island.page = "";
                let blink = false, last = body.opacity;
                t.wait(() => { if (body.opacity - last > 0.6) blink = true; last = body.opacity; return panel.shownPage === "" && last === 1; });
                t.ok(!blink, "changed back on the way, it fades back in");
            } finally {
                Motion.setSpeed(pace);
                restore();
            }
        },
        "searching: the apps that still match stay, the others go, and the island follows": function () {
            const pace = Motion.speedFactor;
            const { win, island, restore } = root.islandTest();
            try {
                Motion.setSpeed(0);
                launcherIpc.open();
                const view = root.everything(win.contentItem).find(i => t.isType(i, "LauncherView"));
                t.wait(() => view.results.length === 3 && !win.main.resizing);
                const rows = () => root.everything(view).filter(i => i.objectName === "launcherRow").map(i => i.parent);
                const named = n => rows().find(i => i.modelData?.name === n && i.index >= 0);
                t.wait(() => named("Files") && named("Terminal") && named("Editor"));
                const stays = named("Terminal"), goes = named("Files"), before = stays.mapToItem(view, 0, 0).y;
                Motion.setSpeed(3);
                view.query = "term";
                t.wait(() => view.folding);
                let least = 1, faded = false, back = 0, y = before;
                t.wait(() => {
                    least = Math.min(least, stays.opacity);
                    if (goes && goes.there > 0.05 && goes.there < 0.95) faded = true;
                    const now = stays.mapToItem(view, 0, 0).y;
                    back = Math.max(back, now - y);
                    y = now;
                    return !view.folding && !win.main.resizing && stays.spot === 0;
                });
                t.eq([least, faded, named("Terminal") === stays], [1, true, true], "the same row, never faded; the others fade");
                t.ok(back < 0.5, "it moves up to its place, once: " + back);
                view.query = "zzzz";
                t.wait(() => t.find(view, i => String(i.text ?? "").startsWith("No apps match")).length === 1 && !view.folding && !win.main.resizing);
                view.query = "e";
                t.wait(() => !view.folding && !win.main.resizing && view.results.every(a => named(a.name)?.there === 1), "and new ones come");
                t.eq(rows().filter(i => i.index >= 0 ? i.there < 1 || i.spot !== i.index : i.opacity > 0).length, 0, "all whole and in place");
                for (const q of ["a", "", "s", "te", "e", "x", ""]) { view.query = q; t.wait(40); }     // typed faster than it moves
                t.wait(() => !view.folding && !win.main.resizing && named("Editor")?.there === 1);
                launcherIpc.close();
                launcherIpc.open();
                t.wait(300);
                t.eq(rows().filter(i => i.index < 0 && i.opacity > 0).map(i => i.modelData?.name), [], "none that has gone stays in view");
            } finally {
                Motion.setSpeed(pace);
                launcherIpc.close();
                restore();
            }
        },
        "Power's buttons take no click before they can be seen, and all end whole": function () {
            const pace = Motion.speedFactor;
            const { win, island, restore } = root.islandTest();
            try {
                Motion.setSpeed(2);
                island.open("power", "");
                const view = root.everything(win.contentItem).find(i => t.isType(i, "PowerView"));
                const tiles = root.everything(view).filter(i => i.modelData?.asks !== undefined && i.armed !== undefined);
                t.eq(tiles.length, 4);
                t.ok(tiles.every(i => !i.enabled && i.opacity === 0), "none at first");
                let order = true;
                t.wait(() => { for (let i = 1; i < 4; i++) if (tiles[i].opacity > tiles[i - 1].opacity) order = false; return tiles.every(i => i.opacity === 1); });
                t.ok(order && tiles.every(i => i.enabled), "one after another, then all there");
                t.eq(view.armed, "", "and nothing asked");
            } finally {
                Motion.setSpeed(pace);
                restore();
            }
        },
        "in the island Settings is a card in its place: the island fades away first, and is back once Settings has gone": function () {
            const { win, island, restore } = root.islandTest();
            const real = win.settings;
            const asked = [];
            const fake = Qt.createQmlObject('import QtQuick; QtObject { property bool panelOut: false; property string screenName: ""; '
                + 'readonly property string panelScreen: panelOut ? screenName : ""; property var asked; property bool fails: false; '
                + 'function open(scr, tab) { asked.push(fails ? "failed" : "open"); if (fails) return; screenName = scr?.name ?? ""; panelOut = true; } '
                + 'function close() { asked.push("close"); panelOut = false; } }', root);
            fake.asked = asked;
            const canvas = root.everything(win.contentItem).find(i => i.objectName === "islandCanvas");
            Motion.setSpeed(1.4);
            try {
                win.settings = fake;
                t.eq(win.settingsArea, [Math.round(win.width / 2 - 300), win.margin, 600, 500], "centred where the island is, as big as one of its menus");
                island.open("panel", "");
                const panel = root.everything(win.contentItem).find(i => t.isType(i, "ControlPanel"));
                t.wait(() => canvas.opacity === 1 && panel.opacity === 1);
                panel.settingsRequested("");
                t.eq(island.opened, "", "the cog closes the island");
                t.eq(asked, [], "Settings isn't asked yet: everything fades first");
                t.ok(!canvas.enabled, "the island takes no clicks while it goes");
                t.wait(() => asked.length === 1, "then Settings comes");
                t.ok(canvas.opacity < 0.05, "by then the island has faded: " + canvas.opacity);
                t.wait(() => canvas.opacity === 0);
                t.ok(win.away, "away while Settings is out");
                island.endMoment();     // one showing would come in its place
                t.eq(island.view, "rest");
                // Its close button was clicked: the pointer is where that was
                t.input.mouseMove(canvas, win.width / 2 + 270, win.margin + 30);
                fake.close();
                t.input.mouseMove(canvas, win.width / 2 + 271, win.margin + 30);
                const body = win.main.body, rest = root.everything(win.contentItem).find(i => t.isType(i, "RestView"));
                const place = () => [body.x, body.y, body.width, body.height];
                t.eq([canvas.opacity, place()], [1, win.settingsArea], "closing, the island is Settings' card at once, under it");
                t.eq([body.radius, rest.opacity], [win.cornerR, 0], "with its corners, and empty");
                // a stutter just as it sets off: it still waits until it has landed
                const stutter = () => { const until = Date.now() + 500; while (Date.now() < until); };
                win.settingsHoldChanged.connect(stutter);
                let moved = false;
                t.wait(() => {
                    if (win.settingsHold && JSON.stringify(place()) !== JSON.stringify(win.settingsArea)) moved = true;
                    return !win.settingsHold;
                });
                win.settingsHoldChanged.disconnect(stutter);
                t.ok(!moved, "still so while Settings' pages fade");
                let least = 999, hover = false, seen = [];
                t.wait(() => {
                    least = Math.min(least, win.main.visibleHeight === win.restReach ? body.y + body.height : 999);
                    hover = hover || island.hovered || canvas.enabled && win.main.resizing;
                    if (!seen.includes(island.view)) seen.push(island.view);
                    return canvas.enabled && !win.main.resizing && rest.opacity === 1;
                }, "then it goes home");
                t.ok(body.y + body.height === win.restReach && body.radius === win.restReach / 2, "to its place at rest");
                t.ok(least < win.restReach - 2, "with the bounce: " + least);
                t.ok(!hover, "and takes no pointer on the way");
                t.wait(400);
                t.eq([seen, island.view], [["rest"], "rest"], "nor shows the hover card, the pointer left where the close button was");
                fake.open(win.screen, "");
                t.wait(() => canvas.opacity === 0);
                fake.close();
                fake.open(win.screen, "");
                t.ok(win.away && !win.settingsHold, "opened again at once, it goes away again");
                t.wait(() => canvas.opacity === 0);
                t.wait(900);
                t.eq(canvas.opacity, 0, "and stays away");
                fake.close();
                t.wait(() => canvas.enabled);
                island.open("launcher", "");
                fake.open(win.screen, "");
                t.eq(island.opened, "", "opened from elsewhere (the launcher): what showed closes");
                t.ok(win.away);
                fake.close();
                t.wait(() => !win.away);
                // A Settings that never comes out doesn't keep the island away
                fake.fails = true;
                win.settingsPatience = 600;
                panel.settingsRequested("");
                t.ok(win.away);
                t.wait(() => asked.includes("failed"));
                t.ok(win.away, "it waits a while for Settings");
                t.wait(() => !win.away, "then it's back on its own");
            } finally {
                Motion.setSpeed(1);
                win.settingsPatience = 5000;
                win.settings = real;
                fake.destroy();
                restore();
            }
        },
        "the island's wallpaper strip: depth by distance from the middle, the chosen card's faint outline and no name under it, hovering does nothing, and stepping keeps it in the middle": function () {
            const { win, island, restore } = root.islandTest();
            island.open("panel", "wallpaper");
            const strip = root.everything(win.contentItem).find(i => t.isType(i, "WallpaperStrip"));
            t.wait(() => strip.library.wallpapersList.length > 0 && !strip.library.isRefreshing);
            t.wait(300);
            const listWas = strip.library.wallpapersList;
            try {
                strip.library.wallpapersList = Array.from({ length: 7 }, (_, i) => ({ path: "/w/" + i + ".jpg", name: "w" + i, thumb: "" }));
                const row = root.everything(strip).find(i => t.isType(i, "QQuickListView"));
                t.wait(() => row.count === 8 && row.width > 0);
                const cardMiddle = i => row.originX + i * (strip.cardWidth + row.spacing) + strip.cardWidth / 2 - row.contentX;
                const card = idx => root.everything(row.contentItem).find(i => i.index === idx && typeof i.size === "number" && typeof i.ring === "number");
                const face = c => root.everything(c).find(i => t.isType(i, "QQuickRectangle") && i.width === strip.cardWidth);
                const near = (a, b) => Math.abs(a - b) < 0.01;
                const outline = c => root.everything(c).find(i => t.isType(i, "QQuickRectangle") && i.border.width === 2 && !Qt.colorEqual(i.border.color, strip.accent));
                const area = c => root.everything(c).find(i => t.isType(i, "QQuickMouseArea"));
                const caption = () => root.everything(strip).find(i => t.isType(i, "QQuickText") && i.y > row.y + row.height);

                strip.choose(2);
                t.wait(() => Math.abs(cardMiddle(2) - row.width / 2) < 1, "stepping puts the chosen card in the middle");
                t.wait(() => card(2) && near(face(card(2)).scale, 1) && near(card(2).light, 1), "the middle card is full size and full light");
                t.ok(near(face(card(1)).scale, 0.74) && near(face(card(3)).scale, 0.74), "its neighbours smaller: " + face(card(1)).scale);
                t.ok(near(face(card(0)).scale, 0.6) && near(face(card(4)).scale, 0.6), "and the next ones smaller still: " + face(card(0)).scale);
                t.ok(card(1).light < 0.6 && card(0).light < card(1).light, "and darker the further out");
                t.ok(card(2).z > card(1).z && card(1).z > card(0).z, "the middle one is drawn on top");
                const edge = (a, b) => face(card(b)).mapToItem(row, 0, 0).x - face(card(a)).mapToItem(row, face(card(a)).width, 0).x;
                t.ok([edge(0, 1), edge(1, 2), edge(2, 3), edge(3, 4)].every(g => g > 4 && g < 16), "the smaller cards close in: gaps near the row's 14, never overlapping: " + [edge(0, 1), edge(1, 2), edge(2, 3), edge(3, 4)].map(Math.round));
                t.wait(() => Math.abs(outline(card(2)).opacity - 1) < 0.01, "and shows its faint outline");
                t.eq(caption(), undefined, "no name under the row");
                t.wait(() => Math.abs(outline(card(1)).opacity) < 0.01, "another card has no outline");
                t.eq(area(card(1)).hoverEnabled, false, "hovering does nothing");

                strip.choose(3);
                t.wait(() => Math.abs(cardMiddle(3) - row.width / 2) < 1, "stepping right slides the whole row one card");
                t.wait(() => card(3) && near(face(card(3)).scale, 1) && near(face(card(2)).scale, 0.74), "moving the choice moves the depth");
                t.wait(() => Math.abs(outline(card(3)).opacity - 1) < 0.01 && Math.abs(outline(card(2)).opacity) < 0.01, "and the outline");
                t.wait(Motion.durNormal + 200);   // the slide's spring has settled, so it can't pull the row back
                row.contentX = row.contentX - row.slot / 2;
                t.ok(near(face(card(2)).scale, face(card(3)).scale) && face(card(2)).scale < 1 && face(card(2)).scale > 0.74,
                    "halfway between two, both are in between: the depth follows the row as it moves");
            } finally {
                strip.library.wallpapersList = listWas;
                restore();
            }
        },
        "the island's wallpapers: Up steps forward through the pictures and Down back, Left and Right change tabs as everywhere": function () {
            const { win, island, restore } = root.islandTest();
            let step = "opening";
            const strip = () => root.everything(win.contentItem).find(i => t.isType(i, "WallpaperStrip"));
            let listWas = null;
            try {
                island.open("wallpaper", "");
                const panel = t.find(win.contentItem, i => t.isType(i, "ControlPanel"))[0];
                t.wait(() => panel.shownTab === "wallpaper" && strip());
                t.wait(() => !strip().library.isRefreshing);
                listWas = strip().library.wallpapersList;
                strip().library.wallpapersList = Array.from({ length: 6 }, (_, i) => ({ path: "/w/" + i + ".jpg", name: "w" + i, thumb: "" }));
                const row = root.everything(strip()).find(i => t.isType(i, "QQuickListView"));
                t.wait(() => row.count === 7 && row.width > 0);
                panel.Window.window.requestActivate();
                t.wait(() => panel.Window.window.active, "the island has the keys");
                strip().choose(2);
                row.forceActiveFocus();
                t.wait(() => row.activeFocus, "the pictures have them");
                const key = k => t.input.keyClick(k, Qt.NoModifier);
                step = "up and down";
                key(Qt.Key_Up);
                t.wait(() => row.currentIndex === 3, "Up: the next picture");
                key(Qt.Key_Down);
                key(Qt.Key_Down);
                t.wait(() => row.currentIndex === 1, "Down: the ones before");
                t.eq(island.tab, "wallpaper", "and the tab stays");
                step = "left and right";
                key(Qt.Key_Left);
                t.wait(() => island.tab === "theme", "Left: the tab before, the themes");
                t.eq(row.currentIndex, 1, "with the pictures left where they were");
            } catch (e) {
                throw new Error(step + ": " + (e.message ?? e));
            } finally {
                if (listWas !== null) strip().library.wallpapersList = listWas;
                restore();
            }
        },
        "the island's themes: a row like the wallpapers', typing searches after a pause, Up and Down step, Enter applies one at a time": function () {
            const { win, island, restore } = root.islandTest();
            let step = "opening";
            let strip = null;
            try {
                island.open("panel", "");
                const panel = t.find(win.contentItem, i => t.isType(i, "ControlPanel"))[0];
                t.wait(() => panel.shownTab === "panel");
                island.tab = "theme";
                t.wait(() => panel.shownTab === "theme", "the themes are a tab");
                t.eq(panel.tabs[0], "theme", "the first, left of the wallpapers");
                strip = root.everything(win.contentItem).find(i => t.isType(i, "ThemeStrip"));
                const row = root.everything(strip).find(i => t.isType(i, "QQuickListView"));
                t.wait(() => strip.all.length === 18 && row.count === 18 && row.width > 0, "all 18 themes");
                const count = () => root.everything(strip).find(i => t.isType(i, "FadeText"));
                t.wait(() => count().text === "18 themes" && count().opacity === 1);
                const cardMiddle = i => row.originX + i * (strip.cardWidth + row.spacing) + strip.cardWidth / 2 - row.contentX;
                t.ok(Math.abs(cardMiddle(row.currentIndex) - row.width / 2) < 1, "the one in use in the middle");
                const card = idx => root.everything(row.contentItem).find(i => i.index === idx && typeof i.size === "number");

                step = "keys";
                panel.Window.window.requestActivate();
                t.wait(() => panel.Window.window.active, "the island has the keys");
                row.forceActiveFocus();
                t.wait(() => row.activeFocus);
                strip.centre(5);
                t.wait(() => Math.abs(cardMiddle(5) - row.width / 2) < 1);
                const key = (k, text) => t.input.keyClick(k, Qt.NoModifier, text);
                key(Qt.Key_Up);
                t.wait(() => row.currentIndex === 6, "Up: the next theme");
                key(Qt.Key_Down);
                key(Qt.Key_Down);
                t.wait(() => row.currentIndex === 4, "Down: back");

                step = "searching";
                const want = strip.all.filter(x => x.name.toLowerCase().includes("no")).map(x => x.id);
                t.ok(want.length > 0 && want.length < 18, "the test's search matches some: " + want);
                key(Qt.Key_N, "n");
                key(Qt.Key_O, "o");
                t.eq([strip.query, row.count], ["no", 18], "what is typed shows at once; the row waits");
                t.wait(150);
                t.eq(row.count, 18, "still waiting while typing could go on");
                t.wait(() => row.count === want.length, "after a pause, only the matches");
                t.eq(strip.list.map(x => x.id), want);
                t.wait(() => count().text === want.length + " of 18" && count().opacity === 1, "and how many");
                t.ok(Math.abs(cardMiddle(row.currentIndex) - row.width / 2) < 1, "one of them in the middle");
                key(Qt.Key_Z, "z");
                key(Qt.Key_Z, "z");
                t.wait(() => row.count === 0, "nothing matches");
                t.ok(root.everything(strip).some(i => t.isType(i, "QQuickText") && i.visible && i.text === "No theme is called “nozz”"), "and it says so");
                key(Qt.Key_Backspace);
                key(Qt.Key_Backspace);
                t.wait(() => row.count === want.length, "Backspace takes letters away");
                key(Qt.Key_Escape);
                t.eq(strip.query, "", "Escape clears the search first");
                t.wait(() => row.count === 18);
                t.ok(island.opened !== "", "and keeps the island open");

                step = "applying";
                strip.centre(3);
                t.wait(() => Math.abs(cardMiddle(3) - row.width / 2) < 1);
                const id = strip.list[3].id;
                key(Qt.Key_Return);
                t.wait(() => t.calls("python3").some(c => c.endsWith("apply.py --theme " + id)), "Enter applies it");
                t.eq(strip.inUse, id, "and it is ringed at once");
                t.wait(() => card(3).ring === 1);
                strip.asked = "";
                strip.apply("slow-a");
                t.wait(() => t.calls("python3").some(c => c.includes("--theme slow-a")));
                strip.apply("slow-b");
                strip.apply("slow-c");
                t.eq(strip.inUse, "slow-c", "the newest shows as in use while it waits");
                t.wait(() => !strip.applying);
                t.eq(t.calls().filter(c => /^(applied|killed) /.test(c)).map(c => c.split(" ").pop()), ["slow-a", "slow-c"],
                    "one at a time, nothing cut short, only the newest waiting");

                step = "a failed apply";
                strip.apply("x--fail");
                t.wait(() => !strip.applying && strip.error !== "");
                t.eq(strip.error, "Couldn't apply the theme", "said in plain words, not apply.py's message");
                t.wait(() => count().text === "Couldn't apply the theme" && count().opacity === 1, "where the count was");
                t.eq(strip.inUse, strip.theme.theme ?? "", "and the ring goes back to the theme in use");

                step = "tabs";
                key(Qt.Key_Right);
                t.wait(() => island.tab === "wallpaper", "Right: on to the wallpapers");
            } catch (e) {
                throw new Error(step + ": " + (e.message ?? e));
            } finally {
                if (strip) strip.asked = "";
                restore();
            }
        },
        "the island's wallpapers: with collections it starts at them, one opens and Escape goes back, then closes": function () {
            const { win, island, restore } = root.islandTest();
            let strip = null, listWas = null, step = "opening";
            const put = all => t.run("sh", "-c", 'mkdir -p "$HOME/.config/dotfiles" && printf %s "$1" > "$HOME/.config/dotfiles/c.new" && mv "$HOME/.config/dotfiles/c.new" "$HOME/.config/dotfiles/wallpaper-collections.json"',
                                       "sh", JSON.stringify({ collections: all }));
            try {
                put([{ name: "Space", pictures: ["3.jpg", "gone.jpg", "1.jpg"] }, { name: "Quiet", pictures: ["2.jpg"] }, { name: "Bare", pictures: [] }]);
                t.wait(() => t.read(".config/dotfiles/wallpaper-collections.json").includes("Bare"));
                island.open("wallpaper", "");
                strip = root.everything(win.contentItem).find(i => t.isType(i, "WallpaperStrip"));
                t.wait(() => strip && !strip.library.isRefreshing && strip.collections.list.length === 3);
                listWas = strip.library.wallpapersList;
                strip.library.wallpapersList = Array.from({ length: 5 }, (_, i) => ({ path: "/w/" + i + ".jpg", name: "w" + i, thumb: "" }));
                strip.library.optimisticPath = "/w/2.jpg";
                const row = strip.wheelRow;
                const card = idx => root.everything(row.contentItem).find(i => i.index === idx && typeof i.size === "number");
                const stack = idx => root.everything(card(idx)).find(i => t.isType(i, "CollectionStack"));
                const says = text => root.everything(strip).some(i => t.isType(i, "QQuickText") && i.visible && i.text === text);
                const settled = () => t.wait(() => !strip.turning && strip.away === 0);
                const key = k => t.input.keyClick(k, Qt.NoModifier);
                t.ok(strip.choosing);
                t.wait(() => row.count === 5, "All, the three, and Find New");
                t.wait(() => stack(0) && stack(1));
                t.eq([stack(0).name, stack(0).pictures.length, stack(1).name, stack(1).pictures.map(p => p.path)], ["All", 5, "Space", ["/w/3.jpg", "/w/1.jpg"]], "what is gone isn't counted");
                t.ok(says("3 collections"));
                strip.home();
                t.eq(row.currentIndex, 2, "on the one that holds the wallpaper in use");
                step = "going in";
                strip.Window.window.requestActivate();
                row.forceActiveFocus();
                t.wait(() => row.activeFocus);
                key(Qt.Key_Down);
                t.eq(row.currentIndex, 1);
                key(Qt.Key_Return);
                settled();
                t.eq([strip.inside, strip.name, strip.list.map(w => w.path)], [true, "Space", ["/w/3.jpg", "/w/1.jpg"]]);
                t.wait(() => row.count === 2, "its pictures, without Find New");
                t.ok(says("Space") && says("2") && !says("Wallpaper"));
                t.eq(strip.library.optimisticPath, "/w/2.jpg", "going in changes nothing on the desktop");
                step = "rotating";
                t.ok(says("Change every day") && !says("Every day"));
                const turns = root.everything(strip).find(i => i.objectName === "turns");
                t.click(turns);
                t.ok(strip.collections.rotates === "Space" && says("Every day"), "on, from here");
                t.click(turns);
                t.ok(strip.collections.rotates === null && says("Change every day"), "and off");
                t.wait(() => !strip.collections.busy);
                step = "picking";
                strip.pick(1);
                t.eq(strip.library.activePath, "/w/1.jpg");
                step = "going back";
                key(Qt.Key_Escape);
                settled();
                t.ok(strip.choosing && island.opened === "panel", "back to the collections, still open");
                t.eq(row.currentIndex, 1, "on the one left");
                step = "the way back with the pointer";
                strip.enter(0);
                settled();
                t.eq([strip.name, row.count], ["", 5], "All of them");
                t.clickText(strip, "All");
                settled();
                t.ok(strip.choosing);
                step = "an empty one";
                strip.enter(3);
                settled();
                t.ok(says("Nothing in it. The folder on a wallpaper in Settings puts it here"));
                strip.pick(0);
                step = "deleted meanwhile";
                put([{ name: "Space", pictures: ["1.jpg"] }]);
                t.wait(() => strip.collections.list.length === 1);
                t.ok(strip.choosing, "back at the collections");
                step = "closing";
                row.forceActiveFocus();
                key(Qt.Key_Escape);
                t.eq(island.opened, "", "nothing to go back to: it closes");
                step = "opening again";
                island.open("wallpaper", "");
                t.wait(() => strip.active);
                t.ok(strip.choosing);
                step = "without any";
                put([]);
                t.wait(() => !strip.sorted);
                t.wait(() => !strip.library.isRefreshing);
                const all = strip.library.wallpapersList.length;    // read from the folder again by now
                t.wait(() => row.count === all + 1, "the pictures at once, and Find New");
                t.ok(says("Wallpaper") && says(all + " downloaded"));
            } catch (e) {
                throw new Error(step + ": " + (e.message ?? e));
            } finally {
                put([]);
                if (strip && listWas !== null) {
                    t.wait(() => !strip.library.changing);
                    strip.library.optimisticPath = "";
                    strip.library.wallpapersList = listWas;
                    t.wait(() => !strip.sorted);
                }
                restore();
            }
        },
        "the island's colors by meaning: the accent for its music line and your workspace in the ring; the support color for a level's fill; the selection color for the launcher's selected tile": function () {
            const { win, island, restore } = root.islandTest();
            try {
                const rest = root.everything(win.contentItem).find(i => t.isType(i, "RestView"));
                t.ok(rest, "the rest view");
                t.ok(Qt.colorEqual(rest.accent, rest.theme.accent ?? Defaults.accent), "the accent: " + rest.accent);
                Moments.happened("volume", { value: 0.4, muted: false });
                t.wait(() => root.everything(win.contentItem).some(i => t.isType(i, "MomentView") && i.visible), "a level shows");
                const view = root.everything(win.contentItem).find(i => t.isType(i, "MomentView"));
                const themeWas = view.theme;
                view.theme = Object.assign({}, themeWas, { support_color: "#ff00aa", accent: "#00aaff" });
                try {
                    t.wait(() => root.everything(view).find(i => t.isType(i, "QQuickRectangle") && i.width > 0 && i.color.toString() === "#ff00aa"), "a level's fill is an amount: the support color, not the accent");
                } finally {
                    view.theme = Qt.binding(() => win.themeData);   // as IslandWindow binds it
                }
                island.open("launcher", "");
                const launcher = root.everything(win.contentItem).find(i => t.isType(i, "LauncherView"));
                t.wait(() => root.everything(launcher).some(i => t.isType(i, "AppIconTile")), "the launcher's apps");
                launcher.theme = Object.assign({}, win.themeData, { selection_bg: "#ff00aa" });
                try {
                    const tile = root.everything(launcher).find(i => t.isType(i, "AppIconTile"));
                    t.eq(tile.selectionColor.toString(), "#ff00aa", "the launcher's selected tile: the theme's selection color");
                } finally {
                    launcher.theme = Qt.binding(() => win.themeData);   // as IslandWindow binds it
                }
            } finally {
                restore();
            }
        },
        "on a laptop's battery the music line and its analyzer wait for the charger": function () {
            const device = BatteryState.device;
            const battery = state => ({ ready: true, isLaptopBattery: true, isPresent: true, percentage: 0.6,
                                        state: state, timeToEmpty: 0, timeToFull: 0 });
            const { win, island, restore } = root.islandTest();
            t.wait(() => island.view === "rest");
            const rest = root.everything(win.contentItem).find(i => t.isType(i, "RestView"));
            const line = root.everything(rest).find(i => i.objectName === "restLine");
            try {
                t.wait(1200);   // a restart left from a case above would land here
                BatteryState.device = battery(2);   // running on the battery
                rest.playing = true;
                const n = root.spectrumCalls().length;
                AudioSpectrum.playing = true;
                t.wait(1200);
                t.eq([root.spectrumCalls().length, AudioSpectrum.running], [n, false], "on the battery nothing listens");
                t.wait(() => !line.visible && rest.room === 0, "and the time takes no room for a line");
                BatteryState.device = battery(1);   // on the charger
                t.wait(() => AudioSpectrum.running && line.visible && line.opacity > 0, "on the charger: listening, and the line back");
                t.eq(root.spectrumCalls().length, n + 1, "started once");
                BatteryState.device = null;
                t.wait(500);
                t.ok(AudioSpectrum.running && line.visible, "without a battery, as before");
            } finally {
                AudioSpectrum.playing = false;
                BatteryState.device = device;
                rest.playing = Qt.binding(() => MediaState.isPlaying);
                restore();
            }
        },
        "the terminal's cursor: solid on a laptop's battery, fading on the charger, untouched without a battery": function () {
            const device = BatteryState.device;
            const battery = state => ({ ready: true, isLaptopBattery: true, isPresent: true, percentage: 0.6,
                                        state: state, timeToEmpty: 0, timeToFull: 0 });
            const conf = () => t.read(".cache/theme/kitty-cursor.conf");
            const reloads = () => t.calls("pkill").filter(c => c.endsWith(" kitty")).length;
            try {
                BatteryState.device = battery(1);   // a case above may have left it on the battery
                t.wait(1200);
                t.ok(!conf().startsWith("cursor_blink"), "the fade on the charger");
                const n = reloads();
                BatteryState.device = battery(2);
                t.wait(() => conf().trim() === "cursor_blink_interval 0", "solid on the battery");
                t.wait(() => reloads() === n + 1, "and kitty told once");
                BatteryState.device = battery(1);
                t.wait(() => conf().startsWith("#") && reloads() === n + 2, "the fade back on the charger");
                BatteryState.device = null;
                t.wait(1200);
                t.eq(reloads(), n + 2, "nothing more once the battery is gone");
            } finally {
                BatteryState.device = device;
            }
        },
        "the launcher's card glides from row to row, and the list follows it": function () {
            const { win, island, restore } = root.islandTest();
            const apps = LauncherModel.apps;
            launcherIpc.open();
            t.eq(island.opened, "launcher");
            const view = root.everything(win.contentItem).find(i => t.isType(i, "LauncherView"));
            t.wait(() => view.results.length === 3);
            try {
                LauncherModel.apps = Array.from({ length: 20 }, (_, i) => apps[i % 3]);   // real entries: Qt can crash on a list that changes to plain objects
                t.wait(() => view.results.length === 20);
                t.wait(100);
                const card = root.everything(view).find(i => i.objectName === "launcherCard"), frame = card.parent;
                const rows = () => root.everything(frame).filter(i => i.objectName === "launcherRow" && i.parent.visible && i.parent.index >= 0);
                const chosen = () => rows().find(i => i.parent.index === view.selected);
                const top = i => i.mapToItem(frame, 0, 0).y;
                const settled = what => {
                    t.wait(() => view.at === view.selected && chosen() && Math.abs(top(chosen()) - card.y) < 0.01, what);
                    t.eq([chosen().height, card.height], [46, 46], what + ": its row is open");
                    t.ok(card.y >= 0 && card.y + card.height <= frame.height, what + ": in view, at " + card.y);
                    const shown = rows().filter(i => top(i) > -46 && top(i) < frame.height).sort((a, b) => top(a) - top(b));
                    for (let i = 1; i < shown.length; i++)
                        t.ok(Math.abs(top(shown[i]) - top(shown[i - 1]) - shown[i - 1].height - 2) < 0.01, what + ": the rows keep their gaps");
                };
                settled("opened");
                for (let i = 1; i < 20; i++) { view.move(1); settled("down to " + i); }
                t.eq(card.y + card.height, frame.height, "the last one ends the list");
                view.move(1);
                settled("round to the first");
                t.eq(card.y, 0);
                view.move(-1);
                settled("back round to the last");
                for (let i = 18; i >= 0; i--) { view.move(-1); settled("up to " + i); }

                Motion.setSpeed(3);
                view.move(1);
                t.wait(() => view.at > 0.05 && view.at < 0.95, "between two rows on the way");
                const near = rows().filter(i => i.parent.index < 2);
                t.ok(Math.abs(near[0].height + near[1].height - 76) < 0.01 && near.every(i => i.height > 30 && i.height < 46), "one closes as the next opens");
                t.wait(() => view.at === 1);
            } finally {
                Motion.setSpeed(0);
                LauncherModel.apps = apps;
                restore();
            }
        },
        "the island's hover card: the coming days, and a song with its buttons or else the app in front with the workspaces": function () {
            const { win, island, restore } = root.islandTest();
            const card = root.everything(win.contentItem).find(i => t.isType(i, "HoverCard"));
            const song = card.song, workspaces = Niri.workspaces, apps = Niri.apps;
            const all = (from, name) => root.everything(from).filter(i => i.objectName === name);
            const side = name => all(card, name)[0];
            try {
                const strip = root.everything(card).find(i => t.isType(i, "DayStrip"));
                strip.today = new Date(2026, 11, 29, 23, 59);
                t.eq(all(strip, "dayNumber").map(i => i.text), ["29", "30", "31", "1", "2", "3", "4"], "over the end of a year");
                t.eq(all(strip, "dayName").map(i => i.text), ["Tue", "W", "T", "F", "S", "S", "M"]);

                Niri._handle({ WorkspacesChanged: { workspaces: [
                    { id: 1, idx: 1, name: null, output: card.screenName, is_active: false, active_window_id: 7 },
                    { id: 2, idx: 2, name: null, output: card.screenName, is_active: true, active_window_id: 8 }] } });
                Niri._handle({ WindowsChanged: { windows: [{ id: 7, app_id: "org.test.Other" }, { id: 8, app_id: "org.test.Painter" }] } });
                card.song = false;
                island.hovered = true;
                t.wait(() => island.view === "hover" && side("hoverApp").shown === 1);
                const words = name => ["hoverTitle", "hoverLine"].map(n => all(side(name), n)[0].text);
                t.wait(() => words("hoverApp").join() === "Painter,Workspace 2", "the app in front on this screen");
                t.eq([side("hoverSong").visible, root.everything(side("hoverApp")).filter(i => t.isType(i, "IslandDots")).length], [false, 1]);
                Niri._handle({ WindowOpenedOrChanged: { window: { id: 9, app_id: "org.test.Later" } } });
                Niri._handle({ WorkspaceActiveWindowChanged: { workspace_id: 2, active_window_id: 9 } });
                t.wait(() => words("hoverApp")[0] === "Later", "another one comes to the front");
                const icon = side("hoverIcon"), named = () => root.everything(icon).find(i => t.isType(i, "AppIconTile")).name;
                t.wait(() => named() === "Later", "with its icon");
                Motion.setSpeed(1.4);
                let least = 1, early = false;
                Niri._handle({ WorkspaceActiveWindowChanged: { workspace_id: 2, active_window_id: 7 } });
                t.wait(() => {
                    least = Math.min(least, icon.opacity);
                    if (named() === "Other" && least > 0.3) early = true;
                    return named() === "Other" && icon.opacity === 1;
                }, "the icon goes, and the next comes");
                t.ok(least < 0.3 && !early, "faded out before it changed: " + least);
                Motion.setSpeed(0);
                Niri._handle({ WindowClosed: { id: 9 } });
                Niri._handle({ WorkspaceActiveWindowChanged: { workspace_id: 2, active_window_id: null } });
                t.wait(() => words("hoverApp")[0] === "Nothing open", "and none is left");
                t.eq(Object.keys(Niri.apps), ["7", "8"], "a closed window is forgotten");

                card.song = true;
                t.wait(() => side("hoverSong").shown === 1 && !side("hoverApp").visible, "a song takes the side");
                t.eq(["media-previous", "media-toggle", "media-next"].map(n => all(side("hoverSong"), n).length), [1, 1, 1]);
                const middle = all(side("hoverSong"), "media-toggle")[0].mapToItem(card, 14, 14);
                t.input.mouseClick(card, middle.x, middle.y);
                t.wait(100);
                t.eq(island.opened, "", "its buttons don't open the media center");
                const cover = root.everything(side("hoverSong")).find(i => t.isType(i, "RoundedPicture")).mapToItem(card, 36, 36);
                t.input.mouseClick(card, cover.x, cover.y);
                t.wait(() => island.opened === "panel" && island.tab === "media", "a click on the cover does");
            } finally {
                Motion.setSpeed(0);
                island.hovered = false;
                card.song = Qt.binding(() => MediaState.hasMedia && MediaState.title !== "");
                Niri.workspaces = workspaces;
                Niri.apps = apps;
                restore();
            }
        },
        "another track passes: sideways in the media center, up and down in the hover card with its words, back the other way": function () {
            const { win, island, restore } = root.islandTest();
            const every = root.everything(win.contentItem);
            const media = every.find(i => t.isType(i, "MediaCenter")), card = every.find(i => t.isType(i, "HoverCard"));
            const song = every.find(i => i.objectName === "hoverSong");
            const inside = (from, name) => root.everything(from).find(i => i.objectName === name);
            const png = 'printf %s iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg== | base64 -d >"$1"';
            const path = n => Quickshell.env("HOME") + "/passing-" + n + ".png";
            const names = ["One", "Two", "Three"];
            // Changes the track and watches the way: [the old cover, the new one, the old title, the new one], each -1, 0 or 1
            const pass = (cover, title, next, change) => {
                const old = cover.here, was = title.text, way = [0, 0, 0, 0];
                let together = false;
                const saw = (n, at) => { if (Math.abs(at) > 0.01) way[n] = Math.sign(at); };
                change();
                t.eq(title.text, was, "not at once");
                t.wait(() => {
                    if (cover.here !== old) {
                        saw(0, old[cover.axis]);
                        saw(1, cover.here[cover.axis]);
                        if (old.opacity > 0.05 && old.opacity < 1 && cover.here.opacity > 0.05) together = true;
                    }
                    saw(title.text === was ? 2 : 3, title.transform[0].y);
                    return title.text === next && cover.here !== old && cover.here.opacity === 1 && old.opacity === 0
                        && cover.here[cover.axis] === 0 && title.opacity === 1 && title.transform[0].y === 0;
                }, "to " + next);
                t.ok(together, "the old cover is still leaving as the new one comes");
                return way;
            };
            try {
                for (const n of names)
                    t.run("sh", "-c", png, "sh", path(n));
                t.wait(() => names.every(n => t.read("passing-" + n + ".png") !== ""));
                const track = n => ({ trackTitle: n, trackArtist: "Band", trackArtUrl: "file://" + path(n) });
                const cover = inside(media, "mediaCover"), title = inside(media, "mediaTitle");
                media.player = track("One");
                island.open("panel", "media");
                t.wait(() => media.active && title.text === "One" && cover.shown.endsWith("One.png") && cover.here.opacity === 1);
                cover.limit = 60000;        // so only a loaded picture lets it go on
                Motion.setSpeed(1.4);
                MediaState.turned(false);
                t.eq(pass(cover, title, "Two", () => media.player = track("Two")), [-1, 1, 1, -1], "the next comes from the right, its words from above");
                MediaState.turned(true);
                t.eq(pass(cover, title, "One", () => media.player = track("One")), [1, -1, 1, -1], "the one before from the left");
                cover.limit = 100;
                media.player = { trackTitle: "Lost", trackArtist: "Band", trackArtUrl: "file:///nowhere/lost.png" };
                t.wait(() => cover.shown.endsWith("lost.png"), "a cover that doesn't load isn't waited for");
                media.player = track("Two");
                media.player = track("Three");
                t.wait(() => title.text === "Three" && cover.shown.endsWith("Three.png") && cover.here.opacity === 1 && cover.spare.opacity === 0, "quick skips end on the last");
                media.player = null;
                t.wait(() => !title.visible && cover.shown === "" && cover.spare.opacity === 0, "no player, no old title or cover");
                Motion.setSpeed(0);
                island.close();

                const small = inside(song, "hoverCover"), name = inside(song, "hoverTitle");
                card.song = true;
                small.source = "file://" + path("One");
                song.title = "One";
                island.hovered = true;
                t.wait(() => island.view === "hover" && song.shown === 1 && name.text === "One" && small.here.opacity === 1);
                small.limit = 60000;
                Motion.setSpeed(1.4);
                const turn = n => () => { small.source = "file://" + path(n); song.title = n; };
                MediaState.turned(false);
                t.eq(pass(small, name, "Two", turn("Two")), [-1, 1, -1, 1], "the next comes from below, words and all");
                MediaState.turned(true);
                t.eq(pass(small, name, "One", turn("One")), [1, -1, 1, -1], "the one before from above");
                MediaState.next();
                t.eq(MediaState.back, false);
                MediaState.previous();
                t.eq(MediaState.back, true, "the buttons say which way");
            } finally {
                Motion.setSpeed(0);
                MediaState.turned(false);
                MediaState.askedAt = 0;
                island.hovered = false;
                media.player = Qt.binding(() => MediaState.player);
                card.song = Qt.binding(() => MediaState.hasMedia && MediaState.title !== "");
                song.title = Qt.binding(() => MediaState.title);
                inside(song, "hoverCover").source = Qt.binding(() => MediaState.artUrl);
                for (const c of [inside(song, "hoverCover"), inside(media, "mediaCover")])
                    c.limit = 600;
                t.run("rm", "-f", ...names.map(path));
                restore();
            }
        },
        "the pickers draw every card in view, also as the row settles a little past its stop": function () {
            const { win, island, restore } = root.islandTest();
            let lib = null, listWas = null;
            try {
                for (const [tab, type] of [["theme", "ThemeStrip"], ["wallpaper", "WallpaperStrip"]]) {
                    island.open("wallpaper", "");
                    island.tab = tab;
                    const strip = root.everything(win.contentItem).find(i => t.isType(i, type));
                    const row = strip.wheelRow;
                    t.wait(() => strip.active);
                    if (tab === "wallpaper") {
                        lib = strip.library;
                        t.wait(() => !lib.isRefreshing);
                        listWas = lib.wallpapersList;
                        lib.wallpapersList = Array.from({ length: 12 }, (_, i) => ({ path: "/w/" + i + ".jpg", name: "w" + i, thumb: "" }));
                    }
                    t.wait(() => row.count >= 12 && row.width > 0);
                    const spare = row.cacheBuffer;
                    row.cacheBuffer = 0;        // no card kept ready out of sight: one that isn't drawn isn't there
                    strip.centre(5);
                    t.wait(() => Math.abs(row.contentX - row.wheelTo) < 0.5);
                    for (const past of [0, 15, -15]) {
                        row.contentX = row.wheelTo + past;
                        t.wait(50);
                        t.eq([3, 4, 5, 6, 7].filter(i => row.itemAtIndex(i) === null), [], type + ", " + past + " px past its stop");
                    }
                    row.cacheBuffer = spare;
                }
            } finally {
                if (listWas !== null) lib.wallpapersList = listWas;
                restore();
            }
        },
        "the panel's header keeps its distance to the island's edges while a tab of another width comes, and stands still while it opens": function () {
            const pace = Motion.speedFactor;
            const { win, island, restore } = root.islandTest();
            try {
                t.wait(() => island.view === "rest");
                Motion.setSpeed(1.4);
                const card = win.main.body;
                const panel = root.everything(win.contentItem).find(i => t.isType(i, "ControlPanel"));
                const header = root.everything(panel).find(i => i.objectName === "panelHeader");
                const done = () => Math.abs(card.width - (win.main.contentWidth + 2 * win.main.padding)) < 0.01 && !win.main.resizing;
                const left = () => header.mapToItem(win.contentItem, 0, 0).x;
                island.open("panel", "");
                const spots = new Set();
                t.wait(() => { spots.add(left().toFixed(1)); return panel.settled && done(); }, "the panel opens");
                t.eq(spots.size, 1, "the header stood still while it opened");
                for (const tab of ["media", "panel"]) {
                    const before = left(), widths = new Set(), margins = new Set();
                    island.tab = tab;
                    t.wait(() => {
                        widths.add(card.width.toFixed(1));
                        margins.add(Math.round(left() - card.mapToItem(win.contentItem, 0, 0).x));
                        return panel.shownTab === tab && done() && widths.size > 1;
                    }, "the island takes the width of " + tab);
                    t.ok(widths.size > 4, "over several widths: " + widths.size);
                    t.ok(Math.abs(left() - before) > 10, "the header moved");
                    t.ok([...margins].every(m => Math.abs(m - win.main.padding) <= 1), "always as far from the edge: " + [...margins]);
                }
            } finally {
                Motion.setSpeed(pace);
                restore();
            }
        },
        "the launcher's cursor: fades out and in, is solid again on typing, glides after the letters, and stops": function () {
            const win = islandWindows[0], island = win.islandState, pace = Motion.speedFactor;
            const carets = () => root.everything(win.contentItem).filter(i => t.isType(i, "Caret") && i.visible);
            t.eq(carets().length, 0, "none while the launcher is closed");
            try {
                Motion.setSpeed(0.5);
                island.open("launcher", "");
                t.wait(() => carets().length === 1, "one in the search field");
                const caret = carets()[0];
                t.wait(() => caret.opacity > 0.1 && caret.opacity < 0.9, "it fades, not just on and off");
                t.wait(() => caret.opacity < 0.05, "all the way out");
                caret.field.text = "a";
                t.ok(caret.opacity === 1, "solid at once on typing");
                t.wait(() => caret.opacity < 0.05, "then it fades again");
                t.wait(() => caret.opacity > 0.95, "and comes back");
                Motion.setSpeed(3);
                const bar = caret.children.find(c => c.objectName === "caretBar");
                const at = () => caret.x + bar.x;
                const from = at();
                t.eq(from, caret.x - 1, "on its place");
                caret.field.text = "mmmmmm";
                t.ok(caret.x > from + 30, "the letters are there at once");
                t.ok(Math.abs(at() - from) < 1, "the bar starts from where it was");
                t.wait(() => at() > from + 2 && at() < caret.x - 3, "and glides");
                t.wait(() => at() === caret.x - 1, "to its new place");
                Motion.setSpeed(0.02);
                caret.field.text = "";
                t.wait(700);
                const still = new Set();
                for (let n = 0; n < 8; n++) {
                    t.wait(17);
                    still.add(caret.opacity);
                }
                t.eq([...still], [1], "after a while it stays solid");
                Motion.setSpeed(0.5);
                island.close();
                t.wait(() => !caret.visible, "gone with the launcher");
                t.wait(200);
                t.eq(caret.opacity, 1, "and no longer fading");
            } finally {
                Motion.setSpeed(pace);
                island.close();
            }
        },
        "a full-screen window: the island slides into its edge and fades as the window grows, and comes back out": function () {
            const { win, island, restore } = root.islandTest({ island_edge: "top" });
            const pace = Motion.speedFactor, workspaces = Niri.workspaces, sizes = Niri.sizes, apps = Niri.apps;
            const canvas = root.everything(win.contentItem).find(i => i.objectName === "islandCanvas");
            const name = win.screen.name, full = [win.screen.width + 0.33, win.screen.height], tile = [win.screen.width - 44, win.screen.height - 78];
            const top = () => canvas.mapToItem(null, 0, 0).y;
            const resize = (id, size) => Niri._handle({ WindowLayoutsChanged: { changes: [[id, { tile_size: size }]] } });
            const away = () => canvas.opacity === 0 && Math.abs(top() + win.restReach) < 0.01;
            const back = () => canvas.opacity === 1 && top() === 0;
            try {
                Niri._handle({ WorkspacesChanged: { workspaces: [
                    { id: 1, idx: 1, output: name, is_active: true, is_focused: true, active_window_id: 7 },
                    { id: 2, idx: 2, output: name, is_active: false, is_focused: false, active_window_id: 8 },
                    { id: 3, idx: 1, output: name + "-other", is_active: true, is_focused: false, active_window_id: 9 }] } });
                Niri._handle({ WindowsChanged: { windows: [7, 8, 9].map(id => ({ id: id, app_id: "a", layout: { tile_size: tile } })) } });
                t.wait(back);
                resize(9, full);
                resize(8, full);
                t.ok(!win.tucked, "not for another screen, or a workspace that doesn't show");
                const before = Niri.sizes;
                resize(7, tile);
                t.ok(Niri.sizes === before, "the same size again changes nothing");

                Motion.setSpeed(1.4);
                resize(7, full);
                t.ok(canvas.opacity === 1 && top() === 0, "no cut");
                t.wait(() => canvas.opacity > 0.1 && canvas.opacity < 0.9 && top() < -1 && top() > -win.restReach, "on its way");
                t.wait(away, "into the edge");
                t.ok(!win.mask.item, "out of place it takes no pointer: a region worked out here stays here");
                resize(7, tile);
                t.ok(canvas.opacity === 0, "no cut on the way back either");
                t.wait(() => canvas.opacity > 0.1 && canvas.opacity < 0.9 && top() < -1, "on its way back");
                let far = 0, faint = false, early = false;
                t.wait(() => {
                    far = Math.max(far, top());
                    if (top() > 0 && canvas.opacity < 1) faint = true;
                    if (top() !== 0 && win.mask.item) early = true;
                    return far > 0 && back();
                }, "out again");
                t.ok(far > 2 && far < 5 && !faint, "a little too far first, fully visible: " + far);
                t.ok(!early && win.mask.item === win.main.body, "the pointer's region is set again only once it is in place");

                Motion.setSpeed(0);
                Niri._handle({ WorkspaceActivated: { id: 2, focused: true } });
                t.wait(away, "a workspace with a full-screen window");
                Niri._handle({ OverviewOpenedOrClosed: { is_open: true } });
                t.wait(back, "the overview shows the island");
                Niri._handle({ OverviewOpenedOrClosed: { is_open: false } });
                t.wait(away);
                island.open("launcher", "");
                t.ok(win.mask.item === win.contentItem, "opened from under the window: the whole screen takes the pointer, also on the way");
                t.wait(back, "what is opened keeps its place");
                island.close();
                t.wait(away);
                UserSettings.values = Object.assign({}, UserSettings.values, { island_edge: "bottom" });
                t.wait(() => Math.abs(top() - win.restReach) < 0.01, "at the bottom it goes down");
                Niri._handle({ WindowClosed: { id: 8 } });
                Niri._handle({ WorkspaceActiveWindowChanged: { workspace_id: 2, active_window_id: null } });
                t.wait(back, "the window closed");
                t.eq(Object.keys(Niri.sizes), ["7", "9"], "and is forgotten");
            } finally {
                Motion.setSpeed(pace);
                Niri.overview = false;
                Niri.workspaces = workspaces;
                Niri.sizes = sizes;
                Niri.apps = apps;
                restore();
            }
        },
        "Power, the launcher or a password opened from any page: that page leaves as it is, never by the control center": function () {
            const { win, island, restore } = root.islandTest();
            const pace = Motion.speedFactor;
            const panel = root.everything(win.contentItem).find(i => t.isType(i, "ControlPanel"));
            const header = root.everything(panel).find(i => i.objectName === "panelHeader");
            const looks = () => [panel.shownTab, panel.shownPage, Math.round(panel.width), Math.round(panel.height), Math.round(header.mapToItem(win.contentItem, 0, 0).x)].join(" ");
            const wrong = [];
            try {
                island.endMoment();
                for (const what of ["power", "launcher", "password"]) {
                    for (const [tab, page] of [["wallpaper", ""], ["theme", ""], ["media", ""], ["inbox", ""], ["panel", ""], ["panel", "audio"]]) {
                        Motion.setSpeed(0);
                        island.open("panel", page);
                        island.tab = tab;
                        t.wait(() => panel.shownTab === tab && panel.shownPage === page && panel.opacity === 1 && !win.main.resizing);
                        t.wait(60);
                        const before = looks(), from = what + " from " + tab + page;
                        Motion.setSpeed(2);
                        island.open(what, "");
                        let frames = 0;
                        t.wait(() => {
                            if (!panel.visible) return true;
                            frames++;
                            if (looks() !== before && !wrong.some(w => w.startsWith(from))) wrong.push(from + ": " + before + " > " + looks());
                            return false;
                        });
                        t.ok(frames > 1, from + ": it fades");
                        Motion.setSpeed(0);
                        t.wait(() => !win.main.resizing);
                        if (what === "power") {
                            island.toggle("power", "");
                            t.eq(island.opened, "", "the same key closes it again");
                        }
                        island.close();
                        // and what opens next is what was asked for, at once
                        island.open("panel", "");
                        t.eq([panel.shownTab, panel.shownPage], ["panel", ""], "the panel opens on its own page after " + from);
                        island.close();
                    }
                }
                t.eq(wrong, [], "nothing changes in what leaves");
                // Another tab was on its way: what shows leaves, and the next opening is whole
                island.open("panel", "");
                t.wait(() => panel.opacity === 1 && !win.main.resizing);
                Motion.setSpeed(2);
                island.tab = "wallpaper";
                t.wait(30);
                island.open("power", "");
                t.eq(panel.shownTab, "panel", "a change cut short: what showed leaves");
                t.wait(() => !panel.visible);
                Motion.setSpeed(0);
                island.open("wallpaper", "");
                t.eq(panel.shownTab, "wallpaper");
                t.eq(panel.children.filter(c => c.objectName === "tabBody").map(c => c.opacity), [1], "and it isn't left faded");
            } finally {
                Motion.setSpeed(pace);
                restore();
            }
        },
        "what opens in the island over Settings closes Settings, and shows": function () {
            const { win, island, restore } = root.islandTest();
            settingsDialog.open(win.screen, "input");
            t.wait(() => win.settingsHere && win.away);
            launcherIpc.open();
            t.wait(() => !win.settingsHere && !win.away);
            t.eq(island.opened, "launcher");
            island.close();
            t.wait(() => !settingsDialog.visible);
            restore();
        },
        "the island's wallpapers end in Find New, which opens Settings on Find by Enter and by a click, and stays lighter than a picture": function () {
            const { win, island, restore } = root.islandTest();
            const settingsWas = win.settings, asked = [];
            const fake = Qt.createQmlObject('import QtQuick; QtObject { property bool panelOut: false; property string panelScreen: ""; property var asked; '
                + 'function open(scr, tab) { asked.push(tab); } function close() {} }', root);
            fake.asked = asked;
            let strip = null, listWas = null;
            try {
                win.settings = fake;
                const wallpapers = n => Array.from({ length: n }, (_, i) => ({ path: "/w/" + i + ".jpg", name: "w" + i, thumb: "" }));
                const card = idx => root.everything(strip.wheelRow.contentItem).find(i => i.index === idx && typeof i.size === "number");
                const words = c => root.everything(c).filter(i => t.isType(i, "QQuickText") && i.visible).map(i => i.text);
                const show = n => {
                    island.open("wallpaper", "");
                    strip = root.everything(win.contentItem).find(i => t.isType(i, "WallpaperStrip"));
                    t.wait(() => strip.active && !strip.library.isRefreshing);
                    if (listWas === null) listWas = strip.library.wallpapersList;
                    strip.library.wallpapersList = wallpapers(n);
                    t.wait(() => strip.wheelRow.count === n + 1 && strip.wheelRow.width > 0);
                };
                show(3);
                strip.centre(2);
                t.wait(() => card(2)?.light === 1 && card(1) && card(3));
                t.ok(words(card(3)).includes("Find New") && !words(card(2)).includes("Find New"), "only the last card");
                t.ok(card(3).light > card(1).light + 0.2 && card(3).light < 1, "lighter than the picture as far out: " + [card(3).light, card(1).light]);
                t.eq(root.everything(strip).filter(i => t.isType(i, "QQuickText") && i.text === "3 downloaded").length, 1, "it isn't counted as one");
                strip.choose(3);
                strip.wheelRow.forceActiveFocus();
                strip.Window.window.requestActivate();
                t.wait(() => strip.wheelRow.activeFocus);
                t.input.keyClick(Qt.Key_Up, Qt.NoModifier);
                t.eq(strip.wheelRow.currentIndex, 3, "nothing after it");
                t.input.keyClick(Qt.Key_Return, Qt.NoModifier);
                t.eq([island.opened, strip.library.changing], ["", false], "the island closes, with the wallpaper left as it is");
                t.wait(() => asked.length === 1);
                t.eq(asked[0], "wallpaper/find");
                win.settingsAsked = win.away = false;
                show(1);
                strip.centre(1);
                t.wait(() => card(1)?.light === 1);
                t.input.mouseClick(card(1), strip.cardWidth / 2, strip.cardHeight / 2);
                t.wait(() => asked.length === 2, "a click does the same");
                t.eq(asked[1], "wallpaper/find");
                win.settingsAsked = win.away = false;
                // The gear afterwards: where Settings was left, not Find again
                island.open("panel", "");
                root.everything(win.contentItem).find(i => t.isType(i, "ControlPanel")).settingsRequested("");
                t.wait(() => asked.length === 3);
                t.eq(asked[2], "");
            } finally {
                win.settings = settingsWas;
                win.settingsAsked = win.away = false;
                if (listWas !== null) strip.library.wallpapersList = listWas;
                fake.destroy();
                restore();
            }
        },
        "the keyboard guide lies on the wallpaper after login's fade, clear of the island, fits a narrow screen, and goes when turned off": function () {
            const guide = keyGuides.instances[0], content = guide.contentItem.children[0];
            const was = UserSettings.values, choose = v => UserSettings.values = Object.assign({}, UserSettings.values, v);
            const table = () => root.everything(content).find(i => t.isType(i, "QQuickRow"));
            const words = text => root.everything(content).find(i => i.text === text);
            const bottom = i => i.mapToItem(content, 0, i.height).y;
            const right = i => i.mapToItem(content, i.width, 0).x;
            try {
                t.wait(() => guide.visible && content.opacity === 1, "on by default");
                t.eq(keyGuides.instances.length, Quickshell.screens.length, "one on each screen");
                WallpaperFade.loginFade = true;
                t.wait(() => !guide.visible, "not before login's wallpaper is there");
                WallpaperFade.loginFade = false;
                t.wait(() => guide.visible);
                t.eq(content.fit, 1, "1100 px holds it at full size");
                content.anchors.rightMargin = content.width - 800;
                t.wait(() => content.width === 800);
                t.ok(content.fit < 1 && right(table()) <= content.width - guide.side + 1, "800 px: smaller, whole: " + [content.fit, right(table()), content.width]);
                t.ok(!content.hintBeside && bottom(table()) < words("Turn this guide off in Settings, General").y, "how to turn it off goes under the shortcuts");
                const low = bottom(words("Turn this guide off in Settings, General"));
                choose({ island_edge: "bottom" });
                t.wait(() => guide.lift > 0);
                t.eq(guide.lift, islandWindows[0].restReach, "above an island at the bottom");
                t.wait(() => Math.abs(low - bottom(words("Turn this guide off in Settings, General")) - guide.lift) < 1.5);
                choose({ key_guide: false });
                t.wait(() => !guide.visible, "turned off: no window left");
            } finally {
                content.anchors.rightMargin = 0;
                WallpaperFade.loginFade = false;
                UserSettings.values = was;
            }
        }
,
        "every clock in the island follows the 12- or 24-hour setting": function () {
            const { win, restore } = root.islandTest();
            const was = UserSettings.values, all = root.everything(win.contentItem);
            const view = type => all.find(i => t.isType(i, type));
            const words = item => root.everything(item).filter(i => t.isType(i, "QQuickText")).map(i => i.text);
            const at = (h, m) => new Date(2026, 0, 5, h, m);
            try {
                const read = () => [[0, 5], [9, 7], [12, 0], [23, 59]].map(([h, m]) => UserSettings.clockTime(at(h, m)) + "|" + UserSettings.clockHalf(at(h, m)));
                UserSettings.values = Object.assign({}, was, { clock_24h: true });
                t.eq(read(), ["00:05|", "09:07|", "12:00|", "23:59|"]);
                for (const on of [true, false]) {
                    UserSettings.values = Object.assign({}, was, { clock_24h: on });
                    t.wait(50);
                    if (new Date().getSeconds() > 57) t.wait(3500);     // not across a minute
                    const now = new Date(), time = UserSettings.clockTime(now), half = UserSettings.clockHalf(now);
                    const what = on ? "24-hour" : "12-hour";
                    t.eq(half === "", on, what);
                    const rest = words(all.find(i => i.objectName === "restTime"));
                    t.eq(rest.slice(0, 4), [time.split(":")[0], ":", time.split(":")[1], half], what + ", at rest");
                    t.ok(words(view("HoverCard")).includes(time), what + ", the hover card: " + time);
                    t.eq(all.find(i => i.objectName === "hoverHalf").text, half);
                    t.eq(all.find(i => i.objectName === "panelClock").text, time, what + ", the panel");
                    t.eq(all.find(i => i.objectName === "panelHalf").text, half);
                }
                t.eq(read(), ["12:05|AM", "9:07|AM", "12:00|PM", "11:59|PM"]);
            } finally {
                UserSettings.values = was;
                restore();
            }
        }
,
        "the light on a card: there in every theme, and never so strong that small text gets hard to read": function () {
            // The shell's background, border, small text and accent, and whether it is light (theme/colors.json, capped)
            const themes = {
                "catppuccin": ["#0a0a13", "#303240", "#8c92ad", "#cba6f7", false],
                "chameleon": ["#0b0b0b", "#333333", "#9e9e9e", "#569dff", false],
                "cyberpunk": ["#06070e", "#272c4c", "#848cb3", "#ff2a6d", false],
                "dracula": ["#0a0b10", "#2f3240", "#8f99bd", "#bd93f9", false],
                "everforest": ["#090b0e", "#2d3438", "#8e9c92", "#a7c080", false],
                "github-light": ["#ffffff", "#d0d7de", "#59636e", "#0969da", true],
                "gruvbox": ["#0b0b0b", "#37312f", "#a1937f", "#fe8019", false],
                "iro": ["#0b0b0b", "#333333", "#9e9e9e", "#569dff", false],
                "night-owl": ["#000b18", "#1a354b", "#7e97ac", "#82aaff", false],
                "noir": ["#070707", "#303030", "#9e9e9e", "#f2f2f2", false],
                "nord": ["#090b0f", "#2c3340", "#909cb3", "#88c0d0", false],
                "oceanic-next": ["#050c10", "#27353d", "#889aa6", "#6699cc", false],
                "onedark": ["#090b0e", "#2e333c", "#868f9e", "#61afef", false],
                "shades-of-purple": ["#09091a", "#312c56", "#9f94db", "#fad000", false],
                "solarized": ["#000e13", "#153841", "#82969c", "#268bd2", false],
                "sunset-aurant": ["#0f090b", "#3b2a2e", "#a88d80", "#ff7b47", false],
                "synthwave-84": ["#0b0a13", "#332f45", "#9690ad", "#ff7edb", false],
                "tokyo-dark": ["#0a0b11", "#2c314a", "#7c87b0", "#7aa2f7", false]
            };
            const over = (back, film) => Lit.mix(back, Qt.rgba(film.r, film.g, film.b, 1), film.a);
            for (const name in themes) {
                const [background, border, foreground_muted, accent, light] = themes[name];
                const theme = { background: background, border: border, foreground_muted: foreground_muted, accent: accent, light: light };
                const muted = Qt.color(foreground_muted), top = Lit.top(theme), flat = Qt.color(background);
                t.ok(Lit.contrast(muted, over(top, Lit.film(theme))) >= 4.5, name + ": small text on a card at the brightest spot");
                t.ok(Lit.luminance(top) > Lit.luminance(Lit.bottom(theme)), name + ": lighter above than below");
                if (!light) t.ok(Lit.contrast(top, flat) > 1.03, name + ": enough of it to see");
            }
            t.eq([Lit.left(0, 330), Lit.left(330, 330), Lit.left(500, 330)], [1, 0, 0], "all of it at the edge, none where it ends");
        },
        "Wi-Fi and Bluetooth under the pointer: a film their words stay readable on, as the other cards": function () {
            const { win, island, restore } = root.islandTest();
            try {
                island.open("panel", "panel");
                const rows = root.everything(win.contentItem).filter(i => i.objectName === "rowHover");
                const lit = Lit.filmHover(root.themeData);
                t.eq(rows.length > 0 && rows.every(r => Qt.colorEqual(r.color, lit)), true, "rows: " + rows.map(r => r.color));
                t.ok(lit.a < 0.2, "see-through");
            } finally {
                restore();
            }
        },
        "a dismissed notification doesn't show through the card it goes under, which keeps the island's own colour": function () {
            const pace = Motion.speedFactor;
            const { win, island, restore } = root.islandTest();
            const all = root.everything(win.contentItem), inbox = all.find(i => t.isType(i, "InboxPage")), list = inbox.noteList;
            const back = i => root.everything(i).find(c => c.objectName === "noteBacking");
            try {
                Motion.setSpeed(0);
                Notifications.dismissAll();
                for (const n of ["One", "Two", "Three"]) {
                    t.run("gdbus", "call", "--session", "--dest", "org.freedesktop.Notifications", "--object-path", "/org/freedesktop/Notifications",
                          "--method", "org.freedesktop.Notifications.Notify", "Test", "0", "", n, "Body of " + n, "[]", "{}", "0");
                    t.wait(() => Notifications.notificationList[0]?.summary === n, "sent: " + n);
                }
                island.endMoment();
                island.open("panel", "notifications");
                Motion.setSpeed(2);
                t.wait(() => inbox.folds && !win.main.resizing && list.count === 3, "open and still");
                const newest = list.itemAtIndex(0), middle = list.itemAtIndex(1);
                t.eq(back(newest).visible, false, "nothing behind it while all stand still");
                // For the message below: it has failed in CI only, the card never leaving. Was it the
                // card of what was dismissed, and did the service, the page and the list each let go of it?
                const names = notes => "[" + notes.map(n => n?.summary ?? "none").join(", ") + "]";
                const cards = () => names([0, 1, 2].map(i => list.itemAtIndex(i)?.modelData));
                const before = names(Notifications.notificationList) + ", cards " + cards();
                Notifications.dismiss(Notifications.notificationList[1]);
                let bare = false, off = 0, seen = 0, left = false, last = Date.now(), stall = 0;
                const face = all.find(i => t.isType(i, "LitCard"));
                t.wait(() => {
                    left = left || middle?.leaving === true;
                    stall = Math.max(stall, Date.now() - last);
                    last = Date.now();
                    if (middle?.leaving && middle.there > 0.05 && middle.gone > 0.05) {
                        seen++;
                        if (!back(newest).visible) bare = true;
                        const should = face.colorAt(newest.mapToItem(win.main.body, 0, 0).y), is = back(newest).gradient.stops[0].color;
                        off = Math.max(off, Math.abs(should.r - is.r), Math.abs(should.g - is.g), Math.abs(should.b - is.b));
                    }
                    return seen > 0 && !((middle?.there ?? 0) > 0) && !inbox.folding && !win.main.resizing;
                }, () => "its slide was seen " + seen + " times, it left: " + left + ", still there: " + (middle?.there ?? "gone") + ", folding: " + inbox.folding + ", resizing: " + win.main.resizing + ", longest pause " + stall + " ms; before: " + before
                    + "; now: service " + names(Notifications.notificationList) + ", page " + names(inbox.notes) + ", list " + list.count + ", cards " + cards()
                    + "; its card: index " + middle?.index + ", of " + (middle?.modelData?.summary ?? "none") + ", folds: " + inbox.folds);
                t.eq(bare, false, "covered all the way");
                t.wait(() => !back(newest).visible, "and nothing behind it again after");
                t.ok(off < 0.008, "in the island's colour there: off by " + off);
            } finally {
                Motion.setSpeed(pace);
                Notifications.dismissAll();
                restore();
            }
        }
,
        "the light stays as it is while the inbox grows and shrinks: only how far the card goes on changes": function () {
            const { win, island, restore } = root.islandTest();
            const face = root.everything(win.contentItem).find(i => t.isType(i, "LitCard"));
            const send = n => {
                t.run("gdbus", "call", "--session", "--dest", "org.freedesktop.Notifications", "--object-path", "/org/freedesktop/Notifications",
                      "--method", "org.freedesktop.Notifications.Notify", "Test", "0", "", n, "Body of " + n, "[]", "{}", "0");
                t.wait(() => Notifications.notificationList[0]?.summary === n, "sent: " + n);
            };
            const heights = [], rows = [];
            const look = () => {
                t.wait(() => !win.main.resizing);
                t.wait(50);
                heights.push(Math.round(face.height));
                rows.push([5, 60, 120, 180, 240].map(y => Math.round(face.colorAt(y).g * 2550) / 10));
            };
            try {
                Notifications.dismissAll();
                island.open("panel", "notifications");
                look();
                for (const n of ["One", "Two", "Three", "Four"]) { send(n); look(); }
                t.ok(heights[4] > heights[0] + 100, "it grew: " + heights);
                for (const row of rows)
                    t.ok(row.every((v, i) => Math.abs(v - rows[0][i]) < 0.6), "the same light at every height: " + JSON.stringify([heights, rows]));
            } finally {
                Notifications.dismissAll();
                restore();
            }
        }
,
        "the shell listens for what sounds": function () {
            const before = root.sounds().length;
            AudioSpectrum.playing = false;
            Moments.happened("volume", { value: 0.5, muted: false });
            t.wait(() => root.sounds().slice(before).includes("volume"));
        }
,
        "the launcher searches the web only when asked: google/, g/, youtube/ or yt/ before the words, instead of the apps": function () {
            const { win, island, restore } = root.islandTest();
            try {
                launcherIpc.open();
                const view = root.everything(win.contentItem).find(i => t.isType(i, "LauncherView"));
                const names = q => { view.query = q; return view.results.map(a => a.name); };
                const search = t.inputs(view)[0], before = t.calls("xdg-open").length;
                t.eq(names("").filter(n => n.includes("Google")), [], "not before typing");
                t.eq(names("terminal"), ["Terminal", "Default Apps"]);
                t.eq(names("how tall is it"), [], "not by itself, also when nothing matches");
                names("g/a");
                const row = view.results[0];
                for (const q of ["g/terminal", "google/terminal", " Google/ terminal "])
                    t.eq(names(q), ["Search Google for \u201cterminal\u201d"], q);
                t.ok(view.results[0] === row, "the same row, so it stays while the words change");
                t.eq(names("log/terminal"), [], "only as the first word");

                for (const q of ["yt/terminal", "YouTube/terminal"])
                    t.eq(names(q), ["Search YouTube for \u201cterminal\u201d"], q);
                // The site's mark, loaded and in view, and nothing else in its tile
                const drawn = () => {
                    const tile = root.everything(view).find(i => t.isType(i, "AppIconTile") && i.name.startsWith("Search ") && i.parent.parent.index >= 0);
                    return !tile ? [] : tile.children.filter(i => i.visible).map(i => t.isType(i, "QQuickImage") && i.status === Image.Ready ? String(i.source).split("/").pop() : String(i));
                };
                t.wait(() => String(drawn()) === "youtube.svg", "YouTube's mark");
                t.eq(names("g/terminal"), ["Search Google for \u201cterminal\u201d"]);
                t.wait(() => String(drawn()) === "google.svg", "Google's mark");

                t.eq(names("g/"), ["Search Google"]);
                view.launch(view.results[0]);
                t.eq(island.opened, "launcher", "nothing to search for: Enter does nothing");

                search.text = "g/a&b=c #1 50% \u00e9";
                search.forceActiveFocus();
                search.Window.window.requestActivate();
                t.wait(() => search.activeFocus);
                t.input.keyClick(Qt.Key_Return, Qt.NoModifier);
                t.eq(island.opened, "", "Enter closes the launcher");
                t.wait(() => t.calls("xdg-open").length > before);
                t.eq(t.calls("xdg-open").slice(before), ["xdg-open https://www.google.com/search?q=a%26b%3Dc%20%231%2050%25%20%C3%A9"], "one search, with only what was asked, whole");
                launcherIpc.open();
                view.query = "yt/lo-fi & rain";
                view.launch(view.results[0]);
                t.wait(() => t.calls("xdg-open").length > before + 1);
                t.eq(t.calls("xdg-open")[before + 1], "xdg-open https://www.youtube.com/results?search_query=lo-fi%20%26%20rain");
            } finally {
                launcherIpc.close();
                restore();
            }
        }
,
        "the clipboard: pinned first, the search, Enter copies and closes, Ctrl+P pins, Delete removes, and what is chosen stays chosen": function () {
            const { win, island, restore } = root.islandTest();
            const item = (id, title, more) => Object.assign({ id: id, kind: "text", title: title, about: "Text · 5 chars", text: title, file: "/nowhere/" + id, pinned: false }, more ?? {});
            const pinned = item("aa", "a pinned link", { kind: "url", pinned: true }), one = item("bb", "first words"), two = item("cc", "other", { text: "other\nhidden Words <b>" });
            const asked = () => t.calls("python3").filter(c => c.includes("clipboard.py ")).map(c => c.split("clipboard.py ")[1]);
            try {
                t.wait(() => t.calls("setpriv").some(c => c.includes(" wl-paste --watch python3 ") && c.endsWith("/scripts/clipboard.py store")), "every copy is kept, from the start");
                Clipboard.read("[]");
                clipboardIpc.open();
                const main = win.main.body;
                t.wait(() => t.find(win.contentItem, i => i.text === "Nothing copied yet").length === 1);
                t.wait(() => main.height > 60 && main.height < 150, () => "nothing copied: a small island, not " + main.height);
                clipboardIpc.close();
                Clipboard.read(JSON.stringify([pinned, one, two]));
                clipboardIpc.toggle();
                t.eq(island.opened, "clipboard");
                const view = root.everything(win.contentItem).find(i => t.isType(i, "ClipboardView"));
                const field = t.inputs(view)[0];
                const key = (k, mod) => t.input.keyClick(k, mod ?? Qt.NoModifier);
                field.Window.window.requestActivate();
                t.wait(() => field.activeFocus, "typing searches at once");
                t.eq([view.results, view.chosen], [["aa", "bb", "cc"], "aa"]);
                t.ok(view.implicitHeight > 300, "room for the list and the whole of one");

                t.type(field, "words");
                t.eq([view.results, view.chosen], [["bb", "cc"], "bb"], "it finds what is further down too, whatever its case");
                field.text = "";
                view.choose(2);
                field.text = "words";
                t.eq(view.chosen, "bb", "a new search starts at its first");
                t.type(field, "words hidden");
                t.eq(view.results, ["cc"], "every word counts");
                t.wait(() => t.find(view, i => i.text === "other\nhidden Words <b>").length === 1, "the whole of it beside the list, as it is");
                field.text = "nothing like it";
                t.eq([view.results, view.chosen, view.entry], [[], "", null]);
                t.ok(view.implicitHeight < 100, "nothing found: only the line that says so: " + view.implicitHeight);
                key(Qt.Key_Return);
                t.eq([island.opened, asked()], ["clipboard", []], "nothing to copy: Enter does nothing");
                field.text = "";

                key(Qt.Key_Down);
                t.eq(view.chosen, "bb");
                key(Qt.Key_P, Qt.ControlModifier);
                t.wait(() => asked().length === 1);
                Clipboard.read(JSON.stringify([Object.assign({}, one, { pinned: true }), pinned, two]));
                t.eq([view.chosen, view.at], ["bb", 0], "pinned, it moves up and stays chosen");
                key(Qt.Key_P, Qt.ControlModifier);
                t.wait(() => asked().length === 2);
                Clipboard.read(JSON.stringify([pinned, one, two]));

                field.text = "ir";
                field.text = "fir";
                field.cursorPosition = 0;
                key(Qt.Key_Delete);
                t.eq([field.text, asked().length], ["ir", 2], "Delete in the words deletes a letter");
                field.text = "";
                view.choose(1);
                key(Qt.Key_Delete);
                t.wait(() => asked().length === 3);
                Clipboard.read(JSON.stringify([pinned, two]));
                t.eq(view.chosen, "cc", "removed, the one that takes its place is chosen");

                const rows = () => root.everything(view).filter(i => i.objectName === "clipboardRow" && i.index >= 0);
                t.wait(() => rows().length === 2);
                const area = id => rows().find(r => r.modelData === id).children.find(c => t.isType(c, "QQuickMouseArea"));
                t.click(area("aa"));
                t.eq([view.chosen, island.opened], ["aa", "clipboard"], "a click chooses");
                t.clickText(view, "Clear");
                t.wait(() => asked().length === 4);
                t.click(area("aa"));
                t.eq(island.opened, "", "a click on the chosen one copies it and closes");
                t.wait(() => asked().length === 5);
                t.eq(asked(), ["pin bb", "unpin bb", "delete bb", "clear", "copy aa"]);
            } finally {
                clipboardIpc.close();
                Clipboard.read("[]");
                restore();
            }
        }
    })
