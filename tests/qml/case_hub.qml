import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import "components"

// The hub: the right frame widening into a bar. Where it opens, how it closes, the card beside
// it, and the apps' tray menus (stand-ins: there is no session bus here).
ShellRoot {
    id: root
    property var themeData: ({})
    readonly property string here: Quickshell.screens[0].name
    property var log: []
    property int opens: 0   // counted, as a hub opened by a click may close again before a test looks
    Connections { target: HubState; function onOpened() { root.opens++; } }

    // A tray app as SystemTray gives it. `menu.children` makes TrayMenu read it directly.
    function app(id, extra): var {
        return Object.assign({
            id: id, title: id, tooltipTitle: "", icon: "", status: Status.Active, hasMenu: true, onlyMenu: false,
            activate: () => root.log.push(id + " activate"),
            secondaryActivate: () => root.log.push(id + " secondary"),
            scroll: (delta, horizontal) => root.log.push(id + " scroll " + delta + " " + horizontal),
            menu: { children: [] }
        }, extra ?? {});
    }
    function entry(text, extra): var {
        const e = Object.assign({ text: text, icon: "", isSeparator: false, enabled: true, hasChildren: false,
                                  buttonType: QsMenuButtonType.None, checkState: Qt.Unchecked }, extra ?? {});
        e.triggered = () => root.log.push("triggered " + text);
        return e;
    }
    readonly property var chat: app("chat", {
        title: "Chat", status: Status.NeedsAttention,
        menu: { children: [
            entry("_Open"),
            entry("Mute for an hour", { buttonType: QsMenuButtonType.CheckBox, checkState: Qt.Checked }),
            entry("", { isSeparator: true }),
            entry("Status", { hasChildren: true, children: [
                entry("Online", { buttonType: QsMenuButtonType.RadioButton, checkState: Qt.Checked }),
                entry("Away", { buttonType: QsMenuButtonType.RadioButton })
            ] }),
            entry("Check for updates", { enabled: false }),
            entry("Save__as")
        ] }
    })
    readonly property var quiet: app("quiet", { status: Status.Passive })
    readonly property var vpn: app("vpn", { onlyMenu: true, tooltipTitle: "VPN", menu: { children: [entry("Connect")] } })

    FloatingWindow {
        implicitWidth: 300
        implicitHeight: 200
        Harness { id: t; cases: root.cases }
    }
    // The chassis window, as big as a screen.
    FloatingWindow {
        id: win
        implicitWidth: 1000
        implicitHeight: 800
        // As the chassis places them: the room for Settings beside the bar
        SettingsSlot {
            id: slot
            x: win.width - bar.rightWidth - width
            openRight: win.width - bar.openWidth
            height: win.height
            snap: bar.snap
        }
        HubBar {
            id: bar
            anchors.fill: parent
            screenName: root.here
            themeData: ({ outer_padding: 14, sidebar_width: 50 })
            trayItems: [root.chat, root.quiet, root.vpn]
            settingsOpen: slot.open
            besideGrow: slot.grow
            onSettingsRequested: root.log.push("settings")
        }
    }

    function named(name): var { return t.find(bar, i => i.objectName === name)[0] ?? null; }
    function areaOf(item): var { return t.find(item, i => t.isType(i, "QQuickMouseArea"))[0]; }
    function press(name, button): void {
        const a = areaOf(named(name));
        t.input.mouseClick(a, a.width / 2, a.height / 2, button ?? Qt.LeftButton);
    }
    // Rows are placed on the next frame: wait until the first and last differ.
    function laidOut(first, last): void {
        t.wait(() => {
            const a = t.find(bar, i => i.text === first)[0], b = t.find(bar, i => i.text === last)[0];
            return a && b && a.mapToItem(null, 0, 0).y < b.mapToItem(null, 0, 0).y;
        });
    }
    // The pointer: on the frame at a height, or out over the windows in the middle.
    function touch(y): void { t.input.mouseMove(bar, bar.width - 3, y); }
    // A test click sends no move, as a real pointer's does first.
    function clickFrame(y): void {
        root.touch(y);
        t.input.mouseClick(bar, bar.width - 3, y);
    }
    // Out the way a real pointer goes: across the bar first, so never straight from the edge.
    function away(): void {
        t.input.mouseMove(bar, bar.width - bar.pad - 20, bar.height / 2);
        t.input.mouseMove(bar, bar.width / 3, bar.height / 2);
    }
    function fresh(): void {
        HubState.close();
        root.away();
        root.log = [];
        t.wait(() => bar.grow === 0);
        root.opens = 0;
    }
    // Two screens side by side: the right one starts at x 1000, from y 300 down.
    function besideAt(y): void {
        bar.screens = [{ name: root.here, x: 0, y: 0, width: 1000, height: 800 },
                       { name: "other", x: 1000, y: y, width: 1000, height: 800 }];
    }
    function opened(): void {
        HubState.open(root.here, "key");
        t.wait(() => bar.grow === 1);
    }

    property var cases: ({
        "a right edge is a wall where no screen continues past it": function () {
            const one = { name: "A", x: 0, y: 0, width: 1000, height: 800 };
            t.eq(HubState.wallSpans("A", [one]), [[0, 800]], "alone: all of it");
            t.eq(HubState.wallSpans("A", [one, { name: "B", x: 1000, y: 0, width: 1000, height: 800 }]), [], "side by side: none");
            t.eq(HubState.wallSpans("B", [one, { name: "B", x: 1000, y: 0, width: 1000, height: 800 }]), [[0, 800]], "the rightmost: all");
            t.eq(HubState.wallSpans("A", [one, { name: "B", x: 0, y: 800, width: 1000, height: 600 }]), [[0, 800]], "stacked: all");
            t.eq(HubState.wallSpans("A", [one, { name: "B", x: 1000, y: 300, width: 1000, height: 200 }]), [[0, 300], [500, 800]],
                 "a smaller screen beside the middle: above and below it");
            t.eq(HubState.wallSpans("A", [one, { name: "B", x: 1010, y: 0, width: 1000, height: 800 }]), [[0, 800]],
                 "a gap between them: the pointer stops, so it is a wall");
            t.eq(HubState.wallSpans("A", [one, { name: "B", x: 1000, y: -500, width: 1000, height: 700 }]), [[200, 800]],
                 "offset upwards: below it");
        },
        "touching the frame opens nothing, a click on it opens the hub": function () {
            root.fresh();
            bar.screens = [{ name: root.here, x: 0, y: 0, width: 1000, height: 800 }];
            root.touch(100);
            t.input.mouseMove(bar, bar.width - 1, 300);
            t.wait(HubState.grace);
            t.eq(root.opens, 0, "resting on a wall doesn't open it either");
            root.clickFrame(300);
            t.eq([HubState.isOpen, HubState.screen, HubState.by], [true, root.here, "hover"]);
            t.wait(() => bar.grow === 1);
            t.eq(bar.rightWidth, 14 + 50, "the frame is the left bar's width");
        },
        "a click on the frame opens it, even beside another screen": function () {
            root.fresh();
            root.besideAt(0);
            root.touch(500);
            t.ok(!HubState.isOpen);
            t.input.mouseClick(bar, bar.width - 3, 500);
            t.ok(HubState.isOpen);
            root.away();
            t.wait(() => !HubState.isOpen, "and closes when the pointer leaves");
        },
        "opened by hovering, it closes when the pointer has been away a moment": function () {
            root.fresh();
            bar.screens = [{ name: root.here, x: 0, y: 0, width: 1000, height: 800 }];
            root.clickFrame(300);
            t.wait(() => bar.grow === 1);
            root.away();
            t.wait(HubState.grace / 3);
            t.ok(HubState.isOpen, "not at once: a sloppy move may come back");
            root.touch(400);   // back on the bar, now wide
            t.wait(HubState.grace * 2);
            t.ok(HubState.isOpen, "it came back in time");
            root.away();
            t.wait(() => !HubState.isOpen);
            t.wait(() => bar.grow === 0);
            t.eq(bar.rightWidth, 14, "the plain frame again");
        },
        "opened by hovering with the pointer already gone, it still closes": function () {
            root.fresh();
            HubState.open(root.here, "hover");
            t.wait(() => !HubState.isOpen);
        },
        "opened with the key it stays, until the pointer has come and gone": function () {
            root.fresh();
            root.opened();
            t.wait(HubState.grace * 2);
            t.ok(HubState.isOpen, "the pointer elsewhere doesn't close it");
            HubState.open(root.here, "hover");
            t.eq(HubState.by, "key", "hovering doesn't take it over");
            root.touch(400);
            t.eq(HubState.by, "hover", "the pointer came: now it follows the pointer");
            root.away();
            t.wait(() => !HubState.isOpen);
            root.opened();
            HubState.toggle(root.here);
            t.ok(!HubState.isOpen, "the key again closes it");
        },
        "the bar: Iro's actions, a line, the apps that have something to show": function () {
            root.fresh();
            root.opened();
            t.ok(root.named("hubAction-screenshot") && root.named("hubAction-settings"), "both actions");
            t.ok(root.named("hubApp-chat") && root.named("hubApp-vpn"), "the apps");
            t.ok(!root.named("hubApp-quiet"), "a passive app isn't shown");
            const b = root.named("hubAction-screenshot"), at = b.mapToItem(null, 0, 0);
            t.eq(Math.round(at.x + b.width / 2), Math.round(bar.width - (14 + 50) / 2), "in the middle of the bar");
            t.eq(at.y, bar.columnTop);
        },
        "Screenshot opens its choices beside the bar, and each runs niri's own": function () {
            root.fresh();
            root.opened();
            root.press("hubAction-screenshot");
            t.wait(() => bar.menuCard.opacity === 1);
            t.eq(HubState.view, "screenshot");
            const m = bar.menuCard;
            t.eq(m.y, 14 + Defaults.windowGaps - 8, "from the top icon: inside the desktop, level with the toasts' top");
            t.eq(m.x + m.width, bar.width - bar.rightWidth - 10, "beside the bar, toward the middle");
            root.laidOut("Pick an area", "Whole screen");
            Motion.setSpeed(1.4);   // with motion, the bar would otherwise fold for a while
            t.clickText(bar, "Pick an area");
            const gone = !HubState.isOpen && bar.grow === 0;
            Motion.setSpeed(0);
            t.ok(gone, "the bar folds at once, so it isn't in the picture");
            t.wait(() => t.calls("niri msg action screenshot").length === 1);
            t.eq(t.calls("niri msg action screenshot"), ["niri msg action screenshot"]);
        },
        "the same action again puts the card away": function () {
            root.fresh();
            root.opened();
            root.press("hubAction-screenshot");
            t.wait(() => bar.menuCard.opacity === 1);
            root.press("hubAction-screenshot");
            t.wait(() => !bar.menuCard.visible);
            t.ok(HubState.isOpen);
        },
        "Settings opens Settings and the hub closes": function () {
            root.fresh();
            root.opened();
            root.press("hubAction-settings");
            t.eq(root.log, ["settings"]);
            t.ok(!HubState.isOpen);
        },
        "an app asking for attention: a dot on the frame at its icon, and on the icon": function () {
            root.fresh();
            const dot = root.named("hubAttention");
            t.ok(dot && dot.opacity > 0.9, "shown while the hub is closed");
            t.eq(dot.y + dot.height / 2, bar.appY(0));
            root.opened();
            t.wait(() => dot.opacity === 0);
            const icon = root.named("hubApp-chat"), at = icon.mapToItem(bar, 0, 0);
            t.eq(at.y + icon.height / 2, bar.appY(0), "the dot was level with the icon");
            t.ok(t.find(icon, i => i.objectName === "hubButtonAttention")[0], "the icon has it too");
        },
        "an app: click opens it, middle click its other action, the wheel goes to it": function () {
            root.fresh();
            root.opened();
            root.press("hubApp-chat", Qt.MiddleButton);
            t.eq(root.log, ["chat secondary"]);
            t.ok(!HubState.isOpen, "closes after");
            root.opened();
            const a = root.areaOf(root.named("hubApp-chat"));
            t.input.mouseWheel(a, a.width / 2, a.height / 2, 0, 120);
            t.eq(root.log[1], "chat scroll 120 false");
            root.press("hubApp-chat");
            t.eq(root.log[2], "chat activate");
            t.ok(!HubState.isOpen);
        },
        "right click shows the app's menu beside it, its marks and words cleaned": function () {
            root.fresh();
            root.opened();
            root.press("hubApp-chat", Qt.RightButton);
            t.wait(() => HubState.view === "tray" && HubState.trayItem?.id === "chat");
            t.wait(() => t.find(bar, i => i.text === "Chat" && i.visible).length > 0);
            t.textItem(bar, "Open");
            t.textItem(bar, "Save_as");
            root.laidOut("Open", "Save_as");
            const icon = root.named("hubApp-chat");
            t.eq(bar.menuCard.y, icon.mapToItem(bar, 0, 0).y - 8, "level with the icon");
            const mute = t.textItem(bar, "Mute for an hour").parent;
            t.eq(t.find(mute, i => i.text === "󰄬").length, 1, "a check on the checked entry");
            t.clickText(bar, "Check for updates");
            t.eq(root.log, [], "a greyed-out entry does nothing");
            t.ok(HubState.isOpen);
            t.clickText(bar, "Open");
            t.eq(root.log, ["triggered _Open"]);
            t.ok(!HubState.isOpen, "an entry that ran closes the hub");
        },
        "a submenu takes the list's place, and Back returns": function () {
            root.fresh();
            root.opened();
            root.press("hubApp-chat", Qt.RightButton);
            t.wait(() => HubState.view === "tray");
            root.laidOut("Open", "Save_as");
            t.clickText(bar, "Status");
            t.wait(() => t.find(bar, i => i.text === "Online").length > 0);
            t.eq(t.find(bar, i => i.text === "Open").length, 0, "the menu above is gone");
            const online = t.textItem(bar, "Online").parent;
            t.eq(t.find(online, i => i.text === "󰐾").length, 1, "the chosen one is marked");
            t.ok(HubState.isOpen, "entering a submenu runs nothing");
            root.laidOut("Back", "Away");
            t.clickText(bar, "Back");
            t.wait(() => t.find(bar, i => i.text === "Open").length > 0);
        },
        "an app that only has a menu shows it on a plain click": function () {
            root.fresh();
            root.opened();
            root.press("hubApp-vpn");
            t.wait(() => HubState.view === "tray" && HubState.trayItem?.id === "vpn");
            t.wait(() => t.find(bar, i => i.text === "VPN" && i.visible).length > 0);
            t.eq(root.log, [], "nothing else ran");
        },
        "Escape puts the card away first, then closes": function () {
            root.fresh();
            root.opened();
            HubState.show("screenshot");
            t.wait(() => bar.menuCard.opacity === 1);
            bar.forceActiveFocus();
            t.input.keyClick(Qt.Key_Escape);
            t.wait(() => HubState.view === "");
            t.ok(HubState.isOpen);
            t.input.keyClick(Qt.Key_Escape);
            t.wait(() => !HubState.isOpen);
        },
        // The test platform can't send niri's "pointer left": the bar is told directly, after a
        // real move to the last column.
        "pushed into the edge, where niri says the pointer left, it counts as still in": function () {
            root.fresh();
            bar.screens = [{ name: root.here, x: 0, y: 0, width: 1000, height: 800 }];
            t.input.mouseMove(bar, bar.width - 1, 300);
            t.input.mouseClick(bar, bar.width - 1, 300);
            t.wait(() => bar.grow === 1);
            t.eq(bar.lastSeen.x, bar.width - 1, "the position is the screen's, not the widening frame's");
            bar.lostPointer();
            t.ok(bar.pinned, "pressed into the edge");
            t.input.mouseMove(bar, bar.width - 20, 300);
            t.ok(!bar.pinned, "moving again ends it");
            t.input.mouseMove(bar, bar.width - 20, 300);
            bar.lostPointer();
            t.ok(!bar.pinned, "lost from inside the bar: it left");
        },
        "lost from the last column beside another screen, it left": function () {
            root.fresh();
            root.besideAt(0);
            t.input.mouseMove(bar, bar.width - 1, 300);
            bar.lostPointer();
            t.ok(!bar.pinned, "the pointer went on to the next screen");
        },
        "resting on an icon in the bar keeps it open": function () {
            root.fresh();
            bar.screens = [{ name: root.here, x: 0, y: 0, width: 1000, height: 800 }];
            root.clickFrame(300);
            t.wait(() => bar.grow === 1);
            const a = root.areaOf(root.named("hubAction-settings"));
            t.input.mouseMove(a, a.width / 2, a.height / 2);
            t.wait(HubState.grace * 2);
            t.ok(HubState.isOpen);
            root.away();
            t.wait(() => !HubState.isOpen);
        },
        "laid out like the left bar: tools at the top, apps in the middle, Settings on Power's line": function () {
            root.fresh();
            root.opened();
            const y = name => root.named(name).mapToItem(bar, 0, 0).y;
            t.eq(y("hubAction-screenshot") + 18, 14 + 12, "centred as far from the top as Settings from the bottom");
            t.eq(y("hubAction-color"), bar.columnTop + bar.step);
            const vpn = root.named("hubApp-vpn");
            t.eq(Math.round(y("hubApp-chat") + (y("hubApp-vpn") + vpn.height - y("hubApp-chat")) / 2), bar.height / 2, "the apps centred");
            const s = root.named("hubAction-settings");
            t.eq(y("hubAction-settings") + s.height / 2, bar.height - 14 - 12, "level with Power: 24 high, one frame above the edge");
        },
        "Color picks from the screen once the bar has folded, and copies #rrggbb": function () {
            root.fresh();
            HubState.colors = [];
            root.opened();
            root.press("hubAction-color");
            t.wait(() => bar.menuCard.opacity === 1);
            t.eq(bar.menuCard.y, 14 + Defaults.windowGaps - 8, "where the Screenshot card opens, not level with its icon");
            t.textItem(bar, "Pick from the screen");
            t.clickText(bar, "Pick from the screen");
            t.ok(!HubState.isOpen, "the bar folds first");
            t.wait(() => HubState.colors.length === 1);
            t.eq(t.calls("niri msg --json pick-color"), ["niri msg --json pick-color"]);
            t.eq(HubState.colors, ["#ff8000"]);
            root.opened();
            root.press("hubAction-color");
            t.wait(() => t.find(bar, i => i.text === "#ff8000").length > 0);
            const row = t.textItem(bar, "#ff8000").parent;
            t.eq(String(t.find(row, i => i.objectName === "hubSwatch")[0].color), "#ff8000", "with its swatch");
        },
        "niri's answer: a color, or nothing when the pick was cancelled": function () {
            t.eq(bar.hexOf('{"rgb":[0, 0.5, 1]}'), "#0080ff");
            t.eq(bar.hexOf('{"rgb":[1.2, -0.1, 0.2]}'), "#ff0033", "kept within 0 and 1");
            t.eq(bar.hexOf("null"), "");
            t.eq(bar.hexOf(""), "");
            t.eq(bar.hexOf("Error: no"), "");
            HubState.colors = ["#111111", "#222222"];
            bar.copyColor("#222222");
            t.eq(HubState.colors, ["#222222", "#111111"], "copied again: first, not twice");
            for (const c of ["#a", "#b", "#c", "#d", "#e"]) bar.copyColor(c);
            t.eq(HubState.colors.length, 5, "the last five");
        },
        "switching apps keeps the last menu drawn until the next one has arrived": function () {
            root.fresh();
            root.opened();
            root.press("hubApp-chat", Qt.RightButton);
            t.wait(() => t.find(bar, i => i.text === "Open").length > 0);
            const vpnFirst = root.named("hubApp-vpn");
            root.press("hubApp-vpn", Qt.RightButton);
            t.wait(() => t.find(bar, i => i.text === "Connect").length > 0);
            t.eq(t.find(bar, i => i.text === "Open").length, 0, "a menu that is there shows at once");
            HubState.show("tray", root.app("slow", { title: "Slow", menu: { children: [] } }));   // its menu hasn't come
            t.wait(60);   // the switch has settled, the menu hasn't come
            t.ok(t.find(bar, i => i.text === "Connect").length > 0, "still the last menu, not an empty card");
            t.eq(t.find(bar, i => i.text === "This app has nothing in its menu").filter(i => i.visible).length, 0);
            t.wait(() => t.find(bar, i => i.text === "This app has nothing in its menu" && i.visible).length > 0);
            t.textItem(bar, "Slow");
        },
        "niri's overview opens the hub, and closing it puts away the hub it opened": function () {
            root.fresh();
            Niri.overviewOpen = true;
            t.eq([HubState.isOpen, HubState.screen, HubState.by], [true, root.here, "overview"]);
            root.away();
            t.wait(HubState.grace * 2);
            t.ok(HubState.isOpen, "the pointer elsewhere doesn't close it");
            Niri.overviewOpen = false;
            t.ok(!HubState.isOpen);
            root.opened();
            Niri.overviewOpen = true;
            Niri.overviewOpen = false;
            t.eq([HubState.isOpen, HubState.by], [true, "key"], "a hub open before stays open");
            HubState.close();
        },
        "the pull: halfway down the frame, lit by the pointer on the frame, gone while open or an app asks": function () {
            root.fresh();
            bar.trayItems = [root.vpn];
            const pull = root.named("hubPull");
            t.eq(Math.round(pull.mapToItem(bar, 0, pull.height / 2).y), Math.round(bar.height / 2), "halfway down");
            t.eq(Math.round(pull.mapToItem(bar, pull.width / 2, 0).x), Math.round(bar.width - 7), "in the middle of the frame");
            t.wait(() => pull.opacity > 0.2 && pull.opacity < 0.3, "quiet at rest");
            root.touch(100);
            t.wait(() => pull.opacity > 0.7, "the pointer anywhere on the frame lights it");
            t.eq(root.opens, 0, "and opens nothing");
            root.clickFrame(100);
            t.wait(() => !pull.visible, "gone while the bar is open");
            HubState.close();
            root.away();
            t.wait(() => pull.visible);
            bar.trayItems = [root.chat, root.quiet, root.vpn];
            t.wait(() => !pull.visible, "the attention dot takes its place");
        },
        "Settings widens the frame by its pages, with the hub's column beside them and the cog lit": function () {
            HubState.close();
            t.wait(() => bar.rightWidth === bar.pad && slot.width === 0);
            slot.open = true;
            t.wait(() => bar.rightWidth === bar.pad + bar.sideWidth && slot.width === slot.openWidth);
            t.eq(HubState.isOpen, false, "the hub itself stays closed");
            t.eq(named("hubAction-settings").lit, true);
            t.eq(slot.x + slot.width, bar.width - bar.rightWidth, "the pages' room right beside the bar");
            const speed = Motion.speedFactor;
            Motion.setSpeed(1.4);
            slot.open = false;
            t.wait(Motion.settingsFoldWait / 2);
            t.eq([bar.rightWidth, slot.width], [bar.pad + bar.sideWidth, slot.openWidth], "both wait for the pages to fade first");
            t.wait(() => bar.rightWidth === bar.pad && slot.width === 0);
            Motion.setSpeed(speed);
        },
        "beside Settings a tool opens the hub, and its card shows once the frame has folded, already in place": function () {
            HubState.close();
            slot.open = true;
            t.wait(() => slot.grow === 1);
            const speed = Motion.speedFactor;
            Motion.setSpeed(1.4);
            const opened = root.opens;
            const menu = bar.menuCard;
            press("hubAction-screenshot");
            t.eq([HubState.isOpen, HubState.view, root.opens], [true, "screenshot", opened + 1], "the shell puts Settings away when the hub opens");
            t.eq(menu.shown, false, "not over Settings");
            slot.open = false;
            const xs = [];
            t.wait(() => { if (menu.opacity > 0.01) xs.push(Math.round(menu.x)); return slot.grow === 0 && menu.opacity === 1; });
            t.ok(xs.length > 0 && Math.max(...xs) - Math.min(...xs) <= 8, "only its own small slide: " + xs.join(","));
            t.eq(Math.round(menu.x + menu.width), Math.round(bar.width - bar.pad - bar.sideWidth - 10), "beside the bar");
            Motion.setSpeed(speed);
            HubState.close();
        }
    })
}
