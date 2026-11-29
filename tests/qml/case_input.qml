import QtQuick
import Quickshell
import "components"
import "components/settings"

ShellRoot {
    id: root
    property var themeData: ({})
    FloatingWindow {
        implicitWidth: 720
        implicitHeight: 1500
        Item {
            id: stage
            anchors.fill: parent
            InputPage { id: page; width: 560; height: 1450 }
            Harness { id: t; cases: root.cases }
        }
    }
    function calls(): var { return t.calls("python3").filter(c => c.includes("/settings.py set") || c.includes("/settings.py reset")); }
    function args(i): string { return calls()[i].replace(/.*settings\.py /, ""); }
    function idle(): void { t.wait(() => !UserSettings.saving); }
    function saved(): var { try { return JSON.parse(t.read(".config/dotfiles/settings.json")); } catch (e) { return null; } }
    function section(title): var {
        for (let i = t.textItem(page, title); i; i = i.parent)
            if (i.valueFace !== undefined) return i;
        throw new Error("no section " + title);
    }
    function slider(title): var { return t.find(section(title), i => i.chosen !== undefined && i.step !== undefined && i.dragging !== undefined)[0]; }
    function area(item): var { return t.find(item, i => t.isType(i, "QQuickMouseArea"))[0]; }
    function flip(title): void { t.click(area(section(title))); }
    function unfold(): var { return t.find(page, i => t.isType(i, "Unfold"))[0]; }
    // What `get` returns over the next `ms`, rounded.
    function frames(get, ms): var {
        const out = [], until = Date.now() + ms;
        while (Date.now() < until) { out.push(Math.round(get() * 100) / 100); t.wait(16); }
        return out;
    }
    function partway(values, full): int { return new Set(values.filter(v => v > full * 0.03 && v < full * 0.97)).size; }
    function picker(): var { return t.find(page, i => t.isType(i, "LayoutPicker"))[0] ?? null; }
    function list(): var { return t.find(picker(), i => t.isType(i, "QQuickListView"))[0]; }
    function search(text): void {
        const field = t.inputs(picker())[0];
        field.selectAll();
        t.input.keyClick(Qt.Key_Backspace);
        for (const ch of text) t.input.keyClick(ch);
    }
    property var cases: ({
        "shows the defaults and saves nothing on its own": function () {
            page.refresh();
            t.wait(() => UserSettings.ready && UserSettings.layouts.length > 100);
            t.eq(section("Mouse speed").value, "+0.2");
            t.eq(section("Mouse acceleration").on, true);
            t.eq(section("Natural scrolling").on, false);
            t.textItem(section("Keyboard layout"), "Portuguese (Brazil)");
            t.eq(section("Keyboard layout").code, "br");
            t.eq(UserSettings.changes("input"), 0);
            t.eq(calls(), []);
            t.eq(saved(), null);
        },
        "dragging the speed saves once, when let go": function () {
            const s = slider("Mouse speed"), a = area(s);
            t.input.mousePress(a, 7 + (a.width - 14) * 0.6, 14);
            for (const f of [0.7, 0.8, 0.9, 1.0]) t.input.mouseMove(a, 7 + (a.width - 14) * f, 14);
            t.eq(section("Mouse speed").value, "+1.0", "shown while dragging");
            t.wait(300);
            t.eq(calls(), [], "saved while dragging");
            t.input.mouseRelease(a, 7 + (a.width - 14) * 0.25, 14);
            idle();
            t.eq(calls().length, 1);
            t.eq(saved().mouse_speed, UserSettings.values.mouse_speed);
            t.eq(section("Mouse speed").value, page.signed(saved().mouse_speed));
        },
        "the slider snaps and stays in range": function () {
            const s = slider("Mouse speed");
            t.eq([s.snap(0.34), s.snap(-0.26), s.snap(5), s.snap(-5), s.snap(0.04)], [0.3, -0.3, 1, -1, 0]);
            t.eq([slider("Key repeat speed").snap(33), slider("Key repeat delay").snap(1200)], [35, 1000]);
        },
        "the fill starts at zero for a speed, at the left for the others": function () {
            const fill = title => {
                const s = slider(title), bar = t.find(s, i => t.isType(i, "QQuickRectangle") && i.height === 4 && i.parent !== s)[0];
                return [Math.round(bar.x), Math.round(bar.x + bar.width), Math.round(s.width)];
            };
            const before = UserSettings.values;
            UserSettings.values = Object.assign({}, before, { mouse_speed: 1, repeat_rate: 80 });
            let [a, b, w] = fill("Mouse speed");
            t.eq([a, b], [Math.round(w / 2), w - 8]);
            t.eq(fill("Key repeat speed").slice(0, 2), [0, w - 8]);
            UserSettings.values = Object.assign({}, before, { mouse_speed: -1 });
            [a, b, w] = fill("Mouse speed");
            t.eq([a, b], [8, Math.round(w / 2)]);
            UserSettings.values = before;
        },
        "a click without a change saves nothing": function () {
            const s = slider("Key repeat delay"), a = area(s), n = calls().length;
            t.input.mouseClick(a, 7 + (a.width - 14) * (600 - 150) / 850, 14);
            t.wait(150);
            t.eq(calls().length, n);
        },
        "mouse acceleration turns off and on": function () {
            flip("Mouse acceleration");
            t.eq(section("Mouse acceleration").on, false, "shown at once");
            idle();
            t.eq(saved().mouse_accel, false);
            t.ok(t.read(".config/dotfiles/niri.kdl").includes('accel-profile "flat"'), "niri configuration");
            flip("Mouse acceleration");
            idle();
            t.eq(saved().mouse_accel, undefined);
        },
        "every switch and choice saves its own setting": function () {
            for (const [title, key] of [["Natural scrolling", "mouse_natural"], ["Num Lock at startup", "numlock"]]) {
                const before = UserSettings.values[key];
                flip(title);
                idle();
                t.eq(saved()[key], !before, key);
            }
            t.clickText(page, "Escape");
            idle();
            t.eq(saved().caps, "escape");
            t.ok(t.read(".config/dotfiles/niri.kdl").includes('layout "br"'), "keeps the system layout");
            for (const [title, key] of [["Key repeat delay", "repeat_delay"], ["Key repeat speed", "repeat_rate"]]) {
                const a = area(slider(title));
                t.input.mouseClick(a, 7, 14);
                idle();
                t.eq(saved()[key], slider(title).from, key);
            }
        },
        "changes made while saving are saved next, together": function () {
            const n = calls().length;
            UserSettings.set("mouse_speed", 0.9);
            UserSettings.set("mouse_speed", 0.8);
            UserSettings.set("repeat_rate", 40);
            t.eq(UserSettings.values.mouse_speed, 0.8, "shown at once");
            idle();
            t.eq([saved().mouse_speed, saved().repeat_rate], [0.8, 40]);
            t.eq(calls().length, n + 2);
            t.eq(args(n), "set mouse_speed=0.9");
            t.eq(args(n + 1), "set mouse_speed=0.8 repeat_rate=40");
            t.eq(UserSettings.values.mouse_speed, 0.8, "never jumps back");
        },
        "the layout list opens on the current layout": function () {
            const sec = section("Keyboard layout");
            t.eq(picker(), null, "closed at first");
            t.eq(sec.current, "");
            t.textItem(sec, "System default");
            t.clickText(sec, "Portuguese (Brazil)");
            t.ok(picker(), "open");
            t.eq(list().currentIndex, 0);
            t.eq(picker().rows[0].name, "System default");
            t.ok(picker().rows.length > 50, "languages to browse");
            t.ok(!picker().rows.some(r => r.id.includes(":")), "no variants while browsing");
            t.ok(t.inputs(picker())[0].activeFocus, "ready to type");
            UserSettings.values = Object.assign({}, UserSettings.values, { layout: "us" });
            sec.open = false;
            sec.show();
            t.eq(picker().rows[list().currentIndex].id, "us");
            UserSettings.values = Object.assign({}, UserSettings.values, { layout: "" });
            sec.open = false;
            t.eq(picker(), null);
        },
        "searching finds codes, names and variants": function () {
            section("Keyboard layout").show();
            search("br");
            t.eq(picker().rows[0].id, "br", "the code comes first");
            search("portug");
            t.eq(picker().rows[0].id, "pt", "then names that start with it");
            search("dead brazil");
            t.ok(picker().rows.some(r => r.id === "br:nodeadkeys"));
            t.ok(picker().rows.every(r => /dead/i.test(r.name) && /brazil/i.test(r.name)), "every word counts");
            search("qqqq");
            t.textItem(page, "No layout matches “qqqq”");
            t.input.keyClick(Qt.Key_Return);
            t.ok(picker(), "Enter on nothing does nothing");
            search("");
        },
        "the list can be used from the keyboard": function () {
            const n = calls().length;
            t.eq(list().currentIndex, 0);
            t.input.keyClick(Qt.Key_Up);
            t.eq(list().currentIndex, 0);
            for (let i = 0; i < 12; i++) t.input.keyClick(Qt.Key_Down);
            t.eq(list().currentIndex, 12);
            t.wait(100);
            t.ok(list().contentY > 0 && list().contentY <= 12 * 34, "scrolls along");
            t.input.keyClick(Qt.Key_Escape);
            t.eq(picker(), null, "Escape closes it");
            t.eq(calls().length, n, "and saves nothing");
            section("Keyboard layout").show();
            t.eq(list().currentIndex, 0, "starts over");
            search("dvorak brazil");
            t.input.keyClick(Qt.Key_Return);
            idle();
            t.eq(saved().layout, "br:dvorak");
            t.eq(picker(), null);
        },
        "after a change the keys can be tried, and it can be undone": function () {
            const sec = section("Keyboard layout");
            t.textItem(sec, "Portuguese (Brazil, Dvorak)");
            t.eq(t.find(sec, i => i.text === "System default").length, 0, "no longer the system's");
            t.textItem(sec, "Try it");
            t.ok(t.inputs(sec)[0].activeFocus, "ready to type");
            t.clickText(sec, "Undo");
            idle();
            t.eq(saved().layout, undefined);
            t.eq(t.find(sec, i => i.text === "Try it").length, 0);
            sec.show();
            search("dead brazil");
            t.clickText(picker(), "Portuguese (Brazil, no dead keys)");
            idle();
            t.eq(saved().layout, "br:nodeadkeys");
            sec.show();
            t.eq(picker().rows[list().currentIndex].id, "br:nodeadkeys", "a chosen variant is listed");
            search("system");
            t.clickText(picker(), "System default");
            idle();
            t.eq(saved().layout, undefined);
            page.refresh();
            t.eq(t.find(sec, i => i.text === "Try it").length, 0, "gone when Settings opens again");
        },
        "results that start with the search come first": function () {
            section("Keyboard layout").show();
            let mixed = 0;
            for (const word of ["english", "french", "la", "in"]) {
                search(word);
                const starts = picker().rows.map(r => r.name.toLowerCase().startsWith(word));
                t.eq(starts, starts.slice().sort((x, y) => y - x), word);
                if (starts.includes(true) && starts.includes(false)) mixed++;
            }
            t.ok(mixed > 0, "some search has both kinds");
        },
        "typing starts again from the first result, opening with no search": function () {
            search("e");
            for (let i = 0; i < 4; i++) t.input.keyClick(Qt.Key_Down);
            t.eq(list().currentIndex, 4);
            t.input.keyClick("n");
            t.eq(list().currentIndex, 0);
            section("Keyboard layout").open = false;
            section("Keyboard layout").show();
            t.eq(t.inputs(picker())[0].text, "");
            t.input.keyClick(Qt.Key_Escape);
        },
        "undo goes back to the layout before, not to the system's": function () {
            const sec = section("Keyboard layout");
            UserSettings.set("layout", "us");
            idle();
            sec.pick("br:dvorak");
            idle();
            sec.pick("br:dvorak");
            t.textItem(sec, "Try it");
            t.clickText(sec, "Undo");
            idle();
            t.eq(saved().layout, "us");
            UserSettings.set("layout", "");
            idle();
            page.refresh();
        },
        "a refused layout leaves nothing to try": function () {
            const sec = section("Keyboard layout");
            t.run("touch", t.home + "/settings.fail");
            t.wait(100);
            sec.pick("us");
            t.wait(() => page.statusMessage !== "");
            t.wait(() => sec.current === "");
            t.eq(t.find(sec, i => i.text === "Try it").length, 0);
            t.run("rm", t.home + "/settings.fail");
            t.wait(100);
            page.refresh();
        },
        "choosing the same layout changes nothing": function () {
            const sec = section("Keyboard layout"), n = calls().length;
            sec.show();
            search("system");
            t.clickText(picker(), "System default");
            t.eq(picker(), null);
            t.eq(calls().length, n);
            t.eq(t.find(sec, i => i.text === "Try it").length, 0);
        },
        "opening the list near the bottom scrolls it into view": function () {
            page.height = 340;
            t.wait(50);
            const sec = section("Keyboard layout");
            page.flickable.contentY = 0;
            sec.show();
            t.wait(100);
            const bottom = picker().mapToItem(page.flickable, 0, picker().height).y;
            t.ok(bottom <= page.flickable.height + 1 || sec.y === page.flickable.contentY, "list ends at " + bottom);
            t.ok(page.flickable.contentY > 0, "scrolled");
            sec.open = false;
            page.height = 1450;
        },
        "scrolled to the end, the last row keeps clear of the footer": function () {
            page.height = 340;
            t.wait(50);
            const view = page.flickable;
            view.contentY = view.contentHeight + view.bottomMargin - view.height;
            view.returnToBounds();
            t.wait(50);
            const last = section("Num Lock at startup");
            t.eq(Math.round(view.height - last.mapToItem(view, 0, last.height).y), 20);
            view.contentY = 0;
            page.height = 1450;
        },
        "a refused change goes back and says why": function () {
            const before = UserSettings.values.mouse_speed;
            t.run("touch", t.home + "/settings.fail");
            t.wait(100);
            UserSettings.set("mouse_speed", -1);
            t.wait(() => page.statusMessage !== "");
            t.eq(page.statusMessage, "Error: niri rejects the new configuration");
            t.wait(() => UserSettings.values.mouse_speed === before);
            t.run("rm", t.home + "/settings.fail");
            t.wait(100);
            UserSettings.set("mouse_speed", 0.5);
            idle();
            t.eq(page.statusMessage, "", "cleared by the next change");
            t.eq(saved().mouse_speed, 0.5);
        },
        "touchpad settings only with a touchpad": function () {
            const titles = ["Touchpad speed", "Tap to click", "Touchpad natural scrolling", "Off while typing"];
            UserSettings.hasTouchpad = false;
            t.wait(50);
            t.eq(t.find(page, i => titles.includes(i.text)).length, 0);
            UserSettings.hasTouchpad = true;
            t.wait(50);
            for (const [title, key] of [["Tap to click", "touchpad_tap"], ["Touchpad natural scrolling", "touchpad_natural"], ["Off while typing", "touchpad_dwt"]]) {
                const before = UserSettings.values[key];
                flip(title);
                idle();
                t.eq(saved()[key], !before, key);
            }
            UserSettings.set("touchpad_speed", 0.4);
            idle();
            t.eq(section("Touchpad speed").value, "+0.4");
        },
        "with animations on, the layout list unfolds and folds": function () {
            const sec = section("Keyboard layout");
            Motion.setSpeed(1.4);
            const full = () => picker().height + 8;
            t.clickText(sec, "Portuguese (Brazil)");
            t.ok(t.inputs(picker())[0].activeFocus, "ready to type before it has opened");
            const heights = frames(() => unfold().height, 500);
            t.ok(partway(heights, full()) >= 4, "unfolds in steps: " + heights);
            t.eq(unfold().height, full());
            t.input.keyClick(Qt.Key_Escape);
            t.ok(!t.inputs(picker())[0].activeFocus, "lets go of the keys at once");
            const u = unfold(), open = full();
            t.ok(partway(frames(() => u.height, 500), open) >= 4, "folds in steps");
            t.eq(picker(), null);
        },
        "with animations on, the highlight glides and the pointer moves it": function () {
            section("Keyboard layout").show();
            t.wait(500);
            const y = () => list().highlightItem.y;
            t.eq(y(), 0);
            t.input.keyClick(Qt.Key_Down);
            t.ok(frames(y, 400).some(v => v > 0 && v < 34), "glides");
            t.eq(y(), 34);
            t.input.mouseMove(list(), 60, 34 * 3 + 10);
            t.input.mouseMove(list(), 64, 34 * 3 + 12);
            t.eq(list().currentIndex, 3);
            t.wait(300);
            t.input.keyClick(Qt.Key_Escape);
            t.wait(500);
        },
        "with animations on, a new value glides the knob, dragging doesn't lag": function () {
            UserSettings.set("mouse_speed", -1);
            idle();
            t.wait(500);
            const s = slider("Mouse speed"), knob = t.find(s, i => t.isType(i, "QQuickRectangle") && i.width === 16)[0], a = area(s);
            t.eq(Math.round(knob.x), 0);
            UserSettings.set("mouse_speed", 1);
            t.ok(partway(frames(() => knob.x, 500), s.width - 16) >= 4, "glides");
            t.input.mousePress(a, a.width - 8, 14);
            t.input.mouseMove(a, a.width / 2, 14);
            t.eq(Math.round(knob.x + 8), Math.round(a.width / 2), "follows the mouse at once");
            t.input.mouseMove(a, 8, 14);
            t.input.mouseRelease(a, 8, 14);
            const after = frames(() => knob.x, 300);
            t.ok(after.every(x => x < 1), "stays where it was let go: " + after);
            idle();
        },
        "with animations on, the reset question crossfades": function () {
            const button = t.textItem(page, "Restore defaults");
            t.clickText(page, "Restore defaults");
            const question = () => t.find(page, i => i.text === "Restore every mouse, keyboard and touchpad setting?")[0];
            const overlaps = [];
            const seen = frames(() => {
                const o = question()?.parent.opacity ?? 0;
                overlaps.push(Math.min(o, button.parent.opacity));
                return o;
            }, 500);
            t.ok(overlaps.every(o => o < 0.2), "the two never show together: " + overlaps);
            t.ok(seen.some(o => o > 0.05 && o < 0.95), "fades in: " + seen);
            t.eq(question().parent.opacity, 1);
            const left = i => i.mapToItem(page, 0, 0).x;
            const cancel = t.textItem(page, "Cancel");
            t.eq(left(cancel) + cancel.width, left(button) + button.width, "Cancel ends where the button did");
            t.clickText(page, "Cancel");
            t.wait(500);
            t.eq(question(), undefined);
            Motion.setSpeed(0);
        },
        "restoring defaults asks first": function () {
            t.clickText(page, "Restore defaults");
            t.clickText(page, "Cancel");
            t.wait(100);
            t.eq(args(calls().length - 1).startsWith("set"), true);
            t.eq(UserSettings.changes("input") > 0, true);
            t.clickText(page, "Restore defaults");
            page.refresh();
            t.eq(t.find(page, i => i.text === "Cancel").length, 0, "reopening drops the question");
            t.clickText(page, "Restore defaults");
            t.clickText(page, "Restore");
            idle();
            t.eq(args(calls().length - 1), "reset input");
            t.eq(UserSettings.changes("input"), 0);
            t.eq(saved(), {});
        }
    })
}
