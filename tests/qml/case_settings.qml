    // Inserted into a copy of settings.qml (Settings as its own process), so it sees its ids.
    // tests/qml/run.py starts it with IRO_SETTINGS_TAB=general, as the shell would.
    Harness { id: t; parent: settingsDialog.contentItem; cases: root.testCases }
    function pressEscape(): void { t.input.keyClick(Qt.Key_Escape); }
    function dialog(type: string): var { return t.find(settingsDialog.contentItem, i => t.isType(i, type))[0]; }
    function ipcCalls(): var { return t.calls("qs ipc"); }
    // One level down, in whichever child is shown; hidden ones included (find skips them).
    function shownChild(item, type): var {
        for (let i = 0; i < item.children.length; i++) {
            const c = item.children[i];
            if (!c.visible) continue;
            for (let j = 0; j < c.children.length; j++)
                if (t.isType(c.children[j], type)) return c.children[j];
        }
        return null;
    }
    property var testCases: ({
        "it opens on the page the shell asked for, and stays for these tests": function () {
            root.exitOnClose = false;
            t.wait(() => settingsDialog.visible);
            t.eq(settingsDialog.currentTab, "general");
        },
        "once shown it has the shell put the dimming above it": function () {
            t.wait(() => root.ipcCalls().includes("qs ipc call dimming raise"));
        },
        "closing ends it, once the dialog is gone": function () {
            let gone = 0;
            const count = () => gone++;
            settingsDialog.dismissed.connect(count);
            Motion.setSpeed(1.4);
            settingsDialog.close();
            t.eq(gone, 0, "not while it fades out");
            t.wait(() => gone === 1);
            t.eq(settingsDialog.visible, false);
            settingsDialog.dismissed.disconnect(count);
            Motion.setSpeed(0);
        },
        "the shell's requests while it runs reach the dialog": function () {
            const screen = Quickshell.screens[0];
            settingsDialog.open(screen, "input");
            t.wait(() => settingsDialog.visible);
            t.eq(root.screenNamed(screen.name), screen);
            t.eq(root.screenNamed("nowhere"), null);
            settingsDialog.close();
            t.wait(() => !settingsDialog.visible);
        },
        "each settings tab opens": function () {
            const side = t.find(settingsDialog.contentItem, i => t.isType(i, "SettingsSidebar"))[0];
            for (const tab of settingsDialog.tabs) {
                settingsDialog.open(Quickshell.screens[0]);
                t.wait(150);
                t.clickText(side, tab.icon);
                t.eq(settingsDialog.currentTab, tab.id);
            }
        },
        "another page comes once the old one has gone, section by section": function () {
            const pace = Motion.speedFactor;
            try {
                settingsDialog.open(Quickshell.screens[0], "general");
                t.wait(300);
                Motion.setSpeed(3);
                const wrap = i => { while (i && i.isCurrent === undefined) i = i.parent; return i; };
                const old = root.dialog("GeneralPage"), seen = i => i ? wrap(i).opacity * wrap(i).parent.opacity : 0;
                let low = 1;
                settingsDialog.currentTab = "windows";
                let both = "";
                t.wait(() => {
                    const now = root.dialog("WindowsPage");
                    if (seen(old) > 0.02 && seen(now) > 0.02) both = seen(old) + " / " + seen(now);
                    if (seen(old) > 0) low = seen(old);
                    return seen(now) > 0.02;
                });
                t.eq(both, "", "never one over the other");
                t.ok(low < 0.4, "the old one fades, it isn't cut: " + low);
                const all = [], walk = i => { all.push(i); for (const c of i.children) walk(c); };
                walk(root.dialog("WindowsPage"));
                const sections = all.filter(i => i.turn !== undefined && i.turn >= 0);
                t.ok(sections.length > 2, "sections: " + sections.length);
                let order = false;
                t.wait(() => { if (sections[0].opacity > sections[sections.length - 1].opacity + 0.1) order = true; return sections.every(i => i.opacity === 1); });
                t.ok(order, "from the top down");
                t.wait(() => seen(sections[0]) === 1);
            } finally {
                Motion.setSpeed(pace);
            }
        },
        "scroll markers never cover page content": function () {
            for (const [tab, type] of [["themes", "ThemesPage"], ["appearance", "AppearancePage"], ["island", "IslandPage"], ["wallpaper", "WallpaperPage"], ["webapps", "WebAppsPage"], ["appimages", "AppImagesPage"], ["apps", "DefaultAppsPage"], ["display", "DisplayPage"], ["input", "InputPage"], ["windows", "WindowsPage"], ["general", "GeneralPage"]]) {
                settingsDialog.open(Quickshell.screens[0], tab);
                t.wait(150);
                const page = root.dialog(type);
                // opacity hides the marker when nothing scrolls, so look through all children
                // the page's own, or the one of the tab it shows (Wallpaper)
                const pill = Array.from(page.children).find(c => t.isType(c, "ScrollPill"))
                    ?? root.shownChild(page, "ScrollPill");
                t.ok(pill, tab + " has no scroll marker");
                const right = i => i.mapToItem(settingsDialog.contentItem, i.width, 0).x;
                const left = pill.mapToItem(settingsDialog.contentItem, 0, 0).x;
                const content = Array.from(pill.view.contentItem.children).find(c => c.width > 100);
                t.ok(left - right(content) >= 8, tab + ": marker is " + (left - right(content)) + "px from the content");
                t.ok(right(pill) <= right(page.parent.parent), tab + ": marker is clipped");
            }
        },
        "the header shows the tab's title without duplicating its icon": function () {
            for (const tab of settingsDialog.tabs) {
                settingsDialog.open(Quickshell.screens[0], tab.id);
                t.wait(150);
                const header = t.find(settingsDialog.contentItem, i => t.isType(i, "SettingsHeader"))[0];
                t.textItem(header, tab.name);
                t.eq(t.find(header, i => i.text === tab.icon).length, 0, "no redundant icon in the header");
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
        "Settings opens as a floating card, and only it takes clicks": function () {
            settingsDialog.open(Quickshell.screens[0], "appearance");
            t.wait(400);
            const all = settingsDialog.contentItem, card = settingsDialog.pagesItem;
            t.eq([card.x, card.y, card.width, card.height], [Math.round(all.width / 2 - 300), 13, 600, 500], "told nothing: centred at the top");
            t.ok(card.radius > 0 && card.border.width === 1, "rounded and outlined");
            const before = settingsDialog.themeData;
            settingsDialog.themeData = Object.assign({}, before, { light: false, background: "#090c0e" });
            t.wait(() => card.color === Qt.color("#090c0e"));    // the theme's background, dark themes too
            settingsDialog.themeData = before;
            t.eq(t.find(all, i => t.isType(i, "Scrim") && i.visible).length, 0, "nothing dims the desktop");
            t.ok(settingsDialog.mask !== null && settingsDialog.mask.item === card, "the desktop around it stays usable");
        },
        "Appearance scrolls to its last section": function () {
            settingsDialog.open(Quickshell.screens[0], "appearance");
            t.wait(150);
            const view = Array.from(root.dialog("AppearancePage").children).find(c => t.isType(c, "ScrollPill")).view;
            t.ok(view.interactive && view.contentHeight > view.height, view.contentHeight + " in " + view.height);
            const last = t.find(view.contentItem, i => t.isType(i, "StyleSection"))[0];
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
        "Settings has a Default Apps tab that reads the list each time it opens": function () {
            const lists = () => t.calls("python3").filter(c => c.endsWith("default-apps.py list")).length;
            const content = settingsDialog.contentItem;
            const side = t.find(content, i => t.isType(i, "SettingsSidebar"))[0];
            settingsDialog.open(Quickshell.screens[0], "appearance");
            t.wait(100);
            const before = lists();
            t.clickText(side, "󰀻");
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
        "a Wallhaven picture opens big over all of Settings, and Escape closes only that": function () {
            settingsDialog.open(Quickshell.screens[0], "wallpaper");
            t.wait(() => settingsDialog.visible && root.dialog("WallpaperPage") !== undefined);
            const page = root.dialog("WallpaperPage");
            page.previewRequested({ id: "aaaa11", thumb: "", picture: "", resolution: "3840x2160", size: 3 * 1048576, type: "image/jpeg" });
            const preview = t.find(settingsDialog.contentItem, i => t.isType(i, "PreviewDialog"))[0];
            t.wait(() => preview.isOpen);
            const all = settingsDialog.contentItem;
            t.eq([preview.width, preview.height], [all.width, all.height]);
            // Seen, not only there: the Try slot folds with a clip, so it must have the button's room.
            for (const label of ["Close", "Try", "Download"]) {
                const text = t.textItem(preview, label);
                let box = text;
                while (box.parent && !box.parent.clip && box.parent !== preview) box = box.parent;
                t.ok(text.width > 0 && box.parent.width >= box.x + box.width, label + " fits in its place");
            }
            t.textItem(preview, "3840 × 2160  ·  3.0 MB  ·  wallhaven.cc");
            const folded = i => { for (let p = i.parent; p && p !== preview; p = p.parent) if (p.clip) return p.width === 0; return false; };
            t.ok(t.find(preview, i => i.text === "Star").every(folded), "no star for a picture you don't have");
            root.pressEscape();
            t.wait(() => !preview.isOpen);
            t.ok(settingsDialog.visible, "Settings stays");
        },
        "a picture you have offers Use it, and switches to it": function () {
            const page = root.dialog("WallpaperPage");
            const path = Quickshell.env("HOME") + "/Wallpapers/wallhaven-aaaa11.jpg";
            page.wallpapersList = page.wallpapersList.concat([{ name: "wallhaven aaaa11", filename: "wallhaven-aaaa11.jpg", path: path, thumb: "", display: path }]);
            page.previewRequested({ id: "aaaa11", thumb: "", picture: "", resolution: "3840x2160", size: 1, type: "image/jpeg" });
            const preview = t.find(settingsDialog.contentItem, i => t.isType(i, "PreviewDialog"))[0];
            t.wait(() => preview.isOpen);
            t.wait(60);   // laid out
            t.clickText(preview, "Collections");
            t.wait(() => preview.menuShown !== null);
            root.pressEscape();
            t.ok(preview.menuShown === null && preview.isOpen, "Escape closes the menu, not the preview");
            t.clickText(preview, "Use it");
            t.wait(() => !preview.isOpen);
            t.wait(() => root.ipcCalls().includes("qs ipc call wallpaper change " + path));
            t.ok(!t.calls("python3").some(c => c.includes("wallhaven.py download")), "nothing downloaded");
        },
        "Escape closes an open filter menu before Settings": function () {
            const page = root.dialog("WallpaperPage");
            page.tab = "find";
            let view = null;
            for (let i = 0; i < page.children.length; i++)
                if (t.isType(page.children[i], "SearchView")) view = page.children[i];
            t.wait(() => view.visible);
            view.toggleMenu("sort");
            root.pressEscape();
            t.eq(view.openMenu, "");
            t.ok(settingsDialog.visible, "Settings stays");
            page.tab = "downloaded";
        },
        "Escape leaves an opened collection before Settings": function () {
            const page = root.dialog("WallpaperPage");
            page.collections.create("Space", "/x/red.png");
            page.tab = "collections";
            const view = t.find(page, i => t.isType(i, "CollectionsView"))[0];
            view.open("Space");
            root.pressEscape();
            t.ok(!view.inside && settingsDialog.visible, "back to all of them");
            page.tab = "downloaded";
        },
        "the scroll marker can be grabbed and dragged, and its grip covers no content": function () {
            settingsDialog.open(Quickshell.screens[0], "appearance");
            t.wait(150);
            const page = root.dialog("AppearancePage");
            const pill = Array.from(page.children).find(c => t.isType(c, "ScrollPill"));
            const view = pill.view, all = settingsDialog.contentItem;
            const grab = Array.from(pill.children).find(c => t.isType(c, "QQuickMouseArea"));
            const content = Array.from(view.contentItem.children).find(c => c.width > 100);
            const gripLeft = grab.mapToItem(all, 0, 0).x, contentRight = content.mapToItem(all, content.width, 0).x;
            t.ok(gripLeft >= contentRight, "the grip starts " + (gripLeft - contentRight) + "px from the content");
            view.contentY = 0;
            t.eq(pill.width, 3);
            const at = () => grab.mapToItem(all, grab.width / 2, grab.height / 2);
            const start = at();
            t.input.mouseMove(all, start.x, start.y);
            t.wait(() => pill.width === pill.wideWidth);   // it widens under the pointer
            t.input.mousePress(all, start.x, start.y);
            t.input.mouseMove(all, start.x, start.y + 40);
            // the marker moves by view.height for every contentHeight of content
            t.ok(Math.abs(view.contentY - 40 * view.contentHeight / view.height) < 2, "scrolled to " + view.contentY);
            t.input.mouseMove(all, start.x, start.y + 4000);
            t.eq(Math.round(view.contentY), Math.round(view.contentHeight - view.height), "it stops at the end");
            t.input.mouseMove(all, start.x, start.y - 4000);
            t.eq(view.contentY, 0, "and at the start");
            t.input.mouseRelease(all, start.x, start.y - 4000);
            t.input.mouseMove(all, 5, 5);
            t.wait(() => pill.width === 3);
        },
        "dragging the marker reaches the same end as the wheel, the room above the footer included": function () {
            // A page with room under its last row that is long enough to scroll here.
            const all = settingsDialog.contentItem;
            let pill = null;
            for (const [tab, type] of [["input", "InputPage"], ["general", "GeneralPage"], ["windows", "WindowsPage"]]) {
                settingsDialog.open(Quickshell.screens[0], tab);
                t.wait(150);
                pill = Array.from(root.dialog(type).children).find(c => t.isType(c, "ScrollPill"));
                if (pill.scrollable) break;
            }
            const view = pill.view;
            t.ok(view.bottomMargin > 0 && pill.scrollable, "a page keeps room under its last row, and scrolls");
            view.contentY = 0;
            const grab = Array.from(pill.children).find(c => t.isType(c, "QQuickMouseArea"));
            const start = grab.mapToItem(all, grab.width / 2, grab.height / 2);
            t.input.mousePress(all, start.x, start.y);
            t.input.mouseMove(all, start.x, start.y + 4000);
            t.eq(Math.round(view.contentY), Math.round(view.originY + view.contentHeight + view.bottomMargin - view.height));
            t.input.mouseRelease(all, start.x, start.y + 4000);
            view.contentY = 0;
        },
        "the preview's buttons change without jumps: Try never shows Try again once downloading, Download goes straight to Use it": function () {
            settingsDialog.open(Quickshell.screens[0], "wallpaper");
            t.wait(() => settingsDialog.visible && root.dialog("WallpaperPage") !== undefined);
            const page = root.dialog("WallpaperPage");
            const speed = Motion.speedFactor;
            Motion.setSpeed(1.4);
            page.previewRequested({ id: "ffff66", thumb: "", picture: "", resolution: "3840x2160", size: 1048576, type: "image/jpeg" });
            let preview;
            t.wait(() => (preview = t.find(settingsDialog.contentItem, i => t.isType(i, "PreviewDialog"))[0])?.isOpen);
            const buttons = () => t.find(preview, i => t.isType(i, "SettingsButton"));
            const tryButton = buttons().find(b => b.shownText === "Try");
            const download = buttons().find(b => b.shownText === "Download");
            // Every label Try shows, from the click until it has folded away.
            const seen = ["Try"];
            const note = () => { if (seen[seen.length - 1] !== tryButton.shownText) seen.push(tryButton.shownText); };
            page.install(preview.item, true);
            t.ok(tryButton.shownText === "Try", "the new label cross-fades in, not at once");
            t.wait(() => { note(); return page.installingId === "" && tryButton.parent.width === 0; });
            t.wait(() => { note(); return !page.changing; });
            t.eq(seen, ["Try", "Downloading"]);
            t.wait(() => download.enabled);
            page.install(preview.item, false);
            t.wait(() => page.installingId === "");
            t.eq(page.installedPath("ffff66"), "", "the gallery hasn't scanned it yet");
            t.wait(() => download.shownText === "In use" || download.shownText === "Use it");
            Motion.setSpeed(speed);
            preview.close();
            t.wait(() => !preview.isOpen);
            settingsDialog.close();
            t.wait(() => !settingsDialog.visible);
        },
        "closed on the Wallpaper page with a picture open, Settings comes back to both; closed elsewhere, it doesn't": function () {
            const item = { id: "gggg77", thumb: "", picture: "", resolution: "3840x2160", size: 1048576, type: "image/jpeg" };
            settingsDialog.open(Quickshell.screens[0], "wallpaper");
            t.wait(() => settingsDialog.visible && root.dialog("WallpaperPage") !== undefined);
            const page = root.dialog("WallpaperPage");
            let shown;   // found while it shows: find skips hidden items
            const preview = () => shown;
            page.tab = "find";
            page.previewRequested(item);
            t.wait(() => (shown = t.find(settingsDialog.contentItem, i => t.isType(i, "PreviewDialog"))[0])?.isOpen);
            settingsDialog.close();
            t.wait(() => !settingsDialog.visible);
            const saved = JSON.parse(t.read(".cache/theme/wallpaper-page.json"));
            t.eq([saved.onPage, saved.tab, saved.preview.id], [true, "find", "gggg77"]);

            // A new Settings: as this process would be, had it exited.
            page.resumed = undefined;
            page.tab = "downloaded";
            settingsDialog.currentTab = "general";
            preview().isOpen = false;
            settingsDialog.open(Quickshell.screens[0], "");
            t.wait(() => settingsDialog.visible);
            t.eq(settingsDialog.currentTab, "wallpaper");
            t.eq(page.tab, "find");
            t.wait(() => preview()?.isOpen && preview().item.id === "gggg77");
            preview().close();
            t.wait(() => !preview().isOpen);
            settingsDialog.close();
            t.wait(() => !settingsDialog.visible);
            settingsDialog.open(Quickshell.screens[0], "");
            t.wait(() => settingsDialog.visible);
            t.ok(!preview().isOpen, "once: opening again in the same run doesn't bring it back");

            // Closed from another page: the search is kept, but Settings opens as usual.
            settingsDialog.currentTab = "general";
            settingsDialog.close();
            t.wait(() => !settingsDialog.visible);
            page.resumed = undefined;
            settingsDialog.open(Quickshell.screens[0], "");
            t.wait(() => settingsDialog.visible);
            t.eq(settingsDialog.currentTab, "general");
            settingsDialog.close();
            t.wait(() => !settingsDialog.visible);
        },
        "the preview steps between the last seen without reordering them, and shows one full screen until a click or Escape": function () {
            const it = id => ({ id: id, thumb: "file://" + Quickshell.env("HOME") + "/Wallpapers/red.png", picture: "", resolution: "3840x2160", size: 1048576, type: "image/jpeg" });
            settingsDialog.open(Quickshell.screens[0], "wallpaper");
            t.wait(() => settingsDialog.visible && root.dialog("WallpaperPage") !== undefined);
            const page = root.dialog("WallpaperPage");
            page.seen = [];
            page.previewRequested(it("hhhh01"));
            page.previewRequested(it("hhhh02"));
            let preview;
            t.wait(() => (preview = root.dialog("PreviewDialog"))?.isOpen && preview.item.id === "hhhh02");
            let tiles;
            t.wait(() => (tiles = t.find(preview, i => t.isType(i, "SeenTile"))).length === 2);
            t.eq(tiles.filter(x => x.marked).map(x => x.entry.id), ["hhhh02"], "the one shown is outlined");
            t.click(t.find(tiles.find(x => x.entry.id === "hhhh01"), i => t.isType(i, "QQuickMouseArea"))[0]);
            t.wait(() => preview.item.id === "hhhh01");
            t.eq(page.seen.map(s => s.id), ["hhhh02", "hhhh01"], "stepping doesn't reorder");

            t.clickText(preview, "See it full screen");
            t.wait(() => settingsDialog.peeking);
            t.eq(settingsDialog.peekItem.id, "hhhh01");
            t.textItem(settingsDialog.contentItem, "Click or press Esc to come back");
            root.pressEscape();
            t.wait(() => !settingsDialog.peeking);
            t.ok(preview.isOpen, "Escape ends full screen first, the preview stays");
            t.clickText(preview, "See it full screen");
            t.wait(() => settingsDialog.peeking);
            const catcher = t.find(settingsDialog.contentItem, i => t.isType(i, "QQuickMouseArea") && i.parent === settingsDialog.contentItem && i.visible)[0];
            t.click(catcher);
            t.wait(() => !settingsDialog.peeking);
            preview.close();
            t.wait(() => !preview.isOpen);
            settingsDialog.close();
            t.wait(() => !settingsDialog.visible);
        },
        "closed while a page still writes, it stays until that ends, and an open keeps it": function () {
            settingsDialog.open(Quickshell.screens[0], "colors");
            t.wait(() => settingsDialog.visible);
            settingsDialog.applying = true;     // as a Save on Colors does
            settingsDialog.close();
            t.wait(() => root.leaving && !settingsDialog.visible);
            t.eq([settingsDialog.busy, root.canExit], [true, false], "the theme is still being written");
            settingsDialog.applying = false;
            t.eq(root.canExit, true, "then it may go");
            root.leaving = false;
            settingsDialog.open(Quickshell.screens[0], "wallpaper");
            t.wait(() => settingsDialog.visible);
            const page = root.dialog("WallpaperPage");
            page.setting = true;                // a wallpaper being set
            settingsDialog.close();
            t.wait(() => root.leaving && !settingsDialog.visible);
            t.eq(root.canExit, false, "the wallpaper is still being set");
            settingsDialog.open(Quickshell.screens[0], "wallpaper");
            t.wait(() => settingsDialog.visible);
            t.eq(root.leaving, false, "opened again while finishing: it stays");
            page.setting = false;
            t.eq(root.canExit, false);
            settingsDialog.close();
            t.wait(() => !settingsDialog.visible);
            root.leaving = false;
        },
        "a Bing picture shows its credit, offers no More like this, and downloads with bing.py": function () {
            settingsDialog.open(Quickshell.screens[0], "wallpaper");
            t.wait(() => settingsDialog.visible && root.dialog("WallpaperPage") !== undefined);
            const page = root.dialog("WallpaperPage");
            const id = "bing-FourGait_EN-US3037551528";
            page.previewRequested({ id: id, thumb: "", picture: "", resolution: "3840x2160", date: "2026-12-13", title: "Small but sturdy",
                                    about: "Icelandic horses", credit: "© Jude Limage/Getty Images" });
            const preview = root.dialog("PreviewDialog");
            t.wait(() => preview.isOpen);
            t.textItem(preview, "3840 × 2160  ·  © Jude Limage/Getty Images");
            t.ok(t.find(preview, i => i.text === "More like this").every(i => !i.visible || !i.parent.visible), "Wallhaven's alone");
            t.clickText(preview, "Download");
            t.wait(() => t.calls("python3").some(c => c.includes("bing.py download " + id)));
            t.ok(!t.calls("python3").some(c => c.includes("wallhaven.py download " + id)), "not asked of Wallhaven");
            t.wait(() => preview.installedPath === Quickshell.env("HOME") + "/Wallpapers/" + id + ".jpg");
            root.pressEscape();
            t.wait(() => !preview.isOpen);
            settingsDialog.close();
            t.wait(() => !settingsDialog.visible);
            root.leaving = false;
        },
        "a list fades an edge only while content is hidden past it, and only while it can scroll": function () {
            settingsDialog.open(Quickshell.screens[0], "appearance");
            t.wait(() => settingsDialog.visible && root.dialog("AppearancePage") !== undefined);
            t.wait(150);
            const page = root.dialog("AppearancePage");
            const view = Array.from(page.children).find(c => t.isType(c, "ScrollPill")).view;
            t.ok(view.contentHeight > view.height + 100, "it scrolls: " + view.contentHeight + " in " + view.height);
            t.ok(view.layer.enabled, "the fade is on");
            const fade = t.find(page, i => t.isType(i, "ScrollFade"))[0];
            t.ok(fade && fade.view === view, "the fade follows the list");
            view.contentY = view.originY - view.topMargin;
            t.wait(() => fade.topFade === 0 && fade.bottomFade === 1);
            view.contentY = (view.contentHeight - view.height) / 2;
            t.wait(() => fade.topFade === 1 && fade.bottomFade === 1);
            view.contentY = view.originY + view.contentHeight + view.bottomMargin - view.height;
            t.wait(() => fade.topFade === 1 && fade.bottomFade === 0);
            view.contentY = view.originY - view.topMargin;
            for (const [tab, type] of [["themes", "ThemesPage"], ["island", "IslandPage"], ["webapps", "WebAppsPage"], ["appimages", "AppImagesPage"], ["apps", "DefaultAppsPage"], ["display", "DisplayPage"], ["input", "InputPage"], ["windows", "WindowsPage"], ["general", "GeneralPage"]]) {
                settingsDialog.open(Quickshell.screens[0], tab);
                t.wait(150);
                const v = Array.from(root.dialog(type).children).find(c => t.isType(c, "ScrollPill")).view;
                t.eq(v.layer.enabled, v.visibleArea.heightRatio < 1.0, tab + ": a layer only while it scrolls");
            }
            settingsDialog.close();
            t.wait(() => !settingsDialog.visible);
        },
        "it tells the shell as it opens and as it closes": function () {
            const said = [];
            const note = m => said.push(m.join(" "));
            root.said.connect(note);
            settingsDialog.open(Quickshell.screens[0], "general");
            settingsDialog.close();
            t.wait(() => !settingsDialog.visible);
            root.said.disconnect(note);
            t.eq(said, ["opening", "closing"]);
        },
        "the card goes where the shell says, and stays put on nonsense": function () {
            const screen = Quickshell.screens[0];
            const card = settingsDialog.pagesItem;
            t.eq(settingsDialog.areas[screen.name], undefined, "the tests' shell passed none");
            root.call("area", screen.name, JSON.stringify([100, 20, 600, 500]));
            settingsDialog.open(screen, "general");
            t.wait(() => card.opacity === 1);
            t.eq([card.x, card.y, card.width, card.height], [100, 20, 600, 500]);
            for (const bad of ["not json", "[1, 2]", "[1, 2, 3, \"4\"]"]) {
                root.call("area", screen.name, bad);
                t.eq([card.x, card.y, card.width, card.height], [100, 20, 600, 500], "ignored: " + bad);
            }
            root.call("area", "elsewhere", JSON.stringify([7, 7, 7, 7]));
            t.eq(card.x, 100, "another screen's room is that screen's");
            settingsDialog.close();
            t.wait(() => !settingsDialog.visible);
            settingsDialog.areas = ({});
        },
        "the Island page saves and resets the island's options": function () {
            settingsDialog.open(Quickshell.screens[0], "island");
            t.wait(() => UserSettings.ready && root.dialog("IslandPage") !== undefined);
            const page = root.dialog("IslandPage"), all = settingsDialog.contentItem;
            const shows = text => t.find(all, i => i.text === text && !t.isType(i, "QQuickTextInput")).length > 0;
            const saved = () => { try { return JSON.parse(t.read(".config/dotfiles/settings.json")); } catch (e) { return {}; } };
            t.ok(shows("Edge") && shows("Shape") && shows("Moments") && shows("Track change"));
            t.clickText(all, "Floating");
            t.wait(() => saved().island_shape === "floating");
            t.wait(() => !UserSettings.saving);
            const volume = t.find(page, i => t.isType(i, "Toggle_") && i.parent?.modelData?.key === "island_moment_volume")[0];
            t.ok(volume !== undefined, "a switch for each moment");
            const flick = t.find(page, i => t.isType(i, "QQuickFlickable"))[0];
            flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, volume.mapToItem(flick.contentItem, 0, 0).y - flick.height / 2));
            t.wait(200);
            t.click(volume);
            t.wait(() => saved().island_moment_volume === false);
            t.wait(() => !UserSettings.saving);
            UserSettings.reset("island");
            t.wait(() => saved().island_shape === undefined && saved().island_moment_volume === undefined);
            settingsDialog.close();
            t.wait(() => !settingsDialog.visible);
        },
        "the tabs are icons named on hover, and the card drops in without sliding": function () {
            const screen = Quickshell.screens[0], card = settingsDialog.pagesItem, all = settingsDialog.contentItem;
            const side = () => t.find(all, i => t.isType(i, "SettingsSidebar"))[0];
            const names = () => t.find(side(), i => i.text === "General" && i.visible);
            Motion.setSpeed(1.4);
            try {
                root.call("area", screen.name, JSON.stringify([100, 20, 600, 500]));
                const xs = [], ys = [];
                const seen = () => { xs.push(card.x); ys.push(card.y); };
                card.xChanged.connect(seen);
                card.yChanged.connect(seen);
                settingsDialog.open(screen, "general");
                t.wait(() => card.opacity === 1 && card.y === 20);
                card.xChanged.disconnect(seen);
                card.yChanged.disconnect(seen);
                t.ok(xs.every(x => x === 100), "no sideways motion: " + xs.join(","));
                t.ok(ys.some(y => y < 20), "it drops in from just above");
                t.eq(side().width, 72, "the tabs are icons in a narrow column");
                t.eq(names().length, 0, "no names showing");
                const tab = t.find(side(), i => t.isType(i, "QQuickMouseArea") && i.cursorShape === Qt.PointingHandCursor).slice(-1)[0];
                const p = tab.mapToItem(all, tab.width / 2, tab.height / 2);
                t.input.mouseMove(all, p.x, p.y);
                t.wait(() => names().length === 1 && names()[0].parent.opacity === 1, "its name beside it, on hover");
                t.ok(names()[0].parent.mapToItem(all, 0, 0).x > side().mapToItem(all, side().width, 0).x, "beside the column, over the page");
                t.input.mouseMove(all, p.x + 300, p.y);
                t.wait(() => names().length === 0, "and gone after");
                settingsDialog.close();
                t.wait(() => !settingsDialog.visible);
            } finally {
                Motion.setSpeed(1);
                settingsDialog.areas = ({});
            }
        },
        "theme changes run one at a time and only the newest waits": function () {
            const done = () => t.calls().filter(c => /^(applied|killed) /.test(c));
            const starts = () => t.calls("python3").filter(c => c.includes("apply.py --slow"));
            settingsDialog.runApply(["--slow", "a"]);
            t.wait(() => starts().length === 1);
            settingsDialog.runApply(["--slow", "b"]);
            settingsDialog.runApply(["--slow", "c"]);
            t.wait(300);
            t.eq([settingsDialog.applying, done()], [true, []], "the first is still running and nothing was killed");
            t.wait(() => done().length === 1);
            t.eq(settingsDialog.applying, true, "still busy: c is next");
            t.wait(() => !settingsDialog.applying);
            t.eq(done().map(c => c.split(" ").pop()), ["a", "c"]);
        },
        "with no ring the arrows go through the pages, and Ctrl+Tab from anywhere": function () {
            Motion.setSpeed(0);   // the cases before leave it on
            settingsDialog.open(Quickshell.screens[0], "themes");
            t.wait(200);
            const key = (k, m) => { t.input.keyClick(k, m ?? Qt.NoModifier); t.wait(80); };
            key(Qt.Key_Up);
            t.eq(settingsDialog.currentTab, "themes", "the first stays");
            key(Qt.Key_Down);
            t.eq([settingsDialog.currentTab, settingsDialog.keyStop.shown], ["appearance", false]);
            key(Qt.Key_Right);
            t.eq([settingsDialog.currentTab, settingsDialog.keyStop.shown], ["appearance", true]);
            key(Qt.Key_Down);
            t.eq(settingsDialog.currentTab, "appearance", "with a ring they move it");
            key(Qt.Key_Tab, Qt.ControlModifier);
            t.eq([settingsDialog.currentTab, settingsDialog.keyStop.shown], ["island", false]);
            key(Qt.Key_Tab, Qt.ControlModifier | Qt.ShiftModifier);
            t.eq(settingsDialog.currentTab, "appearance");
        },
        "Right pressed while the next page still comes goes into that page": function () {
            const pace = Motion.speedFactor;
            Motion.setSpeed(1.4);
            try {
                settingsDialog.open(Quickshell.screens[0], "themes");
                t.wait(400);
                t.input.keyClick(Qt.Key_Down);
                t.input.keyClick(Qt.Key_Right);
                t.wait(() => settingsDialog.keyStop.shown);
                t.ok(settingsDialog.keyStop.within(root.dialog("AppearancePage")));
            } finally {
                Motion.setSpeed(pace);
            }
        },
        "the ring goes to the nearest control, Enter presses it, and Left leads back to the pages": function () {
            settingsDialog.open(Quickshell.screens[0], "appearance");
            t.wait(200);
            const page = root.dialog("AppearancePage"), key = k => { t.input.keyClick(k); t.wait(60); };
            const on = () => settingsDialog.keyStop.target.parent.text;
            page.resetDraft();
            key(Qt.Key_Return);
            t.eq([on(), page.hasChanges], ["Off", false], "the first Enter only goes in");
            key(Qt.Key_Right);
            t.eq(on(), "Faint");
            key(Qt.Key_Down);
            t.eq(on(), "Faint", "the one under it, in Window shadow");
            key(Qt.Key_Return);
            t.eq([page.draftWindowShadow, page.draftFrameShadow === "faint"], ["faint", false]);
            key(Qt.Key_Right);
            key(Qt.Key_Space);
            t.eq(page.draftWindowShadow, "soft");
            key(Qt.Key_Left);
            key(Qt.Key_Left);
            t.eq([on(), settingsDialog.keyStop.shown], ["Off", true]);
            key(Qt.Key_Left);
            t.eq([settingsDialog.keyStop.shown, settingsDialog.keyStop.target], [false, null]);
            key(Qt.Key_Down);
            t.eq(settingsDialog.currentTab, "island");
            page.resetDraft();
        },
        "Tab reaches everything on every page and scrolls to it, and comes round": function () {
            for (const tab of settingsDialog.tabs) {
                settingsDialog.open(Quickshell.screens[0], tab.id);
                t.wait(250);
                t.input.keyClick(Qt.Key_Tab);
                const first = settingsDialog.keyStop.target;
                t.ok(first, tab.id + " has nothing to go to");
                let n = 0;
                do {
                    const box = t.isType(settingsDialog.keyStop.target, "QQuickTextInput") ? settingsDialog.keyStop.target : settingsDialog.keyStop.target.parent;
                    const y = box.mapToItem(settingsDialog.pagesItem, 0, 0).y;
                    t.ok(y >= 0 && y + box.height <= 500, tab.id + ": out of sight at " + y);
                    t.input.keyClick(Qt.Key_Tab);
                    n++;
                } while (settingsDialog.keyStop.target !== first && n < 200);
                t.ok(n > 1 && n < 200, tab.id + ": " + n);
            }
        },
        "Left and Right change a slider by a step": function () {
            settingsDialog.open(Quickshell.screens[0], "appearance");
            t.wait(200);
            const page = root.dialog("AppearancePage");
            page.resetDraft();
            t.input.keyClick(Qt.Key_Tab);
            for (let i = 0; i < 60 && !t.isType(settingsDialog.keyStop.target.parent, "Slider"); i++) t.input.keyClick(Qt.Key_Tab);
            const was = page.draftBlur;
            t.eq(settingsDialog.keyStop.target.parent.value, was, "on Blur " + settingsDialog.keyStop.target.parent);
            t.input.keyClick(Qt.Key_Left);
            t.eq(page.draftBlur, was - 10);
            t.input.keyClick(Qt.Key_Right);
            t.input.keyClick(Qt.Key_Right);
            t.eq(page.draftBlur, Math.min(100, was + 10));
            page.resetDraft();
        },
        "the pointer hides the ring, and the next key brings it back where it was": function () {
            settingsDialog.open(Quickshell.screens[0], "appearance");
            t.wait(200);
            t.input.keyClick(Qt.Key_Tab);
            t.input.keyClick(Qt.Key_Tab);
            const was = settingsDialog.keyStop.target;
            t.input.mouseMove(settingsDialog.pagesItem, 300, 300);
            t.input.mouseMove(settingsDialog.pagesItem, 340, 340);
            t.wait(() => !settingsDialog.keyStop.shown);
            t.input.keyClick(Qt.Key_Right);
            t.eq([settingsDialog.keyStop.shown, settingsDialog.keyStop.target === was], [true, true]);
        },
        "the keys keep working after a field that had them folds away, and Escape closes from any field or ring": function () {
            settingsDialog.open(Quickshell.screens[0], "input");
            t.wait(300);
            const section = root.dialog("LayoutSection");
            section.show();
            t.wait(100);
            section.open = false;
            t.wait(100);
            settingsDialog.contentItem.forceActiveFocus();   // held by nobody, as when an item goes with its page
            t.wait(50);
            t.input.keyClick(Qt.Key_Tab, Qt.ControlModifier);
            t.eq(settingsDialog.currentTab, "windows");
            t.input.keyClick(Qt.Key_Tab);
            t.ok(settingsDialog.keyStop.shown);
            root.pressEscape();
            t.wait(() => !settingsDialog.visible);
            settingsDialog.open(Quickshell.screens[0], "wallpaper");
            root.dialog("WallpaperPage").tab = "find";
            t.wait(200);
            t.eq(settingsDialog.keyStop.shown, false, "opened again without the old ring");
            t.input.keyClick(Qt.Key_Tab);
            for (let i = 0; i < 20 && !t.isType(settingsDialog.keyStop.target, "QQuickTextInput"); i++) t.input.keyClick(Qt.Key_Tab);
            t.ok(settingsDialog.keyStop.target.activeFocus, "the search has the keys");
            root.pressEscape();
            t.wait(() => !settingsDialog.visible);
        },
        "in the web app dialog the keys stay in it": function () {
            settingsDialog.openCreateWebApp(Quickshell.screens[0]);
            t.wait(300);
            const modal = root.dialog("CreateWebAppDialog");
            for (let i = 0; i < 12; i++) {
                t.input.keyClick(Qt.Key_Tab);
                t.ok(settingsDialog.keyStop.within(modal), "step " + i);
            }
            t.input.keyClick(Qt.Key_Tab, Qt.ControlModifier);
            t.eq(settingsDialog.currentTab, "webapps");
            root.pressEscape();
            t.wait(() => !modal.isOpen);
            root.pressEscape();
            t.wait(() => !settingsDialog.visible);
        },
        "Escape closes Settings while a picture downloads, which it waits for": function () {
            settingsDialog.open(Quickshell.screens[0], "wallpaper");
            t.wait(200);
            const page = root.dialog("WallpaperPage");
            settingsDialog.wallpaperPreview.open({ id: "zzz999", thumb: "", picture: "", resolution: "1x1", size: 1 });
            page.install(settingsDialog.wallpaperPreview.item, false);
            t.ok(settingsDialog.wallpaperPreview.installing);
            root.pressEscape();
            t.wait(() => !settingsDialog.visible);
            t.ok(settingsDialog.busy, "still downloading");
            t.wait(() => !settingsDialog.busy);
        },
        "the ring goes evenly around a Wallpaper tab's words, and nothing cuts it off": function () {
            settingsDialog.open(Quickshell.screens[0], "wallpaper");
            t.wait(300);
            const page = root.dialog("WallpaperPage");
            settingsDialog.wallpaperPreview.close();   // the case before leaves it open
            page.tab = "downloaded";
            t.wait(300);
            for (const name of ["Downloaded", "Find"]) {
                t.input.keyClick(name === "Find" ? Qt.Key_Right : Qt.Key_Tab);
                t.wait(50);
                const box = settingsDialog.keyStop.target.parent, words = t.textItem(page, name);
                const at = words.mapToItem(box, 0, 0);
                t.eq(at.x, 9, name + ": room on the left");
                if (name === "Find") t.ok(Math.abs(box.width - at.x - words.width - 9) < 1, "and as much on the right, to the pixel");
                for (let i = box.parent; i && i !== settingsDialog.pagesItem; i = i.parent)
                    t.ok(!i.clip || box.mapToItem(i, 0, 0).x >= 0, name + ": cut by " + i);
            }
            // Chosen, its name gets bolder and the tab grows: the ring stays whole meanwhile
            const pace = Motion.speedFactor, box = settingsDialog.keyStop.target.parent, was = box.width;
            Motion.setSpeed(1.4);
            try {
                t.input.keyClick(Qt.Key_Return);
                t.eq(page.tab, "find");
                let grew = false;
                for (let n = 0; n < 25; n++) {
                    grew = grew || (box.width > was && box.parent.width < box.parent.full);
                    t.ok(!box.parent.clip, "cut while it grows, at " + n);
                    t.wait(10);
                }
                t.ok(grew, "it was seen growing");
            } finally {
                Motion.setSpeed(pace);
            }
            root.pressEscape();
            t.wait(() => !settingsDialog.visible);
        },
        "going back to the pages, the ring fades where it was, never around the whole screen": function () {
            const pace = Motion.speedFactor;
            settingsDialog.open(Quickshell.screens[0], "appearance");
            t.wait(300);
            t.input.keyClick(Qt.Key_Right);
            t.wait(50);
            const box = settingsDialog.keyStop.target.parent;
            const ring = Array.from(box.children).find(c => t.isType(c, "KeyRing"));
            t.eq([ring.visible, ring.width], [true, box.width]);
            Motion.setSpeed(1.4);
            try {
                t.input.keyClick(Qt.Key_Left);
                t.eq(settingsDialog.keyStop.target, null, "back at the pages");
                let faded = false;
                for (let n = 0; n < 40 && ring.visible; n++) {
                    faded = faded || (ring.opacity > 0.01 && ring.opacity < 1);
                    t.eq([ring.parent === box, ring.width], [true, box.width], "at " + n);
                    t.wait(10);
                }
                t.eq([faded, ring.visible], [true, false], "it fades out");
            } finally {
                Motion.setSpeed(pace);
            }
            root.pressEscape();
            t.wait(() => !settingsDialog.visible);
        },
        "the ring has the corners of what it is on, a wallpaper's card too, as the theme rounds them": function () {
            settingsDialog.open(Quickshell.screens[0], "wallpaper");
            const page = root.dialog("WallpaperPage"), before = settingsDialog.themeData;
            page.tab = "downloaded";
            t.wait(300);
            t.input.keyClick(Qt.Key_Tab);
            for (let i = 0; i < 20 && !t.isType(settingsDialog.keyStop.target.parent, "WallpaperCard"); i++) t.input.keyClick(Qt.Key_Tab);
            const card = settingsDialog.keyStop.target.parent;
            const ring = Array.from(card.children).find(c => t.isType(c, "KeyRing"));
            settingsDialog.themeData = Object.assign({}, before, { border_radius: 24 });
            t.eq([page.cardRadius, ring.radius], [17, 17]);
            settingsDialog.themeData = Object.assign({}, before, { border_radius: 0 });
            t.eq(ring.radius, 0, "square with a square theme");
            settingsDialog.themeData = before;
            root.pressEscape();
            t.wait(() => !settingsDialog.visible);
        },
        "asked for wallpaper/find, Settings opens on Find, whatever it was left on, without the picture that was open": function () {
            settingsDialog.open(Quickshell.screens[0], "wallpaper");
            const page = root.dialog("WallpaperPage");
            let preview;   // found while it shows: find skips hidden items
            page.previewRequested({ id: "ffff11", thumb: "", picture: "", resolution: "3840x2160", size: 1048576, type: "image/jpeg" });
            t.wait(() => (preview = t.find(settingsDialog.contentItem, i => t.isType(i, "PreviewDialog"))[0])?.isOpen);
            page.tab = "downloaded";
            settingsDialog.close();
            t.wait(() => !settingsDialog.visible);
            page.resumed = undefined;   // a new Settings, as in the test above
            preview.isOpen = false;
            settingsDialog.currentTab = "general";
            settingsDialog.open(Quickshell.screens[0], "wallpaper/find");
            t.wait(() => settingsDialog.visible);
            t.eq([settingsDialog.currentTab, page.tab], ["wallpaper", "find"]);
            t.wait(300);
            t.ok(!preview.isOpen, "Find itself, not a picture over it");
            settingsDialog.close();
            t.wait(() => !settingsDialog.visible);
        }
,
        "while an AppImage is chosen Settings is closed but stays, and comes back to that page": function () {
            settingsDialog.open(Quickshell.screens[0], "appimages");
            const page = root.dialog("AppImagesPage");
            t.wait(() => settingsDialog.visible && page.read);
            t.run("touch", t.home + "/pick.wait");
            t.wait(100);
            page.pickFile();
            t.wait(() => !settingsDialog.visible);
            t.wait(200);
            t.eq([root.leaving, root.canExit], [true, false], "closed, and waiting for the file");
            let left = false;
            const watch = () => { if (root.canExit) left = true; };
            root.canExitChanged.connect(watch);
            t.run("rm", t.home + "/pick.wait");
            t.wait(() => settingsDialog.visible && !page.picking);
            root.canExitChanged.disconnect(watch);
            t.eq([left, root.leaving, settingsDialog.currentTab], [false, false, "appimages"], "it never looked done on the way back");
            settingsDialog.close();
            t.wait(() => root.canExit, "closed for good, it goes");
        }
,
        "fading, the card fades as one: the light's rim doesn't shine through it": function () {
            settingsDialog.open(Quickshell.screens[0], "general");
            t.wait(() => settingsDialog.visible);
            const card = t.find(settingsDialog.contentItem, i => i.objectName === "settingsPages")[0];
            t.wait(() => card.opacity === 1);
            t.eq(card.layer.enabled, false, "still, it is drawn as it is");
            card.opacity = 0.5;
            t.wait(() => card.opacity === 0.5);
            t.eq(card.layer.enabled, true);
            card.opacity = 1;
            settingsDialog.close();
            t.wait(() => !settingsDialog.visible);
        }
    })
