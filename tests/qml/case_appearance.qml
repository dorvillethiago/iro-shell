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
        "shows the current theme": function* () {
            yield () => root.selected().length === 4;
            t.eq(root.selected(), ["Minimal", "16", "12", "Normal"]);
            t.eq(page.hasChanges, false);
        },
        "Save does nothing without changes": function* () {
            t.clickText(page, "Saved");
            t.eq(root.applied, []);
        },
        "each choice makes a draft without applying it": function* () {
            for (const [label, prop, want] of [["OLED", "draftBase", "oled"], ["20", "draftRadius", 20], ["14", "draftPadding", 14], ["Fast", "draftSpeed", 0.6]]) {
                t.clickText(page, label);
                t.eq(page[prop], want);
            }
            t.eq(root.selected(), ["OLED", "20", "14", "Fast"]);
            t.eq(page.hasChanges, true);
            t.eq(root.applied, []);
        },
        "Reset goes back to the saved theme": function* () {
            yield 60;
            t.clickText(page, "Reset");
            t.eq(root.selected(), ["Minimal", "16", "12", "Normal"]);
            t.eq(page.hasChanges, false);
        },
        "a swatch sets the accent": function* () {
            const swatch = t.find(page, i => i.modelData === "#4ade80")[0];
            t.click(swatch);
            t.eq(page.draftAccent, "#4ade80");
        },
        "Save sends every setting": function* () {
            t.clickText(page, "Off");
            t.clickText(page, "0");
            yield 60;
            t.clickText(page, "Save Changes");
            t.eq(root.applied, ["--base minimal --radius 0 --internal-padding 12 --anim-speed 0 --auto-accent off --accent #4ade80"]);
        },
        "matching the wallpaper locks the swatches and drops the accent": function* () {
            page.resetDraft();
            const toggle = t.find(page, i => t.isType(i, "Toggle"))[0];
            t.click(toggle);
            t.eq(page.draftAutoAccent, true);
            t.click(t.find(page, i => i.modelData === "#f472b6")[0]);
            t.eq(page.draftAccent, "#90d5ff");
            yield 60;
            t.clickText(page, "Save Changes");
            t.eq(root.applied[1], "--base minimal --radius 16 --internal-padding 12 --anim-speed 1 --auto-accent on");
        },
        "saved values the page doesn't list still show": function* () {
            root.themeData = Object.assign({}, root.saved, { border_radius: 13, anim_speed: 0.9 });
            yield 60;
            t.eq(root.selected(), ["Minimal", "12"]);
            t.textItem(page, "13 px");
            t.textItem(page, "216 ms");
        }
    })
}
