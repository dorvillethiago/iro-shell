    // What the shell does: its services, Settings, the launcher, Power, passwords, notifications.
    // The island's own pages and motion are case_island. Helpers: shell_helpers.qml.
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
            const [first, second] = Compositor.workspaces;
            t.eq(first, { id: 1, screen: "", index: 1, name: "", active: true, focused: true, urgent: false, window: 7 }, "as the shell reads them");
            t.eq([second.index, second.active, second.focused, second.window], [2, false, false, -1]);
        },
        "urgent workspaces are tracked": function () {
            t.wait(() => Compositor.workspaces.find(w => w.id === 2)?.urgent === true);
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
        "the launcher's cursor: fades out and in, is solid again on typing, glides after the letters, and stops": function () {
            const win = islandWindows[0], island = win.islandState, pace = Motion.speedFactor;
            const carets = () => root.everything(win.contentItem).filter(i => t.isType(i, "Caret") && i.visible);
            t.eq(carets().length, 0, "none while the launcher is closed");
            try {
                Motion.setSpeed(0.5);
                island.open("launcher", "");
                win.contentItem.Window.window.requestActivate();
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
        },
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
        },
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
        },
        "the shell listens for what sounds": function () {
            const before = root.sounds().length;
            AudioSpectrum.playing = false;
            Moments.happened("volume", { value: 0.5, muted: false });
            t.wait(() => root.sounds().slice(before).includes("volume"));
        },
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
        },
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
