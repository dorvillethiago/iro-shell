pragma ComponentBehavior: Bound

import QtQuick
import "../../components"
import "../../components/launcher" as L

// The launcher in the island, in one of three styles (the layout's "launcher" option):
//   list   the search, then a list of apps with what each is, as the shell's launcher
//   grid   the search, then a grid of icons with names
//   bar    the island stays a bar: the search, then a row of icons; the selected one's name
// The apps, the search and launching are LauncherModel's; this keeps the query and the
// selection, and the keys: arrows move, Enter starts, Escape closes.
Item {
    id: view

    property bool active: false
    property string style: "list"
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
    readonly property int columns: style === "grid" ? 4 : style === "bar" ? 6 : 1
    readonly property int shownCount: style === "grid" ? 12 : style === "bar" ? 6 : 6

    opacity: active ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: Motion.durFast } }

    // The bar is as wide as what it holds, the chosen one's name last
    implicitWidth: style === "bar" ? grid.x + grid.width + 12 + barName.width : 480
    implicitHeight: style === "bar" ? 44 : search.height + (style === "grid" ? 12 : 6) + (results.length === 0 ? empty.height : style === "grid" ? grid.height : list.height)

    // The list and the grid: the button beside the search changes one for the other (the layout's
    // Launcher option)
    function switchStyle(): void {
        UserSettings.set("preset_island_launcher", style === "grid" ? "list" : "grid");
    }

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
        const n = Math.min(results.length, style === "list" ? results.length : shownCount);
        if (n > 0) selected = (selected + by + n) % n;
    }

    // The search: on the island itself (in a box of its own for the bar)
    Rectangle {
        id: search
        width: view.style === "bar" ? 220 : view.width
        height: 44
        radius: view.rr(view.itemRadius + 2)
        color: view.style === "bar" ? view.surface : "transparent"
        border.color: view.style === "bar" ? view.border : "transparent"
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
            x: 40
            width: parent.width - 40 - (styleButton.visible ? styleButton.width + 8 : 14)
            anchors.verticalCenter: parent.verticalCenter
            color: view.fg
            font.family: Type.sans
            font.pixelSize: 14
            selectionColor: view.accent
            clip: true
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
            Keys.onDownPressed: { settleNow(); view.move(view.style === "list" ? 1 : view.columns); }
            Keys.onUpPressed: { settleNow(); view.move(view.style === "list" ? -1 : -view.columns); }
            Keys.onRightPressed: event => {
                if (view.style === "list" || cursorPosition < text.length) event.accepted = false;
                else view.move(1);
            }
            Keys.onLeftPressed: event => {
                if (view.style === "list" || cursorPosition > 0) event.accepted = false;
                else view.move(-1);
            }
            Keys.onTabPressed: { settleNow(); view.move(1); }
            Keys.onReturnPressed: { settleNow(); view.launch(view.results[view.selected]); }
            Keys.onEnterPressed: { settleNow(); view.launch(view.results[view.selected]); }
            Keys.onEscapePressed: view.done()
        }
        Text {
            textFormat: Text.PlainText
            x: 40
            anchors.verticalCenter: parent.verticalCenter
            visible: input.text === ""
            text: "Search apps"
            color: view.muted
            font.family: Type.sans
            font.pixelSize: 14
        }
        Rectangle {
            id: styleButton
            visible: view.style !== "bar"
            anchors.right: parent.right
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            width: 30
            height: 30
            radius: view.rr(15)
            color: view.surface
            opacity: styleArea.containsMouse ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
        }
        Text {
            textFormat: Text.PlainText
            visible: styleButton.visible
            anchors.centerIn: styleButton
            text: view.style === "grid" ? "󰕲" : "󰀻"
            color: styleArea.containsMouse ? view.fg : view.muted
            font.family: Type.glyphs
            font.pixelSize: 15
            MouseArea {
                id: styleArea
                anchors.centerIn: parent
                width: 30
                height: 30
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: view.switchStyle()
            }
        }
    }

    Text {
        textFormat: Text.PlainText
        id: empty
        // Fades in with a small drop, and out
        readonly property bool shown: view.results.length === 0 && view.style !== "bar"
        opacity: empty.shown ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: empty.shown ? Motion.durNormal : Motion.durInstant; easing.type: Motion.easeStandard } }
        transform: Translate {
            y: empty.shown ? 0 : -4
            Behavior on y { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
        }
        y: search.height + 2
        x: 40
        height: 30
        width: view.width - 54
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        text: view.query === "" ? "No apps" : "No apps match \u201c" + view.query + "\u201d"
        color: view.muted
        font.family: Type.sans
        font.pixelSize: Type.body
    }

    // List: the apps in compact rows; the chosen one a card, with what it is and Enter
    readonly property int rowHeight: 30
    readonly property int chosenHeight: 46
    ListView {
        id: list
        visible: view.style === "list"
        y: search.height + 6
        width: view.width
        readonly property int rows: Math.min(view.results.length, 6)
        height: rows === 0 ? 0 : (rows - 1) * (view.rowHeight + spacing) + view.chosenHeight
        clip: true
        spacing: 2
        model: view.style === "list" ? view.results : []
        currentIndex: view.selected
        highlightMoveDuration: Motion.durFast
        highlightRangeMode: ListView.ApplyRange
        preferredHighlightBegin: 0
        preferredHighlightEnd: height
        boundsBehavior: Flickable.StopAtBounds
        delegate: Item {
            id: row
            required property var modelData
            required property int index
            readonly property bool chosen: index === view.selected
            readonly property string about: modelData.genericName || modelData.comment || ""
            width: list.width
            height: chosen ? view.chosenHeight : view.rowHeight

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

            // The card, or a faint one under the pointer (fading: from "transparent" a colour
            // would pass through black)
            Rectangle {
                anchors.fill: parent
                radius: view.itemRadius
                color: view.surface
                border.color: row.chosen ? view.border : "transparent"
                opacity: row.chosen ? 1 : rowArea.containsMouse ? 0.5 : 0
                Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
            }
            L.AppIconTile {
                id: tileIcon
                x: row.chosen ? 7 : 13
                anchors.verticalCenter: parent.verticalCenter
                width: row.chosen ? 32 : 20
                height: width
                bare: true
                iconSize: row.chosen ? 22 : 20
                icon: row.modelData.icon ?? ""
                glyph: row.modelData.glyph ?? ""
                name: row.modelData.name ?? ""
                selected: row.chosen
                accentColor: view.accent
                fgColor: view.fg
                Behavior on x { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
                Behavior on width { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
            }
            Column {
                x: 50
                width: parent.width - x - (enterGlyph.visible ? 40 : 12)
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1
                Text {
                    textFormat: Text.PlainText
                    width: parent.width
                    elide: Text.ElideRight
                    text: row.modelData.name ?? ""
                    color: view.fg
                    font.family: Type.sans
                    font.pixelSize: Type.body
                    font.weight: row.chosen ? Type.strong : Font.Normal
                }
                Text {
                    textFormat: Text.PlainText
                    width: parent.width
                    visible: row.chosen && row.about !== ""
                    elide: Text.ElideRight
                    text: row.about
                    color: view.muted
                    font.family: Type.sans
                    font.pixelSize: Type.caption
                }
            }
            Text {
                textFormat: Text.PlainText
                id: enterGlyph
                visible: row.chosen
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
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

    // Grid and bar: icons, the first of the results
    Grid {
        id: grid
        visible: view.style !== "list"
        x: view.style === "bar" ? search.width + 12 : 0
        y: view.style === "bar" ? 0 : search.height + 12
        columns: view.columns
        columnSpacing: view.style === "bar" ? 4 : 0
        rowSpacing: 6
        Repeater {
            model: view.style === "list" ? [] : view.results.slice(0, view.shownCount)
            Rectangle {
                id: cell
                required property var modelData
                required property int index
                opacity: 0
                Component.onCompleted: cellIn.start()
                SequentialAnimation {
                    id: cellIn
                    PauseAnimation { duration: view.active ? Math.min(cell.index, 12) * 12 : 0 }
                    NumberAnimation {
                        target: cell
                        property: "opacity"
                        to: 1
                        duration: view.active ? Motion.durFast : 0
                        easing.type: Motion.easeStandard
                    }
                }
                readonly property bool chosen: index === view.selected
                width: view.style === "bar" ? 44 : view.width / 4
                height: view.style === "bar" ? 44 : 88
                radius: view.itemRadius
                color: chosen ? view.surface : cellArea.containsMouse ? Qt.rgba(view.surface.r, view.surface.g, view.surface.b, 0.5) : "transparent"
                border.color: chosen ? view.border : "transparent"
                Behavior on color { ColorAnimation { duration: Motion.durFast } }
                L.AppIconTile {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: view.style === "bar" ? 6 : 12
                    width: view.style === "bar" ? 32 : 40
                    height: width
                    icon: cell.modelData.icon ?? ""
                    glyph: cell.modelData.glyph ?? ""
                    name: cell.modelData.name ?? ""
                    selected: cell.chosen
                    accentColor: view.accent
                    fgColor: view.fg
                }
                Text {
                    textFormat: Text.PlainText
                    visible: view.style === "grid"
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 60
                    width: parent.width - 8
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: cell.modelData.name ?? ""
                    color: view.fg
                    font.family: Type.sans
                    font.pixelSize: Type.body
                    font.weight: cell.chosen ? Type.strong : Font.Normal
                }
                MouseArea {
                    id: cellArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: view.launch(cell.modelData)
                }
            }
        }
    }
    // Bar: the selected one's name, after the icons
    Text {
        textFormat: Text.PlainText
        id: barName
        visible: view.style === "bar"
        x: grid.x + grid.width + 12
        width: Math.min(160, implicitWidth)
        anchors.verticalCenter: search.verticalCenter
        elide: Text.ElideRight
        text: view.results.length === 0 ? "Nothing found" : view.results[view.selected]?.name ?? ""
        color: view.results.length === 0 ? view.muted : view.fg
        font.family: Type.sans
        font.pixelSize: Type.body
    }
}
