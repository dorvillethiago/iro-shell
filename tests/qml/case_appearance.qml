import QtQuick
import Quickshell
import "components"

ShellRoot {
    id: root
    readonly property var saved: ({ base: "minimal", accent: "#90d5ff", border_radius: 16, anim_speed: 1, auto_accent: false })
    property var themeData: saved
    property var applied: []
    FloatingWindow {
        implicitWidth: 720
        implicitHeight: 1640
        Item {
            anchors.fill: parent
            AppearancePage { id: page; width: 700; height: 1600; themeData: root.themeData; onApplyRequested: args => root.applied.push(args.join(" ")) }
            Harness { id: t; cases: root.cases }
        }
    }
    function selected() { return t.find(page, i => t.isType(i, "OptionButton") && i.selected).map(i => i.text); }
    property var cases: ({
        "shows the current theme": function () {
            t.wait(() => root.selected().length === 7);
            t.eq(root.selected(), ["Off", "Off", "1", "Plain", "16", "Grow", "Normal"]);
            t.eq(page.hasChanges, false);
        },
        "Save does nothing without changes": function () {
            t.clickText(page, "Saved");
            t.eq(root.applied, []);
        },
        "each choice makes a draft without applying it": function () {
            for (const [label, prop, want] of [["20", "draftRadius", 20], ["Fast", "draftSpeed", 0.6]]) {
                t.clickText(page, label);
                t.eq(page[prop], want);
            }
            t.eq(root.selected(), ["Off", "Off", "1", "Plain", "20", "Grow", "Fast"]);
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
                t.find(page, i => t.isType(i, "OptionButton") && i.text === label).pop().clicked();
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
            t.eq(root.selected(), ["Off", "Off", "1", "Plain", "16", "Grow", "Normal"]);
            t.eq(page.hasChanges, false);
        },
        "Save sends every setting": function () {
            const speed = t.find(page, i => t.isType(i, "SpeedSection"))[0];
            t.find(speed, i => t.isType(i, "OptionButton") && i.text === "Off")[0].clicked();
            t.clickText(t.find(page, i => t.isType(i, "ChoiceSection") && i.title === "Corner radius")[0], "0");
            t.wait(60);
            t.clickText(page, "Save Changes");
            t.eq(root.applied, ["--radius 0 --anim-speed 0 --anim-style grow --frame-shadow off --window-shadow off --focus-border plain --border-width 1 --blur 50 --grain 50"]);
        },
        "saved values the page doesn't list still show": function () {
            root.themeData = Object.assign({}, root.saved, { border_radius: 13, anim_speed: 0.9 });
            t.wait(60);
            t.eq(root.selected(), ["Off", "Off", "1", "Plain", "Grow"]);
            t.textItem(page, "13 px");
            t.textItem(page, "216 ms");
            root.themeData = root.saved;
        },
        "a style is drafted, described and played in the preview": function () {
            t.wait(60);
            const opening = t.find(page, i => i.shift !== undefined && i.restX !== undefined)[0];
            const saves = root.applied.length;
            t.clickText(page, "Slide");
            t.eq(page.draftStyle, "slide");
            t.eq(page.hasChanges, true);
            t.textItem(page, "Windows slide in from the side they open on");
            t.ok(opening.shift > 0, "the window starts to the side, at " + opening.shift);
            t.wait(() => opening.shift === 0 && opening.opacity === 1);
            t.clickText(page, "Bounce");
            t.ok(opening.scale < 1, "the window starts small, at " + opening.scale);
            t.wait(() => opening.scale === 1);
            t.eq(root.applied.length, saves, "choosing a style doesn't save it");
        },
        "the style folds away while the speed is Off": function () {
            const fold = t.find(page, i => t.isType(i, "StyleSection"))[0].parent.parent;
            const speed = t.find(page, i => t.isType(i, "SpeedSection"))[0];
            t.find(speed, i => t.isType(i, "OptionButton") && i.text === "Off")[0].clicked();
            t.eq(fold.open, false);
            t.wait(() => !fold.visible);
            t.clickText(page, "Normal");
            t.wait(() => fold.visible && fold.height === fold.fullHeight);
        },
        "Save sends the style": function () {
            page.resetDraft();
            t.clickText(page, "Ink");
            t.wait(60);
            t.clickText(page, "Save Changes");
            t.eq(root.applied.pop(), "--radius 16 --anim-speed 1 --anim-style ink --frame-shadow off --window-shadow off --focus-border plain --border-width 1 --blur 50 --grain 50");
        },
        "each shadow has its own select, and Save sends both": function () {
            page.resetDraft();
            const select = title => t.find(page, i => t.isType(i, "ChoiceSection") && i.title === title)[0];
            const pick = (title, label) => t.find(select(title), i => t.isType(i, "OptionButton") && i.text === label)[0].clicked();
            t.eq(select("Shadows").current, "off");
            pick("Shadows", "Soft");
            pick("Window shadow", "Deep");
            t.eq([page.draftFrameShadow, page.draftWindowShadow, page.hasChanges], ["soft", "deep", true]);
            t.clickText(page, "Save Changes");
            t.ok(root.applied.pop().includes("--frame-shadow soft --window-shadow deep"), "both are sent");
        },
        "blur is a slider whose draft Save sends, and window opacity isn't a setting": function () {
            page.resetDraft();
            root.applied = [];
            const slider = title => t.find(page, i => t.isType(i, "SliderSection") && i.title === title)[0];
            t.eq(slider("Window opacity"), undefined, "the theme sets it");
            t.eq(slider("Blur").value, "50%");
            slider("Blur").chosen(60);
            t.eq([page.draftBlur, page.hasChanges], [60, true]);
            t.eq(slider("Blur").value, "60%");
            t.eq(root.applied, []);
            t.clickText(page, "Save Changes");
            const sent = root.applied.pop();
            t.ok(sent.includes("--blur 60 --grain 50"), "sent");
            t.ok(!sent.includes("--window-opacity"), "a saved window opacity is left alone");
            slider("Blur").chosen(0);
            t.eq(slider("Blur").value, "Off");
            root.themeData = Object.assign({}, root.saved, { blur: 20, window_opacity: 0.65 });
            t.eq([slider("Blur").current, page.hasChanges], [20, false]);
            root.themeData = root.saved;
        },
        "grain is a slider under the blur that folds away when the blur is off": function () {
            page.resetDraft();
            root.applied = [];
            const slider = title => t.find(page, i => t.isType(i, "SliderSection") && i.title === title)[0];
            const fold = t.find(page, i => t.isType(i, "Unfold") && t.find(i, j => j === slider("Grain")).length > 0)[0];
            t.eq([slider("Grain").value, fold.open], ["50%", true]);
            slider("Grain").chosen(60);
            t.eq([page.draftGrain, slider("Grain").value, page.hasChanges], [60, "60%", true]);
            t.clickText(page, "Save Changes");
            t.ok(root.applied.pop().endsWith("--blur 50 --grain 60"), "sent with the blur");
            slider("Grain").chosen(0);
            t.eq(slider("Grain").value, "None");
            slider("Blur").chosen(0);
            t.eq(fold.open, false);
            slider("Blur").chosen(30);
            t.eq(fold.open, true);
            root.themeData = Object.assign({}, root.saved, { grain: 40 });
            t.eq([slider("Grain").current, page.hasChanges], [40, false]);
            root.themeData = root.saved;
        },
        "the focus border and the border width are chosen and saved together": function () {
            page.resetDraft();
            root.applied = [];
            const section = title => t.find(page, i => t.isType(i, "ChoiceSection") && i.title === title)[0];
            t.eq([section("Focus border").current, section("Border width").current, section("Border width").value], ["plain", 1, "1 px"]);
            t.clickText(section("Focus border"), "Spread");
            t.clickText(section("Border width"), "2");
            t.eq([page.draftFocusBorder, page.draftBorderWidth, page.hasChanges], ["spread", 2, true]);
            t.wait(60);
            t.clickText(page, "Save Changes");
            t.ok(root.applied.pop().includes("--focus-border spread --border-width 2 "), "both are sent");
            root.themeData = Object.assign({}, root.saved, { focus_border: "neutral", border_width: 3 });
            t.eq([section("Focus border").current, section("Border width").current, page.hasChanges], ["neutral", 3, false]);
            root.themeData = root.saved;
        },
        "no borders folds the focus border away and is saved as 0": function () {
            page.resetDraft();
            root.applied = [];
            const section = title => t.find(page, i => t.isType(i, "ChoiceSection") && i.title === title)[0];
            const fold = t.find(page, i => t.isType(i, "Unfold") && t.find(i, j => j === section("Focus border")).length > 0)[0];
            t.eq(fold.open, true);
            t.clickText(section("Border width"), "0");
            t.eq([page.draftBorderWidth, section("Border width").value, fold.open], [0, "No borders", false]);
            t.wait(() => !fold.visible);
            t.clickText(page, "Save Changes");
            t.ok(root.applied.pop().includes("--border-width 0 "), "0 is sent");
            t.clickText(section("Border width"), "2");
            t.wait(() => fold.visible && fold.height === fold.fullHeight);
            page.resetDraft();
        },
        "a slider is an amount: it takes the theme's support color, not the accent": function () {
            root.themeData = Object.assign({}, root.saved, { support_color: "#ff00aa" });
            try {
                const slider = t.find(page, i => i.knobSize !== undefined && i.accent !== undefined)[0];
                t.ok(slider, "a slider on the page");
                t.eq(slider.accent.toString(), "#ff00aa", "its fill and knob");
            } finally {
                root.themeData = root.saved;
            }
        }
    })
}
