import QtQuick
import Quickshell
import "components"

ShellRoot {
    id: root
    FloatingWindow {
        implicitWidth: 200
        implicitHeight: 200
        Item {
            anchors.fill: parent
            Harness { id: t; cases: root.cases }
        }
    }
    readonly property var fade: WallpaperFade
    readonly property string dir: Quickshell.env("HOME") + "/fade/"
    // wallpaper.py as the fade calls it: "--show PICTURE"
    function steps(): var {
        return t.calls("python3").filter(c => c.includes("wallpaper.py")).map(c => c.split("wallpaper.py ")[1]);
    }
    property var cases: ({
        "pictures to fade to": function () {
            const png = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==";
            t.run("sh", "-c", 'mkdir -p "$1" && for n in a b c; do printf %s "$2" | base64 -d >"$1/$n.png"; done', "sh", root.dir, png);
            t.wait(() => t.read("fade/c.png") !== "");
        },
        "the cover fades in first, then swaybg takes over with the same picture": function () {
            Motion.setSpeed(1.4);
            fade.change(root.dir + "b.png");
            t.eq(fade.busy, true);
            t.wait(() => fade.covers.length > 0);
            t.wait(() => fade.faded);
            t.eq(root.steps(), [], "swaybg waits for the fade");
            t.wait(() => root.steps().length === 1);
            t.eq(root.steps(), ["--show " + root.dir + "b.png"]);
            t.wait(100);
            t.eq(fade.busy, true, "the cover stays a moment after swaybg has drawn");
            t.wait(() => !fade.busy);
            t.eq(fade.covers.length, 0);
            t.eq(fade.shown, root.dir + "b.png");
            Motion.setSpeed(0);
        },
        "the picture already shown, or being faded to, isn't faded to again": function () {
            Motion.setSpeed(1.4);
            const before = root.steps().length;
            fade.change(root.dir + "b.png");
            t.eq(fade.busy, false, "already shown");
            fade.change(root.dir + "c.png");
            fade.change(root.dir + "c.png");
            t.eq(fade.pending, "", "already being faded to");
            t.wait(() => root.steps().length === before + 1);
            t.wait(() => !fade.busy);
            t.eq(root.steps().slice(before), ["--show " + root.dir + "c.png"]);
            Motion.setSpeed(0);
        },
        "a change asked for during one follows it": function () {
            Motion.setSpeed(1.4);
            const before = root.steps().length;
            fade.change(root.dir + "a.png");
            t.wait(() => fade.faded);
            fade.change(root.dir + "b.png");
            t.wait(() => root.steps().length === before + 1);   // the first fade ends
            t.wait(() => root.steps().length === before + 2);   // then the one asked for during it
            t.eq(root.steps().slice(before), ["--show " + root.dir + "a.png", "--show " + root.dir + "b.png"]);
            t.wait(() => !fade.busy);
            Motion.setSpeed(0);
        },
        "with animations off the new picture is just shown": function () {
            Motion.setSpeed(0);
            const before = root.steps().length;
            fade.change(root.dir + "c.png");
            t.eq(fade.covering, false, "no cover, no fade");
            t.wait(() => root.steps().length === before + 1);
            t.wait(() => !fade.busy);
            t.eq(root.steps()[before], "--show " + root.dir + "c.png");
        },
        "a picture that can't be read gives up on the fade": function () {
            Motion.setSpeed(1.4);
            const before = root.steps().length;
            fade.change(root.dir + "missing.png");
            t.wait(() => !fade.busy);
            t.eq(fade.faded, false);
            t.wait(() => root.steps().length === before + 1);
            t.eq(root.steps().slice(before), ["--show " + root.dir + "missing.png"]);
            Motion.setSpeed(0);
        },
        "with animations off, quick changes are each shown, in order": function () {
            Motion.setSpeed(0);
            t.wait(() => !fade.busy);
            const before = root.steps().length;
            t.run("sh", "-c", 'printf x >"$HOME/fade/slow.png"');
            t.wait(() => t.read("fade/slow.png") !== "");
            fade.change(root.dir + "slow.png");   // the stand-in takes 3 s for slow.png
            fade.change(root.dir + "a.png");
            t.eq(fade.pending, root.dir + "a.png", "waits for the one being shown");
            t.wait(() => root.steps().length === before + 1);
            t.wait(4000);
            t.wait(() => root.steps().length === before + 2);
            t.eq(root.steps().slice(before), ["--show " + root.dir + "slow.png", "--show " + root.dir + "a.png"]);
        },
        "at login the picture fades in after the chassis, over what's there, slowly and evenly": function () {
            Motion.setSpeed(1.4);
            t.wait(() => !fade.busy);
            const before = root.steps().length;
            fade.chassisArriving = true;
            fade.start(root.dir + "b.png");
            t.wait(() => fade.covers.length > 0 && fade.covers.every(w => w.loaded && w.drawn));
            t.eq(String(fade.covers[0].color), "#00000000", "no black: niri's background shows until the picture fades in");
            t.wait(300);
            t.eq(fade.faded, false, "waits for the chassis");
            t.eq(fade.duration, Motion.durWallpaper, "a slow setting: as long as a change");
            t.eq(fade.easing, Motion.easeInOut, "evenly in and out, not front-loaded");
            Motion.setSpeed(0.6);
            t.eq(fade.duration, 800, "the fastest setting: still never under 800 ms");
            Motion.setSpeed(1.4);
            fade.chassisArriving = false;
            t.wait(() => fade.faded);
            t.wait(() => root.steps().length === before + 1);
            t.eq(root.steps()[before], "--show " + root.dir + "b.png");
            t.wait(() => !fade.busy);
            t.eq(fade.duration, Motion.durWallpaper, "a later change takes its usual time");
            t.eq(fade.easing, Motion.easeStandard, "and its usual curve");
            fade.chassisArriving = true;
            fade.change(root.dir + "c.png");
            t.wait(() => fade.faded);   // only a login fade waits for the chassis
            t.wait(() => !fade.busy);
            fade.chassisArriving = false;
            Motion.setSpeed(0);
        }
    })
}
