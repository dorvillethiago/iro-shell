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
            t.wait(() => root.selected().length === 10);
            t.eq(root.selected(), ["Minimal", "Muted", "Off", "Off", "Lit", "1", "16", "12", "Grow", "Normal"]);
            t.eq(page.hasChanges, false);
        },
        "Save does nothing without changes": function () {
            t.clickText(page, "Saved");
            t.eq(root.applied, []);
        },
        "each choice makes a draft without applying it": function () {
            for (const [label, prop, want] of [["OLED", "draftBase", "oled"], ["Gray", "draftFolderIcons", "neutral"], ["20", "draftRadius", 20], ["14", "draftPadding", 14], ["Fast", "draftSpeed", 0.6]]) {
                t.clickText(page, label);
                t.eq(page[prop], want);
            }
            t.eq(root.selected(), ["OLED", "Gray", "Off", "Off", "Lit", "1", "20", "14", "Grow", "Fast"]);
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
            t.eq(root.selected(), ["Minimal", "Muted", "Off", "Off", "Lit", "1", "16", "12", "Grow", "Normal"]);
            t.eq(page.hasChanges, false);
        },
        "a swatch sets the accent": function () {
            const swatch = t.find(page, i => i.modelData === "#4ade80")[0];
            t.click(swatch);
            t.eq(page.draftAccent, "#4ade80");
        },
        "Save sends every setting": function () {
            const speed = t.find(page, i => t.isType(i, "SpeedSection"))[0];
            t.find(speed, i => t.isType(i, "OptionButton") && i.text === "Off")[0].clicked();
            t.click(t.find(t.find(page, i => t.isType(i, "OptionButton") && i.text === "Accent")[0], i => t.isType(i, "QQuickMouseArea"))[0]);
            t.clickText(page, "0");
            t.wait(60);
            t.clickText(page, "Save Changes");
            t.eq(root.applied, ["--base minimal --radius 0 --internal-padding 12 --anim-speed 0 --anim-style grow --auto-accent off --folder-icons accent --frame-shadow off --window-shadow off --focus-border lit --border-width 1 --blur 50 --grain 20 --window-opacity 0.8 --accent #4ade80"]);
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
            t.eq(root.applied[1], "--base minimal --radius 16 --internal-padding 12 --anim-speed 1 --anim-style grow --auto-accent on --folder-icons muted --frame-shadow off --window-shadow off --focus-border lit --border-width 1 --blur 50 --grain 20 --window-opacity 0.8");
        },
        "saved values the page doesn't list still show": function () {
            root.themeData = Object.assign({}, root.saved, { border_radius: 13, anim_speed: 0.9 });
            t.wait(60);
            t.eq(root.selected(), ["Minimal", "Muted", "Off", "Off", "Lit", "1", "12", "Grow"]);
            t.textItem(page, "13 px");
            t.textItem(page, "216 ms");
        },
        // test_apply.py expects the same colors of the real icons
        "the folders show the base and accent being drafted": function () {
            root.themeData = root.saved;
            page.resetDraft();
            const colors = () => t.find(page, i => t.isType(i, "FolderPreview")).map(f => [f.tab, f.front, f.symbol].map(String).join(" "));
            page.draftAccent = "#f39f4d";
            t.eq(colors(), ["#444444 #5b5b5b #f39f4d", "#675646 #796958 #f39f4d", "#bb7c3e #f6ba7f #a46d38", "#438de6 #a4caee #438de6"]);
            page.draftBase = "grayish";
            page.draftAccent = "#90d5ff";
            t.eq(colors().map(c => c.split(" ")[1]), ["#65676b", "#6d7d88", "#afe1ff", "#a4caee"]);
            page.resetDraft();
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
            t.eq(root.applied.pop(), "--base minimal --radius 16 --internal-padding 12 --anim-speed 1 --anim-style ink --auto-accent off --folder-icons muted --frame-shadow off --window-shadow off --focus-border lit --border-width 1 --blur 50 --grain 20 --window-opacity 0.8 --accent #90d5ff");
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
        "blur and window opacity are sliders whose drafts Save sends": function () {
            page.resetDraft();
            root.applied = [];
            const slider = title => t.find(page, i => t.isType(i, "SliderSection") && i.title === title)[0];
            t.eq([slider("Blur").value, slider("Window opacity").value], ["50%", "80%"]);
            slider("Blur").chosen(80);
            slider("Window opacity").chosen(1);
            t.eq([page.draftBlur, page.draftWindowOpacity, page.hasChanges], [80, 1, true]);
            t.eq([slider("Blur").value, slider("Window opacity").value], ["80%", "Solid"]);
            t.eq(root.applied, []);
            t.clickText(page, "Save Changes");
            t.ok(root.applied.pop().includes("--blur 80 --grain 20 --window-opacity 1"), "both are sent");
            slider("Blur").chosen(0);
            t.eq(slider("Blur").value, "Off");
            root.themeData = Object.assign({}, root.saved, { blur: 20, window_opacity: 0.65 });
            t.eq([slider("Blur").current, slider("Window opacity").current, slider("Window opacity").value, page.hasChanges], [20, 0.65, "65%", false]);
            root.themeData = root.saved;
        },
        "grain is a slider under the blur that folds away when the blur is off": function () {
            page.resetDraft();
            root.applied = [];
            const slider = title => t.find(page, i => t.isType(i, "SliderSection") && i.title === title)[0];
            const fold = t.find(page, i => t.isType(i, "Unfold") && t.find(i, j => j === slider("Grain")).length > 0)[0];
            t.eq([slider("Grain").value, fold.open], ["20%", true]);
            slider("Grain").chosen(60);
            t.eq([page.draftGrain, slider("Grain").value, page.hasChanges], [60, "60%", true]);
            t.clickText(page, "Save Changes");
            t.ok(root.applied.pop().includes("--blur 50 --grain 60 "), "sent with the blur");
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
            t.eq([section("Focus border").current, section("Border width").current, section("Border width").value], ["lit", 1, "1 px"]);
            t.clickText(section("Focus border"), "Spread");
            t.clickText(section("Border width"), "2");
            t.eq([page.draftFocusBorder, page.draftBorderWidth, page.hasChanges], ["spread", 2, true]);
            t.wait(60);
            t.clickText(page, "Save Changes");
            t.ok(root.applied.pop().includes("--focus-border spread --border-width 2 "), "both are sent");
            root.themeData = Object.assign({}, root.saved, { focus_border: "neutral", border_width: 3 });
            t.eq([section("Focus border").current, section("Border width").current, page.hasChanges], ["neutral", 3, false]);
            root.themeData = root.saved;
        }
    })
}
