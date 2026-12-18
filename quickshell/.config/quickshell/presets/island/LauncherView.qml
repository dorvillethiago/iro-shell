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
    property var screen: null
    signal done()

    readonly property color fg: theme.foreground ?? Defaults.foreground
    readonly property color muted: theme.foreground_muted ?? Defaults.foregroundMuted
    readonly property color accent: theme.accent ?? Defaults.accent
    readonly property color surface: theme.surface_variant ?? Defaults.surfaceVariant
    readonly property color border: theme.border ?? Defaults.border
    readonly property int itemRadius: Math.max(6, Math.min(16, (theme.container_radius ?? 16) - 2))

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
    implicitHeight: style === "bar" ? 44 : search.height + 12 + (results.length === 0 ? empty.height : style === "grid" ? grid.height : list.height)

    // Each opening starts afresh, with the keys here
    onActiveChanged: {
        if (active) {
            query = "";
            input.text = "";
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

    Rectangle {
        id: search
        width: view.style === "bar" ? 220 : view.width
        height: 44
        radius: view.itemRadius + 2
        color: view.surface
        border.color: view.border
        Text {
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
            width: parent.width - 54
            anchors.verticalCenter: parent.verticalCenter
            color: view.fg
            font.family: Type.sans
            font.pixelSize: 14
            selectionColor: view.accent
            clip: true
            onTextChanged: view.query = text
            Keys.onDownPressed: view.move(view.style === "list" ? 1 : view.columns)
            Keys.onUpPressed: view.move(view.style === "list" ? -1 : -view.columns)
            Keys.onRightPressed: event => {
                if (view.style === "list" || cursorPosition < text.length) event.accepted = false;
                else view.move(1);
            }
            Keys.onLeftPressed: event => {
                if (view.style === "list" || cursorPosition > 0) event.accepted = false;
                else view.move(-1);
            }
            Keys.onTabPressed: view.move(1)
            Keys.onReturnPressed: view.launch(view.results[view.selected])
            Keys.onEnterPressed: view.launch(view.results[view.selected])
            Keys.onEscapePressed: view.done()
        }
        Text {
            x: 40
            anchors.verticalCenter: parent.verticalCenter
            visible: input.text === ""
            text: "Search apps"
            color: view.muted
            font.family: Type.sans
            font.pixelSize: 14
        }
    }

    Text {
        id: empty
        visible: view.results.length === 0 && view.style !== "bar"
        y: search.height + 12
        height: 40
        width: view.width
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        text: "Nothing found"
        color: view.muted
        font.family: Type.sans
        font.pixelSize: Type.body
    }

    // List: a scrolling list, as the shell's launcher
    ListView {
        id: list
        visible: view.style === "list"
        y: search.height + 12
        width: view.width
        height: Math.min(view.results.length, 6) * 52 - 4   // rows of 48, 4 between
        clip: true
        spacing: 4
        model: view.style === "list" ? view.results : []
        currentIndex: view.selected
        highlightMoveDuration: Motion.durFast
        boundsBehavior: Flickable.StopAtBounds
        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            readonly property bool chosen: index === view.selected
            width: list.width
            height: 48
            radius: view.itemRadius
            color: chosen ? view.surface : rowArea.containsMouse ? Qt.rgba(view.surface.r, view.surface.g, view.surface.b, 0.5) : "transparent"
            border.color: chosen ? view.border : "transparent"
            Behavior on color { ColorAnimation { duration: Motion.durFast } }
            L.AppIconTile {
                x: 8
                anchors.verticalCenter: parent.verticalCenter
                icon: row.modelData.icon ?? ""
                glyph: row.modelData.glyph ?? ""
                name: row.modelData.name ?? ""
                selected: row.chosen
                accentColor: view.accent
                fgColor: view.fg
            }
            Column {
                x: 52
                width: parent.width - 60
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: row.modelData.name ?? ""
                    color: view.fg
                    font.family: Type.sans
                    font.pixelSize: Type.heading
                    font.weight: row.chosen ? Type.strong : Font.Normal
                }
                Text {
                    width: parent.width
                    visible: text !== ""
                    elide: Text.ElideRight
                    text: row.modelData.genericName || row.modelData.comment || ""
                    color: view.muted
                    font.family: Type.sans
                    font.pixelSize: Type.caption
                }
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
