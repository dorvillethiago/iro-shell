import QtQuick
import Quickshell
import "components"
import "components/settings"

ShellRoot {
    id: root
    property var themeData: ({})
    FloatingWindow {
        implicitWidth: 720
        implicitHeight: 900
        Item {
            id: stage
            anchors.fill: parent
            WindowsPage { id: page; width: 560; height: 850 }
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
    function area(item): var { return t.find(item, i => t.isType(i, "QQuickMouseArea"))[0]; }
    function preview(): var { return t.find(page, i => t.isType(i, "LayoutPreview"))[0]; }
    function show(gaps, width, center): var {
        UserSettings.values = Object.assign({}, UserSettings.values, { gaps: gaps, column_width: width, center: center });
        t.wait(30);
        const p = preview(), all = t.find(p, i => i.focused !== undefined && i.index !== undefined).sort((a, b) => a.index - b.index);
        return { w: all[0].parent.width, h: all[0].parent.height, gap: gaps * all[0].parent.width / 1920, win: all };
    }
    function near(got, want, what): void { t.ok(Math.abs(got - want) < 0.6, what + ": expected " + want + ", got " + got); }
    property var cases: ({
        "shows the defaults and saves nothing on its own": function () {
            page.refresh();
            t.wait(() => UserSettings.ready);
            t.eq(section("Gaps").value, "16 px");
            t.eq(section("New window width").current, "half");
            t.eq(section("Center the focused window").current, "never");
            t.eq(section("Center a window that is alone").on, true);
            t.eq([section("Focus follows the pointer").on, section("Pointer follows the focus").on], [false, false]);
            t.eq(calls(), []);
            t.textItem(page, "Everything is at its default");
        },
        "every control saves its own setting": function () {
            for (const [label, key, value] of [["Third", "column_width", "third"], ["Two thirds", "column_width", "two-thirds"], ["Full", "column_width", "full"],
                                               ["When it doesn't fit", "center", "on-overflow"], ["Always", "center", "always"]]) {
                t.clickText(page, label);
                idle();
                t.eq(saved()[key], value, label);
            }
            for (const [title, key] of [["Focus follows the pointer", "focus_follows"], ["Pointer follows the focus", "pointer_follows"]]) {
                t.click(area(section(title)));
                idle();
                t.eq(saved()[key], true, key);
            }
            t.input.mouseClick(area(section("Gaps")), 8, 14);
            idle();
            t.eq(saved().gaps, 0);
            t.textItem(page, "5 settings changed from the defaults");
        },
        "the preview follows the gap slider while it is dragged": function () {
            const a = area(section("Gaps")), n = calls().length;
            t.input.mousePress(a, a.width / 2, 14);
            t.input.mouseMove(a, a.width - 8, 14);
            t.eq(preview().gaps, 48);
            t.eq(calls().length, n, "nothing saved yet");
            t.input.mouseMove(a, 8, 14);
            t.input.mouseRelease(a, 8, 14);
            idle();
        },
        "preview: two halves fill the screen, gaps included": function () {
            const s = show(16, "half", "never"), [a, b] = s.win;
            near(a.x, s.gap, "left gap");
            near(b.x - (a.x + a.width), s.gap, "gap between");
            near(s.w - (b.x + b.width), s.gap, "right gap");
            near(a.y, s.gap, "top gap");
            near(s.h - (a.y + a.height), s.gap, "bottom gap");
            t.eq(s.win.map(w => w.focused), [false, true, false]);
        },
        "preview: without gaps windows touch": function () {
            const s = show(0, "third", "never"), [a, b, c] = s.win;
            near(a.x, 0, "left");
            near(b.x, a.x + a.width, "touch");
            near(c.x + c.width, s.w, "three thirds fill the screen");
        },
        "preview: a focused window that doesn't fit is scrolled to, or centered": function () {
            let s = show(16, "two-thirds", "never");
            near(s.win[1].x + s.win[1].width, s.w - s.gap, "never: just fully visible");
            s = show(16, "two-thirds", "on-overflow");
            near(s.win[1].x + s.win[1].width / 2, s.w / 2, "when it doesn't fit: centered");
            s = show(16, "half", "on-overflow");
            near(s.win[0].x, s.gap, "when it fits: left alone");
            s = show(16, "half", "always");
            near(s.win[1].x + s.win[1].width / 2, s.w / 2, "always: centered");
            s = show(16, "full", "never");
            near(s.win[1].x, s.gap, "full: left");
            near(s.win[1].width, s.w - 2 * s.gap, "full: width");
        },
        "preview: changes are animated": function () {
            show(16, "half", "never");
            t.wait(50);
            Motion.setSpeed(1.4);
            const w = t.find(preview(), i => i.focused === true)[0], from = w.x;
            UserSettings.values = Object.assign({}, UserSettings.values, { center: "always" });
            const seen = new Set();
            for (let i = 0; i < 30; i++) { t.wait(16); seen.add(Math.round(w.x)); }
            Motion.setSpeed(0);
            t.ok(seen.size > 4 && w.x !== from, "moves in steps: " + Array.from(seen));
        },
        "restoring asks first and leaves the other pages alone": function () {
            page.refresh();
            t.wait(300);
            UserSettings.set("mouse_speed", 0.7);
            idle();
            t.clickText(page, "Restore defaults");
            t.textItem(page, "Restore every window setting?");
            t.clickText(page, "Cancel");
            t.clickText(page, "Restore defaults");
            t.clickText(page, "Restore");
            idle();
            t.eq(args(calls().length - 1), "reset windows");
            t.eq(saved(), { mouse_speed: 0.7 });
            t.eq([UserSettings.changes("windows"), UserSettings.changes("input")], [0, 1]);
        },
        "reopening drops the question": function () {
            UserSettings.set("gaps", 4);
            idle();
            t.clickText(page, "Restore defaults");
            page.refresh();
            t.eq(t.find(page, i => i.text === "Cancel").length, 0);
        },
        "a window alone can be left at the left edge": function () {
            UserSettings.reset("windows");
            idle();
            t.click(area(section("Center a window that is alone")));
            idle();
            t.eq(saved().center_single, false);
            t.eq(section("Center a window that is alone").on, false);
            t.eq(UserSettings.changes("windows"), 1);
        }
    })
}
