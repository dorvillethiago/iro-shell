    // Inserted into a copy of shell.qml, so it sees the real shell's ids.
    Harness { id: t; parent: appLauncher.contentItem; cases: root.testCases }
    function setTheme(json: string): void {
        t.run("sh", "-c", "printf %s '" + json + "' > $HOME/.cache/theme/t && mv $HOME/.cache/theme/t $HOME/.cache/theme/theme.json");
    }
    function pressEscape(): void { t.input.keyClick(Qt.Key_Escape); }
    // A binding on what the layout reports (Frame), as other parts of the shell will have
    QtObject {
        id: frameWatch
        property string screenName: "-"
        readonly property real openingWidth: Frame.opening(screenName).width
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
    // A window on the screen's active workspace that fills the screen, or leaves it; its size
    // changes as niri says it, with WindowLayoutsChanged
    function fullscreen(screen, on: bool): void {
        if (!Niri.windows[99]) {
            Niri._handle({ WorkspacesChanged: { workspaces: [{ id: 50, idx: 1, output: screen.name, is_active: true, is_focused: true,
                                                               is_urgent: false, active_window_id: 99 }] } });
            Niri._handle({ WindowOpenedOrChanged: { window: { id: 99, title: "Video", app_id: "player", workspace_id: 50, is_focused: true,
                                                              is_floating: false, is_urgent: false, layout: { window_size: [400, 300] } } } });
        }
        const size = on ? [screen.width, screen.height] : [screen.width - 100, screen.height - 120];
        Niri._handle({ WindowLayoutsChanged: { changes: [[99, { window_size: size }]] } });
    }
    function focusedTitle(): string { return Object.values(Niri.windows).find(w => w.is_focused)?.title ?? ""; }
    function spectrumCalls(): var { return t.calls("python3").filter(c => c.includes("audio-spectrum")); }
    // The island chosen for one case: returns its window, its state and how to put things back
    function islandFor(extra): var {
        const file = Quickshell.env("HOME") + "/.config/dotfiles/settings.json", before = t.read(".config/dotfiles/settings.json");
        t.run("sh", "-c", 'mkdir -p "$(dirname "$1")" && printf %s "$2" >"$1.tmp" && mv "$1.tmp" "$1"', "sh", file,
              JSON.stringify(Object.assign({ preset: "island" }, extra ?? {})));
        t.wait(() => Presets.name === "island" && layoutWindows.every(w => w?.islandState !== undefined), "the island");
        const win = layoutWindows[0];
        return { win: win, island: win.islandState, restore: () => {
            win.islandState.close();
            if (before === "") t.run("rm", "-f", file);
            else t.run("sh", "-c", 'printf %s "$1" >"$2"', "sh", before, file);
            t.wait(() => t.read(".config/dotfiles/settings.json") === before);
            if (!before.includes("island"))
                t.wait(() => layoutWindows.every(w => w?.frameShadow !== undefined), "back to the frame");
        } };
    }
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
            t.eq([UserSettings.values.lock_minutes, UserSettings.values.night_mode], [0, "off"]);
            t.eq(t.calls("setpriv").filter(c => !c.includes(" qs -p ")), [], "nothing runs by default, but Settings waiting");
        },
        "every theme change reaches the shell, including the last": function () {
            for (const [accent, speed] of [["#000002", 1.4], ["#000003", 0.6], ["#000004", 0]]) {
                root.setTheme('{"accent":"' + accent + '","anim_speed":' + speed + '}');
                t.wait(() => root.themeData.accent === accent && Motion.speedFactor === speed);
            }
        },
        "a damaged theme file keeps the current theme": function () {
            root.setTheme('{"accent":');
            t.wait(400);
            t.eq(root.themeData.accent, "#000004");
        },
        "niri state is mirrored": function () {
            t.wait(() => root.focusedTitle().startsWith("First"));
            t.eq(Object.values(Niri.workspaces).map(w => w.idx), [1, 2]);
        },
        "urgent workspaces are tracked": function () {
            t.wait(() => Niri.workspaces[2]?.is_urgent === true);
        },
        "the shell reconnects when niri's event stream ends": function () {
            t.run("sh", "-c", "touch $HOME/stop-niri");
            t.wait(() => root.focusedTitle() === "Second");
            t.eq(t.calls("niri msg --json event-stream").length, 2, "one stream per shell, restarted once");
        },
        "the audio analyzer is restarted when it dies": function () {
            t.eq(root.spectrumCalls().length, 0, "nothing plays, so nothing listens");
            AudioSpectrum.playing = true;
            t.wait(() => root.spectrumCalls().length >= 2);
            AudioSpectrum.playing = false;
        },
        "notifications and window titles never load remote images": function () {
            const u = Quickshell.env("HTTP");
            const img = n => "x <img src='" + u + "/" + n + ".png'>";
            t.run("gdbus", "call", "--session", "--dest", "org.freedesktop.Notifications", "--object-path", "/org/freedesktop/Notifications",
                  "--method", "org.freedesktop.Notifications.Notify", img("app"), "0", u + "/icon.png", img("summary"), "<b>bold</b> " + img("body"),
                  "['a', \"" + img("action") + "\"]", "{'image-path': <'" + u + "/hint.png'>}", "0");
            t.wait(() => Notifications.count === 1);
            t.wait(500);
            sidebarPopovers.openNotifications(Quickshell.screens[0]);
            t.wait(700);
            sidebarPopovers.close();
            t.eq(t.read("http.log"), "");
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
        "the launcher lists and walks through apps": function () {
            appLauncher.open(Quickshell.screens[0]);
            t.wait(() => appLauncher.filteredApps.length === 3);
            const first = appLauncher.selectedIndex;
            appLauncher.navigateDown();
            t.eq(appLauncher.selectedIndex, (first + 1) % 3);
            appLauncher.navigateUp();
            t.eq(appLauncher.selectedIndex, first);
            appLauncher.close();
        },
        "the search cursor stands clear of the placeholder, typed text starts at it": function () {
            appLauncher.open(Quickshell.screens[0]);
            t.wait(150);
            const input = t.inputs(appLauncher.contentItem)[0], hint = t.textItem(appLauncher.contentItem, "Search applications...");
            const gap = hint.mapToItem(input, hint.leftPadding, 0).x - (input.cursorRectangle.x + input.cursorRectangle.width);
            t.ok(gap >= 2 && gap <= 5, "gap " + gap);
            input.text = "e";
            t.wait(50);
            t.eq([hint.visible, input.leftPadding], [false, 0]);
            input.text = "";
        },
        "rows have no Open badge, and names use the space": function () {
            t.wait(() => appLauncher.filteredApps.length === 3);
            const rows = t.find(appLauncher.contentItem, i => i.appEntry !== undefined && i.isSelected !== undefined);
            t.ok(rows.length > 0 && rows.some(r => r.isSelected), "a selected row");
            for (const row of rows) {
                t.eq(t.find(row, i => i.text === "Open" || i.text === "↵").length, 0);
                const name = t.textItem(row, row.appEntry.name);
                t.eq(Math.round(name.mapToItem(row, name.width, 0).x), Math.round(row.width - 12));
            }
            appLauncher.close();
        },
        "only one popover is open at a time": function () {
            sidebarPopovers.openCalendar(Quickshell.screens[0]);
            t.wait(100);
            t.eq(sidebarPopovers.activePopup, "calendar");
            sidebarPopovers.openNotifications(Quickshell.screens[0]);
            t.wait(100);
            t.eq(sidebarPopovers.activePopup, "notifications");
            sidebarPopovers.close();
        },
        "the power dialog opens alone": function () {
            sidebarPopovers.openCalendar(Quickshell.screens[0]);
            t.wait(50);
            root.togglePower(Quickshell.screens[0]);
            t.wait(100);
            t.eq([powerDialog.isOpen, powerDialog.visible, sidebarPopovers.activePopup], [true, true, ""]);
            root.togglePower(Quickshell.screens[0]);
            t.wait(100);
            t.eq([powerDialog.isOpen, powerDialog.visible], [false, false]);
            settingsDialog.open(Quickshell.screens[0], "display");
            t.wait(100);
            root.openPower(Quickshell.screens[0]);
            t.wait(400);
            t.wait(() => !settingsDialog.visible);   // asked to close, and gone
            t.eq(powerDialog.isOpen, true);
            powerDialog.close();
            appLauncher.open(Quickshell.screens[0]);
            t.wait(100);
            root.openPower(Quickshell.screens[0]);
            t.wait(400);
            t.eq([powerDialog.isOpen, appLauncher.visible], [true, false]);
            powerDialog.close();
            t.eq(t.calls("systemctl").concat(t.calls("lock")), []);
        },
        "the launcher names Escape once, in the footer, and clearing still works": function () {
            appLauncher.open(Quickshell.screens[0]);
            t.wait(() => appLauncher.filteredApps.length === 3);
            const content = appLauncher.contentItem, input = t.inputs(content)[0];
            const keys = t.find(content, i => i.text === "ESC");
            t.eq(keys.length, 1);
            t.ok(keys[0].mapToItem(content, 0, 0).y > input.mapToItem(content, 0, input.height).y, "it is below the search field");
            input.text = "zzz";
            t.wait(() => appLauncher.filteredApps.length === 0);
            t.wait(100);   // the button has to be laid out before it can be clicked
            const cross = t.textItem(content, "󰅖");
            t.ok(cross.mapToItem(content, cross.width, 0).x <= content.width && cross.mapToItem(input, 0, 0).x >= input.width, "the button is right of the field: " + cross.mapToItem(input, 0, 0).x + " / " + input.width + " / row " + cross.parent.parent.width + " x " + cross.parent.x);
            t.clickText(content, "󰅖");
            t.wait(() => appLauncher.filteredApps.length === 3);
            t.eq(input.text, "");
            root.pressEscape();
            t.wait(() => !appLauncher.visible);
        },
        "the Bluetooth popover opens alone, and the others close it": function () {
            const screen = Quickshell.screens[0];
            sidebarPopovers.openAudio(screen);
            t.wait(50);
            sidebarPopovers.toggleBluetooth(screen);
            t.wait(50);
            t.eq([sidebarPopovers.activePopup, BluetoothState.open], ["bluetooth", true]);
            for (const open of ["openAudio", "openNotifications", "openCalendar"]) {
                sidebarPopovers.openBluetooth(screen);
                t.wait(50);
                sidebarPopovers[open](screen);
                t.wait(50);
                t.eq([open, BluetoothState.open], [open, false]);
            }
            sidebarPopovers.openBluetooth(screen);
            sidebarPopovers.toggleBluetooth(screen);
            t.eq([sidebarPopovers.activePopup, BluetoothState.open], ["", false]);
        },
        "brightness has a slider for each screen, and says which ones dim the picture": function () {
            BrightnessState.outputs = [{ name: "HDMI-A-1", model: "Wide <b>One</b>" }, { name: "eDP-1", model: "Panel" }, { name: "DP-2", model: "TV" }];
            t.wait(() => BrightnessState.looked && !BrightnessState.looking);
            sidebarPopovers.openBrightness(Quickshell.screens[0]);
            t.wait(100);
            t.wait(() => !BrightnessState.looking);
            t.eq(BrightnessState.screens.map(s => [s.value, s.dims]), [[40, false], [80, false], [100, true]]);
            t.textItem(sidebarPopovers.contentItem, "Wide <b>One</b>");
            t.eq(t.find(sidebarPopovers.contentItem, i => i.text === "Dims the picture").length, 1);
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
        "a bar's icon changes only its own screen": function () {
            const values = () => BrightnessState.screens.map(s => s.value);
            const before = values();
            BrightnessState.step("DP-2", 5);
            BrightnessState.step("DP-9", 5);
            t.eq(values(), [before[0], before[1], before[2] + 5]);
        },
        "whatever opens has the dimming put on top of it": function () {
            let n = 0;
            const count = () => n++;
            BrightnessState.surfaceOpened.connect(count);
            const screen = Quickshell.screens[0];
            sidebarPopovers.close();
            t.wait(() => !sidebarPopovers.visible);
            for (const [name, open, close] of [
                ["popovers", () => sidebarPopovers.openCalendar(screen), () => sidebarPopovers.close()],
                ["launcher", () => appLauncher.open(screen), () => appLauncher.close()],
                ["settings", () => settingsDialog.open(screen), () => settingsDialog.close()],
                ["power", () => powerDialog.open(screen), () => powerDialog.close()]]) {
                n = 0;
                open();
                t.wait(100);
                t.eq([name, n > 0], [name, true]);
                close();
                t.wait(200);
            }
            n = 0;
            notificationToasts.toasts.clear();
            t.run("gdbus", "call", "--session", "--dest", "org.freedesktop.Notifications", "--object-path", "/org/freedesktop/Notifications",
                  "--method", "org.freedesktop.Notifications.Notify", "x", "0", "", "toast", "", "[]", "{}", "0");
            t.wait(() => n > 0);
            BrightnessState.surfaceOpened.disconnect(count);
            sidebarPopovers.openBrightness(screen);
            t.wait(50);
        },
        "a refused change is shown, and the real value comes back": function () {
            t.run("touch", t.home + "/brightness.fail");
            t.wait(100);
            BrightnessState.set("eDP-1", 20);
            t.wait(() => BrightnessState.error !== "" && !BrightnessState.looking && BrightnessState.screens[1].value === 80);
            t.textItem(sidebarPopovers.contentItem, "Error: DDC failed");
            sidebarPopovers.toggleBrightness(Quickshell.screens[0]);
            t.eq(sidebarPopovers.activePopup, "");
        },
        "the launcher finds Settings and its pages, only by searching": function () {
            appLauncher.open(Quickshell.screens[0]);
            t.wait(() => appLauncher.filteredApps.length === 3);
            appLauncher.filterApps("settings");
            t.eq([appLauncher.filteredApps[0].name, appLauncher.filteredApps.length], ["Settings", 1 + settingsDialog.tabs.length]);
            appLauncher.filterApps("trackpad");
            t.eq(appLauncher.filteredApps.map(a => a.name), ["Input"]);
            const before = root.settingsStarts().length;
            appLauncher.launchCurrent();
            t.wait(() => settingsDialog.visible && !appLauncher.visible);
            t.wait(() => root.settingsStarts().length === before + 1);
            t.eq(root.settingsStarts()[before].split(" ")[1], "tab=input");
            settingsDialog.close();
            t.wait(() => !settingsDialog.visible);
        },
        "the audio analyzer listens only while sound plays": function () {
            t.wait(1200);   // a restart left from the case above would land here
            const n = root.spectrumCalls().length;
            t.run("sh", "-c", "touch $HOME/spectrum.live");
            t.wait(1200);
            t.eq(root.spectrumCalls().length, n, "not started while quiet");
            AudioSpectrum.playing = true;
            t.wait(() => AudioSpectrum.running && AudioSpectrum.active);
            t.eq(root.spectrumCalls().length, n + 1, "started once");
            AudioSpectrum.playing = false;
            t.wait(() => !AudioSpectrum.running && !AudioSpectrum.active);
            t.eq(AudioSpectrum.levels, [0, 0, 0, 0]);
            t.wait(1200);
            t.eq(root.spectrumCalls().length, n + 1, "and not started again");
        },
        "a toast its app closes leaves with its text, and the others stay": function () {
            const call = (method, ...args) => t.run("gdbus", "call", "--session", "--dest", "org.freedesktop.Notifications",
                "--object-path", "/org/freedesktop/Notifications", "--method", "org.freedesktop.Notifications." + method, ...args);
            const notify = text => call("Notify", "app", "0", "", text, "", "[]", "{}", "0");
            const cards = () => t.find(notificationToasts.contentItem, i => i.toastId !== undefined);
            notificationToasts.toasts.clear();
            notify("first");
            t.wait(() => cards().length === 1);
            const first = cards()[0];
            notify("second");
            t.wait(() => cards().length === 2);
            t.ok(cards().includes(first), "the first card is not rebuilt when another comes");
            const shown = [];
            first.shownChanged.connect(() => shown.push(first.shown?.summary));
            call("CloseNotification", String(first.toastId));   // what Discord does before its next message
            t.wait(() => notificationToasts.toasts.count === 1);
            t.eq(shown, ["first"], "the closing card keeps its text");
            t.eq(cards().map(c => c.shown.summary), ["second"]);
        },
        "the workspaces stay centred, clear of the media and the bottom, also on a short screen": function () {
            const items = t.find(layoutWindows[0].contentItem, i => t.isType(i, "Workspaces_"));
            t.eq(items.length, 1, "one workspaces capsule");
            const ws = items[0];
            const sidebar = ws.parent;
            const media = t.find(sidebar, i => t.isType(i, "MediaPlayer_"))[0];
            const bottom = t.find(sidebar, i => t.isType(i, "ActionCluster_"))[0].parent;
            const show = n => {
                const list = {};
                for (let i = 1; i <= n; i++)
                    list[i] = { id: i, idx: i, output: ws.screenName, is_active: i === 1, is_focused: i === 1, is_urgent: false, active_window_id: null };
                Niri.workspaces = list;
            };
            const settle = () => { let last = -1; t.wait(() => { const now = ws.y + ws.height + ws.gap; const same = now === last; last = now; return same; }); };
            const clear = what => {
                t.ok(ws.y >= media.y + media.height + 12 - 0.5, what + ": clear of the media capsule");
                t.ok(ws.y + ws.height <= bottom.y - 12 + 0.5, what + ": clear of the bottom cluster");
            };
            const tall = sidebar.height;

            sidebar.height = 1080;
            show(3);
            t.wait(100); settle();
            t.eq(Math.round(ws.y + ws.height / 2), 540, "centred on the whole sidebar");
            t.eq(ws.gap, 10, "the full gap when there is room");
            const mediaSize = media.height;
            AudioSpectrum.active = true;
            t.wait(100);
            t.eq(media.height, mediaSize, "the media capsule keeps its size while sound plays");
            AudioSpectrum.active = false;
            clear("1080, 3 workspaces");

            sidebar.height = 720;   // a 1080p laptop at 150%
            show(6);
            t.wait(100); settle();
            clear("720, 6 workspaces");

            // Whatever the bottom cluster holds here, leave room 12px short of what 6 pills
            // need at the full gap: they must move closer, not cross either neighbour.
            const full = 2 * ws.verticalPad + ws.activePillSize + 5 * ws.pillSize + 5 * ws.fullGap;
            sidebar.height += full - 12 - ws.maxHeight;
            t.wait(100); settle();
            clear("12px short");
            t.ok(ws.gap < 10 && ws.gap >= 6, "the pills move closer, but not closer than 6: " + ws.gap);

            show(2);
            t.wait(100); settle();
            t.eq(ws.gap, 10, "the gap comes back when there is room again");
            sidebar.height = tall;
        },
        "with nothing playing, previous and next are muted and the bars rest flat": function () {
            const media = t.find(layoutWindows[0].contentItem, i => t.isType(i, "MediaPlayer_"))[0];
            t.eq([media.hasMedia, media.previousEnabled, media.nextEnabled], [false, false, false]);
            const bars = t.find(media, i => t.isType(i, "QQuickRectangle") && i.width === 3);
            t.eq(bars.length, 4, "four bars");
            AudioSpectrum.active = false;
            t.wait(() => bars.every(b => b.height === 3));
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
        "a long app list gets a scroll marker in its margin, a short one none": function () {
            appLauncher.open(Quickshell.screens[0]);
            t.wait(() => appLauncher.filteredApps.length === 3);
            const list = t.find(appLauncher.contentItem, i => t.isType(i, "AppList"))[0];
            const pill = Array.from(list.children).find(c => t.isType(c, "ScrollPill"));
            t.ok(!pill.scrollable && !pill.visible, "three apps fit: no marker");
            const apps = appLauncher.filteredApps;
            appLauncher.filteredApps = [].concat(apps, apps, apps, apps);
            t.wait(() => pill.scrollable && pill.visible);
            const view = pill.view, right = i => i.mapToItem(list, i.width, 0).x;
            t.ok(pill.mapToItem(list, 0, 0).x >= right(view), "beside the rows, not over them");
            t.ok(right(pill) <= list.width, "inside the launcher");
            appLauncher.close();
        },
        "a long notification list scrolls inside its card, with its edge fading; a short one doesn't": function () {
            Notifications.dismissAll();
            const send = n => t.run("gdbus", "call", "--session", "--dest", "org.freedesktop.Notifications", "--object-path", "/org/freedesktop/Notifications",
                "--method", "org.freedesktop.Notifications.Notify", "app", "0", "", "summary " + n, "body", "[]", "{}", "0");
            send(1);
            t.wait(() => Notifications.count === 1);
            sidebarPopovers.openNotifications(Quickshell.screens[0]);
            const pop = sidebarPopovers.cards.notifications;
            const inbox = t.find(pop, i => t.isType(i, "InboxPage"))[0];
            const list = inbox.noteList;
            t.wait(300);
            t.ok(!list.interactive && !list.layer.enabled, "one fits: no scrolling, no fade");
            for (let n = 2; n <= 10; n++) send(n);
            t.wait(() => Notifications.count === 10);
            t.wait(() => list.interactive && list.contentHeight > list.height, "ten scroll");
            t.ok(list.layer.enabled, "with the edge fading");
            const card = pop.cardItem, bottom = list.mapToItem(card, 0, list.height).y;
            t.ok(bottom <= card.height, "inside the card: " + bottom + " of " + card.height);
            sidebarPopovers.close();
            Notifications.dismissAll();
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
        "toasts sit at the top middle of the desktop, between the left bar and the right frame": function () {
            const theme = notificationToasts.themeData, pad = theme.outer_padding ?? 14, side = theme.sidebar_width ?? 50;
            const w = notificationToasts.screen.width;
            const desktopLeft = side + pad, desktopRight = w - pad;
            const left = notificationToasts.windowLeft + notificationToasts.shadowRoom;
            t.eq(left + notificationToasts.toastWidth / 2, (desktopLeft + desktopRight) / 2);
        },
        "the frame's shadow comes with its setting, changes strength and goes": function () {
            const win = layoutWindows[0].frameShadow;
            const painted = () => t.find(win, i => i.objectName === "frameShadow").length;
            // The blur that is shown, as [reach, darkness]: real numbers, not ones that draw nothing.
            const blur = () => t.find(win, i => i.objectName === "frameShadowBlur")
                .map(e => [e.blurMax, Math.round(e.opacity * 100) / 100]);
            const before = root.themeData;
            const shadow = v => root.themeData = Object.assign({}, before, { frame_shadow: v });
            t.eq([win.visible, painted()], [false, 0], "off by default");
            shadow("soft");
            t.wait(() => win.visible && win.strength === "soft" && painted() === 1);
            t.eq(blur(), [[58, 0.7]]);
            shadow("deep");
            t.wait(() => win.strength === "deep" && painted() === 1);
            t.eq(blur(), [[64, 0.98]]);
            const chassis = layoutWindows[0];
            const opening = () => [win.openX, win.openY, win.openW, win.openH];
            const cutout = () => [chassis.cutoutX, chassis.cutoutY, chassis.cutoutW, chassis.cutoutH];
            t.eq(opening(), cutout(), "the opening is the chassis's");
            const rest = chassis.cutoutW;
            settingsDialog.open(chassis.screen, "general");
            t.wait(() => chassis.cutoutW < rest - 20);
            t.eq(opening(), cutout(), "and follows the frame as Settings widens it");
            settingsDialog.close();
            t.wait(() => chassis.cutoutW === rest);
            shadow("sideways");
            t.wait(() => !win.visible && painted() === 0);
            root.themeData = before;
        },
        "floating cards cast the frame's shadow, under the card, and lose it when it's off": function () {
            const before = root.themeData;
            const shadow = v => root.themeData = Object.assign({}, before, { frame_shadow: v });
            sidebarPopovers.openCalendar(Quickshell.screens[0]);
            const card = sidebarPopovers.cards.calendar.cardItem;
            const casts = () => t.find(sidebarPopovers.cards.calendar, i => i.objectName === "cardShadow");
            t.eq(casts().length, 0, "none while shadows are off");
            shadow("deep");
            t.wait(() => casts().length === 1);
            const s = casts()[0];
            t.wait(() => Math.abs(s.color.a - 0.7) < 0.01);
            t.eq([s.x, s.y, s.width, s.height, s.radius], [card.x, card.y, card.width, card.height, card.radius], "under the card");
            t.eq([s.blur, s.offset.y], [64, 13]);
            t.ok(s.parent === card.parent && s.z <= card.z, "beside the card, behind it");
            shadow("faint");
            t.wait(() => Math.abs(s.color.a - 0.35) < 0.01 && s.blur === 52);
            shadow("off");
            t.wait(() => casts().length === 0);
            sidebarPopovers.close();
            root.themeData = before;
        },
        "idle workspace dots follow the capsule's colors, so they show on every base": function () {
            const ws = t.find(layoutWindows[0].contentItem, i => t.isType(i, "Workspaces_"))[0];
            const before = root.themeData;
            root.themeData = Object.assign({}, before, { surface_variant: "#222222", foreground_muted: "#8c8c8c" });
            t.wait(() => String(ws.inactiveColor) === "#383838");   // Minimal: as it always was
            root.themeData = Object.assign({}, before, { surface_variant: "#26313a", foreground_muted: "#8ea0b1" });
            t.wait(() => String(ws.inactiveColor) === "#3c4853");   // Gray, rich: lighter, and tinted like the capsule
            root.themeData = before;
        },
        "the media capsule takes the support color, and the accent without one": function () {
            const media = t.find(layoutWindows[0].contentItem, i => t.isType(i, "MediaPlayer"))[0];
            const before = root.themeData;
            root.themeData = Object.assign({}, before, { accent: "#61c7db", support_color: "#88bdf9" });
            t.wait(() => String(media.accentColor) === "#88bdf9");
            const rest = Object.assign({}, before, { accent: "#61c7db" });
            delete rest.support_color;
            root.themeData = rest;
            t.wait(() => String(media.accentColor) === "#61c7db");
            root.themeData = before;
        },
        "the side bar's pages take the theme the side bar has": function () {
            const cluster = t.find(layoutWindows[0].contentItem, i => t.isType(i, "ActionCluster"))[0];
            const before = root.themeData;
            root.themeData = Object.assign({}, before, { accent: "#61c7db", support_color: "#88bdf9" });
            t.wait(() => String(cluster.supportColor) === "#88bdf9", "the side bar's levels take the support color");
            for (const name of ["notifications", "audio", "brightness", "network", "bluetooth", "media"])
                t.eq(String(sidebarPopovers.cards[name].host.accent), "#61c7db", name + ": the accent");
            const rest = Object.assign({}, before, { accent: "#61c7db" });
            delete rest.support_color;
            root.themeData = rest;
            t.wait(() => String(cluster.supportColor) === "#61c7db", "and the accent without one");
            root.themeData = before;
        },
        "the launcher's glass is the blurred wallpaper where the card is, and fades and moves with it": function () {
            const speed = Motion.speedFactor;
            Motion.setSpeed(1.4);
            appLauncher.open(Quickshell.screens[0]);
            t.wait(() => t.find(appLauncher.contentItem, i => t.isType(i, "WallpaperGlass")).length === 1, "seen as the card fades in");
            const glass = t.find(appLauncher.contentItem, i => t.isType(i, "WallpaperGlass"))[0];
            const picture = t.find(glass, i => i.objectName === "glassImage")[0];
            const card = glass.target;
            const same = () => {
                t.eq([glass.x, glass.y, glass.width, glass.height], [card.x, card.y, card.width, card.height], "on the card");
                t.eq(glass.opacity, card.opacity, "as see-through as the card");
                const corner = picture.mapToItem(appLauncher.contentItem, 0, 0);
                t.eq([Math.round(corner.x), Math.round(corner.y)], [0, 0], "the picture where it is on the screen");
                const area = t.find(glass, i => i.objectName === "glassArea")[0].mapToItem(appLauncher.contentItem, 0, 0);
                const at = card.mapToItem(appLauncher.contentItem, 0, 0);
                t.eq([Math.round(area.x - at.x), Math.round(area.y - at.y)], [card.border.width, card.border.width], "inside the border");
                t.eq([picture.width, picture.height], [appLauncher.width, appLauncher.height], "filling the screen");
            };
            t.eq(glass.source, root.glassSource);
            t.ok(card.opacity < 0.95, "found mid fade-in");
            same();
            t.wait(() => card.opacity === 1 && card.yOffset === 0);
            same();
            appLauncher.close();
            t.wait(() => !appLauncher.visible);
            Motion.setSpeed(speed);
        },
        "each popover card and panel has the glass where it is on the screen, fading and sliding with it": function () {
            const speed = Motion.speedFactor;
            Motion.setSpeed(1.4);
            const check = (open, name, panels) => {
                open(Quickshell.screens[0]);
                const glasses = () => t.find(sidebarPopovers.cards[name], i => i.objectName === "wallpaperGlass");
                // a page built of cards: one per card it shows (Sound's Input only with a microphone)
                const want = panels >= 0 ? panels : sidebarPopovers.cards[name].cardColumn.children.filter(c => c.visible && c.radius !== undefined).length;
                t.wait(() => glasses().length === want, name + ": one glass per panel, mid fade-in");
                const card = sidebarPopovers.cards[name].cardItem;
                const midFade = card.opacity < 0.95;
                for (const g of glasses()) {
                    const at = g.target.mapToItem(sidebarPopovers.contentItem, 0, 0);
                    const picture = t.find(g, i => i.objectName === "glassImage")[0];
                    const corner = picture.mapToItem(sidebarPopovers.contentItem, 0, 0);
                    t.eq([Math.round(corner.x), Math.round(corner.y)], [0, 0], name + ": the picture where it is on the screen");
                    const area = t.find(g, i => i.objectName === "glassArea")[0].mapToItem(sidebarPopovers.contentItem, 0, 0);
                    t.eq([Math.round(area.x - at.x), Math.round(area.y - at.y)], [g.target.border.width, g.target.border.width], name + ": inside the border");
                    t.eq([g.width, g.height], [g.target.width, g.target.height], name + ": the panel's size");
                    // As drawn: the glass's own opacity times its parents', as the card's is.
                    const drawn = i => { let o = 1; for (; i && i !== sidebarPopovers.contentItem; i = i.parent) o *= i.opacity; return o; };
                    t.eq(Math.round(drawn(g) * 1000), Math.round(drawn(card) * 1000), name + ": as see-through as the card");
                    t.eq(g.source, root.glassSource);
                }
                sidebarPopovers.close();
                t.wait(() => glasses().length === 0, name + ": gone with the card");
                return midFade;
            };
            // a page built of cards: each of its cards has its own glass, and the popover none
            const fading = [check(sidebarPopovers.openCalendar, "calendar", 1), check(sidebarPopovers.openAudio, "audio", -1),
                            check(sidebarPopovers.openBrightness, "brightness", 1), check(sidebarPopovers.openNotifications, "notifications", 1)];
            t.ok(fading.some(f => f), "seen at least once mid fade-in");
            t.wait(() => !sidebarPopovers.visible);
            Motion.setSpeed(speed);
        },
        "the frame's glass is the blurred wallpaper, cut to the frame as Settings widens it": function () {
            const chassis = layoutWindows[0];
            const glass = t.find(chassis.contentItem, i => i.objectName === "frameGlass");
            t.eq(glass.length, 1, "drawn");
            t.eq([glass[0].x, glass[0].y, glass[0].width, glass[0].height], [0, 0, chassis.width, chassis.height], "over the whole screen, under the frame");
            t.eq(String(glass[0].children[0].source), root.glassSource);
            const shape = chassis.frameGlassShape;
            const opening = () => [shape.cutoutX, shape.cutoutY, shape.cutoutW, shape.cutoutH, shape.cornerR];
            // 1 px short of the opening, off the frame's soft edge
            const cutout = () => [chassis.cutoutX - 1, chassis.cutoutY - 1, chassis.cutoutW + 2, chassis.cutoutH + 2, chassis.cornerR + 1];
            t.eq(opening(), cutout(), "cut where the opening is");
            const rest = chassis.cutoutW;
            settingsDialog.open(chassis.screen, "general");
            t.wait(() => chassis.cutoutW < rest - 20);
            t.eq(opening(), cutout(), "and follows the frame as Settings widens it");
            settingsDialog.close();
            t.wait(() => chassis.cutoutW === rest);
        },
        "the glass is its own picture, also with the blur off: never the windows under the cards": function () {
            const chassis = layoutWindows[0];
            const frame = () => t.find(chassis.contentItem, i => i.objectName === "frameGlass").length;
            t.ok(root.glassSource.includes("/.cache/theme/wallpaper_glass.jpg?v="), "the glass's picture, not the overview's");
            const before = root.themeData;
            root.themeData = Object.assign({}, before, { blur: 0 });
            t.wait(() => root.themeData.blur === 0);
            t.ok(root.glassSource.includes("/.cache/theme/wallpaper_glass.jpg?v="), "off: still the glass's picture");
            t.eq(frame(), 1, "the frame keeps it");
            appLauncher.open(Quickshell.screens[0]);
            t.wait(() => t.find(appLauncher.contentItem, i => i.objectName === "wallpaperGlass").length === 1, "and the launcher's card");
            appLauncher.close();
            t.wait(() => !appLauncher.visible);
            root.themeData = before;
        },
        "a dark glass gets see-through cards, so it shows as much as a light one": function () {
            const chassis = layoutWindows[0];
            // The frame and the cards at its edges go by the glass's middle value, the launcher by what is behind the windows
            const edges = () => [chassis.chassisOpacity, sidebarPopovers.chassisOpacity];
            const near = (want, launcher, why) => t.wait(() => edges().every(v => Math.abs(v - want) < 0.002)
                && Math.abs(appLauncher.chassisOpacity - launcher) < 0.002, why + ": " + edges() + " " + appLauncher.chassisOpacity);
            const glass = (level, behind) => t.run("sh", "-c", "printf '{\"level\": " + level + ", \"behind\": " + behind
                + "}' > $HOME/.cache/theme/g && mv $HOME/.cache/theme/g $HOME/.cache/theme/wallpaper_glass.json");
            const before = root.themeData;
            root.themeData = Object.assign({}, before, { background: "#000000", chassis_opacity: 0.92 });
            // The launcher: the brightest tenth (behind) may come through 22/255 above its color
            glass(0.5, 0.7);
            near(0.92, 1 - (22 / 255) / 0.7, "a light glass: the edges keep the chosen opacity, the launcher as its text allows");
            glass(0.125, 0.125);
            near(0.8208, 0.72, "a dark one: the edges let through as much as a light one shows, 8% of 0.28 over 0.125");
            glass(0.01, 0.01);
            near(0.72, 0.72, "never more than 0.2 under the chosen, so text stays on a dark glass");
            glass(0.125, 0.6);
            near(0.8208, 1 - (22 / 255) / 0.6, "dark edges and a sunlit middle: the launcher, in the middle, stays solid");
            root.themeData = Object.assign({}, before, { background: "#808080", chassis_opacity: 0.92 });
            glass(0.5, 0.5);
            near(0.72, 0.72, "it is the contrast with the card's color that shows, not brightness");
            root.themeData = Object.assign({}, before, { background: "#000000", chassis_opacity: 0.8 });
            near(0.8, 0.8, "never more solid than the chosen opacity");
            glass(0.01, 0.01);
            near(0.6, 0.6, "and the most it drops is under the chosen one");
            t.run("sh", "-c", "printf '{\"level\": 0.5}' > $HOME/.cache/theme/g && mv $HOME/.cache/theme/g $HOME/.cache/theme/wallpaper_glass.json");
            t.wait(() => Glass.level === 0.5);
            t.eq(Glass.behind, 0.01, "a file without it keeps the last, never easing through dark on the way");
            glass("\"bright\"", 0.3);
            t.wait(() => Glass.behind === 0.3);
            t.eq(Glass.level, 0.5, "a damaged value keeps the last level");
            root.themeData = before;
        },
        "launcher icons: a web app's file gives way to the theme's icon of its name; only the selected one in color": function () {
            appLauncher.open(Quickshell.screens[0]);
            t.wait(() => appLauncher.filteredApps.length === 3);
            const tiles = () => t.find(appLauncher.contentItem, i => i.glyph !== undefined && i.selected !== undefined && i.icon !== undefined);
            const tile = name => tiles().find(i => i.name === name);
            t.wait(() => tile("Editor") && tile("Terminal") && tile("Files"));
            t.eq(tile("Editor").source, "file:///nowhere/webapps/icons/iro-site.png", "no theme icon of its name");
            t.eq(tile("Files").source, "");
            const editor = tile("Editor");
            editor.lookup = name => name === "iro-site" ? "image://icon/iro-site" : "";
            t.eq(editor.source, "image://icon/iro-site");
            editor.lookup = name => "";
            t.eq(editor.source, "file:///nowhere/webapps/icons/iro-site.png");
            // Read even while hidden: the test's icons are files that don't exist
            const image = i => i.children.find(c => t.isType(c, "QQuickImage"));
            const gray = i => i.children.find(c => String(c).includes("MultiEffect"));
            for (let step = 0; step < 3; step++) {
                // The colored icon shows only on the selected tile, the gray one on the others
                t.wait(() => tiles().every(i => image(i).opacity === (i.selected ? 1 : 0) && gray(i).opacity === (i.selected ? 0 : 1)));
                t.eq(tiles().filter(i => i.selected).length, 1);
                appLauncher.navigateDown();
            }
            appLauncher.close();
        },
        "a toast's glass is the blurred wallpaper where the card is on the screen, still as the card slides in": function () {
            const speed = Motion.speedFactor;
            Motion.setSpeed(1.4);
            notificationToasts.toasts.clear();
            // A real notification: the model's notif role already holds objects from the bus
            t.run("gdbus", "call", "--session", "--dest", "org.freedesktop.Notifications", "--object-path", "/org/freedesktop/Notifications",
                  "--method", "org.freedesktop.Notifications.Notify", "app", "0", "", "glass", "", "[]", "{}", "0");
            const win = notificationToasts.contentItem;
            const glasses = () => t.find(win, i => i.objectName === "wallpaperGlass");
            t.wait(() => glasses().length === 1, "seen as the card fades in");
            const g = glasses()[0], card = g.target;
            const check = what => {
                const picture = t.find(g, i => i.objectName === "glassImage")[0];
                const corner = picture.mapToItem(win, 0, 0);
                // The window starts windowLeft from the screen's left edge, at its top
                t.eq([Math.round(corner.x), Math.round(corner.y)], [-notificationToasts.windowLeft, 0], what + ": the picture where it is on the screen");
                t.eq([picture.width, picture.height], [notificationToasts.screen.width, notificationToasts.screen.height], what + ": the screen's size, not the window's");
                const area = t.find(g, i => i.objectName === "glassArea")[0].mapToItem(win, 0, 0);
                const at = card.mapToItem(win, 0, 0);
                t.eq([Math.round(area.x - at.x), Math.round(area.y - at.y)], [card.border.width, card.border.width], what + ": inside the border");
                t.eq(g.opacity, card.opacity, what + ": as see-through as the card");
            };
            t.eq(g.source, root.glassSource);
            t.ok(card.opacity < 0.95, "found mid fade-in");
            check("sliding in");
            t.wait(() => card.opacity === 1);
            check("in place");
            t.ok(card.color.a < 1 && Math.abs(card.color.a - notificationToasts.chassisOpacity) < 0.01, "see-through by the glass's rule");
            notificationToasts.toasts.clear();
            Motion.setSpeed(speed);
        },
        "the launcher is in the middle of the desktop inside the frame, and of the screen over a fullscreen window": function () {
            const screen = Quickshell.screens[0], side = root.themeData.sidebar_width ?? 50;
            const saved = [Niri.workspaces, Niri.windows];
            appLauncher.open(screen);
            t.wait(() => t.find(appLauncher.contentItem, i => t.isType(i, "WallpaperGlass")).length === 1);
            const card = t.find(appLauncher.contentItem, i => t.isType(i, "WallpaperGlass"))[0].target;
            const middle = () => Math.round(card.mapToItem(appLauncher.contentItem, card.width / 2, 0).x);
            // The launcher's window is the screen (here a test window, not a layer, so its own width)
            const w = appLauncher.width;
            t.eq(middle(), Math.round((w + side) / 2), "inside the frame");
            root.fullscreen(screen, true);
            t.wait(() => middle() === Math.round(w / 2), "the screen's middle over a fullscreen window");
            root.fullscreen(screen, false);
            t.wait(() => middle() === Math.round((w + side) / 2), "back inside the frame when it leaves fullscreen");
            appLauncher.close();
            t.wait(() => !appLauncher.visible);
            Niri.workspaces = saved[0];
            Niri.windows = saved[1];
        },
        "toasts go to the screen's middle over a fullscreen window, and a stack that shows stays where it is": function () {
            const screen = notificationToasts.screen, side = root.themeData.sidebar_width ?? 50;
            const saved = [Niri.workspaces, Niri.windows];
            const notify = text => t.run("gdbus", "call", "--session", "--dest", "org.freedesktop.Notifications", "--object-path",
                "/org/freedesktop/Notifications", "--method", "org.freedesktop.Notifications.Notify", "app", "0", "", text, "", "[]", "{}", "0");
            const middle = () => notificationToasts.windowLeft + notificationToasts.shadowRoom + notificationToasts.toastWidth / 2;
            const desktop = Math.round((screen.width + side) / 2), whole = Math.round(screen.width / 2);
            notificationToasts.toasts.clear();
            notify("one");
            t.wait(() => notificationToasts.toasts.count === 1);
            t.eq(middle(), desktop, "inside the frame, on the launcher's line");
            root.fullscreen(screen, true);
            notify("two");
            t.wait(() => notificationToasts.toasts.count === 2);
            t.eq(middle(), desktop, "a stack that shows stays put when a window goes fullscreen");
            notificationToasts.toasts.clear();
            notify("three");
            t.wait(() => notificationToasts.toasts.count === 1);
            t.eq(middle(), whole, "a new stack over the fullscreen window is in the screen's middle");
            root.fullscreen(screen, false);
            notify("four");
            t.wait(() => notificationToasts.toasts.count === 2);
            t.eq(middle(), whole, "and stays there when the window leaves fullscreen");
            notificationToasts.toasts.clear();
            notify("five");
            t.wait(() => notificationToasts.toasts.count === 1);
            t.eq(middle(), desktop, "the next stack is inside the frame again");
            notificationToasts.toasts.clear();
            Niri.workspaces = saved[0];
            Niri.windows = saved[1];
        },
        "Settings grows the right frame on its screen, and folds it again": function () {
            const chassis = layoutWindows[0];
            const slot = t.find(chassis.contentItem, i => t.isType(i, "SettingsSlot"))[0];
            settingsDialog.open(chassis.screen, "general");
            t.eq(slot.open, true);
            settingsDialog.close();
            t.eq(slot.open, false);
            t.wait(() => !settingsDialog.visible && slot.folded);
        },
        "the shell tells Settings where its frame makes room for the pages: at start, and when it changes": function () {
            const chassis = layoutWindows[0], name = chassis.screen.name;
            const slot = t.find(chassis.contentItem, i => t.isType(i, "SettingsSlot"))[0];
            const w = chassis.width, h = chassis.height, panel = SettingsTabs.panelWidth;
            t.eq(slot.area, [w - 14 - panel, 14, panel, h - 28], "at the right, inside the frame");
            t.eq(settingsDialog.areas[name], JSON.stringify(slot.area));
            t.wait(() => settingsDialog.running);
            const started = t.calls("settings-areas ");
            t.ok(started.length > 0 && JSON.parse(started[started.length - 1].slice("settings-areas ".length))[name] === JSON.stringify(slot.area),
                 "a Settings starting gets them all: " + started[started.length - 1]);
            const before = root.themeData, calls = root.settingsCalls().length;
            root.themeData = Object.assign({}, before, { outer_padding: 20 });
            const moved = [w - 20 - panel, 20, panel, h - 40];
            t.wait(() => root.settingsCalls().slice(calls).includes("area " + name + " " + JSON.stringify(moved)), "one running gets the change");
            const sent = root.settingsCalls().length;
            root.themeData = Object.assign({}, before, { outer_padding: 20, accent: "#123456" });
            t.wait(200);
            t.eq(root.settingsCalls().length, sent, "and nothing when the room stays the same");
            root.themeData = before;
            t.wait(() => settingsDialog.areas[name] === JSON.stringify(slot.area) && slot.area[0] === w - 14 - panel);
        },
        "the chassis tells the rest of the shell where things are (Frame), and a binding follows it": function () {
            const chassis = layoutWindows[0], name = chassis.screen.name, w = chassis.width, h = chassis.height;
            t.ok(Frame.reportFor(name) !== null, "it reports");
            t.eq(Frame.insets(name), { left: 64, top: 14, right: 14, bottom: 14 });
            const watcher = { get width() { return frameWatch.openingWidth; } };
            frameWatch.screenName = name;
            t.wait(() => Frame.opening(name).width === w - 64 - 14);
            t.eq(Frame.opening(name), { x: 64, y: 14, width: w - 78, height: h - 28, radius: chassis.cornerR });
            t.eq(watcher.width, w - 78);
            t.eq(Frame.handle("hub", "toggle"), false, "no hub");
            settingsDialog.open(chassis.screen, "general");
            t.wait(() => watcher.width === w - 78 - SettingsTabs.panelWidth, "a binding follows the opening as Settings widens the frame");
            settingsDialog.close();
            t.wait(() => watcher.width === w - 78);
            frameWatch.screenName = "-";
            const slot = t.find(chassis.contentItem, i => t.isType(i, "SettingsSlot"))[0];
            t.eq(Frame.settingsArea(name), slot.area);
            const clock = t.find(chassis.contentItem, i => t.isType(i, "VerticalClock"))[0];
            t.eq(Frame.popoverAnchor(name, "calendar"), { x: 64, y: clock.y, align: "top" }, "the calendar beside the clock");
            t.eq(Frame.popoverAnchor(name, "audio"), { x: 64, y: h - 14, align: "bottom" }, "the rest on the bottom line");
            t.eq(Frame.handle("calendar", "toggle"), true);
            t.eq(sidebarPopovers.activePopup, "calendar");
            t.eq(Frame.handle("calendar", "close"), true);
            t.eq(sidebarPopovers.activePopup, "");
            t.eq([Frame.handle("hub", "spin"), Frame.handle("dock", "open")], [false, false], "what it doesn't have");
        },
        "what a report leaves out is today's layout": function () {
            const fake = { screenName: "elsewhere" };
            Frame.attach(fake);
            t.eq(Frame.insets("elsewhere"), { left: 64, top: 14, right: 14, bottom: 14 });
            t.eq(Frame.popoverAnchor("elsewhere", "calendar"), { x: 64, y: 54, align: "top" });
            t.eq(Frame.settingsArea("elsewhere")[2], SettingsTabs.panelWidth);
            Frame.attach(fake);
            t.eq(Frame.reports.filter(r => r === fake).length, 1, "attached once");
            Frame.detach(fake);
            t.eq(Frame.reportFor("elsewhere"), null);
        },
        "niri keeps windows clear of what the layout reports: the side bar and the frame": function () {
            const spacers = spacerSets.instances[0], name = layoutWindows[0].screen.name;
            t.eq(spacers.zones, [64, 14, 14, 14], "left, top, right, bottom");
            const before = root.themeData;
            root.themeData = Object.assign({}, before, { sidebar_width: 60, outer_padding: 10 });
            t.wait(() => spacers.zones.join() === [70, 10, 10, 10].join(), "and follow it");
            t.eq(Frame.insets(name), { left: 70, top: 10, right: 10, bottom: 10 });
            root.themeData = before;
            t.wait(() => spacers.zones.join() === [64, 14, 14, 14].join());
        },
        "side popovers open where the layout says, and not where it has none": function () {
            const chassis = layoutWindows[0], screen = chassis.screen, name = screen.name, h = chassis.height;
            const clock = t.find(chassis.contentItem, i => t.isType(i, "VerticalClock"))[0];
            sidebarPopovers.openCalendar(screen);
            t.wait(() => sidebarPopovers.cards.calendar.visible);
            t.eq([sidebarPopovers.cards.calendar.x, sidebarPopovers.cards.calendar.y], [64 + 10, clock.y], "beside the bar, level with the clock");
            sidebarPopovers.openAudio(screen);
            const audio = sidebarPopovers.cards.audio;
            t.wait(() => audio.visible && audio.height > 0);
            t.eq([audio.x, audio.y + audio.height], [64 + 10, h - 14 - 10], "on the bottom line");
            sidebarPopovers.close();
            t.wait(() => !sidebarPopovers.visible);
            // A layout with no side popovers
            const real = Frame.reportFor(name);
            const bare = { screenName: name, insets: real.insets, opening: real.opening, settingsArea: null,
                           popoverAnchor: () => null, closePanels: () => {}, handle: () => false };
            Frame.detach(real);
            Frame.attach(bare);
            sidebarPopovers.toggleCalendar(screen);
            sidebarPopovers.openAudio(screen);
            t.eq(sidebarPopovers.activePopup, "", "nothing opens");
            Frame.detach(bare);
            Frame.attach(real);
            t.eq(Frame.reportFor(name), real);
        },
        "the preset on every screen fills in all of what the shell asks of a layout": function () {
            t.eq(Frame.reports.length, Quickshell.screens.length, "one report a screen");
            for (const r of Frame.reports) {
                t.eq(Frame.parts.filter(p => r[p] === undefined), [], r.screenName + ": nothing left to today's defaults");
                t.eq(["popoverAnchor", "closePanels", "handle"].filter(f => typeof r[f] !== "function"), []);
                t.eq(["left", "top", "right", "bottom"].filter(k => typeof r.insets[k] !== "number"), [], "insets");
                t.eq(["x", "y", "width", "height", "radius"].filter(k => typeof r.opening[k] !== "number"), [], "opening");
                t.ok(r.settingsArea === null || (Array.isArray(r.settingsArea) && r.settingsArea.length === 4), "settingsArea");
            }
        },
        "the layout chosen in Settings is built on every screen, with its options, and a bad one gives the frame": function () {
            const dir = Quickshell.shellDir + "/presets", home = Quickshell.env("HOME");
            const probe = `import QtQuick
import Quickshell
import "../../components"
FloatingWindow {
    id: w
    objectName: "probe"
    property var modelData
    screen: modelData
    property var options: ({})
    property var themeData
    property string glassSource
    property string kanjiFont
    property var settings
    property var popovers
    property var launcher
    property var power
    signal powerRequested(var screen)
    implicitWidth: 100
    implicitHeight: 100
    QtObject {
        id: report
        readonly property string screenName: w.screen?.name ?? ""
        readonly property var insets: ({ left: 30, top: 0, right: 0, bottom: 0 })
        Component.onCompleted: Frame.attach(report)
        Component.onDestruction: Frame.detach(report)
    }
}
`;
            const about = JSON.stringify({ name: "Probe", options: [
                { key: "size", label: "Size", choices: [["small", "Small"], ["big", "Big"]], default: "small" },
                { key: "lit", label: "Lit", switch: true, default: false }] });
            t.run("sh", "-c", 'mkdir -p "$1/probe" "$1/broken" && printf %s "$2" >"$1/probe/Preset.qml" && printf %s "$3" >"$1/probe/preset.json"'
                  + ' && printf "FloatingWindow {" >"$1/broken/Preset.qml" && printf "{}" >"$1/broken/preset.json" && echo ok >"$4/probe-ready"',
                  "sh", dir, probe, about, home);
            t.wait(() => t.read("probe-ready") !== "");
            const before = t.read(".config/dotfiles/settings.json");
            if (before === "") {
                // The first save ever: the shell sees it when it reads the settings again
                t.run("sh", "-c", 'mkdir -p "$(dirname "$1")" && echo "{}" >"$1"', "sh", home + "/.config/dotfiles/settings.json");
                t.wait(() => t.read(".config/dotfiles/settings.json") !== "");
                UserSettings.load();
                t.wait(500);
            }
            const choose = values => t.run("sh", "-c", 'mkdir -p "$(dirname "$2")" && printf %s "$1" >"$2.tmp" && mv "$2.tmp" "$2"',
                                           "sh", JSON.stringify(values), home + "/.config/dotfiles/settings.json");
            const name = layoutWindows[0].screen.name, spacers = spacerSets.instances[0];

            choose({ preset: "probe", preset_probe_size: "big" });
            t.wait(() => layoutWindows.every(w => w?.objectName === "probe"), "the probe on every screen");
            t.eq(layoutWindows[0].options, { size: "big", lit: false }, "its options, defaults filled in");
            t.eq(Frame.reports.length, Quickshell.screens.length, "the frame's reports went with its windows");
            t.wait(() => spacers.zones[0] === 30, "niri's zones follow the new layout");
            t.eq(Frame.insets(name).left, 30);

            choose({ preset: "probe", preset_probe_size: "huge", preset_probe_lit: true });
            t.wait(() => layoutWindows[0].options.lit === true);
            t.eq(layoutWindows[0].options, { size: "small", lit: true }, "a value it doesn't have is its default");

            sidebarPopovers.openAudio(layoutWindows[0].screen);
            choose({ preset: "frame" });
            t.wait(() => layoutWindows.every(w => w?.frameShadow !== undefined), "back to the frame");
            t.eq(sidebarPopovers.activePopup, "", "what was open closed first");
            t.wait(() => spacers.zones[0] === 64);

            for (const bad of ["nothere", "broken"]) {
                const old = layoutWindows[0];
                choose({ preset: "probe" });
                t.wait(() => layoutWindows[0]?.objectName === "probe");
                choose({ preset: bad });
                t.wait(() => layoutWindows.every(w => w?.frameShadow !== undefined), bad + ": the frame instead");
                t.eq(Presets.name, "frame");
                t.ok(layoutWindows[0] !== old);
            }
            if (before === "") t.run("rm", "-f", home + "/.config/dotfiles/settings.json");
            else t.run("sh", "-c", 'printf %s "$1" >"$2"', "sh", before, home + "/.config/dotfiles/settings.json");
            t.wait(() => t.read(".config/dotfiles/settings.json") === before);
        },
        "the tab layout: the side bar on the left edge in each shape, capsules only when chosen, and no hub": function () {
            const home = Quickshell.env("HOME"), file = home + "/.config/dotfiles/settings.json";
            const before = t.read(".config/dotfiles/settings.json");
            const choose = values => t.run("sh", "-c", 'printf %s "$1" >"$2.tmp" && mv "$2.tmp" "$2"', "sh", JSON.stringify(values), file);
            choose({ preset: "tab" });
            t.wait(() => layoutWindows.every(w => w?.tab !== undefined), "the tab on every screen");
            const win = layoutWindows[0], name = win.screen.name, spacers = spacerSets.instances[0];
            t.eq(Frame.reports.length, Quickshell.screens.length);
            const r = Frame.reportFor(name);
            t.eq(Frame.parts.filter(p => r[p] === undefined), [], "it fills in the whole contract");
            t.eq(Frame.insets(name), { left: 58, top: 0, right: 0, bottom: 0 }, "windows start right of the tab, nothing else kept clear");
            t.wait(() => spacers.zones.join() === [58, 0, 0, 0].join());
            t.wait(() => win.tab.y === Math.round(win.height * 0.09), "short: a tenth of the screen above it");
            t.eq(win.height - win.tab.y - win.tab.height, Math.round(win.height * 0.09), "and below");
            t.eq(win.tab.x + win.tab.width, 58, "flush on the left edge");

            const ws = t.find(win.contentItem, i => t.isType(i, "Workspaces"))[0];
            t.eq(ws.surfaceColor.a, 0, "no capsules by default");
            t.eq(Frame.handle("hub", "toggle"), false, "no hub here");
            t.wait(() => JSON.parse(settingsDialog.areas[name] ?? "{}").card === true, "Settings is told to bring its own card");
            t.eq(JSON.parse(settingsDialog.areas[name]).area, Frame.settingsArea(name));

            sidebarPopovers.openCalendar(win.screen);
            t.wait(() => sidebarPopovers.cards.calendar.visible);
            const clock = t.find(win.contentItem, i => t.isType(i, "VerticalClock"))[0];
            t.eq([sidebarPopovers.cards.calendar.x, sidebarPopovers.cards.calendar.y], [58 + 10, Math.round(win.tab.y + clock.y)], "the calendar beside the tab, level with the clock");
            sidebarPopovers.close();
            t.wait(() => !sidebarPopovers.visible);
            const cluster = t.find(win.contentItem, i => t.isType(i, "ActionCluster"))[0];
            for (const name of ["bluetooth", "notifications"]) {
                sidebarPopovers["open" + name[0].toUpperCase() + name.slice(1)](win.screen);
                const card = sidebarPopovers.cards[name], button = cluster.buttonFor(name);
                t.wait(() => card.visible && card.height > 0 && card.opacity === 1);
                const middle = button.mapToItem(win.contentItem, 0, button.height / 2).y;
                const top = win.tab.y, bottom = win.tab.y + win.tab.height;
                const want = Math.round(Math.max(top, Math.min(bottom - card.height, middle - card.height / 2)));
                t.eq([card.x, card.y], [58 + 10, want], name + ": beside the tab, centred on its button, moved up or down to stay beside it");
                t.ok(card.y >= top && card.y + card.height <= bottom, name + ": within the tab's ends");
                sidebarPopovers.close();
                t.wait(() => !sidebarPopovers.visible);
            }
            // Taller than the tab: the screen's padding is the limit
            const real = Frame.reportFor(name), anchor = real.popoverAnchor("audio");
            const tall = win.height - 40;
            t.eq(sidebarPopovers.popoverY("audio", tall), Math.round(Math.max(14, Math.min(win.height - 14 - tall, anchor.y - tall / 2))), "a popover taller than the tab uses the screen");
            t.eq(sidebarPopovers.popoverY("audio", 40), Math.round(Math.max(anchor.top, Math.min(anchor.bottom - 40, anchor.y - 20))));

            choose({ preset: "tab", preset_tab_shape: "full", preset_tab_capsules: true });
            const gaps = Defaults.windowGaps;
            t.wait(() => win.tab.y === gaps && win.tab.height === win.height - 2 * gaps, "full height: the windows' gaps above and below");
            t.wait(() => ws.surfaceColor.a > 0, "capsules when chosen");
            t.ok(layoutWindows[0] === win, "an option changes the layout in place");

            choose({ preset: "tab", preset_tab_shape: "floating" });
            const half = Math.round(gaps * 0.75);
            t.wait(() => win.tab.x === half && win.tab.y === gaps, "floating: three quarters of the gaps from the screen's edge, its top and bottom level with the windows'");
            t.eq(Frame.insets(name).left + gaps, half + 58 + half, "and the windows as far right of it");
            t.wait(() => spacers.zones[0] === half + 58 + half - gaps);
            t.eq(t.find(win.contentItem, i => t.isType(i, "ScreenCorner")).length, 4, "the screen's four corners rounded");

            choose({ preset: "frame" });
            t.wait(() => layoutWindows[0]?.frameShadow !== undefined);
            const frameWs = () => t.find(layoutWindows[0].contentItem, i => t.isType(i, "Workspaces"))[0];
            t.wait(() => frameWs()?.surfaceColor.a > 0);
            const idle = String(frameWs().inactiveColor);
            choose({ preset: "frame", preset_frame_capsules: false });
            t.wait(() => frameWs().surfaceColor.a === 0, "the frame without capsules, when chosen");
            t.eq(String(frameWs().inactiveColor), idle, "its idle workspaces the same as with them");
            choose({ preset: "frame" });
            t.wait(() => frameWs().surfaceColor.a > 0, "and with them by default");

            if (before === "") t.run("rm", "-f", file);
            else t.run("sh", "-c", 'printf %s "$1" >"$2"', "sh", before, file);
            t.wait(() => t.read(".config/dotfiles/settings.json") === before);
            t.wait(() => layoutWindows.every(w => w?.frameShadow !== undefined), "back to the frame");
        },

        "a layout may take the launcher, the popovers, the wallpaper picker and the toasts; what it doesn't take, the shell does": function () {
            const kept = Frame.reports;
            const old = kept[0];
            const asked = [];
            Frame.reports = [{ screenName: old.screenName, insets: old.insets, opening: old.opening, settingsArea: old.settingsArea,
                               settingsCard: false, popoverAnchor: n => old.popoverAnchor(n), closePanels: () => {}, toasts: "own",
                               handle: (target, action) => { asked.push(target + " " + action); return target !== "audio"; } }];

            launcherIpc.toggle();
            t.eq(asked.pop(), "launcher toggle", "the launcher key asks the layout first");
            t.ok(!appLauncher.visible, "and the shell's launcher stays shut when the layout took it");
            wallpapersIpc.open();
            t.eq(asked.pop(), "wallpapers open", "so does Mod+Shift+W");

            audioIpc.toggle();
            t.eq(asked.pop(), "audio toggle");
            t.wait(() => sidebarPopovers.activePopup === "audio", "what the layout doesn't take, the shell's popover does");
            audioIpc.close();
            t.wait(() => sidebarPopovers.activePopup === "");

            const before = notificationToasts.toasts.count;
            notificationToasts.addToast({ id: 4242, urgency: 1, expireTimeout: 0, summary: "Kept by the layout", body: "", appName: "test" });
            t.eq(notificationToasts.toasts.count, before, "no shell toast on a screen whose layout shows its own");

            const seen = [];
            const note = (kind, data) => seen.push(kind);
            Moments.happened.connect(note);
            MediaState.trackChanged();
            BrightnessState.levelSet("DP-1", 40);
            Notifications.toastRequested({ id: 4243, summary: "Hi" });
            Moments.happened.disconnect(note);
            t.eq(seen, ["track", "brightness", "notification"], "moments, one place for any layout to listen");

            Frame.reports = kept;
            t.ok(!Frame.ownsToasts(old.screenName), "the frame keeps the shell's toasts");
        },

        "the island: at rest it keeps windows clear, moments come and go, and it opens the panel, the launcher and the wallpapers": function () {
            const home = Quickshell.env("HOME"), file = home + "/.config/dotfiles/settings.json";
            const before = t.read(".config/dotfiles/settings.json");
            const choose = values => t.run("sh", "-c", 'printf %s "$1" >"$2.tmp" && mv "$2.tmp" "$2"', "sh", JSON.stringify(values), file);
            choose({ preset: "island" });
            t.wait(() => Presets.name === "island" || Presets.broken === "island", "chosen");
            t.ok(Presets.broken !== "island", "the island loads: " + Presets.brokenWhy);
            t.wait(() => layoutWindows[0] !== null && layoutWindows[0] !== undefined, "a window");
            t.wait(() => layoutWindows.every(w => w?.islandState !== undefined), "the island on every screen");
            const win = layoutWindows[0], island = win.islandState, name = win.screen.name, spacers = spacerSets.instances[0];

            t.wait(() => Frame.insets(name).top === win.restReach && win.restReach > 20, "windows keep clear of the island at rest");
            t.eq([Frame.insets(name).left, Frame.insets(name).bottom], [0, 0], "and nothing else: no side bar, no frame");
            t.wait(() => spacers.zones[1] === win.restReach);
            t.ok(Frame.ownsToasts(name), "it shows notifications itself");
            t.eq(Frame.popoverAnchor(name, "audio"), null, "and the side popovers in its panel");
            t.eq(island.view, "rest");
            const rest = t.find(win.contentItem, i => t.isType(i, "RestView"))[0];
            t.ok(rest.visible && t.find(rest, i => t.isType(i, "IslandDots")).length === 0, "at rest only the time, no workspaces");
            const restTime = rest.children.find(c => c.objectName === "restTime"), restMusic = rest.children.find(c => c.objectName === "restMusic");
            rest.playing = false;
            t.wait(() => restTime.visible && !restMusic.visible, "one thing: the time");
            rest.playing = true;
            t.wait(() => restMusic.visible && !restTime.visible, "or, while music plays, only what plays");
            t.eq(rest.implicitWidth, restMusic.implicitWidth, "and the island takes its size");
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
            t.eq(Frame.insets(name).top, win.restReach, "which keep their place");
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
            t.ok(sidebarPopovers.activePopup === "", "not the shell's popover");
            audioIpc.close();
            t.eq(island.opened, "", "and closes it");
            const btWas = { adapter: BluetoothState.adapter, devices: BluetoothState.devices, hardware: BluetoothState.hardware };
            const adapter = Qt.createQmlObject('import QtQuick; QtObject { property bool enabled: false; property bool discovering: false; property int state: 0 }', win);
            const device = name => Qt.createQmlObject('import QtQuick; QtObject { property string dbusPath: "/' + name + '"; property string name: "' + name + '"; property string deviceName: name; property string icon: ""; property bool paired: true; property bool pairing: false; property bool trusted: false; property bool connected: false; property int state: 0; property bool batteryAvailable: false; property real battery: 0 }', win);
            BluetoothState.hardware = "yes";
            BluetoothState.adapter = adapter;
            BluetoothState.devices = [device("One"), device("Two"), device("Three")];
            island.open("panel", "bluetooth");
            t.wait(() => BluetoothState.open, "Bluetooth's page looks for devices, as the side bar's does");
            t.wait(() => win.main.body.height === win.main.visibleHeight + win.main.lift);
            const offHeight = win.main.body.height;
            adapter.enabled = true;
            t.wait(() => win.main.body.height > offHeight + 60 && win.main.body.height === win.main.visibleHeight + win.main.lift,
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
            // the device's icon at the end of the sound's row
            const soundArea = t.find(levels[1], i => t.isType(i, "QQuickMouseArea") && i.cursorShape === Qt.PointingHandCursor && i.parent.text !== undefined)[0];
            t.wait(() => Math.abs(win.main.body.height - (win.main.visibleHeight + win.main.lift)) < 0.5, "grown into the panel");
            t.input.mouseClick(soundArea, soundArea.width / 2, soundArea.height / 2);
            t.eq(island.page, "audio", "a level's icon opens its details");
            panel.Window.window.requestActivate();     // what the compositor does for an exclusive surface
            t.wait(() => panel.Window.window.active, "the island has the keys");
            t.input.keyClick(Qt.Key_Escape);
            t.eq([island.opened, island.page], ["panel", ""], "Escape goes back from a detail");
            t.input.keyClick(Qt.Key_Escape);
            t.eq(island.opened, "", "then closes the panel");
            island.open("panel", "");
            let ran = false;
            panel.trayItem = { title: "An app", hasMenu: true, menu: { children: [{ text: "Quit", enabled: true, triggered: () => ran = true }] } };
            panel.pageRequested("tray");
            t.wait(() => t.find(win.contentItem, i => t.isType(i, "TrayMenu")).length === 1, "an app's tray menu opens in the panel");
            t.wait(() => t.find(win.contentItem, i => i.text === "Quit").length > 0);
            island.close();

            launcherIpc.toggle();
            t.eq(island.opened, "launcher", "the launcher key opens the launcher in the island");
            t.ok(!appLauncher.visible, "not the shell's");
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
            t.wait(() => row.count === 12);
            row.contentX = row.originX + 600;
            strip.library.wallpapersList = many(" again");
            t.wait(50);
            t.eq(row.contentX, row.originX + 600, "a new list after a pick leaves the row where it was");
            strip.library.wallpapersList = listWas;
            wallpapersIpc.toggle();
            t.eq(island.opened, "", "and Mod+Shift+W closes them");

            choose({ preset: "island", preset_island_moment_volume: false, preset_island_edge: "bottom" });
            t.wait(() => win.options.moment_volume === false);
            Moments.happened("volume", { value: 0.3, muted: false });
            t.eq(island.view, "rest", "a moment switched off in Settings doesn't show");
            t.wait(() => Frame.insets(name).bottom === win.restReach && Frame.insets(name).top === 0, "at the bottom edge, windows keep clear below");
            t.wait(() => Math.abs(win.main.body.height - (win.main.visibleHeight + win.main.lift)) < 0.5);
            t.wait(200);
            t.eq(Math.round(win.main.body.height - win.main.lift), win.restReach, "at rest the island keeps its height");
            t.ok(layoutWindows[0] === win, "options change the island in place");

            if (before === "") t.run("rm", "-f", file);
            else t.run("sh", "-c", 'printf %s "$1" >"$2"', "sh", before, file);
            t.wait(() => t.read(".config/dotfiles/settings.json") === before);
            t.wait(() => layoutWindows.every(w => w?.frameShadow !== undefined), "back to the frame");
        },
        "a track's moment waits for its cover, but not long": function () {
            const file = Quickshell.env("HOME") + "/next-cover.png", file2 = Quickshell.env("HOME") + "/next-cover2.png";
            const png = 'printf %s iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg== | base64 -d >"$1"';
            const settings = Quickshell.env("HOME") + "/.config/dotfiles/settings.json", before = t.read(".config/dotfiles/settings.json");
            t.run("sh", "-c", 'mkdir -p "$(dirname "$1")" && printf %s \'{"preset": "island"}\' >"$1"', "sh", settings);
            t.wait(() => layoutWindows.every(w => w?.islandState !== undefined), "the island");
            const win = layoutWindows[0], island = win.islandState;
            // never shown, so not by t.find, which walks only what is visible
            const all = (i, out) => { out.push(i); for (const c of i.children) all(c, out); return out; };
            const wait = all(win.contentItem, []).find(i => i.objectName === "coverWait");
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
            wait.limit = 500;
            wait.art = Qt.binding(() => MediaState.artUrl);
            t.run("rm", "-f", file, file2);
            if (before === "") t.run("rm", "-f", settings);
            else t.run("sh", "-c", 'printf %s "$1" >"$2"', "sh", before, settings);
            t.wait(() => t.read(".config/dotfiles/settings.json") === before);
            t.wait(() => layoutWindows.every(w => w?.frameShadow !== undefined), "back to the frame");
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
            const settings = Quickshell.env("HOME") + "/.config/dotfiles/settings.json", before = t.read(".config/dotfiles/settings.json");
            t.run("sh", "-c", 'mkdir -p "$(dirname "$1")" && printf %s \'{"preset": "island"}\' >"$1"', "sh", settings);
            t.wait(() => layoutWindows.every(w => w?.islandState !== undefined), "the island");
            const win = layoutWindows[0], island = win.islandState;
            const count = what => t.calls(what).length;
            const reboots = count("systemctl reboot"), locks = count("lock");

            root.togglePower(Quickshell.screens[0]);
            t.wait(() => island.view === "power", "opens in the island");
            t.wait(() => t.find(win.contentItem, i => t.isType(i, "PowerView")).length === 1);
            const view = t.find(win.contentItem, i => t.isType(i, "PowerView"))[0];   // found while shown
            t.eq(powerDialog.isOpen, false, "not the dialog");
            t.eq(view.choices.map(c => c.id), ["lock", "logout", "restart", "shutdown"], "the dialog's choices");
            root.togglePower(Quickshell.screens[0]);
            t.wait(() => island.opened === "", "the key again closes it");

            root.openPower(Quickshell.screens[0]);
            t.wait(() => island.view === "power");
            view.choose(2);
            t.eq([view.armed, count("systemctl reboot")], ["restart", reboots], "Restart asks first");
            view.choose(2);
            t.eq(count("systemctl reboot"), reboots, "a double click isn't an answer");
            t.wait(600);
            view.choose(2);
            t.wait(() => count("systemctl reboot") === reboots + 1, "chosen again, it restarts");
            t.wait(() => island.opened === "", "and closes");

            root.openPower(Quickshell.screens[0]);
            t.wait(() => island.view === "power");
            t.eq([view.selected, view.armed], [0, ""], "each opening starts afresh");
            view.choose(0);
            t.wait(() => count("lock") === locks + 1, "Lock locks at once");

            island.open("panel", "");
            t.wait(() => island.view === "panel");
            const panel = t.find(win.contentItem, i => t.isType(i, "ControlPanel"))[0];
            panel.powerRequested();
            t.wait(() => island.view === "power", "the panel's power button opens it too");
            island.close();

            if (before === "") t.run("rm", "-f", settings);
            else t.run("sh", "-c", 'printf %s "$1" >"$2"', "sh", before, settings);
            t.wait(() => t.read(".config/dotfiles/settings.json") === before);
            if (!before.includes("island"))     // a case before may have left the island chosen
                t.wait(() => layoutWindows.every(w => w?.frameShadow !== undefined), "back to the frame");
        },
        "the island's panel: the wheel slides through its tabs, which open where asked and stay while it fades out": function () {
            const { win, island, restore } = root.islandFor();
            island.open("panel", "");
            const panel = t.find(win.contentItem, i => t.isType(i, "ControlPanel"))[0];
            t.eq(panel.tabs, ["wallpaper", "media", "panel", "inbox"]);
            t.eq(island.tab, "panel", "it opens on the control center");
            t.wait(() => Math.abs(win.main.body.height - (win.main.visibleHeight + win.main.lift)) < 0.5);
            t.input.mouseWheel(panel, 40, 12, 0, -120);
            t.ok(panel.scrubbing && panel.scrubIndex === 3, "a slide down picks the next tab at once");
            t.eq(island.tab, "panel", "but shows it only once the slide rests");
            t.wait(() => island.tab === "inbox", "then it shows");
            t.wait(() => panel.shownTab === "inbox");
            t.input.mouseWheel(panel, 40, 12, 0, 60);
            t.input.mouseWheel(panel, 40, 12, 0, 120);
            t.eq([panel.scrubbing, panel.scrubIndex], [true, 1], "sliding on chooses on, past the control center");
            t.wait(() => island.tab === "media", "where it rests");
            t.input.mouseWheel(panel, 40, 12, 0, 120);
            t.input.mouseWheel(panel, 40, 12, 0, 120);
            t.input.mouseWheel(panel, 40, 12, 0, 120);
            t.wait(() => island.tab === "wallpaper", "and never past the first");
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
            const { win, island, restore } = root.islandFor();
            island.open("panel", "notifications");
            t.wait(() => t.find(win.contentItem, i => t.isType(i, "InboxPage")).length === 1);
            const inbox = t.find(win.contentItem, i => t.isType(i, "InboxPage"))[0];
            const note = (summary, extra) => Object.assign({ id: summary, summary: summary, body: "Body of " + summary, appName: "Test",
                                                              appIcon: "", image: "", actions: [], urgency: 1 }, extra ?? {});
            inbox.notes = [note("First"), note("Second", { actions: [{ identifier: "reply", text: "Reply" }, { identifier: "default", text: "Open" }] })];
            t.wait(() => inbox.noteList.count === 2, "a card each");
            t.ok(t.find(inbox, i => i.text === "Reply").length === 1, "its actions, as pills");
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
        "the island's launcher: the search waits for a pause, the style button switches the layout's option": function () {
            const { win, island, restore } = root.islandFor();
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
            const style = win.launcherStyle;
            view.switchStyle();
            t.wait(() => win.launcherStyle === (style === "grid" ? "list" : "grid"), "the button switches list and grid");
            t.eq(UserSettings.values.preset_island_launcher, win.launcherStyle, "as the layout's Launcher option");
            view.switchStyle();
            t.wait(() => win.launcherStyle === style);
            launcherIpc.toggle();
            restore();
        },
        "the island at rest: the time with its ring of the hour's minutes and the short date": function () {
            const { win, island, restore } = root.islandFor();
            t.wait(() => island.view === "rest");
            const rest = t.find(win.contentItem, i => t.isType(i, "RestView"))[0];
            rest.playing = false;
            t.wait(() => rest.children.find(c => c.objectName === "restTime").visible);
            const ring = t.find(rest, i => i.sweep !== undefined)[0];
            const now = new Date();
            t.ok(Math.abs(ring.sweep - now.getMinutes() / 60 * 360) <= 6, "the ring goes round once an hour: " + ring.sweep);
            t.ok(t.find(rest, i => i.text === Qt.formatDate(now, "ddd d")).length === 1, "the date, short");
            rest.playing = Qt.binding(() => MediaState.isPlaying);
            restore();
        },
        "a theme with square corners makes the whole island square": function () {
            const theme = JSON.stringify(root.themeData);     // what the shell holds (a case before leaves a broken file)
            const { win, island, restore } = root.islandFor();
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
        "Caps Lock's key lights and darkens through its animation, never jumping to its end first": function () {
            const { win, island, restore } = root.islandFor();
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
            const { win, island, restore } = root.islandFor();
            const name = win.screen.name;
            t.ok(Frame.ownsPasswords(name), "the island asks passwords itself");
            let answer = root.askSudo();
            Passwords.screenName = name;
            t.wait(() => island.view === "password", "a sudo password opens the island onto it");
            t.eq(polkitDialog.isOpen, false, "not the dialog");
            island.open("launcher", "");
            Frame.closePanels();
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
            const { win, island, restore } = root.islandFor();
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
        "the island's line at rest: a beat enters on the right, runs left and leaves; its ends stay on the middle": function () {
            const { win, island, restore } = root.islandFor();
            t.wait(() => island.view === "rest");
            const rest = t.find(win.contentItem, i => t.isType(i, "RestView"))[0];
            AudioSpectrum.bass = 0;
            AudioSpectrum.mids = 0;
            AudioSpectrum.snare = 0;
            rest.playing = true;
            const mid = rest.waveHeight / 2, w = rest.waveWidth, full = (mid - 2) * rest.maxHeight;
            // how far the line strays from the middle, in one part of its width (0 is its left end)
            const away = (from, to) => Math.max(0, ...rest.wave.filter(p => p.x >= from * w && p.x <= to * w).map(p => Math.abs(p.y - mid)));
            const ripple = rest.silentRipple * full;
            t.wait(() => rest.wave.length > 0 && away(0, 1) > ripple * 0.7 && away(0, 1) < ripple + 0.1,
                   "playing in silence (a song's first second), a small ripple: never a flat bar");
            AudioSpectrum.bass = 0.05;
            t.wait(120);
            AudioSpectrum.bass = 0;
            t.wait(() => away(0.55, 1) > full * 0.6, "a beat comes in on the right");
            t.ok(away(0, 0.3) < ripple + 0.2, "and isn't on the left yet: " + away(0, 0.3));
            t.wait(() => away(0, 0.45) > full * 0.6 && away(0.7, 1) < full * 0.4, "it runs left, leaving the right");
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
            const { win, island, restore } = root.islandFor();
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
            t.wait(1500);       // a build-up's worth of no bass, with the second above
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
            const { win, island, restore } = root.islandFor();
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
            const { win, island, restore } = root.islandFor();
            Motion.setSpeed(6);      // slow: the page takes long enough leaving to slide back meanwhile
            island.open("panel", "");
            const panel = root.everything(win.contentItem).find(i => t.isType(i, "ControlPanel"));
            const body = root.everything(panel).find(i => i.objectName === "tabBody");
            t.wait(() => panel.opacity === 1 && body.opacity === 1);
            t.input.mouseWheel(panel, 40, 12, 0, -120);
            t.wait(() => island.tab === "inbox", "a slide down chooses the inbox");
            t.eq(panel.shownTab, "panel", "the control center is still leaving (speed " + Motion.speedFactor + ", " + Motion.durInstant + " ms)");
            t.input.mouseWheel(panel, 40, 12, 0, 120);
            t.ok(panel.scrubbing, "and a slide back up begins before it has gone");
            t.wait(() => island.tab === "panel", "back on the control center");
            t.wait(() => panel.shownTab === "panel" && body.opacity === 1, "which shows again, not left faded out");
            Motion.setSpeed(pace);
            restore();
        },
        "on a notch, a moment pops out like the launcher and the panel, and goes back in after": function () {
            const { win, island, restore } = root.islandFor({ preset_island_shape: "notch" });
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
        "a wallpaper clicked in the island slides to the middle of the row, as far as its ends allow": function () {
            const { win, island, restore } = root.islandFor();
            island.open("panel", "wallpaper");
            const strip = root.everything(win.contentItem).find(i => t.isType(i, "WallpaperStrip"));
            t.wait(() => !strip.library.isRefreshing);
            const listWas = strip.library.wallpapersList;
            strip.library.wallpapersList = Array.from({ length: 12 }, (_, i) => ({ path: "/w/" + i + ".jpg", name: "w" + i, thumb: "" }));
            const row = root.everything(strip).find(i => t.isType(i, "QQuickListView"));
            t.wait(() => row.count === 12 && row.width > 0);
            const cardMiddle = i => row.originX + i * (216 + row.spacing) + 108 - row.contentX;
            strip.centre(6);
            t.wait(() => Math.abs(cardMiddle(6) - row.width / 2) < 1, "the one clicked ends in the middle");
            t.eq(row.currentIndex, 6, "and is the keys' choice");
            strip.centre(0);
            t.wait(() => Math.abs(row.contentX - row.originX) < 1, "the first: the row goes only to its start");
            strip.centre(11);
            t.wait(() => Math.abs(row.contentX - (row.originX + row.contentWidth - row.width)) < 1, "the last: only to its end");
            strip.library.wallpapersList = listWas;
            restore();
        },
        "the island's inbox: an empty inbox's words and its Do Not Disturb bell change with a fade, never at once": function () {
            const pace = Motion.speedFactor;
            const { win, island, restore } = root.islandFor();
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
            // the lowest each falls to while its text changes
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
        "on a laptop the island's ring at rest is the battery: plain, red when low, the accent breathing on the charger": function () {
            const device = BatteryState.device;
            // A battery as UPower reports it (states: 1 charging, 2 on battery, 4 full)
            const battery = (fraction, state) => ({ ready: true, isLaptopBattery: true, isPresent: true, percentage: fraction,
                                                    state: state, timeToEmpty: 0, timeToFull: 0 });
            const { win, island, restore } = root.islandFor();
            t.wait(() => island.view === "rest");
            const rest = t.find(win.contentItem, i => t.isType(i, "RestView"))[0];
            rest.playing = false;
            const ring = root.everything(rest).find(i => i.sweep !== undefined && i.battery !== undefined);
            BatteryState.device = battery(0.64, 2);
            t.wait(() => Math.abs(ring.sweep - 0.64 * 360) < 1, "as far round as the charge");
            t.ok(Qt.colorEqual(ring.tone, rest.fg), "plain on battery");
            BatteryState.device = battery(0.1, 2);
            t.wait(() => Qt.colorEqual(ring.tone, rest.urgent), "red when low");
            BatteryState.device = battery(0.5, 1);
            t.wait(() => Qt.colorEqual(ring.tone, rest.accent), "the accent on the charger");
            const arc = ring.data.find(d => d.breath !== undefined);
            const pace = Motion.speedFactor;
            Motion.setSpeed(1.4);
            let least = 1;
            t.wait(() => { least = Math.min(least, arc.breath); return least < 0.8; }, "breathing while it charges");
            BatteryState.device = battery(1, 4);
            t.wait(() => arc.breath === 1 && Qt.colorEqual(ring.tone, rest.accent), "full on the charger: the accent, still");
            Motion.setSpeed(pace);
            BatteryState.device = null;
            t.wait(() => Math.abs(ring.sweep - new Date().getMinutes() / 60 * 360) <= 6 && Qt.colorEqual(ring.tone, rest.accent),
                   "without a battery, the hour's minutes again");

            // Hovered: the battery above the clock, small
            const card = root.everything(win.contentItem).find(i => t.isType(i, "HoverCard"));
            const row = root.everything(card).find(i => i.objectName === "hoverBattery");
            t.ok(!BatteryState.present && row.visible === false, "nothing above the clock without a battery");
            BatteryState.device = battery(0.64, 2);
            island.hovered = true;
            t.wait(() => island.view === "hover" && row.visible, "on a laptop, the battery above the clock");
            t.eq([row.children[0].text, row.children[1].text], ["󰁿", "64%"]);
            t.ok(row.children[1].font.pixelSize < 12, "small");
            BatteryState.device = battery(0.64, 1);
            t.wait(() => row.children[0].text === "󰂄" && Qt.colorEqual(row.children[0].color, card.accent), "a bolt on the charger");
            island.hovered = false;
            BatteryState.device = device;
            rest.playing = Qt.binding(() => MediaState.isPlaying);
            restore();
        },
        "the island never loads remote images a notification names: not as a moment, not in the inbox": function () {
            const { win, island, restore } = root.islandFor();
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
            const { win, island, restore } = root.islandFor();
            let step = "opening";
            try {
                island.open("panel", "");
                const panel = t.find(win.contentItem, i => t.isType(i, "ControlPanel"))[0];
                t.wait(() => panel.shownTab === "panel");
                step = "first slide";
                // Qt's test events can't slide only sideways: the panel's sideways handler is handed it
                const sideways = (x, y, dx) => panel.slide({ x: x, y: y, angleDelta: Qt.point(dx, 0) }, true);
                t.eq(Array.from(panel.data).filter(i => t.isType(i, "QQuickWheelHandler") && i.orientation === Qt.Horizontal && i.enabled).length, 1, "a handler for sideways slides");
                sideways(40, 12, -120);
                t.eq([panel.scrubbing, panel.scrubIndex], [true, 3], "a slide to the left picks the next tab");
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
                step = "up and down over the row at " + Math.round(middle.x) + "," + Math.round(middle.y) + " in " + panel.width + "x" + panel.height;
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
        "beside the side bar, the inbox shows the tray's apps under the notifications, and an app's menu": function () {
            const was = sidebarPopovers.trayItems;
            let ran = false;
            // SystemTray's Status by number (shell.qml doesn't import it): 0 passive, 1 active
            const app = { id: "an-app", title: "An app", status: 1, icon: "", hasMenu: true, onlyMenu: false,
                          menu: { children: [{ text: "Quit", enabled: true, triggered: () => ran = true }] } };
            const quiet = { id: "quiet", title: "Quiet", status: 0, icon: "" };
            sidebarPopovers.trayItems = [app, quiet];
            sidebarPopovers.toggleNotifications(Quickshell.screens[0]);
            const card = sidebarPopovers.cards.notifications;
            t.wait(() => card.visible);
            t.eq(card.host.trayApps.map(a => a.id), ["an-app"], "passive apps left out");
            t.wait(() => t.find(card, i => i.text === "An app").length === 1, "one app shows with its name");
            card.host.trayItem = app;
            card.host.trayMenu = true;
            t.wait(() => t.find(card, i => t.isType(i, "TrayMenu")).length === 1, "its menu opens in the card");
            t.wait(() => t.find(card, i => i.text === "Quit").length > 0);
            card.host.done();
            t.wait(() => sidebarPopovers.activePopup === "", "an entry that ran closes the popover");
            sidebarPopovers.toggleNotifications(Quickshell.screens[0]);
            t.wait(() => card.visible);
            t.eq(card.host.trayMenu, false, "opened again, it starts on the notifications");
            sidebarPopovers.close();
            t.wait(() => !card.visible);
            sidebarPopovers.trayItems = was;
        },
        "the island's keys: Ctrl+Tab and Left and Right go through the tabs; on the control center the arrows bring a ring and move it, Space and Enter act, Escape steps back": function () {
            const { win, island, restore } = root.islandFor();
            const dndWas = Notifications.dnd;
            let step = "opening";
            try {
                island.open("panel", "");
                const panel = t.find(win.contentItem, i => t.isType(i, "ControlPanel"))[0];
                t.wait(() => panel.shownTab === "panel");
                t.wait(() => panel.Window.window !== null, "the panel in its window");
                panel.Window.window.requestActivate();     // what the compositor does for an exclusive surface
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
                const calls = t.calls("wpctl").length;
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
            const { win, island, restore } = root.islandFor();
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
                key(Qt.Key_Left);
                t.wait(() => island.tab === "panel", "without one, Left goes to the tab before");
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
            const count = () => told++;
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
            } finally {
                MediaState.trackChanged.disconnect(count);
                MediaState.lastTitle = was[0];
                MediaState.lastArtist = was[1];
            }
        },
        "in the island Settings is a card in its place: the island fades away first, and is back once Settings has gone": function () {
            const { win, island, restore } = root.islandFor();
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
                const r = Frame.reports.find(x => x.screenName === win.screen.name);
                t.eq(r.settingsArea, [Math.round(win.width / 2 - 300), win.margin, 600, 500], "centred where the island is, as big as one of its menus");
                t.eq(r.settingsCard, true, "a card of its own");
                island.open("panel", "");
                const panel = root.everything(win.contentItem).find(i => t.isType(i, "ControlPanel"));
                t.wait(() => canvas.opacity === 1 && panel.opacity === 1);
                panel.settingsRequested();
                t.eq(island.opened, "", "the cog closes the island");
                t.eq(asked, [], "Settings isn't asked yet: everything fades first");
                t.ok(!canvas.enabled, "the island takes no clicks while it goes");
                t.wait(() => asked.length === 1, "then Settings comes");
                t.ok(canvas.opacity < 0.05, "by then the island has faded: " + canvas.opacity);
                t.wait(() => canvas.opacity === 0);
                t.ok(win.away, "away while Settings is out");
                fake.close();
                t.wait(Motion.settingsPagesOut / 2);
                t.ok(win.away, "still away while Settings' pages fade");
                t.wait(() => !win.away && canvas.opacity === 1 && canvas.enabled, "then back");
                island.open("launcher", "");
                fake.open(win.screen, "");
                t.eq(island.opened, "", "opened from elsewhere (the launcher): what showed closes");
                t.ok(win.away);
                fake.close();
                t.wait(() => !win.away);
                // A Settings that never comes out doesn't keep the island away
                fake.fails = true;
                win.settingsPatience = 600;
                panel.settingsRequested();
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
        "the island's wallpaper strip: the chosen card alone lifts, shows its faint outline and name, hovering does nothing, and stepping keeps it in the middle": function () {
            const { win, island, restore } = root.islandFor();
            island.open("panel", "wallpaper");
            const strip = root.everything(win.contentItem).find(i => t.isType(i, "WallpaperStrip"));
            t.wait(() => strip.library.wallpapersList.length > 0 && !strip.library.isRefreshing);
            t.wait(300);
            const listWas = strip.library.wallpapersList;
            try {
                strip.library.wallpapersList = Array.from({ length: 7 }, (_, i) => ({ path: "/w/" + i + ".jpg", name: "w" + i, thumb: "" }));
                const row = root.everything(strip).find(i => t.isType(i, "QQuickListView"));
                t.wait(() => row.count === 7 && row.width > 0);
                const cardMiddle = i => row.originX + i * (216 + row.spacing) + 108 - row.contentX;
                const card = idx => root.everything(row.contentItem).find(i => i.index === idx && typeof i.lift === "number" && typeof i.ring === "number");
                const outline = c => root.everything(c).find(i => t.isType(i, "QQuickRectangle") && i.border.width === 2 && !Qt.colorEqual(i.border.color, strip.accent));
                const area = c => root.everything(c).find(i => t.isType(i, "QQuickMouseArea"));
                const caption = () => root.everything(strip).find(i => t.isType(i, "QQuickText") && i.y > row.y + row.height);

                strip.choose(2);
                t.wait(() => Math.abs(cardMiddle(2) - row.width / 2) < 1, "stepping puts the chosen card in the middle");
                t.wait(() => card(2) && Math.abs(card(2).lift - row.lift) < 0.1, "the chosen card lifts");
                t.wait(() => Math.abs(outline(card(2)).opacity - 1) < 0.01, "and shows its faint outline");
                t.eq(caption().text, "w2", "and its name");
                t.wait(() => Math.abs(card(1).lift) < 0.1 && Math.abs(outline(card(1)).opacity) < 0.01, "another card stays flat and unoutlined");
                t.eq(area(card(1)).hoverEnabled, false, "hovering does nothing");

                strip.choose(3);
                t.wait(() => Math.abs(cardMiddle(3) - row.width / 2) < 1, "stepping right slides the whole row one card");
                t.wait(() => card(3) && Math.abs(card(3).lift - row.lift) < 0.1 && Math.abs(card(2).lift) < 0.1, "moving the choice moves the lift");
                t.wait(() => Math.abs(outline(card(3)).opacity - 1) < 0.01 && Math.abs(outline(card(2)).opacity) < 0.01, "and the outline");
                t.eq(caption().text, "w3", "and the name");
            } finally {
                strip.library.wallpapersList = listWas;
                restore();
            }
        }
    })
