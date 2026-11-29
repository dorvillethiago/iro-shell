import QtQuick
import Quickshell
import "components"

ShellRoot {
    id: root
    PowerDialog { id: dialog; themeData: ({ accent: "#00ffd0", urgent: "#ff0055" }) }
    FloatingWindow {
        implicitWidth: 300
        implicitHeight: 200
        Harness { id: t; cases: root.cases }
    }
    readonly property var none: ({ lock: 0, logout: 0, restart: 0, shutdown: 0 })
    function did(): var {
        return { lock: t.calls("lock").length, logout: t.calls("niri msg action quit").length,
                 restart: t.calls("systemctl reboot").length, shutdown: t.calls("systemctl poweroff").length };
    }
    function tile(id): var { return t.find(dialog.contentItem, i => i.modelData?.id === id && i.clicked !== undefined)[0]; }
    function area(id): var { return t.find(tile(id), i => t.isType(i, "QQuickMouseArea"))[0]; }
    function said(text): bool { return t.find(dialog.contentItem, i => i.text !== undefined && String(i.text).includes(text)).length > 0; }
    function open(): void { dialog.open(Quickshell.screens[0]); t.wait(80); }
    function press(id): void { t.click(area(id)); t.wait(30); }
    property var cases: ({
        "is closed at first, opens on Lock": function () {
            t.eq([dialog.isOpen, dialog.visible], [false, false]);
            root.open();
            t.eq([dialog.visible, dialog.selected, dialog.armed], [true, 0, ""]);
            t.eq(["Lock", "Log Out", "Restart", "Shut Down"].filter(x => !said(x)), []);
            t.eq(t.find(dialog.contentItem, i => i.modelData !== undefined && i.clicked !== undefined).length, 4);
        },
        "arrows and tab move, and stop at the ends": function () {
            const at = key => { t.input.keyClick(key); return dialog.selected; };
            t.eq([Qt.Key_Left, Qt.Key_Right, Qt.Key_Right, Qt.Key_Tab, Qt.Key_Right, Qt.Key_Left].map(at), [0, 1, 2, 3, 3, 2]);
        },
        "escape closes it": function () {
            t.input.keyClick(Qt.Key_Escape);
            t.wait(50);
            t.eq([dialog.isOpen, dialog.visible], [false, false]);
            root.open();
            t.eq(dialog.selected, 0, "opens on Lock again");
        },
        "clicking outside closes it, beside a tile doesn't": function () {
            const scrim = t.find(dialog.contentItem, i => t.isType(i, "Scrim"))[0];
            t.eq(scrim.dim, 0.4);
            const first = tile("lock").mapToItem(scrim, 0, 0);
            t.input.mouseClick(scrim, first.x - 6, first.y - 6);
            t.wait(50);
            t.eq(dialog.isOpen, true);
            t.input.mouseClick(scrim, 5, 5);
            t.wait(50);
            t.eq(dialog.isOpen, false);
            t.eq(root.did(), root.none);
        },
        "lock happens at once, and closes it": function () {
            root.open();
            t.input.keyClick(Qt.Key_Return);
            t.wait(() => root.did().lock === 1);
            t.eq([dialog.isOpen, root.did()], [false, Object.assign({}, root.none, { lock: 1 })]);
            t.eq(t.calls("lock")[0].trim(), "lock", "with the fade");
        },
        "L locks, whatever is selected": function () {
            root.open();
            t.input.keyClick(Qt.Key_Right);
            t.input.keyClick("l");
            t.wait(() => root.did().lock === 2);
            t.eq(dialog.isOpen, false);
        },
        "a click on a tile that can lose work only asks": function () {
            const before = root.did();
            for (const [id, asks] of [["logout", "log out"], ["restart", "restart"], ["shutdown", "shut down"]]) {
                root.open();
                root.press(id);
                t.eq([dialog.isOpen, dialog.armed], [true, id]);
                t.ok(said("Choose it again to " + asks), id);
                t.ok(said("Unsaved work will be lost"));
                dialog.close();
            }
            t.wait(200);
            t.eq(root.did(), before);
        },
        "a double-click does nothing more": function () {
            const before = root.did();
            for (const id of ["logout", "restart", "shutdown"]) {
                root.open();
                t.click(area(id));
                t.click(area(id));
                t.click(area(id));
                t.eq([dialog.isOpen, dialog.armed], [true, id]);
                dialog.close();
            }
            t.wait(200);
            t.eq(root.did(), before);
        },
        "asked and answered, each runs its own command, once": function () {
            for (const id of ["logout", "restart", "shutdown"]) {
                const before = root.did();
                root.open();
                root.press(id);
                t.wait(550);
                root.press(id);
                t.eq(dialog.isOpen, false);
                t.wait(() => root.did()[id] === before[id] + 1);
                t.wait(150);
                t.eq(root.did(), Object.assign({}, before, { [id]: before[id] + 1 }));
            }
            t.eq(t.calls("niri msg action quit"), ["niri msg action quit --skip-confirmation"]);
        },
        "its letters ask too, and answer": function () {
            for (const [key, id] of [["o", "logout"], ["r", "restart"], ["s", "shutdown"]]) {
                const before = root.did();
                root.open();
                t.input.keyClick(key);
                t.eq(dialog.armed, id);
                t.wait(550);
                t.eq(root.did(), before);
                t.input.keyClick(key);
                t.wait(() => root.did()[id] === before[id] + 1);
            }
        },
        "going elsewhere takes the question back": function () {
            const before = root.did();
            root.open();
            root.press("shutdown");
            t.input.keyClick(Qt.Key_Left);
            t.eq([dialog.selected, dialog.armed], [2, ""]);
            t.wait(550);
            root.press("shutdown");
            t.eq(dialog.armed, "shutdown", "asks again");
            t.wait(550);
            t.input.mouseMove(area("restart"), 40, 40);
            t.input.mouseMove(area("restart"), 44, 44);
            t.eq([dialog.selected, dialog.armed], [2, ""]);
            root.press("restart");
            t.wait(550);
            root.press("shutdown");
            t.eq(dialog.armed, "shutdown", "one tile's answer isn't another's");
            dialog.close();
            root.open();
            t.eq(dialog.armed, "", "nor does it survive closing");
            t.wait(100);
            t.eq(root.did(), before);
        },
        "the question times out": function () {
            root.press("restart");
            t.eq(dialog.armed, "restart");
            const timer = Array.from(dialog.data).find(x => x.interval === 6000);
            t.ok(timer && timer.running, "a timer");
            timer.interval = 200;
            t.wait(350);
            t.eq(dialog.armed, "");
            timer.interval = 6000;
            dialog.close();
        },
        "a closed dialog does nothing": function () {
            const before = root.did();
            for (let i = 0; i < 4; i++) dialog.choose(i);
            dialog.armed = "shutdown";
            dialog.choose(3);
            dialog.armed = "";
            t.wait(200);
            t.eq(root.did(), before);
        },
        "moving the pointer selects, and colors warn": function () {
            root.open();
            t.input.mouseMove(area("restart"), 40, 40);
            t.input.mouseMove(area("restart"), 44, 44);
            t.eq(dialog.selected, 2);
            t.eq([String(tile("restart").ink), String(tile("lock").ink === tile("restart").ink)], ["#00ffd0", "false"]);
            root.press("restart");
            t.eq(String(tile("restart").ink), "#ff0055");
            dialog.close();
        },
        "with animations on, it fades and the highlight glides": function () {
            Motion.setSpeed(1.4);
            const seen = (get, ms) => { const out = new Set(), end = Date.now() + ms; while (Date.now() < end) { out.add(Math.round(get() * 50)); t.wait(16); } return out.size; };
            const scrim = t.find(dialog.contentItem, () => true).length ? Array.from(dialog.contentItem.children).find(i => t.isType(i, "Scrim")) : null;
            dialog.open(Quickshell.screens[0]);
            const s = scrim ?? Array.from(dialog.contentItem.children).find(i => t.isType(i, "Scrim"));
            t.ok(seen(() => s.opacity, 500) > 4, "fades in");
            const light = t.find(dialog.contentItem, i => i.tone !== undefined)[0], from = light.x;
            t.input.keyClick(Qt.Key_Right);
            t.ok(seen(() => light.x, 500) > 4 && light.x - from === 156, "glides to the next tile");
            dialog.close();
            t.eq(dialog.visible, true, "still there while it fades out");
            t.ok(seen(() => s.opacity, 500) > 4, "fades out");
            t.eq(dialog.visible, false);
            Motion.setSpeed(0);
        }
    })
}
