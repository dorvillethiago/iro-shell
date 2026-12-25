pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import ".."
import "../settings"

// The Find tab. Its source is a menu at the start of the search field: Wallhaven, safe-for-work
// pictures by default at least as big as the biggest screen, or Bing (BingView, which the page
// shows under the field). The filters are a menu behind the icon at the field's end, each opening
// its own; the ones that narrow the search show as chips under the field, a click clearing one.
// More pictures load as the end comes into view. Clicking one asks the page to preview it.
Item {
    id: searchView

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

    readonly property bool bing: page.source === "bing"
    readonly property bool showing: visible && !bing   // Wallhaven's results are on screen
    readonly property real fieldBottom: field.y + field.height
    readonly property var filterIds: ["sort", "category", "kind", "color", "shape", "size"]
    readonly property var sources: [{ id: "wallhaven", name: "Wallhaven", about: "Search millions of pictures" },
                                    { id: "bing", name: "Bing", about: "A new picture every day" }]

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

    function valueOf(id): string {
        switch (id) {
        case "sort": return sorts.find(s => s.id === sortId)?.name ?? "";
        case "category": return categories.length === 0 ? "Any category" : categories.map(c => categoryName(c)).join(", ");
        case "kind": return kinds.length === 3 ? "All kinds" : kinds.map(k => kindNames[k]).join(", ");
        case "color": return color === "" ? "Any color" : "Color";
        case "shape": return shapes.find(s => s.id === shape)?.name ?? "";
        case "size": return size === "any" ? "Any size" : "Big enough";
        }
        return "";
    }
    function isSet(id): bool {
        switch (id) {
        case "sort": return sortId !== "favorites";
        case "category": return categories.length > 0;
        case "kind": return kinds.length !== 3;
        case "color": return color !== "";
        case "shape": return shape !== "any";
        case "size": return size !== "screens";
        }
        return false;
    }
    // A chip under the field clears its filter.
    function clear(id): void {
        switch (id) {
        case "sort": sorting = "favorites"; topRange = "year"; break;
        case "category": categories = []; break;
        case "kind": kinds = ["general", "anime", "people"]; break;
        case "color": color = ""; break;
        case "shape": shape = "any"; break;
        case "size": size = "screens"; break;
        }
        openMenu = "";
        search();
    }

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

    readonly property Item menuShown: openMenu !== "" ? menu : null   // what the keys move in then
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
                 total: found ? total : 0, y: found ? grid.scrolled : 0 };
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
        if (restoreY < 0 || grid.view.height <= 0) return;
        if (grid.scrollTo(restoreY)) restoreY = -1;
    }

    Connections {
        target: grid.view
        function onContentHeightChanged(): void { searchView.scrollBack(); }
        function onHeightChanged(): void { searchView.scrollBack(); }
        function onMovementStarted(): void { searchView.restoreY = -1; }   // scrolled by hand: that wins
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

    onVisibleChanged: if (!visible) openMenu = ""
    onShowingChanged: if (showing && !searched) search()

    Process {
        id: proc
        stdout: StdioCollector { id: out }
        onExited: (code) => {
            searchView.searching = false;
            if (searchView.searchAgain) {
                searchView.searchAgain = false;   // the answer was for the search before
                searchView.more();
                return;
            }
            if (code !== 0) searchView.errorMessage = "Couldn't search Wallhaven";
            else searchView.answered(out.text);
            Qt.callLater(grid.check);   // the first page may not fill the view
        }
    }

    // Typing searches once it pauses: Wallhaven allows 45 searches a minute.
    Timer {
        id: pause
        interval: 700
        onTriggered: searchView.search()
    }

    // 1 px in from the page's edges, which clip: borders on them would be cut.
    Field {
        id: field
        theme: searchView.theme
        x: 1
        width: parent.width - 2
        inset: sourcePicker.width + 4
        insetEnd: searchView.bing ? 0 : filtersButton.width
        note: searchView.bing ? "A new picture every day; here are the last 15" : ""
        placeholder: searchView.like ? "Pictures like the one you picked" : "Search, like mountains or city night; -word leaves it out"
        onTextChanged: {
            if (searchView.restoring) return;
            if (text !== "") searchView.like = null;
            pause.restart();
        }
        onSubmitted: {
            pause.stop();
            searchView.search();
        }
    }

    // Where the pictures come from, inside the field's start.
    Rectangle {
        id: sourcePicker
        z: 2
        x: field.x + 3
        y: searchView.fieldBottom - 31
        height: 28
        width: sourceName.implicitWidth + 38
        radius: (searchView.theme.border_radius ?? 16) === 0 ? 0 : 6
        color: searchView.hoverFill

        Label {
            id: sourceName
            theme: searchView.theme
            x: 12
            anchors.verticalCenter: parent.verticalCenter
            text: searchView.sources.find(s => s.id === searchView.page.source)?.name ?? ""
            font.weight: Type.strong
        }
        Label {
            theme: searchView.theme
            face: "glyphs"
            role: "icon"
            muted: true
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: "󰅀"
            rotation: searchView.openMenu === "source" ? 180 : 0
            Behavior on rotation { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: searchView.toggleMenu("source")
        }
    }

    // The filters, behind an icon at the field's end; a dot while any narrows the search.
    Rectangle {
        id: filtersButton
        objectName: "filters"
        z: 2
        x: field.x + field.width - 31
        y: searchView.fieldBottom - 31
        width: 28
        height: 28
        radius: (searchView.theme.border_radius ?? 16) === 0 ? 0 : 6
        readonly property color accent: searchView.theme.accent ?? Defaults.accent
        color: searchView.narrowed ? Qt.rgba(accent.r, accent.g, accent.b, 0.14)
             : filtersMouse.containsMouse || searchView.openMenu !== "" && searchView.openMenu !== "source" ? searchView.hoverFill : searchView.hoverClear
        Behavior on color { ColorAnimation { duration: Motion.durFast } }
        opacity: searchView.bing ? 0 : 1
        visible: opacity > 0.001
        Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }

        Label {
            theme: searchView.theme
            face: "glyphs"
            role: "icon"
            anchors.centerIn: parent
            text: "󰘮"
            color: searchView.narrowed ? filtersButton.accent : filtersMouse.containsMouse ? (searchView.theme.foreground ?? Defaults.foreground)
                                                                : (searchView.theme.foreground_muted ?? Defaults.foregroundMuted)
            Behavior on color { ColorAnimation { duration: Motion.durFast } }
        }
        Rectangle {
            x: 19
            y: 4
            width: 7
            height: 7
            radius: 3.5
            color: filtersButton.accent
            opacity: searchView.narrowed ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
        }
        MouseArea {
            id: filtersMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: searchView.openMenu = searchView.openMenu === "" || searchView.openMenu === "source" ? "filters" : ""
        }
    }

    // The filters that narrow the search, each a chip that clears it; open only while there are some.
    Item {
        id: band
        z: 2   // above the catcher below
        anchors.top: field.bottom
        x: 1
        width: parent.width - 2
        readonly property bool shown: searchView.narrowed && !searchView.bing
        height: shown ? chips.implicitHeight + 10 : 0
        Behavior on height { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
        clip: true
        opacity: shown ? 1 : 0
        visible: opacity > 0.001
        Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }

        Flow {
            id: chips
            y: 10
            width: parent.width
            spacing: 8

            Repeater {
                model: searchView.filterIds.filter(id => searchView.isSet(id))
                FilterChip {
                    required property string modelData
                    theme: searchView.theme
                    menu: false
                    active: true
                    text: searchView.valueOf(modelData) + "  ✕"
                    dot: modelData === "color" ? "#" + searchView.color : "transparent"
                    onClicked: searchView.clear(modelData)
                }
            }
            FilterChip {
                theme: searchView.theme
                visible: searchView.like !== null
                menu: false
                active: true
                text: "Like the picked one  ✕"
                onClicked: searchView.choose(() => searchView.like = null)
            }
            FilterChip {
                theme: searchView.theme
                menu: false
                text: "Reset"
                onClicked: {
                    searchView.openMenu = "";
                    searchView.reset();
                }
            }
            // How many there are: each filter narrows it.
            Label {
                theme: searchView.theme
                role: "caption"
                face: "mono"
                muted: true
                height: 30
                verticalAlignment: Text.AlignVCenter
                visible: searchView.results.length > 0
                text: searchView.total.toLocaleString(Qt.locale("en_US"), "f", 0) + (searchView.total === 1 ? " picture" : " pictures")
            }
        }
    }

    ResultGrid {
        id: grid
        page: searchView.page // qmllint disable incompatible-type
        anchors.top: band.bottom
        anchors.topMargin: 12
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        items: searchView.results
        loading: searchView.searching || (!searchView.searched && searchView.showing)
        opacity: searchView.bing ? 0 : 1
        visible: opacity > 0.001
        Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
        onNearEnd: searchView.more()
    }

    Column {
        anchors.centerIn: grid
        spacing: 6
        visible: searchView.results.length === 0 && !grid.loading && searchView.searched && !searchView.bing
        Label {
            theme: searchView.theme
            role: "heading"
            anchors.horizontalCenter: parent.horizontalCenter
            text: searchView.errorMessage !== "" ? "Couldn't search" : "Nothing found"
        }
        Label {
            theme: searchView.theme
            role: "caption"
            anchors.horizontalCenter: parent.horizontalCenter
            text: searchView.errorMessage !== "" ? searchView.errorMessage : searchView.narrowed ? "Fewer filters find more" : "Try other words"
        }
    }

    // A click anywhere else closes the open menu.
    MouseArea {
        z: 1
        anchors.fill: parent
        visible: searchView.openMenu !== ""
        onClicked: searchView.openMenu = ""
    }

    Rectangle {
        id: menu
        z: 3
        // What it shows. One menu at a time: going to another (Filters to Sort, and back), this
        // one fades out whole, and the next fades in in its place, as if opened on its own.
        property string shown: ""
        readonly property string open: shown
        readonly property Item chip: shown === "source" ? sourcePicker : filtersButton
        readonly property int head: searchView.filterIds.includes(shown) ? back.height + 4 : 0   // the way back to Filters
        Connections {
            target: searchView
            function onOpenMenuChanged(): void { menu.follow(); }
        }
        function follow(): void {
            const want = searchView.openMenu;
            swap.stop();
            fadeIn.stop();
            fadeOut.stop();
            if (want === "") {
                fadeOut.start();
            } else if (!visible || shown === "" || shown === want) {
                shown = want;
                fadeIn.start();
            } else {
                swap.start();   // out with this one, then in with the next
            }
        }
        NumberAnimation { id: fadeIn; target: menu; property: "opacity"; to: 1; duration: Motion.durFast; easing.type: Motion.easeStandard }
        NumberAnimation { id: fadeOut; target: menu; property: "opacity"; to: 0; duration: Motion.durFast; easing.type: Motion.easeStandard }
        SequentialAnimation {
            id: swap
            NumberAnimation { target: menu; property: "opacity"; to: 0; duration: Motion.durFast; easing.type: Motion.easeStandard }
            ScriptAction { script: menu.shown = searchView.openMenu }
            NumberAnimation { target: menu; property: "opacity"; to: 1; duration: Motion.durFast; easing.type: Motion.easeStandard }
        }
        visible: opacity > 0.001
        opacity: 0
        x: Math.max(0, Math.min(chip.x + (chip === sourcePicker ? 0 : chip.width - width), searchView.width - width))
        y: chip.y + chip.height + 6 - Math.round((1 - opacity) * 4)   // drops 4 px into place as it comes
        width: open === "color" ? colorGrid.width + 28 : open === "category" ? categoryBody.implicitWidth + 16
             : open === "source" ? sourceBody.implicitWidth + 16 : open === "filters" ? filtersBody.implicitWidth + 16 : Math.max(180, options.implicitWidth + 16)
        height: head + (open === "color" ? colorBody.implicitHeight + 28 : open === "category" ? categoryBody.implicitHeight + 16
              : open === "source" ? sourceBody.implicitHeight + 16 : open === "filters" ? filtersBody.implicitHeight + 16 : options.implicitHeight + 16)
        radius: (searchView.theme.border_radius ?? 16) === 0 ? 0 : 12
        color: searchView.theme.surface ?? Defaults.surface
        border.width: 1
        border.color: searchView.theme.border ?? Defaults.border

        MouseArea { anchors.fill: parent }   // clicks between the options stay here

        // In a filter's own menu: back to the list of filters.
        Rectangle {
            id: back
            visible: menu.head > 0
            x: 8
            y: 8
            width: menu.width - 16
            height: 30
            radius: (searchView.theme.border_radius ?? 16) === 0 ? 0 : 8
            color: backMouse.containsMouse ? searchView.hoverFill : searchView.hoverClear
            Behavior on color { ColorAnimation { duration: Motion.durFast } }
            Label { theme: searchView.theme; face: "glyphs"; role: "icon"; muted: true; x: 6; anchors.verticalCenter: parent.verticalCenter; text: "󰅁" }
            Label { theme: searchView.theme; x: 30; anchors.verticalCenter: parent.verticalCenter; muted: !backMouse.containsMouse; text: "Filters" }
            MouseArea {
                id: backMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: searchView.openMenu = "filters"
            }
        }

        // The filters, each with what it's set to; one opens its own menu here.
        Column {
            id: filtersBody
            visible: menu.shown === "filters"
            x: 8
            y: 8

            Repeater {
                model: [{ id: "sort", name: "Sort" }, { id: "category", name: "Category" }, { id: "kind", name: "Kind" },
                        { id: "color", name: "Color" }, { id: "shape", name: "Shape" }, { id: "size", name: "Size" }]

                Rectangle {
                    id: filterRow
                    required property var modelData
                    readonly property bool set: searchView.isSet(modelData.id)
                    width: 280
                    height: 34
                    radius: (searchView.theme.border_radius ?? 16) === 0 ? 0 : 8
                    color: filterMouse.containsMouse ? searchView.hoverFill : searchView.hoverClear
                    Behavior on color { ColorAnimation { duration: Motion.durFast } }

                    Label { theme: searchView.theme; x: 10; anchors.verticalCenter: parent.verticalCenter; text: filterRow.modelData.name; muted: !filterMouse.containsMouse }
                    Row {
                        anchors.right: parent.right
                        anchors.rightMargin: 28
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6
                        Rectangle {
                            visible: filterRow.modelData.id === "color" && filterRow.set
                            anchors.verticalCenter: parent.verticalCenter
                            width: 10
                            height: 10
                            radius: 5
                            color: "#" + searchView.color
                        }
                        Label {
                            theme: searchView.theme
                            width: Math.min(implicitWidth, 150)
                            elide: Text.ElideRight
                            text: searchView.valueOf(filterRow.modelData.id)
                            color: filterRow.set ? (searchView.theme.accent ?? Defaults.accent) : (searchView.theme.foreground_muted ?? Defaults.foregroundMuted)
                        }
                    }
                    Label { theme: searchView.theme; face: "glyphs"; role: "icon"; muted: true; anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; text: "󰅂" }

                    MouseArea {
                        id: filterMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: searchView.openMenu = filterRow.modelData.id
                    }
                }
            }
        }

        Column {
            id: options
            visible: !["color", "category", "source", "filters"].includes(menu.shown)
            x: 8
            y: 8 + menu.head

            Repeater {
                model: menu.shown === "sort" ? searchView.sorts : menu.shown === "kind" ? ["general", "anime", "people"].map(k => ({ id: k, name: searchView.kindNames[k] }))
                     : menu.shown === "shape" ? searchView.shapes : menu.shown === "size" ? searchView.sizes : []

                Rectangle {
                    id: option
                    required property var modelData
                    readonly property bool chosen: menu.shown === "sort" ? searchView.sortId === modelData.id
                        : menu.shown === "kind" ? searchView.kinds.includes(modelData.id)
                        : menu.shown === "size" ? searchView.size === modelData.id
                        : searchView.shape === modelData.id
                    width: Math.max(164, optionText.implicitWidth + 44)
                    height: 32
                    radius: (searchView.theme.border_radius ?? 16) === 0 ? 0 : 8
                    color: optionMouse.containsMouse ? searchView.hoverFill : searchView.hoverClear
                    Behavior on color { ColorAnimation { duration: Motion.durFast } }

                    Label { theme: searchView.theme; face: "glyphs"; x: 10; anchors.verticalCenter: parent.verticalCenter; text: "✓"; visible: option.chosen; color: searchView.theme.accent ?? Defaults.accent }
                    Label { id: optionText; theme: searchView.theme; x: 30; anchors.verticalCenter: parent.verticalCenter; text: option.modelData.name; muted: !option.chosen && !optionMouse.containsMouse
                        Behavior on color { ColorAnimation { duration: Motion.durFast } } }

                    MouseArea {
                        id: optionMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const id = option.modelData.id;
                            if (searchView.openMenu === "kind") {
                                // Several at once, never none: the menu stays open.
                                const on = searchView.kinds.includes(id);
                                if (on && searchView.kinds.length === 1) return;
                                searchView.kinds = ["general", "anime", "people"].filter(k => k === id ? !on : searchView.kinds.includes(k));
                                searchView.search();
                            } else if (searchView.openMenu === "sort") {
                                searchView.choose(() => {
                                    const [s, r] = id.split("/");
                                    searchView.sorting = s;
                                    if (r) searchView.topRange = r;
                                });
                            } else if (searchView.openMenu === "size") {
                                searchView.choose(() => searchView.size = id);
                            } else {
                                searchView.choose(() => searchView.shape = id);
                            }
                        }
                    }
                }
            }
        }

        // The sources, each with what it is.
        Column {
            id: sourceBody
            visible: menu.shown === "source"
            x: 8
            y: 8

            Repeater {
                model: searchView.sources

                Rectangle {
                    id: sourceOption
                    required property var modelData
                    readonly property bool chosen: searchView.page.source === modelData.id
                    width: Math.max(240, sourceText.implicitWidth + 44)
                    height: 48
                    radius: (searchView.theme.border_radius ?? 16) === 0 ? 0 : 8
                    color: sourceMouse.containsMouse ? searchView.hoverFill : searchView.hoverClear
                    Behavior on color { ColorAnimation { duration: Motion.durFast } }

                    Label { theme: searchView.theme; face: "glyphs"; x: 10; y: 8; text: "✓"; visible: sourceOption.chosen; color: searchView.theme.accent ?? Defaults.accent }
                    Column {
                        id: sourceText
                        x: 30
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Label { theme: searchView.theme; text: sourceOption.modelData.name; muted: !sourceOption.chosen && !sourceMouse.containsMouse
                            Behavior on color { ColorAnimation { duration: Motion.durFast } } }
                        Label { theme: searchView.theme; role: "caption"; text: sourceOption.modelData.about }
                    }

                    MouseArea {
                        id: sourceMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            searchView.openMenu = "";
                            searchView.page.source = sourceOption.modelData.id;
                        }
                    }
                }
            }
        }

        // Subjects in two columns, then Styles; several at once, and the menu stays open.
        Row {
            id: categoryBody
            visible: menu.shown === "category"
            x: 8
            y: 8 + menu.head
            spacing: 4

            Repeater {
                model: [{ title: "Subjects", list: searchView.subjects.slice(0, 8) }, { title: "", list: searchView.subjects.slice(8) },
                        { title: "Styles", list: searchView.styles }]

                Column {
                    id: column
                    required property var modelData

                    // The second column of Subjects keeps the line of the first.
                    Label { theme: searchView.theme; role: "caption"; muted: true; text: column.modelData.title || " "; leftPadding: 10; topPadding: 4; bottomPadding: 6 }

                    Repeater {
                        model: column.modelData.list

                        Rectangle {
                            id: category
                            required property var modelData
                            readonly property bool chosen: searchView.categories.includes(modelData.id)
                            width: 140
                            height: 30
                            radius: (searchView.theme.border_radius ?? 16) === 0 ? 0 : 8
                            color: categoryMouse.containsMouse ? searchView.hoverFill : searchView.hoverClear
                            Behavior on color { ColorAnimation { duration: Motion.durFast } }

                            Label { theme: searchView.theme; face: "glyphs"; x: 10; anchors.verticalCenter: parent.verticalCenter; text: "✓"; visible: category.chosen; color: searchView.theme.accent ?? Defaults.accent }
                            Label { theme: searchView.theme; x: 30; anchors.verticalCenter: parent.verticalCenter; text: category.modelData.name; muted: !category.chosen && !categoryMouse.containsMouse
                                Behavior on color { ColorAnimation { duration: Motion.durFast } } }

                            MouseArea {
                                id: categoryMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    const id = category.modelData.id;
                                    searchView.categories = searchView.categories.includes(id) ? searchView.categories.filter(c => c !== id) : searchView.categories.concat([id]);
                                    searchView.like = null;   // a category is a new search, not "like this one"
                                    searchView.search();
                                }
                            }
                        }
                    }
                }
            }
        }

        Column {
            id: colorBody
            visible: menu.shown === "color"
            x: 14
            y: 14 + menu.head
            spacing: 10

            Label { theme: searchView.theme; role: "caption"; muted: true; text: "Mostly this color" }

            Grid {
                id: colorGrid
                columns: 10
                spacing: 6

                Repeater {
                    model: searchView.colors

                    Rectangle {
                        id: swatch
                        required property string modelData
                        width: 22
                        height: 22
                        radius: (searchView.theme.border_radius ?? 16) === 0 ? 0 : 6
                        color: "#" + modelData
                        border.width: searchView.color === modelData ? 2 : 1
                        border.color: searchView.color === modelData ? (searchView.theme.foreground ?? Defaults.foreground) : Qt.rgba(1, 1, 1, swatchMouse.containsMouse ? 0.5 : 0.08)
                        MouseArea {
                            id: swatchMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: searchView.choose(() => searchView.color = searchView.color === swatch.modelData ? "" : swatch.modelData)
                        }
                    }
                }
            }

            FilterChip {
                theme: searchView.theme
                menu: false
                visible: searchView.color !== ""
                text: "Any color"
                onClicked: searchView.choose(() => searchView.color = "")
            }
        }
    }
}
