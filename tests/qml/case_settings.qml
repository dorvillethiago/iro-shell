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
            for (const name of ["Wallpaper", "Web Apps", "Display", "Input", "Windows", "General", "Layout", "Appearance"]) {
                settingsDialog.open(Quickshell.screens[0]);
                t.wait(150);
                t.clickText(settingsDialog.contentItem, name);
                t.eq(settingsDialog.tabs.find(x => x.id === settingsDialog.currentTab).name, name);
            }
        },
        "scroll markers never cover page content": function () {
            for (const [tab, type] of [["colors", "ColorsPage"], ["appearance", "AppearancePage"], ["wallpaper", "WallpaperPage"], ["webapps", "WebAppsPage"], ["apps", "DefaultAppsPage"], ["display", "DisplayPage"], ["input", "InputPage"], ["windows", "WindowsPage"], ["layout", "LayoutPage"], ["general", "GeneralPage"]]) {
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
        "the pages sit in the frame's right side, and only they take clicks": function () {
            settingsDialog.open(Quickshell.screens[0], "appearance");
            t.wait(400);
            const all = settingsDialog.contentItem, card = settingsDialog.pagesItem;
            t.eq([card.x, card.y, card.width, card.height], [all.width - 14 - SettingsTabs.panelWidth, 14, SettingsTabs.panelWidth, all.height - 28], "told nothing: at the screen's right side");
            t.eq(t.find(all, i => t.isType(i, "Scrim") && i.visible).length, 0, "nothing dims the desktop");
            t.ok(settingsDialog.mask !== null && settingsDialog.mask.item === card, "the desktop around it stays usable");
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
            t.textItem(preview, "Star");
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
            for (const [tab, type] of [["colors", "ColorsPage"], ["webapps", "WebAppsPage"], ["apps", "DefaultAppsPage"], ["display", "DisplayPage"], ["input", "InputPage"], ["windows", "WindowsPage"], ["layout", "LayoutPage"], ["general", "GeneralPage"]]) {
                settingsDialog.open(Quickshell.screens[0], tab);
                t.wait(150);
                const v = Array.from(root.dialog(type).children).find(c => t.isType(c, "ScrollPill")).view;
                t.eq(v.layer.enabled, v.visibleArea.heightRatio < 1.0, tab + ": a layer only while it scrolls");
            }
            settingsDialog.close();
            t.wait(() => !settingsDialog.visible);
        },
        "over a fullscreen window, which covers the shell's frame, it draws that part of the frame itself": function () {
            const screen = settingsDialog.screen ?? Quickshell.screens[0];
            const saved = [Niri.workspaces, Niri.windows];
            const own = settingsDialog.ownFrameItem;
            const size = on => Niri._handle({ WindowLayoutsChanged: { changes: [[99, { window_size: on ? [screen.width, screen.height] : [400, 300] }]] } });
            Niri._handle({ WorkspacesChanged: { workspaces: [{ id: 50, idx: 1, output: screen.name, is_active: true, is_focused: true, is_urgent: false, active_window_id: 99 }] } });
            Niri._handle({ WindowOpenedOrChanged: { window: { id: 99, title: "Video", app_id: "player", workspace_id: 50, is_focused: true,
                                                              is_floating: false, is_urgent: false, layout: { window_size: [400, 300] } } } });
            settingsDialog.open(screen, "general");
            t.wait(() => settingsDialog.pagesItem.opacity === 1);
            t.eq(own.visible, false, "on the desktop the shell's frame is there");
            t.ok(settingsDialog.mask.item === settingsDialog.pagesItem, "its pages take the clicks");
            size(true);
            t.wait(() => own.opacity === 1);
            const all = settingsDialog.contentItem;
            t.eq([own.x, own.width, own.height], [all.width - 14 - SettingsTabs.panelWidth, 14 + SettingsTabs.panelWidth, all.height]);
            t.ok(t.find(all, i => i.objectName === "wallpaperGlass" && i.target === own)[0]?.visible, "on the wallpaper's glass");
            t.ok(settingsDialog.mask.item === own, "its clicks stay off the window under it");
            size(false);
            t.wait(() => !own.visible);
            settingsDialog.close();
            t.wait(() => !settingsDialog.visible);
            Niri.workspaces = saved[0];
            Niri.windows = saved[1];
        },
        "it tells the shell as it opens and as it closes, so the frame grows and folds with it": function () {
            const said = [];
            const note = m => said.push(m.join(" "));
            root.said.connect(note);
            settingsDialog.open(Quickshell.screens[0], "general");
            settingsDialog.close();
            t.wait(() => !settingsDialog.visible);
            root.said.disconnect(note);
            t.eq(said, ["opening", "closing"]);
        },
        "the pages go where the shell's frame makes room for them, and stay put on nonsense": function () {
            const screen = Quickshell.screens[0];
            const card = settingsDialog.pagesItem, own = settingsDialog.ownFrameItem;
            t.eq(settingsDialog.areas[screen.name], undefined, "the tests' shell passed none");
            root.call("area", screen.name, JSON.stringify([100, 20, 500, 400]));
            settingsDialog.open(screen, "general");
            t.wait(() => card.opacity === 1);
            t.eq([card.x, card.y, card.width, card.height], [100, 20, 500, 400]);
            t.eq([own.x, own.width], [100, settingsDialog.contentItem.width - 100], "its own frame, over a fullscreen window, from there to the edge");
            for (const bad of ["not json", "[1, 2]", "[1, 2, 3, \"4\"]"]) {
                root.call("area", screen.name, bad);
                t.eq([card.x, card.y, card.width, card.height], [100, 20, 500, 400], "ignored: " + bad);
            }
            root.call("area", "elsewhere", JSON.stringify([7, 7, 7, 7]));
            t.eq(card.x, 100, "another screen's room is that screen's");
            settingsDialog.close();
            t.wait(() => !settingsDialog.visible);
            settingsDialog.areas = ({});
            settingsDialog.cards = ({});
        },
        "where the layout has no glass behind the pages, they get a card of their own": function () {
            const screen = Quickshell.screens[0], card = settingsDialog.pagesItem;
            const glass = () => t.find(settingsDialog.contentItem, i => i.objectName === "wallpaperGlass" && i.target === card);
            root.call("area", screen.name, JSON.stringify({ area: [100, 20, 500, 400], card: true }));
            settingsDialog.open(screen, "general");
            t.wait(() => card.opacity === 1);
            t.eq([card.x, card.y, card.width, card.height], [100, 20, 500, 400], "where the layout says");
            t.ok(card.radius > 0 && card.color.a > 0.5 && card.border.width === 1, "a card: rounded, shaded, outlined");
            t.eq(glass().length, 1, "on the wallpaper's glass");
            root.call("area", screen.name, JSON.stringify([100, 20, 500, 400]));
            t.wait(() => card.color.a === 0);
            t.eq([card.radius, card.border.width, glass().length], [0, 0, 0], "on the frame's glass: no card");
            settingsDialog.close();
            t.wait(() => !settingsDialog.visible);
            settingsDialog.areas = ({});
            settingsDialog.cards = ({});
        },
        "the Layout page lists the layouts, and under the chosen one its own options, saved as its own": function () {
            settingsDialog.open(Quickshell.screens[0], "layout");
            t.wait(() => UserSettings.ready && root.dialog("LayoutPage") !== undefined);
            const page = root.dialog("LayoutPage"), all = settingsDialog.contentItem;
            const shows = text => t.find(all, i => i.text === text && !t.isType(i, "QQuickTextInput")).length > 0;
            const saved = () => { try { return JSON.parse(t.read(".config/dotfiles/settings.json")); } catch (e) { return {}; } };
            t.eq(UserSettings.presets.map(p => p.id), ["frame", "island", "tab"], "every preset in the repo, the frame first");
            t.ok(shows("Frame") && shows("Island") && shows("Tab"), "all offered");
            t.wait(() => shows("Capsules"), "the frame's own option");
            const previews = () => t.find(page, i => i.objectName === "" && i.options !== undefined && i.theme !== undefined && i.k !== undefined);
            t.wait(() => previews().length === 3, "each layout as a small picture of the desktop");
            t.ok(previews().every(v => v.wallpaper === (settingsDialog.themeData.wallpaper || "")), "on the wallpaper");
            t.ok(previews().every(v => v.width > 100 && v.height === Math.round(v.width * 9 / 16)));
            t.clickText(all, "Tab");
            t.wait(() => saved().preset === "tab");
            t.wait(() => shows("Full height"), "the tab's own options appear");
            t.ok(shows("Capsules"));
            t.ok(!shows("This layout has nothing else to set"));
            t.clickText(all, "Full height");
            t.wait(() => saved().preset_tab_shape === "full");
            t.wait(() => previews().some(v => v.shape === "full"), "the tab's picture follows its options");
            t.wait(() => !UserSettings.saving);
            t.click(t.find(page, i => t.isType(i, "Toggle_"))[0]);
            t.wait(() => saved().preset_tab_capsules === true);
            t.wait(() => !UserSettings.saving);
            UserSettings.reset("preset_tab");
            t.wait(() => saved().preset_tab_shape === undefined && saved().preset_tab_capsules === undefined);
            t.eq(saved().preset, "tab", "a reset keeps the chosen layout");

            t.clickText(all, "Island");
            t.wait(() => saved().preset === "island");
            t.wait(() => shows("Moments") && shows("Track change"), "the island's switches together under their group");
            t.ok(shows("Launcher") && shows("Notch") && !shows("Beside the workspaces"), "and its choices, none for what sits beside the time");
            t.wait(() => !UserSettings.saving);
            const volume = t.find(page, i => t.isType(i, "Toggle_") && i.parent?.modelData?.key === "moment_volume")[0];
            t.ok(volume !== undefined, "a switch for each moment");
            const flick = t.find(page, i => t.isType(i, "QQuickFlickable"))[0];
            flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, volume.mapToItem(flick.contentItem, 0, 0).y - flick.height / 2));
            t.wait(200);
            t.click(volume);
            t.wait(() => saved().preset_island_moment_volume === false, "saved as the island's own");
            t.wait(() => !UserSettings.saving);
            t.clickText(all, "Floating");
            t.wait(() => saved().preset_island_shape === "floating");
            t.wait(() => previews().some(v => v.notch === false), "the island's picture follows its options");
            t.wait(() => !UserSettings.saving);
            UserSettings.reset("preset_island");
            t.wait(() => saved().preset_island_moment_volume === undefined);

            flick.contentY = 0;
            t.wait(200);
            t.clickText(all, "Frame");
            t.wait(() => saved().preset === undefined);
            settingsDialog.close();
            t.wait(() => !settingsDialog.visible);
        },
        "in a narrow place the tabs are icons, each named on hover, and the pages drop in without sliding": function () {
            const screen = Quickshell.screens[0], card = settingsDialog.pagesItem, all = settingsDialog.contentItem;
            const side = () => t.find(all, i => t.isType(i, "SettingsSidebar"))[0];
            const names = () => t.find(side(), i => i.text === "General" && i.visible);
            Motion.setSpeed(1.4);
            try {
                root.call("area", screen.name, JSON.stringify({ area: [100, 20, 600, 500], card: true }));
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
                t.eq([side().rail, side().width], [true, 72], "the tabs are icons in a narrow column");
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
                root.call("area", screen.name, JSON.stringify({ area: [100, 20, 780, 600], card: true }));
                settingsDialog.open(screen, "general");
                t.wait(() => card.opacity === 1);
                t.eq([side().rail, side().width], [false, 200], "with room, the tabs by name");
                t.eq(names().length, 1);
                settingsDialog.close();
                t.wait(() => !settingsDialog.visible);
            } finally {
                Motion.setSpeed(1);
                settingsDialog.areas = ({});
                settingsDialog.cards = ({});
            }
        }
    })
