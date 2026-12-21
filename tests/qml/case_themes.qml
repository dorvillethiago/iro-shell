import QtQuick
import Quickshell
import "components"

ShellRoot {
    id: root
    readonly property var saved: ({
        theme: "tokyo-dark",
        theme_wallpaper: true,
        theme_wallpaper_strength: 50,
        folder_icons: "muted",
        border_radius: 16,
        background: "#1a1b26",
        surface: "#212333",
        surface_variant: "#292e42",
        foreground: "#c0caf5",
        foreground_muted: "#7e89b3",
        border: "#3b4261",
        accent: "#7aa2f7"
    })
    property var themeData: saved
    property var applied: []
    FloatingWindow {
        implicitWidth: 720
        implicitHeight: 900
        Item {
            anchors.fill: parent
            ThemesPage { id: page; width: 700; height: 860; themeData: root.themeData; onApplyRequested: args => root.applied.push(args.join(" ")) }
            Harness { id: t; cases: root.cases }
        }
    }
    function tiles() { return t.find(page, i => i.themeId !== undefined); }
    function tile(id) { return root.tiles().find(i => i.themeId === id); }
    function chosen() { return root.tiles().filter(i => i.selected).map(i => i.themeId); }
    property var cases: ({
        "loads all 22 curated themes and shows the saved one": function () {
            t.wait(() => root.tiles().length === 22);
            t.eq(root.chosen(), ["tokyo-dark"]);
            t.eq(t.find(page, i => t.isType(i, "OptionButton") && i.selected).map(i => i.text), ["Muted"]);
            t.eq([page.draftThemeWallpaper, page.hasChanges], [true, false]);
            t.textItem(root.tile("github-light"), "Light");
        },
        "clicking a theme tile drafts it without saving": function () {
            root.applied = [];
            t.click(root.tile("catppuccin"));
            t.eq([page.draftTheme, page.hasChanges], ["catppuccin", true]);
            t.eq(root.chosen(), ["catppuccin"]);
            t.eq(root.applied, []);
            t.clickText(page, "Save Changes");
            t.eq(root.applied, ["--theme catppuccin --theme-wallpaper on --theme-wallpaper-strength 50 --folder-icons muted"]);
            page.resetDraft();
            t.eq([page.draftTheme, page.hasChanges], ["tokyo-dark", false]);
        },
        "the wallpaper theming toggle and tint strength slider draft and save": function () {
            root.applied = [];
            const flick = t.find(page, i => t.isType(i, "QQuickFlickable"))[0];
            flick.contentY = flick.contentHeight - flick.height;
            t.wait(60);
            const slider = t.find(page, i => t.isType(i, "SliderSection") && i.title === "Tint strength")[0];
            const fold = t.find(page, i => t.isType(i, "Unfold") && t.find(i, j => j === slider).length > 0)[0];
            t.eq([slider.value, fold.open], ["50%", true]);
            slider.chosen(70);
            t.eq([page.draftThemeWallpaperStrength, slider.value, page.hasChanges], [70, "70%", true]);
            t.clickText(page, "Save Changes");
            t.eq(root.applied, ["--theme tokyo-dark --theme-wallpaper on --theme-wallpaper-strength 70 --folder-icons muted"]);
            root.applied = [];
            const toggle = t.find(page, i => t.isType(i, "Toggle"))[0];
            t.click(toggle);
            t.eq([page.draftThemeWallpaper, fold.open, page.hasChanges], [false, false, true]);
            t.clickText(page, "Save Changes");
            t.eq(root.applied, ["--theme tokyo-dark --theme-wallpaper off --theme-wallpaper-strength 70 --folder-icons muted"]);
            page.resetDraft();
            t.eq([page.draftThemeWallpaper, page.draftThemeWallpaperStrength], [true, 50]);
        },
        "folder previews follow the drafted theme": function () {
            page.resetDraft();
            const flick = t.find(page, i => t.isType(i, "QQuickFlickable"))[0];
            flick.contentY = 0;
            t.wait(60);
            const fronts = () => t.find(page, i => t.isType(i, "FolderPreview")).map(f => String(f.front));
            const tokyo = fronts();
            t.click(root.tile("gruvbox"));
            t.ok(fronts()[2] !== tokyo[2], "accent folder updates to gruvbox's accent: " + fronts()[2]);
            t.click(root.tile("github-light"));
            t.ok(fronts()[0] !== tokyo[0], "neutral folder updates to github-light's surface: " + fronts()[0]);
            page.resetDraft();
        },
        "choosing a folder icon style drafts and saves": function () {
            root.applied = [];
            const flick = t.find(page, i => t.isType(i, "QQuickFlickable"))[0];
            flick.contentY = flick.contentHeight - flick.height;
            t.wait(60);
            t.clickText(page, "Accent");
            t.eq([page.draftFolderIcons, page.hasChanges], ["accent", true]);
            t.clickText(page, "Save Changes");
            t.eq(root.applied, ["--theme tokyo-dark --theme-wallpaper on --theme-wallpaper-strength 50 --folder-icons accent"]);
            page.resetDraft();
        }
    })
}
