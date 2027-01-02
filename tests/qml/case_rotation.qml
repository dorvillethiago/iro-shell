import QtQuick
import Quickshell
import "components"

ShellRoot {
    id: root
    property var at: new Date(2027, 0, 6, 10, 0)     // a Wednesday
    property string wallpaper: "red.png"
    WallpaperRotation {
        id: rotation
        themeData: ({ wallpaper: root.dir + root.wallpaper })
        marker: t.home + "/locked"
        now: () => root.at
        settle: 50
        afterUnlock: 50
    }
    FloatingWindow {
        implicitWidth: 200
        implicitHeight: 200
        Item {
            anchors.fill: parent
            Harness { id: t; cases: root.cases }
        }
    }
    readonly property string dir: Quickshell.env("HOME") + "/Wallpapers/"
    readonly property var store: rotation.collections
    // The wallpapers it has set, by file name
    function sets(): var { return t.calls("python3").filter(c => c.includes("wallpaper.py --set ")).map(c => c.replace(/.*Wallpapers\/(\S+).*/, "$1")); }
    // Waits for the next one, which then is the wallpaper in use, as the theme's file says
    function changed(n: int): string {
        t.wait(() => sets().length === n && !rotation.working, () => sets().join(" "));
        wallpaper = sets()[n - 1];
        t.wait(500);     // the library waits out the fade
        return wallpaper;
    }
    function still(n: int, what: string): void {
        rotation.check();
        t.wait(250);
        t.eq(sets().length, n, what);
    }
    function later(y, m, d, h, min): void { at = new Date(y, m - 1, d, h, min ?? 0); }
    property var cases: ({
        "nothing rotates until a collection does": function () {
            UserSettings.load();
            t.wait(() => rotation.started && UserSettings.ready);
            root.still(0, "off");
            root.store.create("Space", root.dir + "red.png");
            root.store.create("Space", root.dir + "blue.png");
            root.store.create("Alone", root.dir + "red.png");
            t.wait(() => !root.store.busy);
            root.still(0, "collections alone change nothing");
        },
        "turned on it changes at once, and then once a day, from 5 in the morning": function () {
            root.store.rotate("Space");
            t.eq(root.changed(1), "blue.png", "not the one in use");
            t.wait(() => t.calls("qs ipc").includes("qs ipc call wallpaper rotation"), "the shell is told");
            root.later(2027, 1, 6, 23);
            root.still(1, "the same day");
            root.later(2027, 1, 7, 4, 59);
            root.still(1, "up late: still the same day");
            root.later(2027, 1, 7, 5, 0);
            rotation.check();
            t.eq(root.changed(2), "red.png");
            root.still(2, "once");
            t.eq(JSON.parse(t.read(".cache/theme/wallpaper-rotation.json")).of, "Space", "kept for the next login");
            t.eq(rotation.state.used, ["blue.png", "red.png"], "the one it replaced counts as shown");
        },
        "one picked by hand stays until the next day": function () {
            root.wallpaper = "blue.png";
            root.still(2, "picked by hand");
            root.later(2027, 1, 8, 9);
            rotation.check();
            t.eq(root.changed(3), "red.png");
        },
        "locked, it waits, and changes once unlocked": function () {
            t.run("touch", t.home + "/locked");
            t.wait(200);
            root.later(2027, 1, 9, 9);
            root.still(3, "locked");
            t.run("rm", t.home + "/locked");
            root.changed(4);     // by itself: nothing asks here
        },
        "under a full-screen window it waits for it to go": function () {
            const s = Quickshell.screens[0], was = Niri.workspaces, sizes = Niri.sizes;
            Niri.sizes = { 9: [s.width, s.height] };
            Niri.workspaces = { 1: { id: 1, is_active: true, is_focused: true, output: s.name, active_window_id: 9 } };
            t.ok(rotation.covered);
            root.later(2027, 1, 10, 9);
            root.still(4, "full screen");
            Niri.sizes = { 9: [100, 100] };
            root.changed(5);
            Niri.workspaces = was;
            Niri.sizes = sizes;
        },
        "every hour and every week": function () {
            UserSettings.set("wallpaper_every", "week");
            t.wait(() => !UserSettings.saving);
            t.wait(() => !rotation.working);
            let n = root.sets().length;      // Sunday the 10th; the change of setting may have brought one
            if (n === 6) root.changed(6);
            root.later(2027, 1, 11, 4);
            root.still(n, "Monday, before the day starts");
            root.later(2027, 1, 11, 6);
            rotation.check();
            root.changed(++n);
            root.later(2027, 1, 17, 23);
            root.still(n, "Sunday: the same week");
            UserSettings.set("wallpaper_every", "hour");
            root.changed(++n);
            t.wait(() => !UserSettings.saving);
            root.later(2027, 1, 17, 23, 59);
            root.still(n, "the same hour");
            root.later(2027, 1, 18, 0, 0);
            rotation.check();
            root.changed(++n);
        },
        "each picture once before any comes again": function () {
            const list = ["a", "b", "c", "d"].map(x => ({ path: "/w/" + x + ".png" }));
            const was = rotation.state, turns = root.store.rotates;
            root.store.rotates = "";
            const seen = [];
            let active = "/w/a.png";
            rotation.state = { at: 1, of: "", used: ["a.png"] };
            for (let i = 0; i < 3; i++) {
                const next = rotation.choose(list, active);
                t.ok(!next.again);
                active = next.picture.path;
                seen.push(active);
                rotation.state = { at: 1, of: "", used: rotation.state.used.concat([active.split("/").pop()]) };
            }
            t.eq(seen.slice().sort(), ["/w/b.png", "/w/c.png", "/w/d.png"], "all but the one it began with");
            const next = rotation.choose([list[1], list[2]], "/w/b.png");
            t.ok(next.again && next.picture.path === "/w/c.png", "then from the start, never the one in use");
            rotation.state = was;
            root.store.rotates = turns;
        },
        "a picture alone stays, and one that can't be shown is given up after three": function () {
            root.wallpaper = "red.png";
            let n = root.sets().length;
            root.store.rotate("Alone");
            t.wait(() => rotation.state.of === "Alone");
            t.eq(root.sets().length, n, "nothing else in it");
            root.store.create("Broken", root.dir + "fail.png");
            t.wait(() => !root.store.busy);
            root.store.rotate("Broken");
            for (let i = 1; i <= 3; i++) {
                t.wait(() => root.sets().length === n + i && !rotation.working);
                t.wait(500);
                rotation.check();
            }
            root.still(n + 3, "not every minute of the day");
            root.store.rotate("Broken");
            t.wait(() => !root.store.busy);
            t.eq([root.store.rotates, rotation.on], [null, false]);
        },
        "the one that rotates is followed by its new name, and ends with it": function () {
            root.store.rotates = null;
            root.store.create("Quiet", root.dir + "red.png");
            root.store.rotate("Quiet");
            root.store.rename("Quiet", "Calm");
            t.eq(root.store.rotates, "Calm");
            t.wait(() => !root.store.busy && t.read(".config/dotfiles/wallpaper-collections.json").includes('"rotates": "Calm"'));
            root.store.remove("Calm");
            t.eq(root.store.rotates, null);
        }
    })
}
