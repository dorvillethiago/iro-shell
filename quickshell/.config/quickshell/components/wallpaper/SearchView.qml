pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import ".."
import "../settings"

// The Search tab: safe-for-work pictures from Wallhaven, by default at least as big as the biggest screen.
// Each filter is a chip; the ones with choices open a small menu, one at a time. More pictures
// load as the end comes into view. Clicking one asks the page to preview it.
Item {
    id: view

    required property WallpaperPage page
    readonly property var theme: page.themeData
    property string script: Quickshell.env("HOME") + "/dotfiles/theme/wallhaven.py"

    // The filters. Their defaults narrow nothing but the size.
    property string sorting: "favorites"
    property string topRange: "year"
    property var kinds: ["general", "anime", "people"]
    property string color: ""
    property string shape: "any"
    property string size: "screens"   // "screens": big enough for the biggest one; "any"
    property var like: null        // "More like this": the picture it started from
    property var categories: []    // Wallhaven tags; a picture needs all of them
    property int total: 0

    property var results: []
    property int loadedPage: 0
    property int lastPage: 1
    property string seed: ""        // keeps Random from repeating across pages
    property string errorMessage: ""
    property bool searching: false  // our own flag: Process.running turns true late
    property bool searchAgain: false
    property bool searched: false
    property string openMenu: ""
    property bool restoring: false  // words put back in the field aren't typing
    property real restoreY: -1      // where the restored results were scrolled to, once they're laid out

    readonly property var colors: ["660000", "990000", "cc0000", "cc3333", "ea4c88", "993399", "663399", "333399", "0066cc",
        "0099cc", "66cccc", "77cc33", "669900", "336600", "666600", "999900", "cccc33", "ffff00", "ffcc33", "ff9900", "ff6600",
        "cc6633", "996633", "663300", "000000", "999999", "cccccc", "ffffff", "424153"]
    readonly property var sorts: [
        { id: "favorites", name: "Most liked" }, { id: "latest", name: "Latest" }, { id: "relevance", name: "Relevance" },
        { id: "top/week", name: "Top · this week" }, { id: "top/month", name: "Top · this month" },
        { id: "top/year", name: "Top · this year" }, { id: "random", name: "Random" },
        { id: "views", name: "Most viewed" }]
    readonly property var shapes: [
        { id: "any", name: "Any shape" }, { id: "screens", name: "Fits my screens" }, { id: "16x9", name: "16:9" },
        { id: "21x9", name: "21:9" }, { id: "32x9", name: "32:9" }, { id: "portrait", name: "Portrait" }]
    readonly property var sizes: [{ id: "screens", name: "Big enough for my screens" }, { id: "any", name: "Any size" }]
    readonly property var kindNames: ({ general: "General", anime: "Anime", people: "People" })
    // Each is one Wallhaven tag, with hundreds or thousands of pictures at 4K.
    readonly property var subjects: [
        { id: "nature", name: "Nature" }, { id: "mountains", name: "Mountains" }, { id: "forest", name: "Forest" },
        { id: "sea", name: "Sea" }, { id: "city", name: "City" }, { id: "night", name: "Night" }, { id: "space", name: "Space" },
        { id: "sunset", name: "Sunset" }, { id: "snow", name: "Snow" }, { id: "rain", name: "Rain" }, { id: "clouds", name: "Clouds" },
        { id: "flowers", name: "Flowers" }, { id: "animals", name: "Animals" }, { id: "cars", name: "Cars" },
        { id: "architecture", name: "Architecture" }]
    readonly property var styles: [
        { id: "minimalism", name: "Minimal" }, { id: "abstract", name: "Abstract" }, { id: "digital art", name: "Digital art" },
        { id: "painting", name: "Painting" }, { id: "fantasy art", name: "Fantasy" }, { id: "science fiction", name: "Sci-fi" },
        { id: "cyberpunk", name: "Cyberpunk" }, { id: "pixel art", name: "Pixel art" }, { id: "video games", name: "Video games" }]
    // A hover fill fades from its own color with no opacity, not from "transparent" (black),
    // which would pass through a darker shade.
    readonly property color hoverFill: theme.surface_variant ?? Defaults.surfaceVariant
    readonly property color hoverClear: Qt.rgba(hoverFill.r, hoverFill.g, hoverFill.b, 0)

    function categoryName(id): string {
        return subjects.concat(styles).find(c => c.id === id)?.name ?? id;
    }

    readonly property string sortId: sorting === "top" ? "top/" + topRange : sorting
    readonly property bool narrowed: sortId !== "favorites" || kinds.length !== 3 || categories.length > 0 || color !== "" || shape !== "any" || size !== "screens" || like !== null

    // The shapes of the screens, as Wallhaven names them (2560 × 1080 is 21:9).
    readonly property string screenRatios: {
        const known = [[16, 9], [16, 10], [21, 9], [32, 9], [4, 3], [5, 4], [3, 2]];
        const found = [];
        for (const s of Quickshell.screens) {
            const r = s.width / Math.max(1, s.height);
            const near = known.reduce((a, b) => Math.abs(a[0] / a[1] - r) <= Math.abs(b[0] / b[1] - r) ? a : b);
            const name = near[0] + "x" + near[1];
            if (!found.includes(name)) found.push(name);
        }
        return found.join(",");
    }

    function closeMenu(): bool {
        if (openMenu === "") return false;
        openMenu = "";
        return true;
    }

    function toggleMenu(name): void {
        openMenu = openMenu === name ? "" : name;
    }

    function choose(apply): void {
        apply();
        openMenu = "";
        search();
    }

    // From the preview: pictures that look like this one. Other words don't mix with it.
    function moreLike(item): void {
        like = item;
        field.text = "";
        pause.stop();
        search();
    }

    function reset(): void {
        sorting = "favorites";
        topRange = "year";
        kinds = ["general", "anime", "people"];
        categories = [];
        color = "";
        shape = "any";
        size = "screens";
        like = null;
        search();
    }

    // What the page saves when Settings closes, to come back to: the words, the filters and,
    // unless it failed, what was found and how far down it was looked at.
    function snapshot(): var {
        const found = searched && errorMessage === "" && results.length > 0;
        return { words: field.text, sorting: sorting, topRange: topRange, kinds: kinds, categories: categories,
                 color: color, shape: shape, size: size, like: like, seed: found ? seed : "",
                 results: found ? results : [], loadedPage: found ? loadedPage : 0, lastPage: found ? lastPage : 1,
                 total: found ? total : 0, y: found ? grid.view.contentY : 0 };
    }

    function restore(s): void {
        if (!s || typeof s !== "object") return;
        restoring = true;
        field.text = typeof s.words === "string" ? s.words : "";
        restoring = false;
        if (typeof s.sorting === "string") sorting = s.sorting;
        if (typeof s.topRange === "string") topRange = s.topRange;
        if (Array.isArray(s.kinds) && s.kinds.length > 0) kinds = s.kinds;
        if (Array.isArray(s.categories)) categories = s.categories;
        if (typeof s.color === "string") color = s.color;
        if (typeof s.shape === "string") shape = s.shape;
        if (s.size === "any" || s.size === "screens") size = s.size;
        like = s.like ?? null;
        if (!Array.isArray(s.results) || s.results.length === 0) return;   // searches again once shown
        results = s.results;
        loadedPage = s.loadedPage ?? 1;
        lastPage = s.lastPage ?? loadedPage;
        total = s.total ?? results.length;
        seed = s.seed ?? "";
        searched = true;
        restoreY = s.y ?? 0;
        scrollBack();
    }

    // The results come back before they're laid out: scroll as far as there is, until there's enough.
    function scrollBack(): void {
        const list = grid.view;
        if (restoreY < 0 || list.height <= 0) return;
        const room = Math.max(0, list.contentHeight - list.height);
        list.contentY = Math.min(restoreY, room);
        if (room >= restoreY) restoreY = -1;
    }

    Connections {
        target: grid.view
        function onContentHeightChanged(): void { view.scrollBack(); }
        function onHeightChanged(): void { view.scrollBack(); }
        function onMovementStarted(): void { view.restoreY = -1; }   // scrolled by hand: that wins
    }

    // A new search starts over; one asked during another runs once that ends.
    function search(): void {
        searched = true;
        restoreY = -1;
        results = [];
        loadedPage = 0;
        lastPage = 1;
        total = 0;
        seed = "";
        errorMessage = "";
        if (searching) {
            searchAgain = true;
            return;
        }
        more();
    }

    function more(): void {
        if (searching || loadedPage >= lastPage || errorMessage !== "") return;
        searching = true;
        const args = ["python3", script, "search", "--sorting", sorting, "--page", String(loadedPage + 1)];
        if (sorting === "top") args.push("--range", topRange);
        if (like) args.push("--like", like.id);
        else {
            if (field.text.trim() !== "") args.push("--query", field.text.trim());
            if (categories.length > 0) args.push("--tags", categories.join(","));
        }
        if (kinds.length !== 3) args.push("--kinds", kinds.join(","));
        if (color !== "") args.push("--color", color);
        const ratios = shape === "screens" ? screenRatios : shape === "any" ? "" : shape;
        if (ratios !== "") args.push("--ratios", ratios);
        if (seed !== "") args.push("--seed", seed);
        // Smaller pictures would look soft on the biggest screen; wallhaven.py knows its real pixels.
        if (size === "screens") args.push("--atleast", "screens");
        proc.command = args;
        proc.running = true;
    }

    function answered(text): void {
        let res;
        try {
            res = JSON.parse(text.trim());
        } catch (e) {
            errorMessage = "Couldn't search Wallhaven";
            return;
        }
        if (res.error) {
            errorMessage = res.error;
            return;
        }
        const seen = new Set(results.map(r => r.id));   // pages can overlap while new pictures arrive
        results = results.concat((res.items ?? []).filter(r => !seen.has(r.id)));
        loadedPage = res.page ?? loadedPage + 1;
        lastPage = res.last_page ?? loadedPage;
        total = res.total ?? results.length;
        seed = res.seed ?? seed;
    }

    onVisibleChanged: {
        if (visible && !searched) search();
        if (!visible) openMenu = "";
    }

    Process {
        id: proc
        stdout: StdioCollector { id: out }
        onExited: (code) => {
            view.searching = false;
            if (view.searchAgain) {
                view.searchAgain = false;   // the answer was for the search before
                view.more();
                return;
            }
            if (code !== 0) view.errorMessage = "Couldn't search Wallhaven";
            else view.answered(out.text);
            Qt.callLater(grid.check);   // the first page may not fill the view
        }
    }

    // Typing searches once it pauses: Wallhaven allows 45 searches a minute.
    Timer {
        id: pause
        interval: 700
        onTriggered: view.search()
    }

    // 1 px in from the page's edges, which clip: borders on them would be cut.
    Field {
        id: field
        theme: view.theme
        x: 1
        width: parent.width - 2
        placeholder: view.like ? "Pictures like the one you picked" : "Search, like mountains or city night; -word leaves it out"
        onTextChanged: {
            if (view.restoring) return;
            if (text !== "") view.like = null;
            pause.restart();
        }
        onSubmitted: {
            pause.stop();
            view.search();
        }
    }

    Flow {
        id: chips
        z: 2   // above the catcher below: another chip opens its own menu at once
        anchors.top: field.bottom
        anchors.topMargin: 10
        x: 1
        width: parent.width - 2
        spacing: 8

        FilterChip {
            id: sortChip
            theme: view.theme
            text: view.sorts.find(s => s.id === view.sortId)?.name ?? ""
            active: view.sortId !== "favorites"
            open: view.openMenu === "sort"
            onClicked: view.toggleMenu("sort")
        }
        FilterChip {
            id: categoryChip
            theme: view.theme
            text: view.categories.length === 0 ? "Any category" : view.categories.map(c => view.categoryName(c)).join(", ")
            active: view.categories.length > 0
            open: view.openMenu === "category"
            onClicked: view.toggleMenu("category")
        }
        FilterChip {
            id: kindChip
            theme: view.theme
            text: view.kinds.length === 3 ? "All kinds" : view.kinds.map(k => view.kindNames[k]).join(", ")
            active: view.kinds.length !== 3
            open: view.openMenu === "kind"
            onClicked: view.toggleMenu("kind")
        }
        FilterChip {
            id: colorChip
            theme: view.theme
            text: view.color === "" ? "Any color" : "Color"
            dot: view.color === "" ? "transparent" : "#" + view.color
            active: view.color !== ""
            open: view.openMenu === "color"
            onClicked: view.toggleMenu("color")
        }
        FilterChip {
            id: shapeChip
            theme: view.theme
            text: view.shapes.find(s => s.id === view.shape)?.name ?? ""
            active: view.shape !== "any"
            open: view.openMenu === "shape"
            onClicked: view.toggleMenu("shape")
        }
        FilterChip {
            id: sizeChip
            theme: view.theme
            text: view.size === "any" ? "Any size" : "Big enough"
            active: view.size !== "screens"
            open: view.openMenu === "size"
            onClicked: view.toggleMenu("size")
        }
        FilterChip {
            theme: view.theme
            visible: view.like !== null
            menu: false
            active: true
            text: "Like the picked one  ✕"
            onClicked: view.choose(() => view.like = null)
        }
        FilterChip {
            theme: view.theme
            visible: view.narrowed
            menu: false
            text: "Reset"
            onClicked: {
                view.openMenu = "";
                view.reset();
            }
        }
        // How many there are: each category narrows it.
        Label {
            theme: view.theme
            role: "caption"
            face: "mono"
            muted: true
            height: 30
            verticalAlignment: Text.AlignVCenter
            visible: view.results.length > 0
            text: view.total.toLocaleString(Qt.locale("en_US"), "f", 0) + (view.total === 1 ? " picture" : " pictures")
        }
    }

    ResultGrid {
        id: grid
        page: view.page // qmllint disable incompatible-type
        anchors.top: chips.bottom
        anchors.topMargin: 12
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        items: view.results
        loading: view.searching || (!view.searched && view.visible)
        onNearEnd: view.more()
    }

    Column {
        anchors.centerIn: grid
        spacing: 6
        visible: view.results.length === 0 && !grid.loading && view.searched
        Label {
            theme: view.theme
            role: "heading"
            anchors.horizontalCenter: parent.horizontalCenter
            text: view.errorMessage !== "" ? "Couldn't search" : "Nothing found"
        }
        Label {
            theme: view.theme
            role: "caption"
            anchors.horizontalCenter: parent.horizontalCenter
            text: view.errorMessage !== "" ? view.errorMessage : view.narrowed ? "Fewer filters find more" : "Try other words"
        }
    }

    // A click anywhere else closes the open menu.
    MouseArea {
        z: 1
        anchors.fill: parent
        visible: view.openMenu !== ""
        onClicked: view.openMenu = ""
    }

    Rectangle {
        id: menu
        z: 3
        readonly property Item chip: ({ sort: sortChip, category: categoryChip, kind: kindChip, color: colorChip, shape: shapeChip, size: sizeChip })[view.openMenu] ?? null
        visible: opacity > 0.001
        opacity: chip ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
        x: chip ? Math.min(chips.x + chip.x, view.width - width) : x
        y: chip ? chips.y + chip.y + chip.height + 6 : y
        width: view.openMenu === "color" ? colorGrid.width + 28 : view.openMenu === "category" ? categoryBody.implicitWidth + 16
             : Math.max(180, options.implicitWidth + 16)
        height: view.openMenu === "color" ? colorBody.implicitHeight + 28 : view.openMenu === "category" ? categoryBody.implicitHeight + 16
              : options.implicitHeight + 16
        radius: (view.theme.border_radius ?? 16) === 0 ? 0 : 12
        color: view.theme.surface ?? Defaults.surface
        border.width: 1
        border.color: view.theme.border ?? Defaults.border

        MouseArea { anchors.fill: parent }   // clicks between the options stay here

        Column {
            id: options
            visible: view.openMenu !== "color" && view.openMenu !== "category"
            x: 8
            y: 8

            Repeater {
                model: view.openMenu === "sort" ? view.sorts : view.openMenu === "kind" ? ["general", "anime", "people"].map(k => ({ id: k, name: view.kindNames[k] }))
                     : view.openMenu === "shape" ? view.shapes : view.openMenu === "size" ? view.sizes : []

                Rectangle {
                    id: option
                    required property var modelData
                    readonly property bool chosen: view.openMenu === "sort" ? view.sortId === modelData.id
                        : view.openMenu === "kind" ? view.kinds.includes(modelData.id)
                        : view.openMenu === "size" ? view.size === modelData.id
                        : view.shape === modelData.id
                    width: Math.max(164, optionText.implicitWidth + 44)
                    height: 32
                    radius: (view.theme.border_radius ?? 16) === 0 ? 0 : 8
                    color: optionMouse.containsMouse ? view.hoverFill : view.hoverClear
                    Behavior on color { ColorAnimation { duration: Motion.durFast } }

                    Label { theme: view.theme; face: "glyphs"; x: 10; anchors.verticalCenter: parent.verticalCenter; text: "✓"; visible: option.chosen; color: view.theme.accent ?? Defaults.accent }
                    Label { id: optionText; theme: view.theme; x: 30; anchors.verticalCenter: parent.verticalCenter; text: option.modelData.name; muted: !option.chosen && !optionMouse.containsMouse
                        Behavior on color { ColorAnimation { duration: Motion.durFast } } }

                    MouseArea {
                        id: optionMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const id = option.modelData.id;
                            if (view.openMenu === "kind") {
                                // Several at once, never none: the menu stays open.
                                const on = view.kinds.includes(id);
                                if (on && view.kinds.length === 1) return;
                                view.kinds = ["general", "anime", "people"].filter(k => k === id ? !on : view.kinds.includes(k));
                                view.search();
                            } else if (view.openMenu === "sort") {
                                view.choose(() => {
                                    const [s, r] = id.split("/");
                                    view.sorting = s;
                                    if (r) view.topRange = r;
                                });
                            } else if (view.openMenu === "size") {
                                view.choose(() => view.size = id);
                            } else {
                                view.choose(() => view.shape = id);
                            }
                        }
                    }
                }
            }
        }

        // Subjects in two columns, then Styles; several at once, and the menu stays open.
        Row {
            id: categoryBody
            visible: view.openMenu === "category"
            x: 8
            y: 8
            spacing: 4

            Repeater {
                model: [{ title: "Subjects", list: view.subjects.slice(0, 8) }, { title: "", list: view.subjects.slice(8) },
                        { title: "Styles", list: view.styles }]

                Column {
                    id: column
                    required property var modelData

                    // The second column of Subjects keeps the line of the first.
                    Label { theme: view.theme; role: "caption"; muted: true; text: column.modelData.title || " "; leftPadding: 10; topPadding: 4; bottomPadding: 6 }

                    Repeater {
                        model: column.modelData.list

                        Rectangle {
                            id: category
                            required property var modelData
                            readonly property bool chosen: view.categories.includes(modelData.id)
                            width: 140
                            height: 30
                            radius: (view.theme.border_radius ?? 16) === 0 ? 0 : 8
                            color: categoryMouse.containsMouse ? view.hoverFill : view.hoverClear
                            Behavior on color { ColorAnimation { duration: Motion.durFast } }

                            Label { theme: view.theme; face: "glyphs"; x: 10; anchors.verticalCenter: parent.verticalCenter; text: "✓"; visible: category.chosen; color: view.theme.accent ?? Defaults.accent }
                            Label { theme: view.theme; x: 30; anchors.verticalCenter: parent.verticalCenter; text: category.modelData.name; muted: !category.chosen && !categoryMouse.containsMouse
                                Behavior on color { ColorAnimation { duration: Motion.durFast } } }

                            MouseArea {
                                id: categoryMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    const id = category.modelData.id;
                                    view.categories = view.categories.includes(id) ? view.categories.filter(c => c !== id) : view.categories.concat([id]);
                                    view.like = null;   // a category is a new search, not "like this one"
                                    view.search();
                                }
                            }
                        }
                    }
                }
            }
        }

        Column {
            id: colorBody
            visible: view.openMenu === "color"
            x: 14
            y: 14
            spacing: 10

            Label { theme: view.theme; role: "caption"; muted: true; text: "Mostly this color" }

            Grid {
                id: colorGrid
                columns: 10
                spacing: 6

                Repeater {
                    model: view.colors

                    Rectangle {
                        id: swatch
                        required property string modelData
                        width: 22
                        height: 22
                        radius: (view.theme.border_radius ?? 16) === 0 ? 0 : 6
                        color: "#" + modelData
                        border.width: view.color === modelData ? 2 : 1
                        border.color: view.color === modelData ? (view.theme.foreground ?? Defaults.foreground) : Qt.rgba(1, 1, 1, swatchMouse.containsMouse ? 0.5 : 0.08)
                        MouseArea {
                            id: swatchMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: view.choose(() => view.color = view.color === swatch.modelData ? "" : swatch.modelData)
                        }
                    }
                }
            }

            FilterChip {
                theme: view.theme
                menu: false
                visible: view.color !== ""
                text: "Any color"
                onClicked: view.choose(() => view.color = "")
            }
        }
    }
}
