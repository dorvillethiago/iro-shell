pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import ".."
import "../pages"
import "../settings"

// What was copied, in the island: a search field, the list, and beside it the whole of the chosen
// one, with its pin and its trash. The history is Clipboard's; this keeps the query and the choice.
// Keys: arrows move, Enter copies and closes, Ctrl+P pins, Delete removes, Escape closes. A click
// chooses, and a click on the chosen one copies it.
Item {
    id: board

    property bool active: false
    property var theme: ({})
    signal done()

    readonly property bool square: (theme.container_radius ?? 16) === 0
    function rr(r: real): real { return square ? 0 : r; }
    readonly property color fg: theme.foreground ?? Defaults.foreground
    readonly property color muted: theme.foreground_muted ?? Defaults.foregroundMuted
    readonly property color accent: theme.accent ?? Defaults.accent
    readonly property color accentInk: theme.background ?? Defaults.background
    readonly property int itemRadius: square ? 0 : Math.max(6, Math.min(16, (theme.container_radius ?? 16) - 2))
    readonly property var glyphs: ({ url: "󰌹", code: "󰅩", command: "󰆍", text: "󰈙", file: "󰈔", image: "󰋩" })

    property string query: ""
    readonly property var results: Clipboard.search(query)      // ids
    property string chosen: ""                                  // one of them, "" for none
    readonly property int at: results.indexOf(chosen)
    readonly property var entry: Clipboard.byId[chosen] ?? null

    readonly property bool folding: foldAnim.running
    implicitWidth: 660
    implicitHeight: head.height + 6 + body.height

    opacity: active ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity {
        id: fade
        NumberAnimation { duration: fade.targetValue === 0 ? Motion.durLeave : 0; easing.type: Motion.easeExit }
    }
    // The field first, then the list, then what is chosen
    Arrival { id: arrival; shown: board.active; lead: 40 }

    onActiveChanged: {
        if (!active)
            return;
        input.text = "";
        choose(0);
        list.positionViewAtBeginning();
        Qt.callLater(() => input.forceActiveFocus());
    }
    // Asked here: `results` may not have followed yet
    onQueryChanged: chosen = Clipboard.search(query)[0] ?? ""
    // The chosen one stays chosen while the list changes round it; gone, the one now in its place is
    property int was: 0
    onResultsChanged: {
        if (!results.includes(chosen))
            choose(Math.min(was, results.length - 1));
        Qt.callLater(follow);
    }
    onAtChanged: {
        if (at >= 0)
            was = at;
        Qt.callLater(follow);
    }
    // The list moves its own index as rows come and go, so it is told, not bound
    function follow(): void { list.currentIndex = at; }

    function choose(index: int): void { chosen = results[index] ?? ""; }
    function move(by: int): void {
        const n = results.length;
        if (n > 0)
            choose((at + by + n) % n);
    }
    function take(): void {
        if (!entry || !active)
            return;
        done();
        Clipboard.copy(chosen);
    }
    function pin(): void {
        if (entry)
            Clipboard.pin(chosen, !entry.pinned);
    }
    function remove(): void {
        if (entry)
            Clipboard.remove(chosen);
    }

    component Words: Text {
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: board.muted
        font.family: Type.sans
        font.pixelSize: Type.caption
    }

    Item {
        id: head
        width: board.width
        height: 44
        opacity: arrival.at(40, 190)
        Text {
            textFormat: Text.PlainText
            x: 14
            anchors.verticalCenter: parent.verticalCenter
            text: "󰅌"
            color: board.muted
            font.family: Type.glyphs
            font.pixelSize: 15
        }
        TextInput {
            id: input
            x: 48
            leftPadding: 2
            width: tally.x - x - 12
            anchors.verticalCenter: parent.verticalCenter
            color: board.fg
            font.family: Type.sans
            font.pixelSize: 14
            selectionColor: board.accent
            clip: true
            cursorDelegate: Caret { field: input }
            onTextChanged: board.query = text
            Keys.onPressed: event => {
                event.accepted = true;
                if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab)
                    board.move(1);
                else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab)
                    board.move(-1);
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                    board.take();
                else if (event.key === Qt.Key_Escape)
                    board.done();
                else if (event.key === Qt.Key_P && event.modifiers === Qt.ControlModifier && !event.isAutoRepeat)
                    board.pin();
                // At the end of the words there is nothing for the field to delete
                else if (event.key === Qt.Key_Delete && cursorPosition === length && selectedText === "" && !event.isAutoRepeat)
                    board.remove();
                else
                    event.accepted = false;
            }
        }
        Words {
            id: tally
            anchors.right: clearAll.left
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            opacity: Clipboard.entries.length > 0 ? 1 : 0       // nothing to count
            Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
            text: board.results.length + (board.results.length === 1 ? " item" : " items")
        }
        // Takes what isn't pinned
        PagePill {
            id: clearAll
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            host: board
            text: "Clear"
            plain: true
            enabled: Clipboard.loose > 0
            opacity: enabled ? 1 : Clipboard.entries.length > 0 ? 0.4 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
            onClicked: Clipboard.clear()
        }
    }

    Item {
        id: body
        y: head.height + 6
        width: board.width
        // With nothing to show, only the line that says so; the island follows it (`folding`)
        readonly property int full: 6 * list.step - list.spacing
        height: board.results.length > 0 ? full : 30
        Behavior on height {
            enabled: board.active && arrival.t >= arrival.length
            NumberAnimation { id: foldAnim; duration: Motion.durFold; easing.type: Motion.easeEmphasized }
        }
        clip: true

        Words {
            x: 50
            y: 4
            width: parent.width - 64
            readonly property bool shown: board.results.length === 0
            opacity: shown ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: board.results.length === 0 ? Motion.durNormal : Motion.durInstant; easing.type: Motion.easeStandard } }
            font.pixelSize: Type.body
            text: Clipboard.error !== "" ? Clipboard.error
                : board.query === "" ? "Nothing copied yet" : "Nothing copied matches “" + board.query + "”"
        }

        ListView {
            id: list
            objectName: "clipboardList"
            readonly property int rowHeight: 48
            readonly property int step: rowHeight + spacing
            width: 256
            height: body.full       // fixed: a change of it would cut short a row on its way out
            spacing: 2
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: ScriptModel { values: board.results }
            layer.enabled: visibleArea.heightRatio < 1.0
            layer.effect: ScrollFade { view: list }

            // The chosen one's card glides from row to row, and the list scrolls with it
            currentIndex: -1
            highlightMoveDuration: Motion.durFast
            highlightMoveVelocity: -1
            highlightResizeDuration: 0
            highlight: Rectangle {
                radius: board.itemRadius
                color: Lit.film(board.theme)
                border.color: Lit.filmEdge(board.theme)
                opacity: arrival.at(70, 190)
            }

            // Only keeps a removed row until it has faded by itself (as in LauncherView)
            remove: Transition { NumberAnimation { property: "kept"; to: 1; duration: board.active ? Motion.durInstant : 0 } }
            displaced: Transition { NumberAnimation { property: "y"; duration: board.active ? Motion.durFold : 0; easing.type: Motion.easeEmphasized } }
            move: Transition { NumberAnimation { property: "y"; duration: board.active ? Motion.durFold : 0; easing.type: Motion.easeEmphasized } }

            delegate: Item {
                id: row
                objectName: "clipboardRow"
                required property string modelData
                required property int index
                // A removed one shows what it was until it has gone
                readonly property var live: Clipboard.byId[modelData] ?? null
                property var item: ({})
                onLiveChanged: if (live) item = live
                Component.onCompleted: {
                    if (live) item = live;
                    if (board.active && arrival.t >= arrival.length) {
                        there = 0;
                        come.start();
                    }
                }
                readonly property bool isChosen: index >= 0 && modelData === board.chosen
                property real kept: 0
                property real there: 1
                onIndexChanged: if (index < 0) { come.stop(); go.start(); }
                NumberAnimation { id: go; target: row; property: "there"; to: 0; duration: 0.9 * Motion.durInstant; easing.type: Motion.easeExit }
                NumberAnimation { id: come; target: row; property: "there"; to: 1; duration: Motion.durNormal; easing.type: Motion.easeStandard }

                width: list.width
                height: list.rowHeight
                enabled: index >= 0
                opacity: there * arrival.at(70 + 26 * Math.max(0, Math.min(6, index)), 190)

                Rectangle {
                    anchors.fill: parent
                    radius: board.itemRadius
                    color: Lit.filmHover(board.theme)
                    opacity: rowArea.containsMouse && !row.isChosen ? 0.5 : 0
                    Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
                }
                Rectangle {
                    id: tile
                    x: 9
                    anchors.verticalCenter: parent.verticalCenter
                    width: 30
                    height: 30
                    radius: board.rr(8)
                    color: Lit.tile(board.theme)
                    Text {
                        textFormat: Text.PlainText
                        anchors.centerIn: parent
                        text: board.glyphs[row.item.kind] ?? ""
                        color: row.isChosen ? board.accent : board.muted
                        font.family: Type.glyphs
                        font.pixelSize: 15
                        Behavior on color { ColorAnimation { duration: Motion.durFast } }
                    }
                    RoundedPicture {
                        anchors.fill: parent
                        visible: row.item.kind === "image"
                        radius: tile.radius
                        source: row.item.kind === "image" ? "file://" + row.item.file : ""
                    }
                }
                Words {
                    id: title
                    x: 50
                    y: (row.height - height - about.height - 1) / 2
                    width: parent.width - x - (mark.visible ? 34 : 12)
                    text: row.item.title ?? ""
                    color: board.fg
                    font.pixelSize: Type.body
                    font.weight: row.isChosen ? Type.strong : Font.Normal
                }
                Words {
                    id: about
                    x: 50
                    y: title.y + title.height + 1
                    width: title.width
                    text: row.item.about ?? ""
                }
                Text {
                    id: mark
                    textFormat: Text.PlainText
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: "󰐃"
                    color: board.accent
                    font.family: Type.glyphs
                    font.pixelSize: 13
                    opacity: row.item.pinned ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
                }
                MouseArea {
                    id: rowArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (row.isChosen)
                            board.take();
                        else
                            board.chosen = row.modelData;
                    }
                }
            }
        }
        ScrollPill {
            x: list.width + 3
            view: list
            theme: board.theme
        }

        // The whole of the chosen one
        Rectangle {
            id: card
            objectName: "clipboardPreview"
            x: list.width + 12
            width: parent.width - x
            height: body.full
            radius: board.itemRadius
            color: Lit.film(board.theme)
            border.color: Lit.filmEdge(board.theme)
            readonly property bool shown: board.entry !== null
            property real there: shown ? 1 : 0
            Behavior on there { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
            opacity: there * arrival.at(120, 210)
            visible: opacity > 0.01

            SwapFade {
                id: swap
                anchors.fill: parent
                instant: !board.active || arrival.t < 120 || card.there < 0.1    // unseen: what was there before doesn't show
                // Only what shows here: pinning it doesn't make it fade
                value: board.entry ? { id: board.chosen, kind: board.entry.kind, text: board.entry.text, about: board.entry.about,
                                      width: board.entry.width ?? 0, height: board.entry.height ?? 0 } : swap.shown
                readonly property bool picture: shown?.kind === "image"

                Flickable {
                    id: page
                    x: 14
                    y: 12
                    width: parent.width - 28
                    height: foot.y - y - 8
                    visible: !swap.picture
                    contentWidth: width
                    contentHeight: words.height
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true
                    layer.enabled: visibleArea.heightRatio < 1.0
                    layer.effect: ScrollFade { view: page }
                    Text {
                        id: words
                        textFormat: Text.PlainText
                        width: page.width
                        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                        text: swap.shown?.text ?? ""
                        color: board.fg
                        font.family: Type.family(["code", "command"].includes(swap.shown?.kind ?? "") ? "mono" : "sans")
                        font.pixelSize: Type.body
                        lineHeight: 1.2
                        onTextChanged: page.contentY = 0
                    }
                }
                ScrollPill {
                    x: parent.width - 9
                    visible: page.visible && opacity > 0.001
                    view: page
                    theme: board.theme
                }
                // As large as it fits, whole, and never larger than it is
                Item {
                    id: room
                    anchors.fill: page
                    RoundedPicture {
                        readonly property real w: swap.shown?.width || room.width
                        readonly property real h: swap.shown?.height || room.height
                        readonly property real fit: Math.min(1, room.width / w, room.height / h)
                        anchors.centerIn: parent
                        width: Math.max(1, Math.round(w * fit))
                        height: Math.max(1, Math.round(h * fit))
                        visible: swap.picture
                        radius: board.rr(8)
                        sourceWidth: 2 * room.width
                        // Gone from the history, it stays until it has faded
                        readonly property string file: swap.picture ? Clipboard.byId[swap.shown.id]?.file ?? "" : ""
                        onFileChanged: if (file !== "") source = "file://" + file
                    }
                }
                Words {
                    id: foot
                    x: 14
                    y: parent.height - 24 - height / 2
                    width: buttons.x - x - 8
                    text: swap.shown?.about ?? ""
                }
            }
            Row {
                id: buttons
                anchors.right: parent.right
                anchors.rightMargin: 10
                y: parent.height - 24 - height / 2
                spacing: 6
                PagePill {
                    objectName: "clipboardPin"
                    host: board
                    glyph: "󰐃"
                    lit: board.entry?.pinned ?? false
                    onClicked: board.pin()
                }
                PagePill {
                    objectName: "clipboardTrash"
                    host: board
                    glyph: "󰆴"
                    warn: true
                    onClicked: board.remove()
                }
            }
        }
    }
}
