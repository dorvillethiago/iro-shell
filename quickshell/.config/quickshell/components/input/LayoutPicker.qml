pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../settings"

// A searchable list of keyboard layouts. Without a search it lists languages; variants
// (no dead keys, Dvorak...) show up once something is typed.
Rectangle {
    id: picker
    required property var theme
    required property string current
    signal picked(string id)
    signal dismissed()

    readonly property int rowHeight: 34
    readonly property int themeRadius: theme.border_radius ?? 16
    readonly property color fg: theme.foreground ?? Defaults.foreground
    readonly property color accent: theme.accent ?? Defaults.accent
    readonly property string query: search.text.trim().toLowerCase()
    readonly property var rows: {
        const system = { id: "", name: "System default", detail: UserSettings.systemLayout };
        const all = UserSettings.layouts.map(l => ({ id: l.id, name: l.name, detail: l.id.replace(":", " ") }));
        if (query === "") {
            const plain = all.filter(l => !l.id.includes(":") || l.id === current);
            return [system].concat(plain.sort((a, b) => a.name.localeCompare(b.name)));
        }
        const words = query.split(/\s+/);
        // The code itself first, then names that start with the search.
        const rank = l => l.id === query ? 0 : l.name.toLowerCase().startsWith(query) ? 1 : 2;
        return [system].concat(all)
            .filter(l => words.every(w => l.id === w || l.name.toLowerCase().includes(w)))
            .sort((a, b) => rank(a) - rank(b) || (a.id.includes(":") ? 1 : 0) - (b.id.includes(":") ? 1 : 0) || a.name.localeCompare(b.name));
    }

    width: parent?.width ?? 0
    height: searchRow.height + 1 + list.height + 8
    radius: themeRadius === 0 ? 0 : Math.min(10, Math.round(themeRadius * 0.5))
    color: theme.background ?? Defaults.background
    border.width: 1
    border.color: theme.border ?? Defaults.border
    clip: true

    function begin(): void {
        list.gliding = false;
        search.text = "";
        list.currentIndex = Math.max(0, rows.findIndex(r => r.id === current));
        list.positionViewAtIndex(list.currentIndex, ListView.Center);
        list.gliding = true;
        search.forceActiveFocus();
    }
    function step(by): void {
        if (rows.length === 0) return;
        list.currentIndex = Math.max(0, Math.min(rows.length - 1, list.currentIndex + by));
    }
    function accept(): void {
        if (rows[list.currentIndex]) picked(rows[list.currentIndex].id);
    }

    Item {
        id: searchRow
        width: parent.width
        height: 38

        Label {
            id: glass
            theme: picker.theme
            face: "glyphs"
            role: "icon"
            muted: true
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            text: "󰍉"
        }
        TextInput {
            id: search
            anchors.left: glass.right
            anchors.leftMargin: 10
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            font.family: Type.sans
            font.pixelSize: Type.body
            color: picker.fg
            selectByMouse: true
            clip: true
            onTextEdited: list.positionViewAtBeginning()   // a new list starts at its first row
            Keys.onUpPressed: picker.step(-1)
            Keys.onDownPressed: picker.step(1)
            Keys.onReturnPressed: picker.accept()
            Keys.onEnterPressed: picker.accept()
            // Keeps Escape from the dialog, which would close Settings.
            Keys.onShortcutOverride: event => event.accepted = event.key === Qt.Key_Escape
            Keys.onEscapePressed: picker.dismissed()

            Label {
                theme: picker.theme
                muted: true
                visible: search.text === ""
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                text: "Search by language, country or code"
            }
        }
    }
    Rectangle {
        id: line
        anchors.top: searchRow.bottom
        width: parent.width
        height: 1
        color: picker.border.color
    }

    ListView {
        id: list
        layer.enabled: visibleArea.heightRatio < 1.0
        layer.effect: ScrollFade { view: list }
        anchors.top: line.bottom
        anchors.topMargin: 4
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 4
        anchors.rightMargin: 12
        height: picker.rowHeight * 5
        model: picker.rows
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        currentIndex: 0

        // The highlight glides between rows, and the list scrolls along with it.
        property bool gliding: false
        highlightMoveDuration: gliding ? Motion.durFast : 0
        highlightMoveVelocity: -1
        highlight: Rectangle {
            radius: picker.themeRadius === 0 ? 0 : 7
            color: Qt.alpha(picker.fg, 0.09)
        }
        add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Motion.durFast } }

        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            readonly property bool chosen: modelData.id === picker.current
            width: ListView.view.width
            height: picker.rowHeight
            color: "transparent"

            Label {
                theme: picker.theme
                anchors.left: parent.left
                anchors.leftMargin: 10
                anchors.right: code.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                text: row.modelData.name
                textFormat: Text.PlainText
                font.weight: row.chosen ? Type.strong : Font.Normal
            }
            Label {
                id: code
                theme: picker.theme
                face: "mono"
                role: "caption"
                anchors.right: check.left
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                text: row.modelData.detail
                textFormat: Text.PlainText
            }
            Label {
                id: check
                theme: picker.theme
                face: "glyphs"
                width: 14
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                text: row.chosen ? "󰄬" : ""
                color: picker.accent
            }
            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPositionChanged: list.currentIndex = row.index   // not onEntered: scrolling would trigger it
                onClicked: picker.picked(row.modelData.id)
            }
        }
    }
    Label {
        theme: picker.theme
        muted: true
        anchors.centerIn: list
        visible: picker.rows.length === 0
        text: "No layout matches “" + search.text.trim() + "”"
        textFormat: Text.PlainText
    }
    ScrollPill {
        anchors.right: parent.right
        anchors.rightMargin: 4
        view: list
        theme: picker.theme
    }
}
