import QtQuick
import Quickshell
import "components"

ShellRoot {
    id: root
    readonly property var saved: ({ base: "minimal", accent: "#90d5ff", border_radius: 16, internal_padding: 12, anim_speed: 1, auto_accent: false })
    property var themeData: saved
    property var applied: []
    FloatingWindow {
        implicitWidth: 720
        implicitHeight: 800
        Item {
            anchors.fill: parent
            AppearancePage { id: page; width: 700; height: 760; themeData: root.themeData; onApplyRequested: args => root.applied.push(args.join(" ")) }
            Harness { id: t; cases: root.cases }
        }
    }
    function selected() { return t.find(page, i => t.isType(i, "OptionButton") && i.selected).map(i => i.text); }
    property var cases: ({
        "shows the current theme": function () {
            t.wait(() => root.selected().length === 4);
            t.eq(root.selected(), ["Minimal", "16", "12", "Normal"]);
            t.eq(page.hasChanges, false);
        },
        "Save does nothing without changes": function () {
            t.clickText(page, "Saved");
            t.eq(root.applied, []);
        },
        "each choice makes a draft without applying it": function () {
            for (const [label, prop, want] of [["OLED", "draftBase", "oled"], ["20", "draftRadius", 20], ["14", "draftPadding", 14], ["Fast", "draftSpeed", 0.6]]) {
                t.clickText(page, label);
                t.eq(page[prop], want);
            }
            t.eq(root.selected(), ["OLED", "20", "14", "Fast"]);
            t.eq(page.hasChanges, true);
            t.eq(root.applied, []);
        },
        "the speed preview moves at the speed just clicked": function () {
            const block = t.find(page, i => i.movedRight !== undefined)[0];
            const right = () => block.parent.width - block.width - 3;
            const runs = {};
            page.draftSpeed = 1;
            t.wait(60);
            for (const [label, ms] of [["Off", 0], ["Smooth", 336], ["Fast", 144], ["Normal", 240], ["Normal", 240]]) {
                const toRight = !block.movedRight;
                const start = Date.now();
                t.clickText(page, label);
                t.eq(block.x === (toRight ? right() : 3), ms === 0, label + " jumps only when off");
                t.wait(() => block.x === (toRight ? right() : 3));
                const took = Date.now() - start;
                t.ok(took >= ms - 40, label + " took " + took + " ms, expected " + ms);   // no upper limit: CI can be slow
                t.eq(Math.round(240 * block.speed), ms);
            }
            page.draftSpeed = 0.6;
        },
        "Reset goes back to the saved theme": function () {
            t.wait(60);
            t.clickText(page, "Reset");
            t.eq(root.selected(), ["Minimal", "16", "12", "Normal"]);
            t.eq(page.hasChanges, false);
        },
        "a swatch sets the accent": function () {
            const swatch = t.find(page, i => i.modelData === "#4ade80")[0];
            t.click(swatch);
            t.eq(page.draftAccent, "#4ade80");
        },
        "Save sends every setting": function () {
            t.clickText(page, "Off");
            t.clickText(page, "0");
            t.wait(60);
            t.clickText(page, "Save Changes");
            t.eq(root.applied, ["--base minimal --radius 0 --internal-padding 12 --anim-speed 0 --auto-accent off --accent #4ade80"]);
        },
        "matching the wallpaper locks the swatches and drops the accent": function () {
            page.resetDraft();
            const toggle = t.find(page, i => t.isType(i, "Toggle"))[0];
            t.click(toggle);
            t.eq(page.draftAutoAccent, true);
            t.click(t.find(page, i => i.modelData === "#f472b6")[0]);
            t.eq(page.draftAccent, "#90d5ff");
            t.wait(60);
            t.clickText(page, "Save Changes");
            t.eq(root.applied[1], "--base minimal --radius 16 --internal-padding 12 --anim-speed 1 --auto-accent on");
        },
        "saved values the page doesn't list still show": function () {
            root.themeData = Object.assign({}, root.saved, { border_radius: 13, anim_speed: 0.9 });
            t.wait(60);
            t.eq(root.selected(), ["Minimal", "12"]);
            t.textItem(page, "13 px");
            t.textItem(page, "216 ms");
        }
    })
}
