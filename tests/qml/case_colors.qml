import QtQuick
import Quickshell
import "components"

ShellRoot {
    id: root
    readonly property var saved: ({ base: "minimal", accent: "#90d5ff", auto_accent: false, folder_icons: "muted", border_radius: 16 })
    property var themeData: saved
    property var applied: []
    FloatingWindow {
        implicitWidth: 720
        implicitHeight: 900
        Item {
            anchors.fill: parent
            ColorsPage { id: page; width: 700; height: 860; themeData: root.themeData; onApplyRequested: args => root.applied.push(args.join(" ")) }
            Harness { id: t; cases: root.cases }
        }
    }
    function tiles() { return t.find(page, i => t.isType(i, "LookTile")); }
    function tile(base, step) { return root.tiles().find(i => i.baseKey === base && i.step === step); }
    function chosen() { return root.tiles().filter(i => i.selected).map(i => i.baseKey + " " + i.step); }
    property var cases: ({
        "shows the saved base and color step": function () {
            t.wait(() => root.tiles().length === 9);
            t.eq(root.chosen(), ["minimal accent"]);
            t.eq(t.find(page, i => t.isType(i, "OptionButton") && i.selected).map(i => i.text), ["Muted"]);
            t.eq(page.hasChanges, false);
        },
        // test_apply.py expects the same colors of theme/palette.py
        "the previews show what the theme would write": function () {
            const look = (base, step) => { const l = root.tile(base, step).look; return [l.accent, l.base.background, l.base.surface_variant, l.base.border, l.base.foreground, l.base.foreground_muted]; };
            page.draftAccent = "#61c7db";
            t.eq(look("minimal", "accent"), ["#61c7db", "#111111", "#222222", "#2a2a2a", "#e0e0e0", "#8c8c8c"]);
            t.eq(look("minimal", "soft"), ["#61c7db", "#0f1212", "#1f2323", "#262b2c", "#dee0e1", "#878d8f"]);
            t.eq(look("minimal", "rich"), ["#70d5e9", "#0b1214", "#1c2325", "#212c2e", "#dce1e2", "#818e91"]);
            t.eq(root.tiles().length, 9, "three bases, three steps: no color is the gray accent");
            page.draftAccent = "#e0e0e0";
            t.eq(look("minimal", "soft")[1], "#111111", "a gray accent has no hue to spread");
            page.resetDraft();
        },
        "a tile drafts its base and step without saving": function () {
            root.tile("grayish", "soft").clicked();
            t.eq([page.draftBase, page.draftColor, page.hasChanges], ["grayish", "soft", true]);
            t.eq(root.chosen(), ["grayish soft"]);
            t.eq(root.applied, []);
            t.clickText(page, "Save Changes");
            t.eq(root.applied, ["--base grayish --color soft --auto-accent off --auto-look off --folder-icons muted --accent #90d5ff"]);
        },
        "a theme saved with the old no-color step shows the gray accent it gave": function () {
            root.themeData = Object.assign({}, root.saved, { color: "none", accent: "#e0e0e0", chosen_accent: "#4ade80" });
            t.wait(60);
            t.eq([page.draftAccent, page.draftColor, page.hasChanges], ["#e0e0e0", "accent", false]);
            t.eq(root.chosen(), ["minimal accent"]);
        },
        "the folders show the drafted colors": function () {
            root.themeData = root.saved;
            page.resetDraft();
            const fronts = () => t.find(page, i => t.isType(i, "FolderPreview")).map(f => String(f.front));
            page.draftAccent = "#90d5ff";
            const plain = fronts();
            page.draftColor = "rich";
            t.ok(fronts()[0] !== plain[0], "the gray folder takes on the tint: " + fronts()[0]);
            page.resetDraft();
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
        "a swatch sets the accent": function () {
            t.click(t.find(page, i => i.modelData === "#4ade80")[0]);
            t.eq(page.draftAccent, "#4ade80");
            page.resetDraft();
        },
        "matching the wallpaper locks the swatches and drops the accent": function () {
            page.resetDraft();
            root.applied = [];
            t.click(t.find(page, i => t.isType(i, "Toggle"))[0]);
            t.eq(page.draftAutoAccent, true);
            t.click(t.find(page, i => i.modelData === "#f472b6")[0]);
            t.eq(page.draftAccent, "#90d5ff");
            t.wait(60);
            t.clickText(page, "Save Changes");
            t.eq(root.applied, ["--base minimal --color accent --auto-accent on --auto-look off --folder-icons muted"]);
        },
        "matching the wallpaper on Look shows its pick and locks the rest of the grid": function () {
            root.themeData = Object.assign({}, root.saved, { base: "oled", color: "rich", auto_look: true });
            t.wait(60);
            t.eq([page.draftAutoLook, page.hasChanges], [true, false]);
            t.eq(root.chosen(), ["oled rich"]);
            t.wait(Motion.durNormal + 100);
            t.eq([root.tile("oled", "rich").opacity, root.tile("minimal", "soft").opacity], [1, 0.35]);
            t.click(root.tile("minimal", "soft"));
            t.eq(root.chosen(), ["oled rich"], "the grid can't be picked from");

            root.applied = [];
            t.click(t.find(page, i => t.isType(i, "Toggle"))[1]);
            t.eq(page.draftAutoLook, false);
            page.resetDraft();
            t.eq(page.draftAutoLook, true, "a reset brings back the saved switch");
            t.click(t.find(page, i => t.isType(i, "Toggle"))[1]);
            t.click(root.tile("minimal", "soft"));
            t.wait(60);
            t.clickText(page, "Save Changes");
            t.eq(root.applied, ["--base minimal --color soft --auto-accent off --auto-look off --folder-icons muted --accent #90d5ff"]);

            root.themeData = root.saved;
            page.resetDraft();
            root.applied = [];
            t.click(t.find(page, i => t.isType(i, "Toggle"))[1]);
            t.wait(60);
            t.clickText(page, "Save Changes");
            t.eq(root.applied, ["--base minimal --color accent --auto-accent off --auto-look on --folder-icons muted --accent #90d5ff"]);
            page.resetDraft();
        }
    })
}
