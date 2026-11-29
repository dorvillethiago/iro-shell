import QtQuick
import Quickshell
import "components"

ShellRoot {
    id: root
    property var themeData: ({ wallpaper: Quickshell.env("HOME") + "/Wallpapers/red.png" })
    FloatingWindow {
        implicitWidth: 720
        implicitHeight: 600
        Item {
            id: stage
            anchors.fill: parent
            WallpaperPage { id: page; width: 700; height: 560; themeData: root.themeData }
            Harness { id: t; cases: root.cases }
        }
    }
    readonly property string dir: Quickshell.env("HOME") + "/Wallpapers/"
    property var cases: ({
        "shows the gallery": function* () {
            yield () => page.wallpapersList.length === 4;
            t.eq(page.activeItem.name, "red");
        },
        "clicking a card switches to it": function* () {
            t.clickText(page, "blue");
            t.eq(page.activePath, root.dir + "blue.png");
            yield () => t.calls("python3").some(c => c.endsWith("wallpaper.py --set " + root.dir + "blue.png"));
        },
        "clicking the active card does nothing": function* () {
            yield 200;
            const n = t.calls("python3").length;
            t.clickText(page, "red");
            yield 200;
            const after = t.calls("python3").length;
            t.eq(after, n + 1);
            page.selectWallpaper(page.activePath);
            yield 200;
            t.eq(t.calls("python3").length, after);
        },
        "a failed switch shows why and clears the selection": function* () {
            page.selectWallpaper(root.dir + "fail.png");
            yield () => page.errorMessage !== "";
            t.eq(page.errorMessage, "Error: daemon unreachable");
            t.eq(page.optimisticPath, "");
        },
        "a newer pick replaces a running one without an error": function* () {
            page.selectWallpaper(root.dir + "slow.png");
            yield 200;
            page.selectWallpaper(root.dir + "blue.png");
            yield 800;
            t.eq(page.errorMessage, "");
            t.eq(page.optimisticPath, root.dir + "blue.png");
        },
        "the selection clears once the theme confirms it": function* () {
            root.themeData = { wallpaper: root.dir + "blue.png" };
            t.eq(page.optimisticPath, "");
            t.eq(page.activePath, root.dir + "blue.png");
        }
    })
}
