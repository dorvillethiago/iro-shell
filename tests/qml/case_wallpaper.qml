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
    function cards(): var { return t.find(page, i => t.isType(i, "WallpaperCard")); }
    function card(name): var { return cards().find(c => c.modelData.name === name); }
    function clickCard(name): void { t.click(t.find(card(name), i => t.isType(i, "QQuickMouseArea"))[0]); }
    function scans(): int { return t.calls("python3").filter(c => c.includes("wallpaper.py --list")).length; }
    function sh(script, ...args): void { t.run("sh", "-c", script, "sh", ...args); }
    function listing(items, extra): void {
        sh('printf %s "$1" >$HOME/l && mv $HOME/l $HOME/list.json', JSON.stringify(Object.assign({ wallpapers: items }, extra)) + "\n");
        t.wait(() => t.read("list.json").includes(JSON.stringify(items)));
    }
    function idle(): void { t.wait(() => !page.isRefreshing); t.wait(60); t.wait(() => !page.isRefreshing); }
    property var cases: ({
        "shows the gallery": function () {
            t.wait(() => page.wallpapersList.length === 4);
            t.eq(page.activePath, root.dir + "red.png");
        },
        "only the active wallpaper is marked": function () {
            const marked = t.find(page, i => t.isType(i, "WallpaperCard") && i.isSelected).map(c => c.modelData.name);
            t.eq(marked, ["red"]);
        },
        "what moves says it shows a still frame, the rest says nothing": function () {
            const said = t.find(page, i => t.isType(i, "WallpaperCard") && t.find(i, x => x.text === "Still frame").length > 0);
            t.eq(said.map(c => c.modelData.name), []);
            const before = page.wallpapersList;
            page.wallpapersList = before.map(w => w.name === "blue" ? Object.assign({}, w, { type: "video", still: true }) : w);
            t.wait(60);
            const now = t.find(page, i => t.isType(i, "WallpaperCard") && t.find(i, x => x.text === "Still frame").length > 0);
            t.eq(now.map(c => c.modelData.name), ["blue"]);
            page.wallpapersList = before;
        },
        "the header buttons open the folder and rescan": function () {
            t.clickText(page, "Open folder");
            t.wait(() => t.calls("nautilus").length === 1);
            t.clickText(page, "Rescan");
            t.wait(() => t.calls("python3").some(c => c.endsWith("wallpaper.py --list --wait")));
        },
        "names show only while hovered": function () {
            const names = () => t.find(page, i => ["red", "blue", "fail", "slow"].includes(i.text)).map(i => i.text);
            t.input.mouseMove(page, 5, 5);
            t.wait(60);
            t.eq(names(), []);
            t.ok(cards().every(c => c.nameOpacity === 0), "nor the shade under them");
            const c = card("blue");
            t.input.mouseMove(c, c.width / 2, c.height / 2);
            t.wait(() => c.nameOpacity === 1);
            t.eq(names(), ["blue"]);
            t.input.mouseMove(page, 5, 5);
            t.wait(() => c.nameOpacity === 0);
            t.eq(names(), []);
        },
        "nothing has a play badge, as the desktop shows still pictures": function () {
            const played = () => cards().filter(c => t.find(c, i => i.text === "󰐊").length > 0).map(c => c.modelData.name);
            const before = page.wallpapersList;
            page.wallpapersList = before.map(w => w.name === "blue" ? Object.assign({}, w, { still: true }) : w);
            t.wait(60);
            t.eq(played(), []);
            page.wallpapersList = before;
            t.textItem(page, "Images and GIFs from ~/Wallpapers");
        },
        "files that come, go or are renamed start a scan": function () {
            t.wait(() => page.folderSeen);
            idle();
            for (const command of ["touch $HOME/Wallpapers/new.png", "mv $HOME/Wallpapers/new.png $HOME/Wallpapers/other.png", "rm $HOME/Wallpapers/other.png"]) {
                const n = scans();
                sh(command);
                t.wait(() => scans() > n);
                idle();
            }
        },
        "a dropped file appears, and the other cards stay": function () {
            const old = page.wallpapersList, kept = card("red");
            const added = Object.assign({}, old[0], { name: "added", filename: "added.png", path: root.dir + "added.png", active: false });
            listing([added].concat(old));
            sh("touch $HOME/Wallpapers/added.png");
            t.wait(() => cards().length === 5);
            t.eq(cards().map(c => c.modelData.name).includes("added"), true);
            t.ok(card("red") === kept, "red's card was kept");
            idle();
            listing(old);
            sh("rm $HOME/Wallpapers/added.png");
            t.wait(() => cards().length === 4);
            t.ok(card("red") === kept);
            idle();
        },
        "a changed wallpaper updates its card": function () {
            const old = page.wallpapersList, kept = card("blue");
            listing(old.map(w => w.name === "blue" ? Object.assign({}, w, { still: true }) : w));
            t.clickText(page, "Rescan");
            t.wait(() => card("blue").modelData.still === true);
            idle();
            listing(old);
            t.clickText(page, "Rescan");
            t.wait(() => !card("blue").modelData.still);
            t.ok(card("blue") === kept, "in place, without rebuilding it");
            idle();
        },
        "a change during a scan is scanned afterwards": function () {
            const n = scans();
            page.scan();
            page.scan();
            page.scan();
            t.eq(page.isRefreshing, true);
            idle();
            t.wait(() => scans() === n + 2);
            idle();
            t.eq(scans(), n + 2);
        },
        "a scan that gave up waiting is repeated": function () {
            const old = page.wallpapersList, n = scans();
            listing(old, { settled: false });
            page.scan();
            t.wait(() => scans() >= n + 2);
            listing(old, { settled: true });
            idle();
            t.wait(400);
            const m = scans();
            t.wait(400);
            t.eq(scans(), m, "stops once settled");
        },
        "opening the page scans": function () {
            const n = scans();
            page.visible = false;
            page.visible = true;
            t.wait(() => scans() > n);
            idle();
        },
        "with no wallpapers left, the gallery is empty": function () {
            const old = page.wallpapersList;
            listing([]);
            page.scan();
            t.wait(() => cards().length === 0);
            t.textItem(page, "No wallpapers yet");
            idle();
            listing(old);
            page.scan();
            t.wait(() => cards().length === 4);
            idle();
            sh("rm -f $HOME/list.json");
            t.wait(100);
        },
        "the page opens scrolled to the active wallpaper": function () {
            const few = page.wallpapersList;
            const many = Array.from({ length: 40 }, (_, i) => Object.assign({}, few[0], { name: "n" + i, filename: "n" + i + ".png", path: "/w/n" + i + ".png" }));
            const view = t.find(page, i => t.isType(i, "QQuickFlickable"))[0];
            for (const [n, what] of [[0, "first"], [21, "middle"], [39, "last"]]) {
                page.wallpapersList = many;
                page.optimisticPath = "/w/n" + n + ".png";
                page.showActive();
                t.wait(80);
                const card = t.find(page, i => t.isType(i, "WallpaperCard") && i.isSelected)[0];
                const y = card.mapToItem(view, 0, 0).y;
                t.ok(y >= 0 && y + card.height <= view.height, what + " card is at " + y + " of " + view.height);
            }
            // Reopening reloads the list from disk, so a long one has to be there.
            const save = list => t.run("sh", "-c", 'printf %s "$1" > $HOME/.cache/theme/w && mv $HOME/.cache/theme/w $HOME/.cache/theme/wallpapers.json', "sh", JSON.stringify({ wallpapers: list }));
            save(many);
            t.wait(300);
            page.visible = false;
            view.contentY = 0;
            page.visible = true;
            t.wait(200);
            t.ok(view.contentY > 500, "reopened at " + view.contentY);
            page.optimisticPath = "";
            save(few);
            t.wait(() => page.wallpapersList.length === 4);
        },
        "clicking a card switches to it": function () {
            root.clickCard("blue");
            t.eq(page.activePath, root.dir + "blue.png");
            t.wait(() => t.calls("python3").some(c => c.endsWith("wallpaper.py --set " + root.dir + "blue.png --shown")));
            // The shell fades the desktop to it; Settings runs apart from the shell.
            t.wait(() => t.calls("qs ipc").includes("qs ipc call wallpaper change " + root.dir + "blue.png"));
        },
        "clicking the active card does nothing": function () {
            t.wait(200);
            const calls = () => t.calls("python3").length + t.calls("qs ipc").length;
            const n = calls();
            root.clickCard("red");
            t.wait(200);
            const after = calls();
            t.eq(after, n + 2, "saved, and shown on the desktop");
            page.selectWallpaper(page.activePath);
            t.wait(200);
            t.eq(calls(), after);
        },
        "picking a wallpaper doesn't move the gallery": function () {
            const view = t.find(page, i => t.isType(i, "QQuickFlickable"))[0];
            page.height = 260;
            t.wait(60);
            view.contentY = 40;
            t.ok(page.activePath !== root.dir + "blue.png");
            page.selectWallpaper(root.dir + "blue.png");
            t.wait(100);
            t.eq(view.contentY, 40);
            page.height = 560;
        },
        "a failed switch shows why and clears the selection": function () {
            page.selectWallpaper(root.dir + "fail.png");
            t.wait(() => page.errorMessage !== "");
            t.eq(page.errorMessage, "Error: daemon unreachable");
            t.eq(page.optimisticPath, "");
        },
        "a newer pick replaces a running one without an error": function () {
            page.selectWallpaper(root.dir + "slow.png");
            t.wait(200);
            page.selectWallpaper(root.dir + "blue.png");
            t.wait(800);
            t.eq(page.errorMessage, "");
            t.eq(page.optimisticPath, root.dir + "blue.png");
        },
        "the selection clears once the theme confirms it": function () {
            root.themeData = { wallpaper: root.dir + "blue.png" };
            t.eq(page.optimisticPath, "");
            t.eq(page.activePath, root.dir + "blue.png");
        }
    })
}
