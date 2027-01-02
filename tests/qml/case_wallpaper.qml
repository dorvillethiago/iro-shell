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
            Component { id: storeMaker; WallpaperCollections {} }
            Component { id: libraryMaker; WallpaperLibrary { themeData: ({ wallpaper: root.dir + "red.png" }) } }
        }
    }
    readonly property string dir: Quickshell.env("HOME") + "/Wallpapers/"
    // The Find and Collections tabs; found among the page's own children, hidden or not.
    function child(type): var {
        for (let i = 0; i < page.children.length; i++)
            if (t.isType(page.children[i], type)) return page.children[i];
        return null;
    }
    function searches(): var { return t.calls("python3").filter(c => c.includes("wallhaven.py search")); }
    function lastSearch(): string { const all = searches(); return all[all.length - 1] ?? ""; }
    function result(id): var { return { id: id, thumb: "", picture: "", resolution: "3840x2160", size: 2097152, type: "image/jpeg" }; }
    function answer(page, ids, last, total): void {
        sh('printf %s "$1" >"$HOME/wallhaven-page$2.json"', JSON.stringify({ items: ids.map(root.result), page: page, last_page: last, total: total }), String(page));
        t.wait(() => t.read("wallhaven-page" + page + ".json") !== "");
    }
    // Waits until `text` in a menu stands still: its rows are laid out a moment after it opens,
    // later on a busy machine.
    // Opens a filter's own menu as a click does: the icon at the field's end, then its row.
    function openFilter(view, name): void {
        const area = t.find(t.find(view, i => i.objectName === "filters")[0], i => t.isType(i, "QQuickMouseArea"))[0];
        for (let i = 0; i < 2 && view.openMenu !== "filters"; i++) t.click(area);
        t.eq(view.openMenu, "filters");
        root.settled(view, name);
        t.clickText(view, name);
    }
    function settled(view, text): void {
        let last = "";
        t.wait(() => {
            let at;
            try { const i = t.textItem(view, text); const p = i.mapToItem(view, 0, 0); at = p.x + "," + p.y; } catch (e) { return false; }
            const same = at === last;
            last = at;
            return same;
        });
    }
    function onlineCard(id): var { return t.find(page, i => t.isType(i, "OnlineCard") && i.modelData.id === id)[0]; }
    // What the file says: [[name, pictures...]...]
    function collectionsSaved(): string { try { return JSON.stringify(JSON.parse(t.read(".config/dotfiles/wallpaper-collections.json")).collections.map(c => [c.name].concat(c.pictures))); } catch (e) { return ""; } }
    function saved(...want): void { t.wait(() => root.collectionsSaved() === JSON.stringify(want), () => root.collectionsSaved()); }
    function pressed(item): void { t.click(t.find(item, i => t.isType(i, "QQuickMouseArea"))[0]); }
    function stacks(): var { return t.find(root.child("CollectionsView"), i => t.isType(i, "CollectionStack")); }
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
        "a pick while a change runs is ignored, and the other cards fade back until it's done": function () {
            t.wait(() => !page.changing);
            const sets = () => t.calls("python3").filter(c => c.includes("wallpaper.py --set")).length;
            page.selectWallpaper(root.dir + "slow.png");   // its save takes 3 s
            t.wait(200);
            const n = sets();
            t.ok(root.card("blue").locked && !root.card("slow").locked, "the others are locked, the picked one isn't");
            t.wait(() => root.card("blue").opacity === 0.6);
            root.clickCard("blue");
            page.selectWallpaper(root.dir + "blue.png");
            t.wait(300);
            t.eq([sets(), page.activePath], [n, root.dir + "slow.png"], "nothing new runs");
            t.wait(() => !page.changing);
            t.eq(page.errorMessage, "");
            t.wait(() => root.card("blue").opacity === 1);
            const speed = Motion.speedFactor;
            Motion.setSpeed(1.4);   // the fade lasts 1.4 s
            page.selectWallpaper(root.dir + "blue.png");
            t.eq(page.optimisticPath, root.dir + "blue.png");
            t.wait(() => !page.setting);
            t.ok(page.changing, "a quick save still holds the lock while the desktop fades");
            t.wait(() => !page.changing);
            Motion.setSpeed(speed);
        },
        "the selection clears once the theme confirms it": function () {
            root.themeData = { wallpaper: root.dir + "blue.png" };
            t.eq(page.optimisticPath, "");
            t.eq(page.activePath, root.dir + "blue.png");
        },
        "four tabs, the downloaded and collections counted, and Seen hidden until something is seen": function () {
            const tabs = t.find(page, i => t.isType(i, "Tabs"))[0];
            t.eq(tabs.model.map(m => [m.name, m.count, m.hidden === true]), [["Downloaded", page.wallpapersList.length, false], ["Find", -1, false], ["Seen", 0, true], ["Collections", 0, false]]);
            t.eq(page.tab, "downloaded");
            // Room for the counts also while the page is hidden: once a tab came back without, its count over the next name
            const all = [].concat(...Array.from(tabs.children).map(c => Array.from(c.children))).filter(i => i.full !== undefined);
            const shown = all.map(i => i.full);
            t.eq(shown.length, 4);
            tabs.visible = false;
            t.eq(all.map(i => i.full), shown);
            tabs.visible = true;
            t.clickText(tabs, "Collections");
            t.eq(page.tab, "collections");
            t.textItem(page, "No collections yet");
            t.clickText(tabs, "Downloaded");
            t.eq(page.tab, "downloaded");
        },
        "Search looks once it is first shown, for pictures as big as the biggest screen, a page at a time": function () {
            root.answer(1, ["aaaa11", "bbbb22"], 2, 30);
            root.answer(2, ["cccc33", "bbbb22"], 2, 30);   // a picture can come again on the next page
            t.eq(root.searches(), [], "not before it is shown");
            page.tab = "find";
            t.wait(() => root.child("SearchView").results.length === 3);
            const first = root.searches()[0];
            t.ok(first.includes("--sorting top --page 1 --range week"), first);
            t.ok(first.includes("--atleast screens"), "the biggest screen: " + first);
            t.ok(root.lastSearch().includes("--page 2"), "the first page didn't fill the view, so the next came");
            t.wait(() => t.find(page, i => t.isType(i, "OnlineCard")).length === 3, "a card each");
            t.eq(root.child("SearchView").total, 30, "counted; shown with the filters that narrow it");
            t.wait(300);
            t.eq(root.searches().length, 2, "no page after the last");
        },
        "each filter is asked for, a menu at a time, and Reset undoes them all": function () {
            const view = root.child("SearchView");
            root.openFilter(view, "Category");
            root.settled(view, "Mountains");
            t.eq(view.openMenu, "category");
            t.clickText(view, "Mountains");
            t.wait(() => root.lastSearch().includes("--tags mountains"));
            t.clickText(view, "Night");
            t.wait(() => root.lastSearch().includes("--tags mountains,night"));
            t.eq(view.openMenu, "category", "several at once: it stays open");
            root.openFilter(view, "Sort");
            root.settled(view, "Top · this year");
            t.eq(view.openMenu, "sort", "another filter opens from the list");
            t.clickText(view, "Top · this year");
            t.eq(view.openMenu, "", "one choice: it closes");
            t.wait(() => root.lastSearch().includes("--sorting top") && root.lastSearch().includes("--range year"));
            root.openFilter(view, "Color");
            root.settled(view, "Mostly this color");
            const swatch = t.find(view, i => i.modelData === "0066cc")[0];
            t.click(t.find(swatch, i => t.isType(i, "QQuickMouseArea"))[0]);
            t.wait(() => root.lastSearch().includes("--color 0066cc"));
            root.openFilter(view, "Shape");
            root.settled(view, "Fits my screens");
            t.clickText(view, "Fits my screens");
            t.wait(() => root.lastSearch().includes("--ratios " + view.screenRatios));
            root.openFilter(view, "Kind");
            root.settled(view, "People");
            t.clickText(view, "People");
            t.wait(() => root.lastSearch().includes("--kinds general,anime"));
            view.openMenu = "";
            t.clickText(view, "Reset");
            t.wait(() => !root.lastSearch().includes("--tags"));
            const now = root.lastSearch();
            for (const gone of ["--tags", "--color", "--ratios", "--kinds", "--range year"])
                t.ok(!now.includes(gone), gone + " still in: " + now);
            t.ok(now.includes("--sorting top") && now.includes("--range week"), "back to the default sort: " + now);
        },
        "typing searches once it pauses, not at every key": function () {
            const view = root.child("SearchView");
            const n = root.searches().length;
            const field = t.find(view, i => t.isType(i, "Field"))[0];
            field.text = "night";
            t.wait(200);
            field.text = "night -snow";
            t.wait(() => root.lastSearch().includes("--query night -snow"));
            t.eq(root.searches().filter(c => c.includes("--page 1")).length - root.searches().slice(0, n).filter(c => c.includes("--page 1")).length, 1);
            field.text = "";
            t.wait(() => !root.lastSearch().includes("--query"));
        },
        "a search that fails says why, and nothing found says so": function () {
            const view = root.child("SearchView");
            root.sh('echo x >"$HOME/wallhaven.error"');
            t.wait(() => t.read("wallhaven.error") !== "");
            view.search();
            t.wait(() => view.errorMessage !== "");
            t.textItem(page, "Couldn't search");
            t.textItem(page, "Couldn't reach Wallhaven: check the connection");
            t.run("rm", t.home + "/wallhaven.error", t.home + "/wallhaven-page1.json", t.home + "/wallhaven-page2.json");
            t.wait(() => t.read("wallhaven-page1.json") === "");
            view.search();
            t.wait(() => !view.searching && view.errorMessage === "");
            t.textItem(page, "Nothing found");
        },
        "a picture you have says so, and the one in use too": function () {
            const old = page.wallpapersList;
            listing(old.concat([{ name: "wallhaven aaaa11", filename: "wallhaven-aaaa11.jpg", path: root.dir + "wallhaven-aaaa11.jpg", thumb: "", display: root.dir + "wallhaven-aaaa11.jpg" }]));
            page.scan();
            idle();
            root.answer(1, ["aaaa11", "bbbb22"], 1, 2);
            root.child("SearchView").search();
            t.wait(() => root.onlineCard("aaaa11") !== undefined && root.onlineCard("bbbb22") !== undefined);
            t.ok(root.onlineCard("aaaa11").installed && !root.onlineCard("bbbb22").installed);
            t.textItem(root.onlineCard("aaaa11"), "Installed");
            root.themeData = { wallpaper: root.dir + "wallhaven-aaaa11.jpg" };
            t.textItem(root.onlineCard("aaaa11"), "In use");
            root.themeData = { wallpaper: root.dir + "red.png" };
        },
        "collections are only for pictures you have": function () {
            const button = c => t.find(c, i => t.isType(i, "CollectionButton"))[0];
            t.eq(button(root.onlineCard("bbbb22")).path, "", "not downloaded: no button");
            t.ok(!button(root.onlineCard("bbbb22")).enabled);
            t.eq(button(root.onlineCard("aaaa11")).path, root.dir + "wallhaven-aaaa11.jpg");
        },
        "Download only saves it, and the desktop stays": function () {
            let done = "";
            const installed = id => done = id;
            page.installed.connect(installed);
            page.install(root.result("bbbb22"));
            t.eq(page.installingId, "bbbb22");
            page.install(root.result("cccc33"));   // one at a time
            t.wait(() => done === "bbbb22");
            page.installed.disconnect(installed);
            t.eq(page.installingId, "");
            const path = root.dir + "wallhaven-bbbb22.jpg";
            t.ok(t.calls("python3").some(c => c.endsWith("wallhaven.py download bbbb22")));
            t.ok(!t.calls("python3").some(c => c.endsWith("wallhaven.py download cccc33")), "the second waited for none: it was refused");
            t.wait(300);
            t.ok(!t.calls("qs ipc").includes("qs ipc call wallpaper change " + path), "not shown");
            t.ok(!t.calls("python3").some(c => c.includes("wallpaper.py --set " + path)), "not saved as the wallpaper");
        },
        "a download that fails says why, and nothing switches": function () {
            let said = "";
            const failed = (id, message) => said = message;
            page.installFailed.connect(failed);
            root.sh('echo x >"$HOME/wallhaven.fail"');
            t.wait(() => t.read("wallhaven.fail") !== "");
            const before = t.calls("qs ipc").length;
            page.install(root.result("dddd44"));
            t.wait(() => said !== "");
            page.installFailed.disconnect(failed);
            t.run("rm", t.home + "/wallhaven.fail");
            t.wait(() => t.read("wallhaven.fail") === "");
            t.eq(said, "Couldn't reach Wallhaven: check the connection");
            t.eq(t.calls("qs ipc").length, before);
        },
        "More like this searches from that picture alone, until a category is picked": function () {
            const view = root.child("SearchView");
            page.tab = "downloaded";
            page.moreLike(root.result("aaaa11"));
            t.eq(page.tab, "find");
            t.wait(() => root.lastSearch().includes("--like aaaa11"));
            t.ok(!root.lastSearch().includes("--query") && !root.lastSearch().includes("--tags"));
            t.textItem(view, "Like the picked one  ✕");
            root.openFilter(view, "Category");
            root.settled(view, "Space");
            t.clickText(view, "Space");
            t.wait(() => root.lastSearch().includes("--tags space"));
            t.ok(!root.lastSearch().includes("--like"));
            view.openMenu = "";
            view.reset();
        },
        "the folder on a card makes the first collection, and the next picture is a click away": function () {
            page.tab = "downloaded";
            const menu = page.collectionMenu;
            root.pressed(t.find(root.card("blue"), i => t.isType(i, "CollectionButton"))[0]);
            t.ok(menu.isOpen && menu.naming, "nothing to choose from: straight to the name");
            t.type(t.inputs(menu)[0], "  Space ");
            t.input.keyClick(Qt.Key_Return);
            root.saved(["Space", "blue.png"]);
            t.ok(menu.isOpen && !menu.naming, "it stays, with the new one in it");
            page.dismiss();
            t.ok(!menu.isOpen, "Escape closes it");
            root.pressed(t.find(root.card("red"), i => t.isType(i, "CollectionButton"))[0]);
            t.ok(!menu.naming);
            t.wait(() => t.find(menu, i => i.text === "Space").length === 1);
            t.clickText(menu, "Space");
            root.saved(["Space", "red.png", "blue.png"]);
            t.clickText(menu, "Space");
            root.saved(["Space", "blue.png"]);
            t.clickText(menu, "New collection");
            t.type(t.inputs(menu)[0], "space");
            t.input.keyClick(Qt.Key_Return);
            root.saved(["Space", "red.png", "blue.png"]);   // the same name in other letters: that one
            t.ok(!page.collections.create("   ", root.dir + "red.png"), "a name of spaces is none");
            menu.close();
        },
        "a collection opens, is renamed and deleted, and its pictures stay": function () {
            const view = root.child("CollectionsView");
            page.collections.create("Quiet", root.dir + "red.png");
            page.tab = "collections";
            t.wait(() => root.stacks().length === 2);
            t.eq(root.stacks().map(s => [s.name, s.pictures.length]), [["Space", 2], ["Quiet", 1]]);
            t.wait(() => root.stacks()[1].x > 0);   // laid out
            root.pressed(root.stacks()[0]);
            t.eq(view.opened, "Space");
            t.wait(() => t.find(view, i => t.isType(i, "WallpaperCard")).length === 2);
            t.eq(t.find(view, i => t.isType(i, "WallpaperCard")).map(c => c.modelData.filename), ["red.png", "blue.png"]);
            t.clickText(view, "Change every day");
            t.eq(page.collections.rotates, "Space");
            t.ok(root.stacks().length === 0 || root.stacks()[0].rotates);
            t.clickText(view, "Every day");
            t.eq(page.collections.rotates, null, "the same again turns it off");
            t.wait(60);
            t.clickText(view, "Rename");
            t.type(t.inputs(view)[0], "quiet");
            t.input.keyClick(Qt.Key_Return);
            t.ok(view.taken && view.renaming, "another one's name");
            t.type(t.inputs(view)[0], "Stars");
            t.input.keyClick(Qt.Key_Return);
            root.saved(["Stars", "red.png", "blue.png"], ["Quiet", "red.png"]);
            t.eq(view.opened, "Stars", "still in it");
            t.clickText(view, "Delete");
            t.ok(view.confirming && page.collections.list.length === 2, "asks first");
            t.ok(page.dismiss() && !view.confirming && view.inside, "Escape: not deleted, still in it");
            t.ok(page.dismiss() && !view.inside, "Escape again: back to all of them");
            t.ok(!page.dismiss(), "then there is nothing left to close");
            view.open("Quiet");
            view.confirming = true;
            t.wait(60);   // laid out
            t.clickText(view, "Delete");
            root.saved(["Stars", "red.png", "blue.png"]);
            t.ok(!view.inside && page.wallpapersList.some(w => w.filename === "red.png"));
            page.tab = "downloaded";
        },
        "a picture whose file is gone isn't shown, and isn't forgotten": function () {
            page.collections.toggle("Stars", root.dir + "gone.png");
            root.saved(["Stars", "gone.png", "red.png", "blue.png"]);
            t.eq(page.picturesOf("Stars").map(w => w.filename), ["red.png", "blue.png"]);
            page.collections.toggle("Stars", root.dir + "gone.png");
            root.saved(["Stars", "red.png", "blue.png"]);
        },
        "without collections, the stars of before are the first one, and a file that makes no sense is kept": function () {
            const dir = "$HOME/.config/dotfiles/";
            const put = (name, text) => root.sh('printf %s "$1" >"' + dir + name + '.t" && mv "' + dir + name + '.t" "' + dir + name + '"', text);
            put("wallpaper-favorites.json", '{"favorites": ["blue.png", 7, "red.png"]}');
            t.wait(() => t.read(".config/dotfiles/wallpaper-favorites.json").includes("red.png"));
            const fresh = () => storeMaker.createObject(stage);
            root.sh('mv "' + dir + 'wallpaper-collections.json" "' + dir + 'aside"');
            t.wait(() => t.read(".config/dotfiles/aside") !== "");
            let store = fresh();
            t.eq(store.list, [{ name: "Favorites", pictures: ["blue.png", "red.png"] }]);
            store.destroy();
            put("wallpaper-collections.json", "{ half a fi");
            t.wait(() => t.read(".config/dotfiles/wallpaper-collections.json") === "{ half a fi");
            store = fresh();
            t.eq(store.list, [], "not the stars again: there were collections");
            store.create("New", root.dir + "red.png");
            root.saved(["New", "red.png"]);
            t.eq(t.read(".config/dotfiles/wallpaper-collections.json.unreadable").trim(), "{ half a fi");
            t.eq(JSON.parse(t.read(".config/dotfiles/wallpaper-favorites.json")).favorites.length, 3, "the stars' file is only read");
            t.wait(() => !store.busy);
            store.destroy();
            root.sh('mv "' + dir + 'aside" "' + dir + 'wallpaper-collections.json"');
            root.saved(["Stars", "red.png", "blue.png"]);
            t.wait(() => page.collections.find("Stars") !== null);
        },
        "a wallpaper changed from somewhere else is the one in use here too, also after a pick of our own": function () {
            const put = name => root.sh('printf %s "$1" >"$HOME/.cache/theme/s.new" && mv "$HOME/.cache/theme/s.new" "$HOME/.cache/theme/state.json"', JSON.stringify({ theme: "iro", wallpaper: root.dir + name }));
            put("blue.png");
            t.wait(() => t.read(".cache/theme/state.json").includes("blue.png"));
            const lib = libraryMaker.createObject(stage);
            t.wait(() => lib.activePath === root.dir + "blue.png", "not what the theme's file still says");
            lib.selectWallpaper(root.dir + "red.png");
            t.eq(lib.activePath, root.dir + "red.png", "a pick shows at once");
            put("red.png");
            t.wait(() => !lib.changing && lib.optimisticPath === "");
            t.eq(lib.activePath, root.dir + "red.png");
            put("blue.png");     // the rotation, say
            t.wait(() => lib.activePath === root.dir + "blue.png", "ours doesn't hide the next one");
            lib.destroy();
            root.sh('rm "$HOME/.cache/theme/state.json"');
            t.wait(() => t.read(".cache/theme/state.json") === "");
            page.visible = false;
            page.visible = true;     // looks again
            t.wait(() => page.activePath === root.dir + "red.png", "without the file, the theme's word again");
        },
        "Share chooses a folder in the system's picker, with Settings out of the way, and says how it goes": function () {
            const asked = () => t.calls("qs ipc").filter(c => c.endsWith("wallpaper share")).length;
            const say = state => root.sh('printf %s "$1" >"$HOME/.cache/theme/w.new" && mv "$HOME/.cache/theme/w.new" "$HOME/.cache/theme/wallpaper-folder.json"', JSON.stringify(state));
            let away = 0, back = 0;
            page.stepAside.connect(() => away++);
            page.comeBack.connect(() => back++);
            UserSettings.load();
            t.wait(() => UserSettings.ready);
            page.tab = "downloaded";
            t.wait(60);
            t.clickText(page, "Rescan");
            t.eq(asked(), 0, "nothing is shared yet");
            t.clickText(page, "Share");
            t.wait(60);
            t.ok(page.menuShown !== null && page.dismiss() && !page.shareMenu.isOpen, "Escape closes it");
            t.clickText(page, "Share");
            t.wait(60);
            t.clickText(page, "Choose a folder");
            t.ok(away === 1 && page.picking && !page.shareMenu.isOpen);
            t.wait(() => !page.picking);
            t.eq([back, page.sharedFolder, page.busy], [1, "", false], "closed without choosing: nothing changes");
            root.sh('printf "%s\\n" "$HOME/My Drive" >"$HOME/pick.path"; touch "$HOME/share.fail"');
            page.chooseShared();
            t.wait(() => page.errorMessage === "Error: couldn't make a folder there");
            t.eq(page.sharedFolder, "");
            root.sh('rm "$HOME/share.fail"');
            page.chooseShared();
            t.wait(() => page.sharedFolder === t.home + "/My Drive" && !UserSettings.saving);
            t.eq(page.errorMessage, "");
            t.ok(t.read(".config/dotfiles/settings.json").includes("/My Drive"));
            t.textItem(page, "Copying to your drive");
            say({ state: "ok" });
            t.wait(() => page.shareSummary === "Also in your drive, up to date");
            say({ state: "partial", failed: 2 });
            t.wait(() => page.shareSummary === "In your drive, 2 not copied");
            say({ state: "missing" });
            t.wait(() => page.shareSummary === "Your drive isn't there now");
            root.sh('touch "$HOME/Wallpapers/gone.png"');
            const gio = t.calls("gio").length;
            page.trash(root.dir + "gone.png");
            t.wait(() => t.calls("python3").some(c => c.endsWith("shared.py trash " + root.dir + "gone.png")) && !page.busy);
            t.eq(t.calls("gio").length, gio, "shared.py does it, for every computer");
            root.idle();
            const n = asked();
            page.collections.create("Shared", root.dir + "red.png");
            t.wait(() => asked() > n, "a change here goes there");
            page.collections.remove("Shared");
            t.wait(() => !page.collections.busy);
            t.clickText(page, "Shared");
            t.wait(60);
            t.clickText(page, "Stop sharing");
            t.ok(page.sharedFolder === "" && !page.shareMenu.isOpen);
            t.textItem(page, "Images and GIFs from ~/Wallpapers");
            t.wait(() => !UserSettings.saving);
        },
        "the trash takes a wallpaper out of its collections, but never the one in use": function () {
            const n = t.calls("gio").length;
            page.trash(page.activePath);
            t.wait(100);
            t.eq(t.calls("gio").length, n, "in use: kept");
            page.trash(root.dir + "blue.png");
            t.ok(!page.wallpapersList.some(w => w.filename === "blue.png"), "gone from the gallery at once");
            t.ok(!page.collections.holds(root.dir + "blue.png"), "and from the collections");
            t.wait(() => t.calls("gio").includes("gio trash -- " + root.dir + "blue.png"));
            root.saved(["Stars", "red.png"]);
            root.sh('echo x >"$HOME/gio.fail"');
            t.wait(() => t.read("gio.fail") !== "");
            page.trash(root.dir + "wallhaven-aaaa11.jpg");
            t.wait(() => page.errorMessage !== "");
            t.eq(page.errorMessage, "Error: gio: Unable to trash: Permission denied");
            t.run("rm", t.home + "/gio.fail");
        },
        "a wallpaper tried during a change is shown after it": function () {
            t.wait(() => !page.changing);
            const path = t.home + "/.cache/theme/wallhaven-try/wallhaven-dddd44.jpg";
            const set = () => t.calls("python3").some(c => c.endsWith("wallpaper.py --set " + path + " --shown"));
            page.selectWallpaper(root.dir + "slow.png");
            t.wait(100);
            page.install(root.result("dddd44"), true);
            t.wait(() => page.installingId === "");
            t.eq(page.afterChange, path);
            t.ok(!set(), "not while slow.png's change runs");
            t.wait(set);
            t.eq(page.activePath, path);
        },
        "Try shows it from the cache, and Download then keeps it without fading again": function () {
            t.wait(() => !page.changing);
            const tried = t.home + "/.cache/theme/wallhaven-try/wallhaven-eeee55.jpg";
            const kept = root.dir + "wallhaven-eeee55.jpg";
            const saved = p => t.calls("python3").some(c => c.endsWith("wallpaper.py --set " + p + " --shown"));
            page.install(root.result("eeee55"), true);
            t.wait(() => saved(tried));
            t.ok(t.calls("qs ipc").includes("qs ipc call wallpaper change " + tried), "the desktop fades to it");
            t.ok(page.inUse("eeee55") && page.installedPath("eeee55") === "", "in use, not in the gallery");
            t.wait(() => !page.changing);
            page.install(root.result("eeee55"));
            t.wait(() => saved(kept));
            t.ok(!t.calls("qs ipc").includes("qs ipc call wallpaper change " + kept), "on screen already: no second fade");
            t.eq(page.activePath, kept);
        },
        "closing saves the search, and the next Settings comes back to it once, scrolled where it was": function () {
            const ids = Array.from({ length: 24 }, (_, i) => "rr" + String(i).padStart(4, "0"));
            root.answer(1, ids, 3, 72);
            page.tab = "find";
            const sv = root.child("SearchView");
            t.type(t.inputs(sv)[0], "lake");
            sv.choose(() => { sv.color = "336600"; sv.shape = "21x9"; sv.size = "any"; sv.sorting = "random"; });
            t.wait(800);   // the search after typing pauses
            t.wait(() => !sv.searching && sv.results.length >= 24);
            sv.seed = "abc123";
            const list = t.find(sv, i => t.isType(i, "ResultGrid"))[0];
            list.scrollTo(900);
            t.ok(list.scrolled === 900, "room to scroll");
            const was = [sv.total, sv.loadedPage, sv.lastPage, sv.results.map(r => r.id)];
            const preview = root.result("rr0005");
            page.remember(true, preview);
            t.wait(() => t.read(".cache/theme/wallpaper-page.json").includes("rr0023"));

            const next = pageMaker.createObject(stage, { width: 700, height: 560 });
            const sv2 = Array.from(next.children).find(c => t.isType(c, "SearchView"));
            const n = root.searches().length;
            const back = next.resume();
            t.eq(back.onPage, true);
            t.eq(back.preview.id, "rr0005");
            t.eq(next.tab, "find");
            t.eq([sv2.color, sv2.shape, sv2.size, sv2.sorting, sv2.seed], ["336600", "21x9", "any", "random", "abc123"]);
            t.eq([sv2.total, sv2.loadedPage, sv2.lastPage, sv2.results.map(r => r.id)], was);
            t.eq(t.inputs(sv2)[0].text, "lake");
            const list2 = t.find(sv2, i => t.isType(i, "ResultGrid"))[0];
            t.wait(() => list2.scrolled === 900);
            t.wait(900);   // past the pause after typing
            t.eq(root.searches().length, n, "put back without asking Wallhaven again");
            t.eq(next.resume(), null, "only once");
            next.destroy();

            // An hour later it's forgotten: a fresh search, on the first tab.
            root.sh('printf %s "$1" >"$HOME/.cache/theme/wallpaper-page.json"', JSON.stringify({ at: Date.now() - 61 * 60 * 1000, onPage: true, tab: "find", search: sv.snapshot() }));
            t.wait(() => t.read(".cache/theme/wallpaper-page.json").includes('"onPage":true'));
            const late = pageMaker.createObject(stage, { width: 700, height: 560 });
            t.eq(late.resume(), null);
            t.eq(late.tab, "downloaded");
            late.destroy();
            page.tab = "downloaded";
        },
        "a picture opened is seen: newest first, once, at most 30, saved, and the Seen tab folds in": function () {
            const tabs = t.find(page, i => t.isType(i, "Tabs"))[0];
            const seenTab = () => t.find(tabs, i => i.modelData?.id === "seen")[0];
            page.seen = [];
            t.wait(() => !seenTab() || seenTab().width === 0);
            page.previewRequested(root.result("ss0001"));
            page.previewRequested(root.result("ss0002"));
            page.previewRequested(root.result("ss0001"));
            t.eq(page.seen.map(s => s.id), ["ss0001", "ss0002"]);
            t.wait(() => seenTab()?.width > 0);
            t.wait(() => JSON.parse(t.read(".cache/theme/wallhaven-seen.json")).seen.map(s => s.id).join() === "ss0001,ss0002");
            page.tab = "seen";
            const grid = Array.from(page.children).find(c => t.isType(c, "ResultGrid"));
            t.wait(() => t.find(grid, i => t.isType(i, "OnlineCard")).length === 2);
            for (let i = 0; i < 32; i++) page.previewRequested(root.result("sm" + String(i).padStart(4, "0")));
            t.eq(page.seen.length, 30);
            t.eq(page.seen[0].id, "sm0031");
            page.seen = [];
            t.eq(page.tab, "find", "nothing left to show there");
            page.tab = "downloaded";
        },
        "any size drops the screen's size, Relevance sorts by the words, and Reset brings back the size and the top of this week": function () {
            page.tab = "find";
            const view = root.child("SearchView");
            view.reset();
            t.wait(() => !view.searching);
            root.openFilter(view, "Size");
            root.settled(view, "Any size");
            t.eq(view.openMenu, "size");
            t.clickText(view, "Any size");
            t.eq(view.openMenu, "", "one choice: it closes");
            t.wait(() => !view.searching && !root.lastSearch().includes("--atleast"));
            t.textItem(view, "Reset");
            root.openFilter(view, "Sort");
            root.settled(view, "Relevance");
            t.clickText(view, "Relevance");
            t.wait(() => root.lastSearch().includes("--sorting relevance"));
            t.ok(!root.lastSearch().includes("--range"), "a range only for the top");
            t.wait(() => !view.searching);
            t.clickText(view, "Reset");
            t.wait(() => root.lastSearch().includes("--atleast screens") && root.lastSearch().includes("--range week"));
            page.tab = "downloaded";
        },
        "a long list of results makes cards only near the view, and makes them again on the way back": function () {
            page.seen = [];
            for (let i = 0; i < 30; i++) page.previewRequested(root.result("lv" + String(i).padStart(4, "0")));
            page.tab = "seen";
            const grid = Array.from(page.children).find(c => t.isType(c, "ResultGrid"));
            const ids = () => t.find(grid, i => t.isType(i, "OnlineCard")).map(c => c.modelData.id);
            t.wait(() => ids().includes("lv0029"));   // the newest, first
            t.ok(ids().length < 20, "only " + ids().length + " of 30 made");
            t.ok(!ids().includes("lv0000"), "the oldest, at the end, isn't made yet");
            grid.scrollTo(grid.view.contentHeight - grid.view.height);
            t.wait(() => ids().includes("lv0000"));
            t.wait(() => !ids().includes("lv0029"));
            grid.scrollTo(0);
            t.wait(() => ids().includes("lv0029"));
            page.seen = [];
            page.tab = "downloaded";
        },
        "with theme_wallpaper enabled, an unthemed card delegates fading to wallpaper.py": function () {
            const saved = root.themeData;
            root.themeData = Object.assign({}, saved, { theme_wallpaper: true });
            const before = t.calls("python3").length;
            page.selectWallpaper(root.dir + "blue.png");
            t.wait(() => t.calls("python3").slice(before).some(c => c.endsWith("wallpaper.py --set " + root.dir + "blue.png")));
            t.wait(() => !page.changing);
            root.themeData = saved;
            page.optimisticPath = "";
        },
        "Find from Bing shows the newest big with its credit, the days before by name, and knows the ones you have": function () {
            const day = n => { const d = new Date(); d.setDate(d.getDate() - n);
                               return d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0"); };
            const bing = (name, n) => ({ id: "bing-" + name + "_EN-US1", thumb: "", picture: "", resolution: "3840x2160", date: day(n),
                                         title: name + " title", about: name + " place", credit: "© " + name + " photographer" });
            sh('printf %s "$1" >"$HOME/bing.json"', JSON.stringify({ items: [bing("Horses", 0), bing("Flower", 1), bing("Peaks", 2), { id: "aaaa11" }] }));
            t.wait(() => t.read("bing.json") !== "");
            const view = root.child("BingView");
            page.tab = "find";
            t.wait(100);
            t.eq(t.calls("python3").filter(c => c.includes("bing.py list")).length, 0, "not asked while Find shows Wallhaven");
            page.source = "bing";
            t.wait(() => view.items.length === 3);
            t.eq(view.items.map(i => i.id), ["bing-Horses_EN-US1", "bing-Flower_EN-US1", "bing-Peaks_EN-US1"], "only Bing's");
            t.textItem(view, "Horses title");
            t.textItem(view, "Today  ·  Horses place  ·  © Horses photographer");
            t.textItem(view, "Yesterday");
            t.textItem(view, Qt.formatDate(new Date(day(2) + "T12:00:00"), "MMM d"));
            const cardFor = id => t.find(view, i => t.isType(i, "OnlineCard") && i.modelData.id === id)[0];
            t.ok(cardFor("bing-Horses_EN-US1").width > 2 * cardFor("bing-Flower_EN-US1").width, "the newest big");

            const path = root.dir + "bing-Flower_EN-US1.jpg";
            page.wallpapersList = page.wallpapersList.concat([{ name: "bing", filename: "bing-Flower_EN-US1.jpg", path: path, thumb: "", display: path }]);
            t.eq([cardFor("bing-Flower_EN-US1").installed, cardFor("bing-Horses_EN-US1").installed], [true, false]);
            t.eq(page.installedPath("Flower_EN-US1"), "", "a Wallhaven id never finds a Bing file");

            page.tab = "downloaded";
            page.tab = "find";
            t.wait(100);
            t.eq(t.calls("python3").filter(c => c.includes("bing.py list")).length, 1, "asked once");

            sh('echo x >"$HOME/bing.error"');
            t.wait(() => t.read("bing.error") !== "");
            view.items = [];
            view.load();
            t.wait(() => !view.loading && view.errorMessage !== "");
            t.textItem(view, "Couldn't reach Bing: check the connection");
            t.run("rm", t.home + "/bing.error");
            t.wait(() => t.read("bing.error") === "");
            t.clickText(view, "Try again");
            t.wait(() => view.items.length === 3 && view.errorMessage === "");
            page.wallpapersList = page.wallpapersList.filter(w => w.path !== path);
            page.tab = "downloaded";
            page.source = "wallhaven";
        },
        "Find's source is a menu in its field: Bing takes Wallhaven's place, is remembered, and More like this goes back": function () {
            const sv = root.child("SearchView");
            const bv = root.child("BingView");
            page.tab = "find";
            t.wait(() => sv.visible);
            t.eq(page.source, "wallhaven");
            t.clickText(sv, "Wallhaven");
            t.eq(sv.openMenu, "source");
            t.textItem(sv, "Search millions of pictures");
            t.clickText(sv, "A new picture every day");
            t.eq([page.source, sv.openMenu], ["bing", ""]);
            t.wait(() => bv.visible && bv.items.length > 0);
            t.textItem(sv, "A new picture every day; here are the last 15");
            t.wait(() => t.find(sv, i => t.isType(i, "FilterChip") || t.isType(i, "ResultGrid")).length === 0, "Wallhaven's chips and results fold away");
            t.ok(t.inputs(sv)[0].readOnly, "no words for Bing");
            t.ok(bv.y >= sv.y + sv.fieldBottom, "under the field");

            page.remember(true, null);
            t.wait(() => t.read(".cache/theme/wallpaper-page.json").includes('"source":"bing"'));
            const next = pageMaker.createObject(stage, { width: 700, height: 560 });
            next.resume();
            t.eq([next.tab, next.source], ["find", "bing"]);
            next.destroy();

            page.moreLike(root.result("aaaa11"));
            t.eq([page.tab, page.source], ["find", "wallhaven"]);
            t.wait(() => root.lastSearch().includes("--like aaaa11"));
            t.ok(!t.inputs(sv)[0].readOnly);
            t.wait(() => !bv.visible);
            page.tab = "downloaded";
        },
        "the filters wait behind an icon: nothing under the field until one narrows, and its chip clears it": function () {
            page.tab = "find";
            const view = root.child("SearchView");
            t.wait(() => view.visible);
            view.like = null;
            view.reset();
            t.wait(() => !view.searching);
            const chips = () => t.find(view, i => t.isType(i, "FilterChip"));
            t.wait(() => chips().length === 0, "nothing set: no chips");
            const field = t.find(view, i => t.isType(i, "Field"))[0];
            t.ok(field.insetEnd > 0, "the words stop short of the icon");

            root.openFilter(view, "Shape");
            t.eq(view.openMenu, "shape");
            t.clickText(view, "Filters");
            t.eq(view.openMenu, "filters", "back to the list");
            t.textItem(view, "Any shape");
            t.clickText(view, "Shape");
            root.settled(view, "21:9");
            t.clickText(view, "21:9");
            t.wait(() => root.lastSearch().includes("--ratios 21x9"));
            t.wait(() => chips().length === 2, "its chip and Reset");
            t.textItem(view, "Reset");
            t.clickText(view, "21:9  ✕");
            t.wait(() => !view.searching && !root.lastSearch().includes("--ratios"));
            t.wait(() => chips().length === 0);
            page.tab = "downloaded";
        },
        "going from the filters to one filter's own, the list fades out whole before that menu fades in: never both": function () {
            page.tab = "find";
            const view = root.child("SearchView");
            t.wait(() => view.visible);
            const box = Array.from(t.find(view, i => i.objectName === "filters")[0].parent.children).find(c => c.shown !== undefined && c.head !== undefined);
            const speed = Motion.speedFactor;
            Motion.setSpeed(1.4);
            root.openFilter(view, "Category");
            const seen = [];
            t.wait(() => { seen.push([box.shown, box.opacity, box.width]); return box.shown === "category" && box.opacity === 1; });
            const first = seen.findIndex(s => s[0] === "category");
            t.ok(first > 0, "the list showed first");
            t.ok(seen[first - 1][1] < 0.05, "the list was gone before the categories came: " + seen[first - 1][1]);
            t.ok(seen.slice(first).some(s => s[1] > 0.05 && s[1] < 0.95), "the categories faded in");
            t.eq(new Set(seen.slice(first).map(s => s[2])).size, 1, "no resizing in view");
            view.openMenu = "";
            t.eq(box.shown, "category", "still the categories as it fades out");
            t.wait(() => !box.visible);
            Motion.setSpeed(speed);
            page.tab = "downloaded";
        },
        "cards moved while they come in still end whole": function () {
            // A Settings just started lays the gallery out again as its list arrives, while the
            // cards are still coming in: they once stayed faint and small where they were.
            const speed = Motion.speedFactor;
            Motion.setSpeed(1.4);
            const before = page.wallpapersList;
            const extra = Object.assign({}, before[0], { name: "x", filename: "x.png", path: "/w/x.png" });
            page.wallpapersList = before.slice(2);
            t.wait(() => cards().length === before.length - 2);
            t.wait(800);
            page.wallpapersList = before;          // two come in
            t.wait(80);
            page.wallpapersList = [extra].concat(before);   // and move before they're in
            t.wait(2500);
            const off = cards().filter(c => c.opacity !== 1 || c.scale !== 1).map(c => c.modelData.name + " " + c.opacity.toFixed(2) + "/" + c.scale.toFixed(2));
            t.eq(off, []);
            page.wallpapersList = before;
            t.wait(() => cards().length === before.length);
            Motion.setSpeed(speed);
        }
    })
    Component { id: pageMaker; WallpaperPage { themeData: root.themeData } }
}
