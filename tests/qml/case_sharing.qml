import QtQuick
import Quickshell
import "components"

ShellRoot {
    id: root
    property int told: 0
    Connections { target: WallpaperSharing; function onSynced(): void { root.told++; } }
    FloatingWindow {
        implicitWidth: 200
        implicitHeight: 200
        Item { anchors.fill: parent; Harness { id: t; cases: root.cases } }
    }
    function syncs(): int { return t.calls("python3").filter(c => c.includes("shared.py sync")).length; }
    function still(n: int, what: string): void { t.wait(250); t.eq(syncs(), n, what); }
    property var cases: ({
        "without a folder it never runs": function () {
            WallpaperSharing.settle = WallpaperSharing.pause = 50;
            WallpaperSharing.retry = 400;
            UserSettings.load();
            t.wait(() => UserSettings.ready);
            WallpaperSharing.begin();
            t.wait(() => WallpaperSharing.started);
            WallpaperSharing.sync();
            root.still(0, "off");
        },
        "a folder chosen starts it, and several changes are one": function () {
            UserSettings.set("wallpaper_folder", "/drive");
            t.wait(() => root.syncs() === 1 && root.told === 1);
            for (let i = 0; i < 5; i++) WallpaperSharing.sync();
            t.wait(() => root.syncs() === 2);
            root.still(2, "once for all of them");
        },
        "a change while it runs is looked at after, never beside it": function () {
            t.run("touch", t.home + "/share.wait");
            WallpaperSharing.sync();
            t.wait(() => root.syncs() === 3);
            WallpaperSharing.sync();
            WallpaperSharing.sync();
            root.still(3, "a drive that hangs holds only this");
            t.run("rm", t.home + "/share.wait");
            t.wait(() => root.syncs() === 4 && !WallpaperSharing.running);
            root.still(4, "once more, and no further");
        },
        "a drive that isn't there at login gets one more try": function () {
            t.run("sh", "-c", "echo '{\"state\": \"missing\"}' >\"$HOME/share.says\"");
            WallpaperSharing.started = false;
            WallpaperSharing.begin();
            t.wait(() => root.syncs() === 6);
            t.wait(600);
            root.still(6, "then it waits until the wallpapers are opened");
        },
        "turned off it stops": function () {
            UserSettings.set("wallpaper_folder", "");
            WallpaperSharing.sync();
            root.still(6, "off");
        }
    })
}
