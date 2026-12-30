import QtQuick
import Quickshell
import "components"
import "components/lock"

ShellRoot {
    id: root
    FloatingWindow {
        implicitWidth: 1400
        implicitHeight: 700
        Item {
            id: stage
            anchors.fill: parent
            LockAuth { id: auth; onSucceeded: root.successes++; onFailed: root.failed++ }
            QtObject {
                id: fake
                property var player: null
                property var notices: []
                property bool capsLock: false
            }
            LockInfo { id: real }
            Item { id: aside }
            LockScreen { id: screen; info: fake; width: 700; height: 700; themeData: ({ accent: "#00ffd0", urgent: "#ff0055" }); auth: auth }
            LockScreen { id: second; info: fake; x: 700; width: 700; height: 700; themeData: ({}); auth: auth }
            Harness { id: t; cases: root.cases }
        }
    }
    readonly property LockAuth shared: auth
    property int successes: 0
    property int failed: 0
    function field(s): var { return t.find(s, i => i.sends !== undefined)[0]; }
    function focus(): void { root.field(screen).forceActiveFocus(); }
    function type(text): void { for (const ch of text) t.input.keyClick(ch); }
    function dots(s): int { return t.find(s, i => t.isType(i, "QQuickRectangle") && i.width === 8 && i.height === 8).length; }
    function texts(s): var { return t.find(s, i => i.text !== undefined && i.sends === undefined).map(i => i.text); }
    function attempt(password): void {
        root.focus();
        auth.password = "";
        root.type(password);
        t.input.keyClick(Qt.Key_Return);
    }
    Component {
        id: stepsMaker
        LockSteps {
            property var log: []
            property double t0: Date.now()
            onCoveredChanged: log.push((covered ? "cover" : "uncover"))
            onLockedChanged: { log.push(locked ? "lock" : "unlock"); if (locked) lockedAfter = Date.now() - t0; }
            onRevealingChanged: log.push("reveal")
            onUnlocked: log.push("unlocked")
            onEnded: log.push("end")
            property int lockedAfter: -1
        }
    }
    function steps(properties): var { return stepsMaker.createObject(root, properties ?? {}); }
    Component {
        id: earlyMaker
        Item { LockInput { auth: root.shared; sends: false } }
    }
    Component {
        id: sceneMaker
        LockScene { width: 300; height: 200; themeData: ({}) }
    }
    component Player: QtObject {
        property string trackTitle: "Song <img src='" + Quickshell.env("HTTP") + "/title.png'>"
        property string trackArtist: "Artist <img src='" + Quickshell.env("HTTP") + "/artist.png'>"
        property string trackArtUrl: Quickshell.env("HTTP") + "/cover.png"
        property bool isPlaying: true
        property int playbackState: 1
        property bool canGoPrevious: true
        property bool canGoNext: true
        property bool canTogglePlaying: true
        property var did: []
        function previous(): void { did.push("previous"); }
        function next(): void { did.push("next"); }
        function togglePlaying(): void { did.push("toggle"); }
    }
    Player { id: player }
    readonly property var shape: screen.island.shape
    // The part of the island that shows, on the screen
    function card(): var {
        const b = shape.body, p = b.mapToItem(screen, 0, 0);
        return { x: p.x, y: p.y, w: b.width, h: b.height };
    }
    function inside(i, what): void {
        const c = card(), p = i.mapToItem(screen, 0, 0);
        t.ok(p.x >= c.x && p.y >= c.y && p.x + i.width <= c.x + c.w && p.y + i.height <= c.y + c.h,
             (what ?? "") + " " + i + " at " + p.x + "," + p.y + " " + i.width + "x" + i.height + " in " + JSON.stringify(c));
    }
    function big(): void { screen.width = 1400; screen.height = 700; auth.forget(); second.visible = false; t.wait(60); }
    function small(): void { screen.width = 700; second.visible = true; t.wait(60); }
    function icon(glyph): var { return t.find(screen, i => i.icon === glyph && i.clicked !== undefined)[0]; }
    function press(glyph): void { t.click(t.find(icon(glyph), i => t.isType(i, "QQuickMouseArea"))[0]); }
    function has(type): bool { return t.find(screen, i => t.isType(i, type)).length > 0; }
    property var cases: ({
        "shows the time, the date and the field": function () {
            screen.tick(new Date(2026, 0, 5, 9, 7));
            t.wait(() => screen.shown);
            t.ok(texts(screen).includes("09:07"));
            const numbers = () => t.find(screen, i => i.objectName === "dayNumber").map(i => Number(i.text));
            t.eq(numbers(), [5, 6, 7, 8, 9, 10, 11], "today and the six days after it");
            screen.tick(new Date(2026, 0, 31, 0, 0));
            t.eq(numbers(), [31, 1, 2, 3, 4, 5, 6], "a new day, at midnight");
            screen.tick(new Date(2026, 0, 5, 9, 7));
            root.focus();
            root.type("a");
            t.wait(50);
            t.ok(texts(screen).includes("Monday, 5 January"), "the date in words, by the password");
            t.input.keyClick(Qt.Key_Escape);
            t.wait(50);
            UserSettings.values = { clock_24h: false };
            const at = h => { screen.tick(new Date(2026, 0, 5, h, 7)); return screen.hour + ":" + screen.minute + screen.half; };
            t.eq([0, 9, 12, 23].map(at), ["12:07AM", "9:07AM", "12:07PM", "11:07PM"]);
            UserSettings.values = {};
            t.eq([0, 9, 12, 23].map(at), ["00:07", "09:07", "12:07", "23:07"]);
        },
        "asks swaylock's PAM service": function () {
            t.eq(auth.pam.config, "swaylock");
        },
        "typing shows one dot per letter, on every monitor, and never the letters": function () {
            root.focus();
            root.type("abc");
            t.wait(50);
            t.eq(auth.password, "abc");
            t.eq([dots(screen), dots(second)], [3, 3]);
            t.eq(field(screen).echoMode, TextInput.NoEcho);
            t.eq(field(screen).displayText, "");
            t.ok(!texts(screen).concat(texts(second)).some(x => x.includes("abc")), "never shown");
            t.input.keyClick(Qt.Key_Backspace);
            t.wait(50);
            t.eq([auth.password, dots(screen)], ["ab", 2]);
        },
        "typing can go on from another monitor": function () {
            field(second).forceActiveFocus();
            t.input.keyClick("x");
            t.wait(50);
            t.eq(auth.password, "abx");
            t.eq(field(screen).text, "abx");
        },
        "however long the password, the dots stay inside and the newest is in view": function () {
            root.focus();
            for (const n of [1, 5, 16, 17, 18, 24, 40, 100, 512]) {
                auth.password = "x".repeat(n);
                t.wait(60);
                const f = t.find(screen, i => t.isType(i, "PasswordField"))[0];
                const all = t.find(f, i => t.isType(i, "QQuickRectangle") && i.width === 8 && i.height === 8);
                t.eq(all.length, n, n + " dots");
                const lane = all[0].parent.parent;
                t.ok(lane.clip, "anything outside is cut off");
                const left = lane.mapToItem(f, 0, 0).x;
                t.ok(left >= 0 && left + lane.width <= f.width, "the lane is inside the field");
                const last = all[all.length - 1].mapToItem(lane, 0, 0).x;
                t.ok(last >= 0 && last + 8 <= lane.width, n + ": the newest dot is at " + last + " of " + lane.width);
                for (const d of all) {
                    const x = d.mapToItem(lane, 0, 0).x;
                    if (x < 0 || x + 8 > lane.width) t.eq(d.opacity, 0, n + ": a dot at " + x + " shows");
                }
                if (n <= 16) t.eq(all[0].opacity, 1, "all of a short one shows");
            }
        },
        "escape clears it": function () {
            t.input.keyClick(Qt.Key_Escape);
            t.wait(50);
            t.eq([auth.password, dots(screen)], ["", 0]);
        },
        "enter on nothing asks nothing": function () {
            const n = auth.pam.started;
            t.input.keyClick(Qt.Key_Return);
            t.eq(auth.pam.started, n);
            t.eq(auth.checking, false);
        },
        "the password goes to PAM only when it asks": function () {
            root.attempt("secret");
            t.eq([auth.checking, auth.pam.started, auth.pam.answers.length], [true, 1, 0]);
            t.ok(texts(screen).includes("󰑐"), "a spinner");
            auth.pam.say("Password:", true);
            t.eq(auth.pam.answers, ["secret"]);
        },
        "while it checks, nothing else can be typed or sent": function () {
            root.type("more");
            t.input.keyClick(Qt.Key_Escape);
            t.input.keyClick(Qt.Key_Return);
            t.eq([auth.password, auth.pam.started], ["secret", 1]);
        },
        "a wrong password says so, clears the field and lets you try again": function () {
            auth.pam.completed(LockAuth.Failed);
            t.eq([auth.message, auth.password, auth.checking, root.failed, root.successes], ["Wrong password", "", false, 1, 0]);
            t.wait(50);
            t.ok(texts(screen).includes("Wrong password"));
            const border = () => String(t.find(screen, i => t.isType(i, "PasswordField"))[0].border.color);
            t.eq(border(), "#ff0055");
            root.focus();
            root.type("a");
            t.wait(50);
            t.eq(auth.message, "", "the message goes when you type");
            t.ok(border() !== "#ff0055");
            t.input.keyClick(Qt.Key_Escape);
        },
        "what PAM says, such as a lockout, is shown": function () {
            root.attempt("x");
            auth.pam.say("The account is locked for 10 minutes", false);
            t.eq(auth.pam.answers.length, 1, "not an answer");
            auth.pam.completed(LockAuth.Failed);
            t.eq(auth.message, "The account is locked for 10 minutes");
            root.attempt("y");
            auth.pam.completed(LockAuth.MaxTries);
            t.eq(auth.message, "Too many attempts");
            root.attempt("z");
            auth.pam.completed(LockAuth.Failed);
            t.eq(auth.message, "Wrong password", "the old message is gone");
        },
        "if PAM can't run, it stays locked and says so": function () {
            auth.pam.starts = false;
            root.attempt("x");
            t.eq([auth.message, auth.checking, root.successes], ["Couldn't check the password", false, 0]);
            auth.pam.starts = true;
            root.attempt("x");
            auth.pam.error();
            t.eq([auth.message, auth.checking, root.successes], ["Couldn't check the password", false, 0]);
        },
        "only success unlocks, and the password is forgotten": function () {
            t.eq(root.successes, 0);
            root.attempt("secret");
            auth.pam.say("Password:", true);
            auth.pam.completed(LockAuth.Success);
            t.eq([root.successes, auth.password, auth.checking, auth.message], [1, "", false, ""]);
        },
        "typing turns the island into the password's, and back": function () {
            auth.forget();
            t.wait(50);
            const fields = () => t.find(screen, i => t.isType(i, "PasswordField"));
            t.eq([screen.island.asking, fields().length], [false, 0]);
            const before = root.card();
            root.focus();
            root.type("a");
            t.wait(50);
            t.eq([screen.asking, screen.island.asking, fields().length], [true, true, 1]);
            t.ok(root.card().w !== before.w, "it takes the field's size");
            root.inside(fields()[0], "the field");
            t.eq(t.find(screen, i => t.isType(i, "LockFace")).length, 0, "and the large time has gone");
            t.input.keyClick(Qt.Key_Escape);
            t.wait(50);
            t.eq([root.card(), screen.asking, fields().length], [before, false, 0]);
        },
        "by the password, AM and PM are small and quiet beside the time, as on the island's other clocks": function () {
            const half = () => t.find(screen, i => i.objectName === "typingHalf")[0];
            try {
                UserSettings.values = { clock_24h: false };
                screen.tick(new Date(2026, 0, 5, 21, 7));
                root.focus();
                root.type("a");
                t.wait(50);
                const clock = half().parent;
                t.eq([clock.text, half().text], ["9:07", "PM"]);
                t.ok(half().font.pixelSize < clock.font.pixelSize / 2 && half().font.weight < clock.font.weight, "smaller and lighter");
                t.ok(half().mapToItem(clock, 0, 0).x >= clock.width, "after the time");
                UserSettings.values = {};
                screen.tick(new Date(2026, 0, 5, 21, 7));
                t.eq([clock.text, t.find(screen, i => i.objectName === "typingHalf").length], ["21:07", 0], "none with the 24-hour clock");
            } finally {
                UserSettings.values = {};
                auth.forget();
                t.wait(50);
            }
        },
        "it comes in whole after the first frame, and is gone before the screen unlocks": function () {
            const isle = screen.island, faces = () => t.find(screen, i => t.isType(i, "LockFace")).length;
            const there = root.card();
            for (const edge of ["top", "bottom"]) {
                UserSettings.values = { island_edge: edge };
                t.wait(60);
                const size = [root.card().w, root.card().h], y = root.card().y;
                for (const speed of [0.6, 1, 1.4]) {
                    Motion.setSpeed(speed);
                    const s = root.steps({ instant: true }), at = edge + " at " + speed;
                    s.leave();
                    screen.leaving = true;
                    t.eq(isle.enabled, false, "nothing in it can be clicked any more");
                    t.wait(() => isle.come < 0.9);
                    t.ok(edge === "top" ? root.card().y < y : root.card().y > y, at + ": into its edge");
                    t.eq([shape.body.width, shape.body.shows], size, at + ": as it is, without shrinking");
                    t.wait(() => !s.locked);
                    t.eq([isle.come, faces()], [0, 0], at + ": gone before it unlocks");
                    s.destroy();
                    screen.leaving = screen.shown = false;
                    t.eq(isle.come, 0, "not before the first frame");
                    t.wait(() => isle.come > 0.05);
                    t.eq([shape.body.width, shape.body.shows, faces()], [...size, 1], at + ": whole from the start");
                    t.wait(() => isle.come === 1);
                }
                Motion.setSpeed(0);
            }
            UserSettings.values = {};
            t.wait(60);
            t.eq(root.card(), there);
        },
        "after the right password it leaves as it is: the dots stay, the wallpaper clears": function () {
            root.attempt("secret");
            t.wait(50);
            const field = () => t.find(screen, i => t.isType(i, "PasswordField"))[0];
            Motion.setSpeed(1.4);
            auth.pam.completed(LockAuth.Success);
            screen.leaving = true;
            t.wait(60);
            t.ok(screen.island.come > 0 && screen.island.come < 1, "on its way");
            t.eq([auth.password, dots(screen), screen.island.asking], ["", 6, true]);
            t.ok(!texts(field()).includes("Password"), "not an empty field again");
            const scene = Array.from(screen.children).find(i => t.isType(i, "LockScene"));
            t.eq(scene.asking, false);
            Motion.setSpeed(0);
            screen.leaving = false;
            auth.forget();
            t.wait(60);
            t.eq([auth.passed, screen.asking, dots(screen)], [false, false, 0]);
        },
        "the island is on the edge Settings puts it, floating": function () {
            for (const island_shape of ["notch", "floating"]) {
                UserSettings.values = { island_edge: "bottom", island_shape };
                t.wait(60);
                const c = root.card();
                t.eq(Math.round(c.y + c.h), screen.height - Math.round(Defaults.windowGaps * 0.6));
                for (const i of t.find(screen, i => t.isType(i, "LockFace"))) root.inside(i);
            }
            UserSettings.values = {};
            t.wait(60);
            t.eq(root.card().y, Math.round(Defaults.windowGaps * 0.6));
        },
        "the wallpaper is sharp until you type": function () {
            const sharp = () => t.find(screen, i => t.isType(i, "QQuickImage") && i.source == screen.wallpaper)[0]?.opacity ?? 0;
            t.run("sh", "-c", "printf 'P3 1 1 1 1 0 0' >$HOME/w.ppm");
            t.wait(200);
            screen.wallpaper = "file://" + t.home + "/w.ppm";
            t.wait(() => sharp() === 1);
            root.focus();
            root.type("a");
            t.wait(50);
            t.eq(sharp(), 0);
            t.input.keyClick(Qt.Key_Escape);
            t.wait(50);
            t.eq(sharp(), 1);
            screen.wallpaper = "file:///missing.png";
            t.wait(200);
            t.eq(sharp(), 0, "a missing one leaves the blurred one");
        },
        "the tinted wallpaper it can't read leaves the picture itself, not the blurred one": function () {
            t.run("sh", "-c", "printf 'P3 1 1 1 1 0 0' >$HOME/plain.ppm; ln -s gone $HOME/shown");
            t.wait(200);
            const plain = "file://" + t.home + "/plain.ppm";
            const shows = s => Array.from(s.children).filter(i => t.isType(i, "QQuickImage") && i.opacity === 1 && i.source == plain).length;
            const scene = sceneMaker.createObject(stage, { wallpaper: "file://" + t.home + "/shown", original: plain });
            t.wait(() => scene.ready);
            t.eq([scene.unreadable, shows(scene)], [true, 1]);
            const none = sceneMaker.createObject(stage, { original: plain });
            t.wait(() => none.ready);
            t.eq(shows(none), 1, "nothing recorded yet");
            const neither = sceneMaker.createObject(stage, { wallpaper: "file:///a.png", original: "file:///b.png" });
            t.wait(() => neither.ready);
            for (const s of [scene, none, neither]) s.destroy();
        },
        "nothing can be forgotten while it checks": function () {
            root.attempt("secret");
            auth.forget();
            t.eq([auth.password, auth.checking], ["secret", true]);
            auth.pam.completed(LockAuth.Failed);
            t.eq(auth.message, "Wrong password");
            auth.forget();
            t.eq([auth.password, auth.message], ["", ""]);
        },
        "an unfinished password is forgotten after a while, typing restarts the wait": function () {
            const timer = t.find(screen, () => true).length && Array.from(screen.resources).find(r => r.interval === 15000);
            t.ok(timer, "no timer");
            t.eq(timer.running, false);
            timer.interval = 400;
            root.focus();
            root.type("a");
            t.wait(250);
            root.type("b");
            t.wait(250);
            t.eq(auth.password, "ab", "still typing");
            t.wait(400);
            t.eq(auth.password, "");
            timer.interval = 15000;
        },
        "nothing of the desktop, and all of it inside the island on any monitor": function () {
            t.eq(["ChassisCutout", "FrameShadow", "KanjiMark"].filter(root.has), []);
            t.eq(t.calls("systemctl"), [], "no power action");
            for (const [w, h] of [[2560, 1080], [1280, 720], [800, 600], [640, 360]]) {
                screen.width = w;
                screen.height = h;
                t.wait(60);
                const at = w + "x" + h;
                for (const i of t.find(screen, i => t.isType(i, "DayStrip") || i.text === screen.hour + ":" + screen.minute)) root.inside(i, at);
                root.focus();
                root.type("a");
                t.wait(60);
                for (const i of t.find(screen, i => t.isType(i, "PasswordField") || i.text === screen.date)) root.inside(i, at);
                const c = root.card();
                t.ok(c.x >= 0 && c.y >= 0 && c.x + c.w <= w && c.y + c.h <= h, at + ": the island is on the screen: " + JSON.stringify(c));
                t.ok(Math.abs(c.x + c.w / 2 - w / 2) <= 1, at + ": and in the middle");
                t.input.keyClick(Qt.Key_Escape);
            }
            screen.width = 700;
            screen.height = 700;
        },
        "with nothing playing and no notifications it is only as wide as the time": function () {
            root.big();
            t.eq([root.has("LockMedia"), root.has("LockNotices")], [false, false]);
            const narrow = root.card().w;
            fake.player = player;
            t.wait(60);
            t.eq(root.has("LockMedia"), true);
            t.ok(root.card().w > narrow);
        },
        "the player's controls work, and typing still goes to the password": function () {
            for (const [glyph, what] of [["󰒮", "previous"], ["󰏤", "toggle"], ["󰒭", "next"]]) {
                player.did = [];
                root.press(glyph);
                t.eq(player.did, [what]);
            }
            player.isPlaying = false;
            t.wait(30);
            t.ok(root.icon("󰐊") && !root.icon("󰏤"), "play, when paused");
            player.canGoNext = player.canGoPrevious = player.canTogglePlaying = false;
            t.wait(30);
            t.ok(!root.icon("󰒮") && !root.icon("󰒭") && !root.icon("󰐊"), "only what it can do");
            root.type("q");
            t.eq(auth.password, "q");
            t.input.keyClick(Qt.Key_Escape);
        },
        "notifications are names and counts, newest on the right": function () {
            fake.notices = [{ app: "New <b>app</b>", count: 12 }, { app: "Old", count: 3 }];
            t.wait(60);
            const n = t.find(screen, i => t.isType(i, "LockNotices"))[0];
            t.eq(["New <b>app</b>", "Old"].filter(x => !texts(n).includes(x)), []);
            t.ok(t.textItem(n, "New <b>app</b>").mapToItem(n, 0, 0).x > t.textItem(n, "Old").mapToItem(n, 0, 0).x);
        },
        "nothing is fetched, whatever titles, covers and names contain": function () {
            fake.notices = [{ app: "<img src='" + Quickshell.env("HTTP") + "/app.png'>", count: 1 }];
            t.wait(400);
            t.eq(t.read("http.log"), "");
            const cover = () => String(t.find(screen, i => t.isType(i, "LockMedia"))[0].art);
            t.eq(cover(), "");
            player.trackArtUrl = "file:///tmp/x.png";
            t.eq(cover(), "file:///tmp/x.png");
            player.trackArtUrl = "";
        },
        "long names and titles stay inside": function () {
            player.trackTitle = "W".repeat(300);
            player.trackArtist = "M".repeat(300);
            fake.notices = Array.from({ length: 4 }, () => ({ app: "W".repeat(200), count: 9999 }));
            t.wait(80);
            const n = t.find(screen, i => t.isType(i, "LockNotices"))[0], day = t.find(screen, i => t.isType(i, "DayStrip"))[0];
            for (const i of [n].concat(t.find(screen, i => i.text !== undefined && i.sends === undefined && i.text !== ""))) root.inside(i);
            t.ok(n.mapToItem(day, 0, 0).x >= day.width, "clear of the days");
            const digits = t.textItem(screen, screen.hour + ":" + screen.minute);
            for (const i of t.find(screen, i => /^[WM]{9}/.test(i.text ?? "") && !n.children.includes(i.parent)))
                t.ok(i.mapToItem(digits, 0, 0).x >= digits.width, "clear of the time");
        },
        "typing puts what plays aside, and it can't be clicked": function () {
            t.ok(root.has("LockMedia"));
            root.focus();
            root.type("a");
            t.wait(60);
            t.ok(!root.has("LockMedia") && !root.has("LockNotices"));
            t.input.keyClick(Qt.Key_Escape);
            t.wait(60);
            t.ok(root.has("LockMedia"));
        },
        "a small monitor leaves what plays and notifications out": function () {
            root.small();
            t.ok(!root.has("LockMedia") && !root.has("LockNotices"));
            root.big();
            fake.player = null;
            fake.notices = [];
            t.wait(60);
        },
        "caps lock shows in the field, and the dots still fit": function () {
            fake.capsLock = true;
            root.focus();
            auth.password = "x".repeat(40);
            t.wait(80);
            const f = t.find(screen, i => t.isType(i, "PasswordField"))[0], mark = t.textItem(f, "󰪛");
            const end = mark.mapToItem(f, 0, 0).x;
            for (const d of t.find(f, i => t.isType(i, "QQuickRectangle") && i.width === 8 && i.height === 8 && i.opacity > 0))
                t.ok(d.mapToItem(f, 8, 0).x <= end, "a dot is under the mark");
            fake.capsLock = false;
            t.wait(30);
            t.eq(t.find(f, i => i.text === "󰪛").length, 0);
            auth.forget();
        },
        "what the shell answers is checked": function () {
            for (const bad of ["", "nonsense", "null", "{}", "3"]) { real.notices = [1]; real.readNotices(bad); t.eq(real.notices, [], bad); }
            real.readNotices('[{"app":"A","count":2},{"app":3,"count":1},{"count":1},{"app":"Z","count":0},{"app":"B","count":1}]');
            t.eq(real.notices, [{ app: "A", count: 2 }, { app: "B", count: 1 }]);
            real.readNotices(JSON.stringify(Array.from({ length: 9 }, (_, i) => ({ app: "a" + i, count: 1 }))));
            t.eq(real.notices.length, 4);
            real.readNotices("[]");
        },
        "the shell tells names and counts, never text": function () {
            const n = (appName, summary) => ({ appName: appName, summary: summary, body: "secret body" });
            const told = Notifications.summarize([n("Chat", "secret"), n("Mail", "x"), n("Chat", "y"), n("", "z")]);
            t.eq(JSON.parse(told), [{ app: "Chat", count: 2 }, { app: "Mail", count: 1 }, { app: "Unknown app", count: 1 }]);
            t.ok(!told.includes("secret"));
            t.eq(Notifications.summary(), "[]");
        },
        "the player that plays is chosen, then a paused one": function () {
            const p = (name, isPlaying, playbackState) => ({ name, isPlaying, playbackState });
            const stopped = p("stopped", false, 0), paused = p("paused", false, 2), playing = p("playing", true, 1);
            const name = list => real.choose(list)?.name ?? null;
            t.eq([name([]), name([stopped]), name([stopped, paused]), name([paused, playing])], [null, null, "paused", "playing"]);
        },
        "covers, then locks; unlocks, then uncovers": function () {
            const s = root.steps({ coversReady: true });
            t.wait(() => s.locked);
            t.eq(s.log, ["cover", "lock"]);
            s.leave();
            t.eq([s.locked, s.leaving, s.revealing], [true, true, false], "still locked while it leaves");
            t.wait(() => s.log.includes("end"));
            t.eq(s.log, ["cover", "lock", "reveal", "unlock", "unlocked", "uncover", "end"]);
        },
        "with animations on, it locks only once it is covered, and in time": function () {
            for (const speed of [0.6, 1, 1.4, 50]) {
                Motion.setSpeed(speed);
                const s = root.steps({ coversReady: true });
                t.eq(s.covered, true);
                t.wait(() => s.locked);
                t.ok(s.fade <= 750 && s.lockedAfter >= s.fade && s.lockedAfter < 1150, speed + ": " + s.lockedAfter);
                s.destroy();
            }
            Motion.setSpeed(0);
        },
        "instantly means without fading first": function () {
            Motion.setSpeed(1);
            const s = root.steps({ instant: true });
            t.eq([s.locked, s.lockedAfter < 50, s.wantsCovers], [true, true, false]);
            s.secure = true;
            t.eq(s.wantsCovers, true, "only once it is locked");
            t.eq(root.steps({}).wantsCovers, true);
            Motion.setSpeed(0);
        },
        "covers that never get ready don't keep it from locking": function () {
            Motion.setSpeed(0.6);
            const s = root.steps({});
            t.eq(s.covered, false);
            t.wait(() => s.locked);
            t.ok(s.lockedAfter >= 240 && s.lockedAfter < 950, "after " + s.lockedAfter);
            Motion.setSpeed(0);
        },
        "it fades in as soon as the pictures are there": function () {
            Motion.setSpeed(0.6);
            const s = root.steps({});
            t.wait(60);
            t.eq(s.covered, false);
            s.coversReady = true;
            t.eq(s.covered, true);
            t.wait(() => s.locked);
            Motion.setSpeed(0);
        },
        "there is a limit, even if nothing else happens": function () {
            const s = root.steps({});
            t.eq(s.longest, 1200);
            for (const r of Array.from(s.children ?? s.data ?? [])) if (r.interval === 250) r.stop();
            t.wait(() => s.locked);
            t.ok(s.lockedAfter < 1400, "after " + s.lockedAfter);
        },
        "it fades out once a cover draws again, and not before": function () {
            Motion.setSpeed(0.6);
            const s = root.steps({ instant: true });
            s.drawn();
            t.eq([s.locked, s.covered], [true, true], "a frame while locked means nothing");
            s.leave();
            s.drawn();
            t.eq([s.locked, s.covered], [true, true], "nor before it unlocks");
            t.wait(() => s.revealing);
            t.wait(100);
            t.eq([s.covered, s.log.includes("end")], [true, false], "waits for the cover");
            s.drawn();
            t.eq(s.covered, false);
            s.drawn();
            t.wait(() => s.log.includes("end"));
            t.eq(s.log.filter(x => x === "uncover" || x === "end"), ["uncover", "end"]);
            Motion.setSpeed(0);
        },
        "if no cover ever draws, it ends all the same": function () {
            const s = root.steps({ instant: true });
            s.leave();
            t.wait(() => s.log.includes("end"));
            t.eq(s.log.filter(x => x === "uncover" || x === "end"), ["uncover", "end"]);
        },
        "leaving needs a locked screen, and happens once": function () {
            const s = root.steps({});
            s.leave();
            t.eq([s.leaving, s.log], [false, []]);
            t.wait(() => s.locked);
            s.leave();
            s.leave();
            t.wait(() => s.log.includes("end"));
            t.wait(400);
            t.eq(s.log.filter(x => x === "unlocked" || x === "end"), ["unlocked", "end"]);
        },
        "what is typed while it fades in is kept, and checked only once locked": function () {
            auth.forget();
            const stage2 = earlyMaker.createObject(aside), early = stage2.children[0];
            screen.enabled = second.enabled = false;    // several in one window would fight for the focus
            t.wait(50);
            early.forceActiveFocus();
            const n = auth.pam.started;
            root.type("abc");
            t.input.keyClick(Qt.Key_Return);
            t.eq([auth.password, auth.pam.started, auth.checking], ["abc", n, false]);
            stage2.destroy();
            t.wait(50);
            screen.enabled = second.enabled = true;
            root.focus();
            t.eq(field(screen).text, "abc");
            t.input.keyClick(Qt.Key_Return);
            t.eq(auth.pam.started, n + 1);
            auth.pam.completed(LockAuth.Failed);
            auth.forget();
        },
        "a lock's picture looks like the cover's from the start": function () {
            t.run("sh", "-c", "printf 'P3 1 1 1 1 0 0' >$HOME/same.ppm");
            t.wait(200);
            Motion.setSpeed(1.4);
            const url = "file://" + t.home + "/same.ppm", make = () => sceneMaker.createObject(stage, { wallpaper: url });
            const image = s => t.find(s, i => t.isType(i, "QQuickImage") && i.source == url)[0] ?? Array.from(s.children).find(i => t.isType(i, "QQuickImage") && i.source == url);
            const cover = make();
            t.wait(() => cover.ready && cover.settled);
            t.eq(image(cover).opacity, 1);
            const lock = make();
            t.wait(() => lock.ready);
            t.eq(image(lock).opacity, 1, "no fading in");
            t.wait(60);
            lock.asking = true;
            t.wait(120);
            const now = image(lock).opacity;
            t.ok(now > 0 && now < 1, "later changes do fade: " + now);
            cover.destroy();
            lock.destroy();
            Motion.setSpeed(0);
        },
        "leaving, only the wallpaper is left": function () {
            screen.leaving = true;
            t.wait(50);
            t.eq(t.find(screen, i => ["LockFace", "LockTyping", "PasswordField", "IslandShape"].some(n => t.isType(i, n))).length, 0);
        }
    })
}
