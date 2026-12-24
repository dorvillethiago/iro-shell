pragma ComponentBehavior: Bound

import QtQuick
import ".."

// The launcher in the island: search field, then a list of apps with what each is.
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
    readonly property color surface: theme.surface_variant ?? Defaults.surfaceVariant
    readonly property color border: theme.border ?? Defaults.border
    readonly property int itemRadius: square ? 0 : Math.max(6, Math.min(16, (theme.container_radius ?? 16) - 2))

    property string query: ""
    property int selected: 0
    readonly property var results: LauncherModel.search(query)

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
    implicitHeight: search.height + 6 + (results.length === 0 ? empty.height : frame.height)

    // Each opening starts afresh, with the keys here
    onActiveChanged: {
        if (active) {
            input.text = "";
            query = "";
            selected = 0;
            LauncherModel.reload();
            Qt.callLater(() => input.forceActiveFocus());
        }
    }
    onQueryChanged: selected = 0

    function launch(app): void {
        if (!app) return;
        done();
        LauncherModel.launch(app, screen);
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
        const top = selected * rowStep, from = scroll.running ? scroll.to + slack : list.contentY + slack;
        const most = Math.max(0, results.length * rowStep + slack - 2 - frame.height);
        const to = Math.max(0, Math.min(most, top, Math.max(from, top + chosenHeight - frame.height)));
        const far = selected !== placed && !glides;
        placed = selected;
        glide.stop();
        scroll.stop();
        list.cancelFlick();
        if (glides) {
            glide.to = selected;
            scroll.to = to - slack;
            glide.start();
            scroll.start();
        } else {
            at = selected;
            list.contentY = to - slack;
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
        Behavior on opacity { NumberAnimation { duration: empty.shown ? Motion.durNormal : Motion.durInstant; easing.type: Motion.easeStandard } }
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
        height: list.rows === 0 ? 0 : (list.rows - 1) * view.rowStep + view.chosenHeight
        clip: true

        Rectangle {
            objectName: "launcherCard"
            y: view.at * view.rowStep - list.contentY - view.slack
            width: parent.width
            height: view.chosenHeight
            radius: view.itemRadius
            color: view.surface
            border.color: view.border
            opacity: arrival.at(70, 190)
        }

        ListView {
            id: list
            readonly property int rows: Math.min(view.results.length, 6)
            // Starts above the frame: a row whose place has just left the top can still show
            y: -view.slack
            width: parent.width
            height: parent.height + view.slack
            topMargin: view.slack
            bottomMargin: view.slack
            spacing: view.rowStep - view.rowHeight
            model: view.results
            onModelChanged: Qt.callLater(() => view.place(false))
            currentIndex: -1
            boundsBehavior: Flickable.StopAtBounds
            delegate: Item {
                id: row
                required property var modelData
                required property int index
                readonly property bool chosen: index === view.selected
                // How far the card is on this row: 1 there, 0 a row or more away
                readonly property real near: Math.max(0, 1 - Math.abs(index - view.at))
                readonly property string about: modelData.genericName || modelData.comment || ""
                width: list.width
                height: view.rowHeight

                // Each search builds the rows afresh: they fade in, one after another from the top
                opacity: 0
                Component.onCompleted: fadeIn.start()
                SequentialAnimation {
                    id: fadeIn
                    PauseAnimation { duration: view.active ? Math.min(row.index, 6) * 18 : 0 }
                    NumberAnimation {
                        target: row
                        property: "opacity"
                        to: 1
                        duration: view.active ? Motion.durFast : 0
                        easing.type: Motion.easeStandard
                    }
                }

                Item {
                    id: face
                    objectName: "launcherRow"
                    readonly property int late: 70 + 26 * Math.min(6, row.index)
                    opacity: arrival.at(late, 190)
                    y: view.slack * Math.max(0, Math.min(1, row.index - view.at))
                    width: parent.width
                    height: view.rowHeight + view.slack * row.near

                    // A faint card under the pointer
                    Rectangle {
                        anchors.fill: parent
                        radius: view.itemRadius
                        color: view.surface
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
