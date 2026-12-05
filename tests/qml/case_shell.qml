    // Inserted into a copy of shell.qml, so it sees the real shell's ids.
    Harness { id: t; parent: settingsDialog.contentItem; cases: root.testCases }
    function setTheme(json: string): void {
        t.run("sh", "-c", "printf %s '" + json + "' > $HOME/.cache/theme/t && mv $HOME/.cache/theme/t $HOME/.cache/theme/theme.json");
    }
    function pressEscape(): void { t.input.keyClick(Qt.Key_Escape); }
    function dialog(type: string): var { return t.find(settingsDialog.contentItem, i => t.isType(i, type))[0]; }
    function focusedTitle(): string { return Object.values(Niri.windows).find(w => w.is_focused)?.title ?? ""; }
    function spectrumCalls(): var { return t.calls("python3").filter(c => c.includes("audio-spectrum")); }
    property var testCases: ({
        "theme.json is applied on start": function () {
            t.wait(() => root.themeData.accent === "#000001");
        },
        "the settings are read when the shell starts": function () {
            t.wait(() => UserSettings.ready);
            t.eq([UserSettings.values.lock_minutes, UserSettings.values.night_mode], [0, "off"]);
            t.eq(t.calls("setpriv"), [], "nothing runs by default");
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
        "each settings tab opens": function () {
            for (const name of ["Wallpaper", "Web Apps", "Display", "Input", "Windows", "General", "Appearance"]) {
                settingsDialog.open(Quickshell.screens[0]);
                t.wait(150);
                t.clickText(settingsDialog.contentItem, name);
                t.eq(settingsDialog.tabs.find(x => x.id === settingsDialog.currentTab).name, name);
            }
        },
        "scroll markers never cover page content": function () {
            for (const [tab, type] of [["appearance", "AppearancePage"], ["wallpaper", "WallpaperPage"], ["webapps", "WebAppsPage"], ["apps", "DefaultAppsPage"], ["display", "DisplayPage"], ["input", "InputPage"], ["windows", "WindowsPage"], ["general", "GeneralPage"]]) {
                settingsDialog.open(Quickshell.screens[0], tab);
                t.wait(150);
                const page = root.dialog(type);
                // opacity hides the marker when nothing scrolls, so look through all children
                const pill = Array.from(page.children).find(c => t.isType(c, "ScrollPill"));
                t.ok(pill, tab + " has no scroll marker");
                const right = i => i.mapToItem(settingsDialog.contentItem, i.width, 0).x;
                const left = pill.mapToItem(settingsDialog.contentItem, 0, 0).x;
                const content = Array.from(pill.view.contentItem.children).find(c => c.width > 100);
                t.ok(left - right(content) >= 8, tab + ": marker is " + (left - right(content)) + "px from the content");
                t.ok(right(pill) <= right(page.parent.parent), tab + ": marker is clipped");
            }
        },
        "the header shows the tab's icon and title": function () {
            for (const tab of settingsDialog.tabs) {
                settingsDialog.open(Quickshell.screens[0], tab.id);
                t.wait(150);
                const header = t.find(settingsDialog.contentItem, i => t.isType(i, "SettingsHeader"))[0];
                const icon = t.textItem(header, tab.icon), title = t.textItem(header, tab.name);
                t.ok(icon.mapToItem(header, icon.width, 0).x <= title.mapToItem(header, 0, 0).x, "the icon is left of the title");
            }
        },
        "Escape closes an open layout list before it closes Settings": function () {
            settingsDialog.open(Quickshell.screens[0], "input");
            t.wait(() => UserSettings.ready);
            t.wait(400);
            const content = settingsDialog.contentItem;
            const pickers = () => t.find(content, i => t.isType(i, "LayoutPicker"));
            t.find(content, i => t.isType(i, "LayoutSection"))[0].show();
            t.wait(100);
            t.eq(pickers().length, 1);
            t.input.keyClick(Qt.Key_Escape);
            t.wait(100);
            t.eq([pickers().length, settingsDialog.visible], [0, true]);
            t.input.keyClick(Qt.Key_Escape);
            t.wait(() => !settingsDialog.visible);
        },
        "clicking outside the settings card closes it, inside doesn't": function () {
            settingsDialog.open(Quickshell.screens[0], "appearance");
            t.wait(400);
            const scrims = t.find(settingsDialog.contentItem, i => t.isType(i, "Scrim") && i.visible);
            t.eq(scrims.map(s => s.dim), [0.4]);
            t.eq([scrims[0].width, scrims[0].height], [settingsDialog.contentItem.width, settingsDialog.contentItem.height]);
            t.input.mouseClick(scrims[0], scrims[0].width / 2, scrims[0].height / 2);
            t.wait(400);
            t.eq(settingsDialog.visible, true);
            t.input.mouseClick(scrims[0], 4, 4);
            t.wait(() => !settingsDialog.visible);
        },
        "Appearance scrolls to its last section": function () {
            settingsDialog.open(Quickshell.screens[0], "appearance");
            t.wait(150);
            const view = Array.from(root.dialog("AppearancePage").children).find(c => t.isType(c, "ScrollPill")).view;
            t.ok(view.interactive && view.contentHeight > view.height, view.contentHeight + " in " + view.height);
            const last = t.find(view.contentItem, i => t.isType(i, "SpeedSection"))[0];
            const bottom = () => last.mapToItem(view, 0, last.height).y;
            t.ok(bottom() > view.height, "it starts below the edge");
            view.contentY = view.contentHeight - view.height;
            t.eq(Math.round(bottom()), Math.round(view.height));
            view.contentY = 0;
        },
        "a failed theme change shows the reason": function () {
            settingsDialog.open(Quickshell.screens[0], "appearance");
            settingsDialog.runApply(["--fail"]);
            t.wait(() => settingsDialog.applyError === "Error: ValueError: bad theme");
            t.textItem(settingsDialog.contentItem, "Error: ValueError: bad theme");
        },
        "Escape closes settings": function () {
            root.pressEscape();
            t.wait(() => !settingsDialog.visible);
        },
        "Escape closes the web app dialog, then settings": function () {
            settingsDialog.openCreateWebApp(Quickshell.screens[0]);
            t.wait(() => root.dialog("CreateWebAppDialog")?.isOpen);
            t.wait(200);
            root.pressEscape();
            t.wait(() => !root.dialog("CreateWebAppDialog")?.isOpen);
            t.eq(settingsDialog.visible, true);
            root.pressEscape();
            t.wait(() => !settingsDialog.visible);
        },
        "Escape still works after the web app dialog is cancelled": function () {
            settingsDialog.openCreateWebApp(Quickshell.screens[0]);
            t.wait(300);
            t.clickText(root.dialog("CreateWebAppDialog"), "Cancel");
            t.wait(100);
            root.pressEscape();
            t.wait(() => !settingsDialog.visible);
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
            sidebarPopovers.openCalendar(Quickshell.screens[0], 100);
            t.wait(100);
            t.eq(sidebarPopovers.activePopup, "calendar");
            sidebarPopovers.openNotifications(Quickshell.screens[0]);
            t.wait(100);
            t.eq(sidebarPopovers.activePopup, "notifications");
            sidebarPopovers.close();
        },
        "the power dialog opens alone": function () {
            sidebarPopovers.openCalendar(Quickshell.screens[0], 100);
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
            t.eq([powerDialog.isOpen, settingsDialog.visible], [true, false]);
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
        "Settings has a Default Apps tab that reads the list each time it opens": function () {
            const lists = () => t.calls("python3").filter(c => c.endsWith("default-apps.py list")).length;
            const content = settingsDialog.contentItem;
            settingsDialog.open(Quickshell.screens[0], "appearance");
            t.wait(100);
            const before = lists();
            t.clickText(content, "Default Apps");
            t.wait(() => lists() === before + 1);
            t.wait(300);
            t.textItem(content, "Which app opens what");
            t.textItem(content, "Firefox");
            settingsDialog.close();
            t.wait(() => !settingsDialog.visible);
            settingsDialog.open(Quickshell.screens[0]);
            t.wait(() => lists() === before + 2);
            settingsDialog.close();
            t.wait(() => !settingsDialog.visible);
        },
        "an error on the Default Apps tab shows under its title": function () {
            settingsDialog.open(Quickshell.screens[0], "apps");
            t.wait(300);
            const page = t.find(settingsDialog.contentItem, i => t.isType(i, "DefaultAppsPage"))[0];
            page.choose("text", "fail.desktop");
            t.wait(() => !page.saving);
            t.eq(settingsDialog.tabSubtitle, "Error: another file decides this one");
            settingsDialog.close();
            t.wait(() => !settingsDialog.visible);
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
            appLauncher.launchCurrent();
            t.wait(() => settingsDialog.visible && !appLauncher.visible);
            t.eq(settingsDialog.currentTab, "input");
            settingsDialog.close();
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
            const items = t.find(chassisWindows.instances[0].contentItem, i => t.isType(i, "Workspaces_"));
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
            const media = t.find(chassisWindows.instances[0].contentItem, i => t.isType(i, "MediaPlayer_"))[0];
            t.eq([media.hasMedia, media.previousEnabled, media.nextEnabled], [false, false, false]);
            const bars = t.find(media, i => t.isType(i, "QQuickRectangle") && i.width === 3);
            t.eq(bars.length, 4, "four bars");
            AudioSpectrum.active = false;
            t.wait(() => bars.every(b => b.height === 3));
        }
    })
