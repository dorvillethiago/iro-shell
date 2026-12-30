pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import ".."

// The launcher in the island: search field, then a list of apps with what each is, or the
// web search asked for ("g/cats", "yt/cats").
// The apps, the search and launching are LauncherModel's; this keeps the query and the
// selection, and the keys: arrows move, Enter starts, Escape closes.
Item {
    id: view

    property bool active: false
    property var theme: ({})
    // The theme's corners at 0: every corner here square, not only the big ones
    readonly property bool square: (theme.container_radius ?? 16) === 0
    function rr(r: real): real { return square ? 0 : r; }
    property var screen: null
    signal done()

    readonly property color fg: theme.foreground ?? Defaults.foreground
    readonly property color muted: theme.foreground_muted ?? Defaults.foregroundMuted
    readonly property color accent: theme.accent ?? Defaults.accent
    readonly property int itemRadius: square ? 0 : Math.max(6, Math.min(16, (theme.container_radius ?? 16) - 2))

    property string query: ""
    property int selected: 0
    readonly property var results: LauncherModel.webQuery(query) ? [web] : LauncherModel.search(query)
    // The web search's row. One object for all of them, so it stays as the words change.
    QtObject {
        id: web
        property var site: LauncherModel.sites[0]
        property string words: ""
        readonly property string name: "Search " + site.name + (words === "" ? "" : " for \u201c" + words + "\u201d")
        readonly property string genericName: "Opens in your browser"
        readonly property url mark: site.mark
    }

    opacity: active ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity {
        id: fade
        NumberAnimation {
            duration: fade.targetValue === 0 ? Motion.durLeave : 0
            easing.type: Motion.easeExit
        }
    }
    // Opening, the field comes first, then the apps down the list, each icon growing into place
    Arrival { id: arrival; shown: view.active; lead: 40 }

    implicitWidth: 480
    implicitHeight: search.height + 6 + frame.height

    // Each opening starts afresh, with the keys here
    onActiveChanged: {
        if (active) {
            input.text = "";
            query = "";
            searched = false;
            selected = 0;
            LauncherModel.reload();
            Qt.callLater(() => input.forceActiveFocus());
        }
    }
    onQueryChanged: {
        const asked = LauncherModel.webQuery(query);
        if (asked) {        // no longer asked, it fades as it was
            web.site = asked.site;
            web.words = asked.words;
        }
        if (active && query !== "") searched = true;
        selected = 0;
    }
    // Since the first search: the apps that still match stay, the others go and the new ones come,
    // and the island follows the list's height (`folding`). Before it, the list is just there.
    property bool searched: false
    readonly property bool folding: foldAnim.running
    onResultsChanged: Qt.callLater(stand)
    // Where the list starts can move as it changes: the card and what shows stay where they were
    function stand(): void {
        list.forceLayout();
        if (!glide.running) place(false);
    }

    function launch(app): void {
        if (!app || (app === web && web.words === "")) return;
        done();
        if (app === web) LauncherModel.searchWeb(web.site, web.words);
        else LauncherModel.launch(app, screen);
    }
    function move(by: int): void {
        const n = results.length;
        if (n > 0) selected = (selected + by + n) % n;
    }

    // Where the card is, in rows: it glides from one row to the next, and each row opens as the
    // card reaches it and closes as it leaves
    property real at: 0
    property int placed: 0          // the row the card is on, or on its way to
    onSelectedChanged: place(results.length <= list.rows || Math.abs(selected - placed) === 1)
    // Brings the card to the selected row and scrolls just enough to show it. Too far to glide
    // (from the last app round to the first), the list fades in there instead.
    function place(glides: bool): void {
        const top = selected * rowStep, from = (scroll.running ? scroll.to : list.contentY) - list.originY + slack;
        const most = Math.max(0, results.length * rowStep + slack - 2 - frame.full);
        const to = Math.max(0, Math.min(most, top, Math.max(from, top + chosenHeight - frame.full)));
        const far = selected !== placed && !glides;
        placed = selected;
        glide.stop();
        scroll.stop();
        list.cancelFlick();
        if (glides) {
            glide.to = selected;
            scroll.to = list.originY + to - slack;
            glide.start();
            scroll.start();
        } else {
            at = selected;
            list.contentY = list.originY + to - slack;
            if (far) arrive.restart();
        }
    }
    NumberAnimation { id: glide; target: view; property: "at"; duration: Motion.durFast; easing.type: Motion.easeStandard }
    NumberAnimation { id: scroll; target: list; property: "contentY"; duration: Motion.durFast; easing.type: Motion.easeStandard }
    NumberAnimation { id: arrive; target: frame; property: "opacity"; from: 0; to: 1; duration: Motion.durFast; easing.type: Motion.easeStandard }

    Rectangle {
        id: search
        width: view.width
        height: 44
        radius: view.rr(view.itemRadius + 2)
        color: "transparent"
        border.color: "transparent"
        opacity: arrival.at(40, 190)
        Text {
            textFormat: Text.PlainText
            x: 14
            anchors.verticalCenter: parent.verticalCenter
            text: "󰍉"
            color: view.muted
            font.family: Type.glyphs
            font.pixelSize: 15
        }
        TextInput {
            id: input
            // What is typed lines up with the names below; the padding leaves room for the cursor
            x: 48
            leftPadding: 2
            width: parent.width - 62
            anchors.verticalCenter: parent.verticalCenter
            color: view.fg
            font.family: Type.sans
            font.pixelSize: 14
            selectionColor: view.accent
            clip: true
            cursorDelegate: Caret { field: input }
            // The search waits for a pause in the typing, so the list doesn't redo itself per
            // key; clearing it is at once
            onTextChanged: {
                if (text === "") {
                    settle.stop();
                    view.query = "";
                } else {
                    settle.restart();
                }
            }
            Timer {
                id: settle
                interval: 140
                onTriggered: view.query = input.text
            }
            // Enter or a move before the pause ends searches first
            function settleNow(): void {
                if (settle.running) {
                    settle.stop();
                    view.query = text;
                }
            }
            Keys.onDownPressed: { settleNow(); view.move(1); }
            Keys.onUpPressed: { settleNow(); view.move(-1); }
            Keys.onTabPressed: { settleNow(); view.move(1); }
            Keys.onReturnPressed: { settleNow(); view.launch(view.results[view.selected]); }
            Keys.onEnterPressed: { settleNow(); view.launch(view.results[view.selected]); }
            Keys.onEscapePressed: view.done()
        }
    }

    Text {
        textFormat: Text.PlainText
        id: empty
        // Fades in with a small drop, and out
        readonly property bool shown: view.results.length === 0
        opacity: empty.shown ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity {
            SequentialAnimation {
                PauseAnimation { duration: empty.shown ? 0.9 * Motion.durInstant : 0 }      // the last apps go first
                NumberAnimation { duration: empty.shown ? Motion.durNormal : Motion.durInstant; easing.type: Motion.easeStandard }
            }
        }
        transform: Translate {
            y: empty.shown ? 0 : -4
            Behavior on y { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
        }
        y: search.height + 2
        x: 50
        height: 30
        width: view.width - 64
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        text: view.query === "" ? "No apps" : "No apps match \u201c" + view.query + "\u201d"
        color: view.muted
        font.family: Type.sans
        font.pixelSize: Type.body
    }

    // List: the apps in compact rows; the chosen one a card, with what it is and Enter.
    // The ListView's own rows are all one height, so it always knows where each is; what they
    // show moves down by up to `slack` to make room for the card.
    readonly property int rowHeight: 30
    readonly property int chosenHeight: 46
    readonly property int rowStep: rowHeight + 2
    readonly property int slack: chosenHeight - rowHeight
    Item {
        id: frame
        y: search.height + 6
        width: view.width
        readonly property real full: list.rows === 0 ? empty.height : (list.rows - 1) * view.rowStep + view.chosenHeight
        height: full
        Behavior on height {
            enabled: view.searched
            NumberAnimation { id: foldAnim; duration: Motion.durFold; easing.type: Motion.easeEmphasized }
        }
        clip: true

        Rectangle {
            objectName: "launcherCard"
            y: view.at * view.rowStep - (list.contentY - list.originY) - view.slack
            width: parent.width
            height: view.chosenHeight
            radius: view.itemRadius
            color: Lit.film(view.theme)
            border.color: Lit.filmEdge(view.theme)
            visible: list.rows > 0
            opacity: arrival.at(70, 190)
        }

        ListView {
            id: list
            readonly property int rows: Math.min(view.results.length, 6)
            // Starts above the frame: a row whose place has just left the top can still show
            y: -view.slack
            width: parent.width
            height: 5 * view.rowStep + view.chosenHeight + view.slack       // fixed: a change of it would cut short a row on its way out
            topMargin: view.slack
            bottomMargin: view.slack
            spacing: view.rowStep - view.rowHeight
            model: ScriptModel { values: view.results }
            currentIndex: -1
            // Only keeps a removed row until it has faded; the row fades by itself, for now and then the
            // list forgets one, which would stay in view
            remove: Transition { NumberAnimation { property: "kept"; to: 1; duration: view.searched && view.active ? Motion.durInstant : 0 } }
            // Its rows start here: a list that changes keeps what shows where it is, and moves this instead
            onOriginYChanged: Qt.callLater(view.stand)
            boundsBehavior: Flickable.StopAtBounds
            delegate: Item {
                id: row
                required property var modelData
                required property int index
                readonly property bool chosen: index === view.selected
                // How far the card is on this row: 1 there, 0 a row or more away
                readonly property real near: Math.max(0, 1 - Math.abs(spot - view.at))
                // Its place: to a new one after a search it moves (its own row is there at once)
                property int place: 0
                property real spot: place
                Behavior on spot { enabled: view.searched && row.there > 0; NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
                property real kept: 0
                onIndexChanged: {
                    if (index >= 0) {
                        place = index;
                        return;
                    }
                    come.stop();
                    if (view.searched && view.active) go.start();
                    else there = 0;
                }
                NumberAnimation { id: go; target: row; property: "there"; to: 0; duration: 0.9 * Motion.durInstant; easing.type: Motion.easeExit }
                transform: Translate { y: list.originY + row.spot * view.rowStep - row.y }
                readonly property string about: modelData.genericName || modelData.comment || ""
                width: list.width
                height: view.rowHeight

                // A search's new ones fade in, one after another, once those that don't match have gone
                property real there: 1
                opacity: there
                Component.onCompleted: {
                    place = index;
                    if (view.searched && view.active) {
                        there = 0;
                        come.start();
                    }
                }
                enabled: index >= 0
                SequentialAnimation {
                    id: come
                    PauseAnimation { duration: 0.9 * Motion.durInstant + Math.min(row.index, 6) * 26 * Motion.speedFactor }
                    NumberAnimation { target: row; property: "there"; to: 1; duration: Motion.durFast; easing.type: Motion.easeStandard }
                }

                Item {
                    id: face
                    objectName: "launcherRow"
                    readonly property int late: 70 + 26 * Math.min(6, row.index)
                    opacity: arrival.at(late, 190)
                    y: view.slack * Math.max(0, Math.min(1, row.spot - view.at))
                    width: parent.width
                    height: view.rowHeight + view.slack * row.near

                    // A faint card under the pointer
                    Rectangle {
                        anchors.fill: parent
                        radius: view.itemRadius
                        color: Lit.filmHover(view.theme)
                        opacity: rowArea.containsMouse && !row.chosen ? 0.5 : 0
                        Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
                    }
                    AppIconTile {
                        x: 13 - 6 * row.near
                        y: (face.height - height) / 2
                        width: 20 + 12 * row.near
                        height: width
                        bare: true
                        scale: 0.6 + 0.4 * arrival.spring(face.late, 260)
                        iconSize: row.chosen ? 22 : 20
                        icon: row.modelData.icon ?? ""
                        glyph: row.modelData.glyph ?? ""
                        mark: row.modelData.mark ?? ""
                        name: row.modelData.name ?? ""
                        selected: row.chosen
                        accentColor: view.accent
                        selectionColor: view.theme.selection_bg ?? Qt.rgba(view.accent.r, view.accent.g, view.accent.b, 0.22)
                        fgColor: view.fg
                    }
                    // The name moves up as what it is fades in under it
                    Text {
                        id: nameText
                        textFormat: Text.PlainText
                        x: 50
                        y: (face.height - height - (row.about === "" ? 0 : (aboutText.height + 1) * row.near)) / 2
                        width: parent.width - x - (row.chosen ? 40 : 12)
                        elide: Text.ElideRight
                        text: row.modelData.name ?? ""
                        color: view.fg
                        font.family: Type.sans
                        font.pixelSize: Type.body
                        font.weight: row.chosen ? Type.strong : Font.Normal
                    }
                    Text {
                        id: aboutText
                        textFormat: Text.PlainText
                        x: 50
                        y: nameText.y + nameText.height + 1
                        width: parent.width - x - 40
                        visible: row.about !== "" && opacity > 0.01
                        opacity: row.near
                        elide: Text.ElideRight
                        text: row.about
                        color: view.muted
                        font.family: Type.sans
                        font.pixelSize: Type.caption
                    }
                    Text {
                        textFormat: Text.PlainText
                        visible: opacity > 0.01
                        opacity: row.near
                        anchors.right: parent.right
                        anchors.rightMargin: 14
                        y: (face.height - height) / 2
                        text: "󰌑"
                        color: view.muted
                        font.family: Type.glyphs
                        font.pixelSize: 14
                    }
                    MouseArea {
                        id: rowArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.launch(row.modelData)
                    }
                }
            }
        }
    }
}
