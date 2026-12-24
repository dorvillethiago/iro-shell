pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import ".."
import "../settings"

// The curated themes as a row like the wallpapers' (WallpaperStrip): the one in use ringed and
// brought to the middle, cards shrinking and fading away from it. Each card is the theme itself:
// its name on its background and a band of its colours. Typing searches them by name; Up and
// Down step, Enter (or a click) applies, through theme/apply.py, one at a time. While typing, the
// row waits for a pause, fades out, and comes back with the matches, with the menus' little drop.
Item {
    id: strip

    property bool active: false
    property var theme: ({})
    readonly property bool square: (theme.container_radius ?? 16) === 0
    function rr(r: real): real { return square ? 0 : r; }
    signal done()

    readonly property color fg: theme.foreground ?? Defaults.foreground
    readonly property color muted: theme.foreground_muted ?? Defaults.foregroundMuted
    readonly property color accent: theme.accent ?? Defaults.accent
    readonly property color bg: theme.background ?? Defaults.background
    // A card's size: small enough that a third of the second neighbour each side shows
    readonly property int cardWidth: 204
    readonly property int cardHeight: 115
    readonly property int cardRadius: square ? 0 : Math.max(6, Math.min(16, theme.container_radius ?? 16))
    readonly property alias wheelRow: row  // scrolls by the wheel itself

    opacity: active ? 1 : 0
    visible: opacity > 0.01
    // It leaves as a whole and arrives part by part: the header once the island is wide enough for
    // it, the cards from the middle outward
    Behavior on opacity { id: fade; NumberAnimation { duration: fade.targetValue === 0 ? Motion.durFast : 0 } }
    property int lead: 70
    Arrival { id: arrival; shown: strip.active; lead: strip.lead }
    readonly property real headerIn: arrival.at(120 - arrival.led, 210)

    implicitWidth: 680
    implicitHeight: headerRow.height + 14 + cardHeight + 16

    // ---- The themes: theme/colors.json, as Settings > Themes reads it
    FileView {
        id: catalogFile
        path: Quickshell.env("IRO_COLORS_JSON") || (Quickshell.env("HOME") + "/dotfiles/theme/colors.json")
        blockLoading: true
        watchChanges: true                 // themes added or taken out reach the row
        onFileChanged: reload()
        printErrors: false
        onLoaded: strip.parseCatalog()
    }
    // Material You's colors as last made from the wallpaper (theme/material.py), for its card
    FileView {
        id: materialFile
        path: Quickshell.env("HOME") + "/.cache/theme/material.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: strip.parseCatalog()
    }
    function madeFromWallpaper(entry: var): var {
        let made = null;
        try { made = JSON.parse(materialFile.text() || "{}").theme; } catch (e) {}
        return entry.dynamic && made ? Object.assign({}, entry, made, { name: entry.name, dynamic: true }) : entry;
    }
    property var all: []
    function parseCatalog(): void {
        try {
            const raw = JSON.parse(catalogFile.text() || "{}").themes ?? {};
            all = Object.keys(raw).map(id => {
                const t = strip.madeFromWallpaper(raw[id]);
                const n = t.ansi?.normal ?? {};
                return Object.assign({ id: id, colours: [t.accent, t.support, n.red, n.green, n.yellow, n.blue].filter(Boolean) }, t);
            });
        } catch (e) {}
    }
    Component.onCompleted: parseCatalog()

    // ---- Searching: what was typed (`query`, in the header at once) and what the row shows
    // (`shownQuery`, once typing pauses, between a fade out and in)
    property string query: ""
    property string shownQuery: ""
    readonly property var list: {
        const q = shownQuery.trim().toLowerCase();
        return q === "" ? all : all.filter(t => (t.name ?? t.id).toLowerCase().includes(q));
    }
    readonly property int count: list.length
    onQueryChanged: if (active) pause.restart()
    Timer {
        id: pause
        interval: 300
        onTriggered: if (strip.query !== strip.shownQuery) swap.restart()
    }
    SequentialAnimation {
        id: swap
        NumberAnimation { target: rowBox; property: "opacity"; to: 0; duration: Motion.durInstant }
        ScriptAction { script: strip.showQuery() }
        ParallelAnimation {
            NumberAnimation { target: rowBox; property: "opacity"; to: 1; duration: Motion.durNormal; easing.type: Motion.easeStandard }
            NumberAnimation { target: rowDrop; property: "y"; from: -4; to: 0; duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }
    }
    // The row takes the search: the choice stays if it still matches, else the theme in use,
    // else the first; in the middle, at once (the row is hidden while this happens)
    function showQuery(): void {
        const keep = list[row.currentIndex]?.id;
        shownQuery = query;
        row.forceLayout();
        let i = list.findIndex(t => t.id === keep);
        if (i < 0) i = list.findIndex(t => t.id === inUse);
        place(Math.max(0, i));
    }
    // Typing is done (Enter): no waiting, no fade
    function settle(): void {
        pause.stop();
        swap.stop();
        if (query !== shownQuery) showQuery();
        rowBox.opacity = 1;
        rowDrop.y = 0;
    }
    function place(i: int): void {
        wheelEase.stop();
        row.currentIndex = i;
        row.contentX = Math.max(row.firstX, Math.min(row.lastX, row.firstX + i * row.slot));
    }

    // ---- Applying: the one asked for shows as in use at once; a request made while one runs
    // waits, only the newest, and none is ever cut short
    property string asked: ""
    readonly property string inUse: asked !== "" ? asked : (theme.theme ?? "")
    property string queued: ""
    property string runningId: ""      // the one apply.py is busy with
    property string error: ""
    Process {
        id: applyProc
        stderr: StdioCollector { id: applyErr }
        onExited: code => {
            if (code !== 0) console.warn("ThemeStrip: apply.py --theme " + strip.runningId + " failed: " + applyErr.text.trim());
            strip.error = code === 0 ? "" : "Couldn't apply " + (strip.all.find(t => t.id === strip.runningId)?.name ?? "the theme");
            if (strip.queued !== "") {
                const next = strip.queued;
                strip.queued = "";
                Qt.callLater(() => strip.start(next));
            } else {
                strip.applying = false;
                // Failed, or the theme already arrived meanwhile: back to what theme.json says
                if (code !== 0 || strip.asked === (strip.theme.theme ?? "")) strip.asked = "";
            }
        }
    }
    property bool applying: false   // our own flag: Process.running turns true late
    // The theme in use arrives (theme.json): the request is done
    onThemeChanged: if (!applying && asked === (theme.theme ?? "")) asked = ""
    function apply(id: string): void {
        if (!id || id === inUse) return;
        asked = id;
        if (applying) {
            queued = id;
            return;
        }
        start(id);
    }
    function start(id: string): void {
        runningId = id;
        applying = true;
        error = "";
        applyProc.command = ["python3", Quickshell.env("HOME") + "/dotfiles/theme/apply.py", "--theme", id];
        applyProc.running = true;
    }

    // Each opening: no search, the one in use in the middle, with the keys here
    onActiveChanged: {
        if (active) {
            catalogFile.reload();   // read again on each opening, as Settings does
            parseCatalog();
            query = "";
            shownQuery = "";
            pause.stop();
            swap.stop();
            rowBox.opacity = 1;
            rowDrop.y = 0;
            row.forceLayout();
            place(Math.max(0, list.findIndex(t => t.id === inUse)));
            Qt.callLater(() => row.forceActiveFocus());
        }
    }

    // ---- The search, and how many there are
    Item {
        id: headerRow
        width: strip.width
        height: 20
        opacity: strip.headerIn
        transform: Translate { y: 6 * (1 - strip.headerIn) }
        Text {
            id: glass
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            text: "󰍉"
            color: strip.muted
            font.family: Type.glyphs
            font.pixelSize: Type.body
        }
        // What to do, until something is typed; then what was typed. The two cross-fade
        Text {
            textFormat: Text.PlainText
            x: queryText.x
            anchors.verticalCenter: parent.verticalCenter
            text: "Type to search themes"
            color: strip.muted
            font.family: Type.sans
            font.pixelSize: Type.body
            opacity: strip.query === "" ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
        }
        Text {
            id: queryText
            textFormat: Text.PlainText
            anchors.left: glass.right
            anchors.leftMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: strip.query
            color: strip.fg
            font.family: Type.sans
            font.pixelSize: Type.body
        }
        // The caret: it glides after the letters, stays lit while typing and breathes when still
        Item {
            id: caret
            x: queryText.x + queryText.implicitWidth + 1
            Behavior on x { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: 14
            opacity: strip.query !== "" ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
            Rectangle {
                id: caretLine
                anchors.fill: parent
                color: strip.fg
            }
            SequentialAnimation {
                id: breathe
                running: strip.active && strip.query !== ""
                loops: Animation.Infinite
                PauseAnimation { duration: 500 }
                NumberAnimation { target: caretLine; property: "opacity"; to: 0.15; duration: 450; easing.type: Easing.InOutSine }
                NumberAnimation { target: caretLine; property: "opacity"; to: 1; duration: 450; easing.type: Easing.InOutSine }
            }
            Connections {
                target: strip
                function onQueryChanged() {
                    caretLine.opacity = 1;
                    if (breathe.running) breathe.restart();
                }
            }
        }
        FadeText {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            shown: strip.error !== "" ? strip.error
                : strip.shownQuery === "" ? strip.all.length + " themes"
                : strip.count === 0 ? "No match"
                : strip.count + " of " + strip.all.length
            color: strip.muted
            elide: Text.ElideLeft
            width: Math.min(implicitWidth, strip.width / 2)
            horizontalAlignment: Text.AlignRight
            font.family: Type.sans
            font.pixelSize: Type.caption
        }
    }

    // The row, and what shows when nothing matches: they fade and drop together on a search
    Item {
        id: rowBox
        y: headerRow.height + 14
        width: strip.width
        height: strip.cardHeight
        transform: Translate { id: rowDrop }

        Text {
            textFormat: Text.PlainText
            anchors.centerIn: parent
            text: "No theme is called “" + strip.shownQuery.trim() + "”"
            color: strip.muted
            font.family: Type.sans
            font.pixelSize: Type.body
            visible: strip.count === 0
            opacity: arrival.at(80, 210)
        }

        ListView {
            id: row
            width: strip.width
            height: strip.cardHeight
            orientation: ListView.Horizontal
            spacing: 14
            clip: true
            readonly property int slot: strip.cardWidth + spacing
            leftMargin: (width - strip.cardWidth) / 2
            rightMargin: leftMargin
            readonly property real firstX: originX - leftMargin
            readonly property real lastX: Math.max(firstX, originX + contentWidth + rightMargin - width)
            model: strip.count
            highlightRangeMode: ListView.NoHighlightRange
            boundsBehavior: Flickable.StopAtBounds
            // The cards are drawn closer in than they stand: without a card's room more at each end, the
            // outer ones would vanish while still in view, and blink as the row settles
            displayMarginBeginning: slot
            displayMarginEnd: slot
            layer.enabled: true
            layer.effect: ScrollFade {
                view: row
                horizontal: true
            }

            // Typing searches; Up steps to the next theme and Down back; Enter applies; Escape
            // clears the search, then closes. Left and Right go on to the panel, which changes tabs
            keyNavigationEnabled: false
            Keys.onPressed: event => {
                const k = event.key;
                if (k === Qt.Key_Up || k === Qt.Key_Down) {
                    strip.settle();
                    strip.centre(currentIndex + (k === Qt.Key_Up ? 1 : -1));
                } else if (k === Qt.Key_Return || k === Qt.Key_Enter) {
                    strip.settle();
                    strip.apply(strip.list[currentIndex]?.id ?? "");
                } else if (k === Qt.Key_Escape) {
                    if (strip.query !== "") strip.query = "";
                    else strip.done();
                } else if (k === Qt.Key_Backspace) {
                    if (strip.query === "") return;
                    strip.query = (event.modifiers & Qt.ControlModifier) ? "" : strip.query.slice(0, -1);
                } else if (event.text !== "" && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
                           && event.text.charCodeAt(0) >= 32 && event.text.charCodeAt(0) !== 127) {
                    strip.query += event.text;
                } else {
                    return;
                }
                event.accepted = true;
            }

            property real wheelTo: 0
            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => {
                    const d = event.angleDelta.y;
                    const from = wheelEase.running ? row.wheelTo : row.contentX;
                    row.wheelTo = Math.max(row.firstX, Math.min(row.lastX, from - d));
                    wheelEase.restart();
                }
            }
            NumberAnimation {
                id: wheelEase
                target: row
                property: "contentX"
                to: row.wheelTo
                duration: Motion.durNormal
                easing.type: Motion.easeSpring
                easing.overshoot: 0.9
            }

            // A theme's card, with the wallpapers' depth (WallpaperStrip): smaller, closer in and
            // faded toward the background the further it is from the middle
            delegate: Item {
                id: card
                required property int index
                readonly property var modelData: strip.list[index] ?? ({})
                readonly property bool inUse: modelData.id === strip.inUse
                readonly property bool current: ListView.isCurrentItem
                property real ring: inUse ? 1 : 0
                Behavior on ring { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
                readonly property real away: (x + width / 2 - row.contentX - row.width / 2) / row.slot
                readonly property real near: Math.min(Math.abs(away), 1)
                readonly property real far: Math.max(0, Math.min(Math.abs(away), 2) - 1)
                readonly property real size: 1 - 0.26 * near - 0.14 * far
                readonly property real light: 1 - 0.5 * near - 0.18 * far
                readonly property real shrunk: {
                    const u = Math.abs(away);
                    if (u <= 1) return 0.13 * u * u;
                    if (u <= 2) return 0.13 + 0.26 * (u - 1) + 0.07 * (u - 1) * (u - 1);
                    return 0.46 + 0.4 * (u - 2);
                }
                width: strip.cardWidth
                height: row.height
                z: -Math.abs(away)
                opacity: strip.applying && !inUse ? 0.6 : 1
                Behavior on opacity { NumberAnimation { duration: Motion.durFast } }

                Item {
                    id: face
                    x: (card.away > 0 ? -1 : 1) * row.slot * card.shrunk
                    readonly property real late: 40 * Math.min(3, Math.abs(card.away))
                    opacity: arrival.at(30 + late, 210)
                    scale: card.size
                    width: strip.cardWidth
                    height: strip.cardHeight

                    // The theme: its name on its background, a band of its colours along the bottom
                    Item {
                        id: swatch
                        anchors.fill: parent
                        anchors.margins: 4 * card.ring
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            maskEnabled: true
                            maskSource: roundMask
                            maskThresholdMin: 0.5
                            maskSpreadAtMin: 1.0
                        }
                        Rectangle {
                            anchors.fill: parent
                            color: card.modelData.background ?? Defaults.background
                        }
                        Text {
                            textFormat: Text.PlainText
                            x: 13
                            y: 13
                            width: parent.width - 26
                            elide: Text.ElideRight
                            text: card.modelData.name ?? card.modelData.id ?? ""
                            color: card.modelData.foreground ?? Defaults.foreground
                            font.family: Type.sans
                            font.pixelSize: Type.body
                            font.weight: card.current ? Type.strong : Font.Normal
                        }
                        Text {
                            textFormat: Text.PlainText
                            x: 13
                            y: 34
                            text: card.modelData.dynamic ? "From wallpaper" : card.modelData.light ? "Light" : "Dark"
                            color: card.modelData.foreground_muted ?? Defaults.foregroundMuted
                            font.family: Type.sans
                            font.pixelSize: Type.caption
                        }
                        Row {
                            id: band
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: 24
                            Repeater {
                                model: card.modelData.colours ?? []
                                Rectangle {
                                    required property string modelData
                                    required property int index
                                    // Arriving, the colours come up one after another
                                    transform: Translate { y: band.height * (1 - arrival.at(80 + face.late + 26 * index, 220)) }
                                    width: band.width / Math.max(1, card.modelData.colours?.length ?? 1)
                                    height: band.height
                                    color: modelData
                                }
                            }
                        }
                    }
                    Item {
                        id: roundMask
                        anchors.fill: swatch
                        visible: false
                        layer.enabled: true
                        Rectangle {
                            anchors.fill: parent
                            radius: strip.rr(Math.max(0, strip.cardRadius - 4 * card.ring))
                        }
                    }
                    // The theme's own edge, so a background like the panel's still has a shape
                    Rectangle {
                        anchors.fill: swatch
                        radius: strip.rr(Math.max(0, strip.cardRadius - 4 * card.ring))
                        color: "transparent"
                        border.width: 1
                        border.color: card.modelData.border ?? Defaults.border
                    }
                    // Further from the middle: faded toward the background (under the outline and ring)
                    Rectangle {
                        anchors.fill: parent
                        radius: strip.cardRadius
                        color: strip.bg
                        opacity: 1 - card.light
                    }
                    // Chosen with the keys or clicked: a clear line
                    Rectangle {
                        anchors.fill: parent
                        radius: strip.cardRadius
                        color: "transparent"
                        border.width: 2
                        border.color: Qt.rgba(strip.fg.r, strip.fg.g, strip.fg.b, 0.85)
                        opacity: card.current ? 1 - card.ring : 0
                        visible: opacity > 0
                        Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
                    }
                    // In use (or asked for): the accent ring
                    Rectangle {
                        anchors.fill: parent
                        radius: strip.cardRadius
                        color: "transparent"
                        border.width: 2
                        border.color: strip.accent
                        opacity: card.ring
                        visible: opacity > 0
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            strip.centre(card.index);
                            strip.apply(card.modelData.id);
                        }
                    }
                }
            }
        }
    }

    function centre(i: int): void {
        if (i < 0 || i >= count) return;
        row.currentIndex = i;
        row.wheelTo = Math.max(row.firstX, Math.min(row.lastX, row.firstX + i * row.slot));
        wheelEase.restart();
    }
}
