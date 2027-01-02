    // The island at rest, its panel, hover card and pickers, and how they move. What the shell does
    // around it is case_shell. Helpers: shell_helpers.qml.
    property var testCases: ({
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
    })
