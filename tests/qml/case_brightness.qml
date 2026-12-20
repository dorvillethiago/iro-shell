import QtQuick
import Quickshell
import "components"
import "components/pages"
import "components/settings"

// The shell is reloaded once before the cases run: what it keeps has to come through that.
ShellRoot {
    id: root
    property var themeData: ({})
    readonly property string screenName: Quickshell.screens[0].name
    readonly property var both: [{ name: "HDMI-A-1", model: "One" }, { name: "DP-2", model: "Two" }, { name: "DP-3", model: "" }]
    readonly property string listed: '[{"id":"ddc:4:100","output":"HDMI-A-1","value":40}]'

    function sent(): var {
        return t.calls("python3").filter(c => c.includes("brightness.py set")).map(c => c.split(" set ")[1]);
    }
    function idle(): void {
        t.wait(() => BrightnessState.looked && !BrightnessState.looking && !BrightnessState.saving && !BrightnessState.again);
    }
    function look(): void {
        t.wait(50);
        BrightnessState.refresh();
        root.idle();
    }
    function listing(text: string): void {
        t.run("sh", "-c", "printf %s '" + text + "' > $HOME/b.new && mv $HOME/b.new $HOME/brightness.json");
        t.wait(150);
    }
    function row(output: string): var { return BrightnessState.screenOf(output); }

    PersistentProperties {
        id: run
        reloadableId: "run"
        property bool started: false
        onReloaded: if (started) again.active = true
    }
    Timer {
        interval: 1500
        running: true
        onTriggered: {
            if (run.started) return;
            BrightnessState.outputs = root.both;
            BrightnessState.set("DP-2", 55);
            run.started = true;
            Quickshell.reload(false);
        }
    }

    FloatingWindow {
        id: win
        implicitWidth: 600
        implicitHeight: 700
        PagePopover {
            id: pop
            visible: false
            BrightnessPage { host: pop.host }
        }
        ActionCluster { id: bar; x: 400; output: "DP-2" }
    }
    DimOverlay { id: overlay; screenTarget: Quickshell.screens[0] }
    readonly property var t: again.item
    Loader {
        id: again
        active: false
        parent: win.contentItem
        sourceComponent: Harness { cases: root.testCases }
    }

    property var testCases: ({
        "dim levels come through a reload": function () {
            BrightnessState.outputs = root.both;
            root.idle();
            t.eq(BrightnessState.dimOf("DP-2").toFixed(2), "0.45");
            t.eq(BrightnessState.screens.map(s => [s.name, s.value, s.dims]), [["One", 40, false], ["Two", 55, true], ["DP-3", 100, true]]);
        },
        "dragging a slider sets the value, and neither end can be passed": function () {
            pop.open();
            root.idle();
            t.wait(50);
            const sliders = t.find(win.contentItem, i => i.objectName === "levelPill");
            t.eq(sliders.length, 3);
            const drag = (level, x) => {
                const s = t.find(level, i => t.isType(i, "QQuickMouseArea"))[0];
                t.input.mousePress(s, s.width / 2, s.height / 2);
                for (const f of [0.4, 0.6, 0.8]) t.input.mouseMove(s, s.width * f, s.height / 2);
                t.input.mouseMove(s, x, s.height / 2);
                t.input.mouseRelease(s, x, s.height / 2);
            };
            drag(sliders[1], -200);
            t.eq([root.row("DP-2").value, sliders[1].value], [20, 20]);
            drag(sliders[1], 2000);
            t.eq(root.row("DP-2").value, 100);
            drag(sliders[0], -200);
            t.eq(root.row("HDMI-A-1").value, 5);
            root.idle();
            t.eq(root.sent().pop(), "ddc:4:100 5", "the last value arrives");
            t.eq([BrightnessState.error, root.row("HDMI-A-1").value], ["", 5], "it was accepted");
            t.ok(sliders[0] === t.find(win.contentItem, i => i.objectName === "levelPill")[0], "the level wasn't rebuilt");
        },
        "no caller can go past the limits": function () {
            BrightnessState.set("DP-2", -50);
            BrightnessState.set("HDMI-A-1", -50);
            t.eq([root.row("DP-2").value, root.row("HDMI-A-1").value], [20, 5]);
            BrightnessState.set("DP-2", 500);
            BrightnessState.set("HDMI-A-1", 500);
            t.eq([root.row("DP-2").value, root.row("HDMI-A-1").value], [100, 100]);
            BrightnessState.set("HDMI-A-1", 5);
            root.idle();
        },
        "scrolling on the icon changes that screen, and a click asks for the popover": function () {
            let asked = 0;
            bar.brightnessRequested.connect(() => asked++);
            BrightnessState.set("DP-2", 50);
            t.wait(50);
            const glyph = t.textItem(bar, BrightnessState.glyph("DP-2"));
            const area = Array.from(glyph.parent.children).find(c => t.isType(c, "QQuickMouseArea"));
            t.input.mouseWheel(area, 5, 5, 0, 120);
            t.eq(root.row("DP-2").value, 55);
            t.input.mouseWheel(area, 5, 5, 0, -120);
            t.input.mouseWheel(area, 5, 5, 0, -120);
            t.eq(root.row("DP-2").value, 45);
            t.input.mouseWheel(area, 5, 5, 120, 0);
            t.eq([root.row("DP-2").value, root.row("HDMI-A-1").value], [45, 5]);
            t.click(area);
            t.eq(asked, 1);
        },
        "a screen keeps its dim level while it is unplugged": function () {
            BrightnessState.outputs = root.both.slice(0, 1);
            root.idle();
            t.eq([BrightnessState.screens.length, root.row("DP-2")], [1, null]);
            BrightnessState.set("DP-2", 80);   // not there
            BrightnessState.outputs = root.both;
            root.idle();
            t.eq(root.row("DP-2").value, 45);
        },
        "a screen that starts to answer is no longer dimmed, and the other way around": function () {
            root.listing('[{"id":"ddc:6:100","output":"DP-2","value":70}]');
            root.look();
            t.eq([root.row("DP-2").dims, root.row("DP-2").value, BrightnessState.dimOf("DP-2")], [false, 70, 0]);
            t.eq(root.row("HDMI-A-1").dims, true);
            root.listing(root.listed);
            root.look();
            t.eq([root.row("DP-2").dims, root.row("DP-2").value, root.row("HDMI-A-1").value], [true, 45, 40]);
        },
        "a list that can't be read keeps what is known, and says so": function () {
            for (const bad of ["", "Traceback", "[{"]) {
                root.listing(bad);
                BrightnessState.error = "";
                root.look();
                t.eq([bad, BrightnessState.error, root.row("HDMI-A-1").value], [bad, "The screens couldn't be read.", 40]);
            }
            root.listing(root.listed);
            pop.open();
            t.eq(BrightnessState.error, "", "opening starts afresh");
            root.idle();
        },
        "a change made while looking is sent at once, and the old value doesn't come back": function () {
            t.run("touch", t.home + "/brightness.slow");
            t.wait(100);
            BrightnessState.refresh();
            t.wait(200);
            const before = root.sent().length;
            BrightnessState.set("HDMI-A-1", 90);
            t.wait(() => root.sent().length === before + 1);
            t.ok(BrightnessState.looking, "still looking");
            t.wait(() => !BrightnessState.looking);
            t.eq(root.row("HDMI-A-1").value, 90);
            t.run("rm", t.home + "/brightness.slow");
            root.idle();
        },
        "two screens changed at once both get their last value": function () {
            root.listing('[{"id":"ddc:4:100","output":"HDMI-A-1","value":40},{"id":"ddc:6:100","output":"DP-2","value":70}]');
            root.look();
            for (const v of [30, 31, 32]) {
                BrightnessState.set("HDMI-A-1", v);
                BrightnessState.set("DP-2", v + 10);
            }
            root.idle();
            const last = id => root.sent().filter(c => c.startsWith(id)).pop();
            t.eq([last("ddc:4"), last("ddc:6")], ["ddc:4:100 32", "ddc:6:100 42"]);
        },
        "a screen that always refuses isn't asked forever": function () {
            t.run("touch", t.home + "/brightness.fail");
            t.wait(100);
            BrightnessState.set("HDMI-A-1", 60);
            root.idle();
            const lists = () => t.calls("python3").filter(c => c.endsWith("brightness.py list")).length;
            const n = [lists(), root.sent().length];
            t.wait(800);
            t.eq([lists(), root.sent().length], n);
            t.eq([BrightnessState.error, root.row("HDMI-A-1").value], ["Error: DDC failed", 40]);
            t.run("rm", t.home + "/brightness.fail");
        },
        "the dim layer is there only while its own screen is dimmed": function () {
            root.listing("[]");
            BrightnessState.outputs = [{ name: root.screenName, model: "S" }, { name: "other", model: "O" }];
            root.look();
            t.eq(overlay.visible, false);
            BrightnessState.set("other", 30);
            t.wait(100);
            t.eq(overlay.visible, false, "another screen");
            BrightnessState.set(root.screenName, 40);
            t.wait(() => overlay.visible);
            t.wait(() => Math.abs(overlay.layers[overlay.front].contentItem.children[0].opacity - 0.6) < 0.01);
            BrightnessState.set(root.screenName, 100);
            t.wait(() => !overlay.visible);
        },
        "the dimming is put on top again without a moment of no or double dimming": function () {
            BrightnessState.outputs = [{ name: root.screenName, model: "S" }];
            root.look();
            BrightnessState.set(root.screenName, 40);
            t.wait(() => Math.abs(overlay.shown - 0.6) < 0.01);
            const levels = () => overlay.layers.map(l => l.visible ? l.level : 0);
            const total = () => levels()[0] + levels()[1];
            for (const times of [1, 3]) {
                let front = overlay.front, swaps = 0;
                for (let i = 0; i < times; i++) { BrightnessState.surfaceOpened(); t.wait(20); }
                const until = Date.now() + 500;
                let together = false;
                while (Date.now() < until) {
                    t.eq(total().toFixed(2), "0.60");
                    if (overlay.front !== front) { swaps++; front = overlay.front; }
                    if (overlay.layers[0].visible && overlay.layers[1].visible) together = true;
                    t.wait(5);
                }
                t.eq([swaps, together, overlay.both, overlay.again], [times > 1 ? 2 : 1, true, false, false]);
                t.eq(overlay.layers.filter(l => l.visible).length, 1, "only one is left");
            }
            BrightnessState.set(root.screenName, 100);
            t.wait(() => !overlay.visible);
            BrightnessState.surfaceOpened();
            t.wait(50);
            t.eq([overlay.visible, overlay.both], [false, false], "nothing to raise");
        },
        "the icon follows the level": function () {
            BrightnessState.outputs = root.both;
            root.look();
            const seen = [20, 33, 34, 66, 67, 100].map(v => { BrightnessState.set("DP-2", v); return BrightnessState.glyph("DP-2"); });
            t.eq(seen, ["󰃞", "󰃞", "󰃟", "󰃟", "󰃠", "󰃠"]);
        }
    })
}
