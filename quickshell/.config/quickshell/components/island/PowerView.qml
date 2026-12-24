pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import ".."

// Power in the island: lock, log out, restart, shut down. What can lose work asks first, in
// place: chosen once it turns red and says so; chosen again it happens.
Item {
    id: view
    property bool active: false
    property var theme: ({})
    signal done()

    readonly property bool square: (theme.container_radius ?? 16) === 0
    readonly property color fg: theme.foreground ?? Defaults.foreground
    readonly property color muted: theme.foreground_muted ?? Defaults.foregroundMuted
    readonly property color accent: theme.accent ?? Defaults.accent
    readonly property color urgent: theme.urgent ?? Defaults.urgent
    readonly property var choices: [
        { id: "lock", name: "Lock", icon: "󰌾", key: "L", asks: "" },
        { id: "logout", name: "Log Out", icon: "󰍃", key: "O", asks: "log out" },
        { id: "restart", name: "Restart", icon: "󰜉", key: "R", asks: "restart" },
        { id: "shutdown", name: "Shut Down", icon: "⏻", key: "S", asks: "shut down" }
    ]
    readonly property var commands: ({
        lock: [Quickshell.env("HOME") + "/dotfiles/quickshell/.config/quickshell/scripts/lock.sh"],
        logout: ["niri", "msg", "action", "quit", "--skip-confirmation"],
        restart: ["systemctl", "reboot"],
        shutdown: ["systemctl", "poweroff"]
    })

    property int selected: 0
    property string armed: ""           // the choice that has been asked about
    property double armedAt: 0

    readonly property int tileWidth: 88
    implicitWidth: tiles.width
    implicitHeight: tiles.height + 12 + hint.height

    // It leaves as a whole; what it holds arrives part by part, once the island is wide enough
    opacity: active ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity {
        id: fade
        NumberAnimation { duration: fade.targetValue === 0 ? Motion.durInstant : 0; easing.type: Motion.easeExit }
    }
    Arrival { id: arrival; shown: view.active; lead: 115 }

    // Each opening starts on Lock, with nothing asked
    onActiveChanged: {
        if (active) {
            selected = 0;
            armed = "";
            pointer.ready = false;
            pointer.from = null;
            keys.forceActiveFocus();
        } else {
            armed = "";
        }
    }

    function select(index: int): void {
        const i = Math.max(0, Math.min(choices.length - 1, index));
        if (i === selected)
            return;
        selected = i;
        armed = "";
    }
    function choose(index: int): void {
        if (!active)
            return;
        select(index);
        const choice = choices[selected];
        if (choice.asks !== "") {
            if (armed !== choice.id) {
                armed = choice.id;
                armedAt = Date.now();
                return;
            }
            // The second click of a double-click isn't an answer
            if (Date.now() - armedAt < 500)
                return;
        }
        done();
        run(choice.id);
    }
    function run(id: string): void {
        if (commands[id])
            Quickshell.execDetached(commands[id]);
    }
    Timer {
        interval: 6000
        running: view.armed !== ""
        onTriggered: view.armed = ""
    }

    Item {
        id: keys
        focus: view.active
        Keys.onPressed: event => {
            event.accepted = true;
            if (event.isAutoRepeat && event.key !== Qt.Key_Left && event.key !== Qt.Key_Right)
                return;     // a held key doesn't answer its own question
            const letter = view.choices.findIndex(c => c.key === event.text.toUpperCase());
            if (event.key === Qt.Key_Escape)
                view.done();
            else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab)
                view.select(view.selected - 1);
            else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab)
                view.select(view.selected + 1);
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space)
                view.choose(view.selected);
            else if (letter >= 0)
                view.choose(letter);
        }
    }

    // It opens under the pointer (the panel's power button sits where Shut Down lands): hovering
    // chooses only once the pointer has really moved since
    HoverHandler {
        id: pointer
        property bool ready: false
        property var from: null
        onPointChanged: {
            if (ready || !hovered)
                return;
            const p = point.scenePosition;
            if (from === null)
                from = Qt.point(p.x, p.y);
            else if (Math.hypot(p.x - from.x, p.y - from.y) > 12)
                ready = true;
        }
    }

    Row {
        id: tiles
        spacing: 8
        Repeater {
            model: view.choices
            Item {
                id: tile
                required property var modelData
                required property int index
                readonly property bool current: view.selected === index
                readonly property bool armed: view.armed === modelData.id
                readonly property color tone: armed ? view.urgent : view.accent
                readonly property color ink: armed ? view.urgent : current ? view.accent : view.muted
                width: view.tileWidth
                height: 84
                // From Lock to Shut Down, each icon growing into place; no click before it can be seen
                readonly property real k: arrival.at(32 * index, 190)
                opacity: k
                enabled: k > 0.5
                scale: mouse.pressed ? 0.96 : 1
                Behavior on scale { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeSnappy } }

                // The chosen one is lit in place (it doesn't slide from tile to tile)
                Rectangle {
                    anchors.fill: parent
                    radius: view.square ? 0 : 14
                    color: Qt.alpha(tile.tone, 0.10)
                    border.width: 1
                    border.color: Qt.alpha(tile.tone, 0.5)
                    opacity: tile.current ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
                    Behavior on color { ColorAnimation { duration: Motion.durFast } }
                    Behavior on border.color { ColorAnimation { duration: Motion.durFast } }
                }
                Text {
                    textFormat: Text.PlainText
                    id: icon
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 17
                    text: tile.modelData.icon
                    scale: 0.6 + 0.4 * arrival.spring(32 * tile.index, 280)
                    color: tile.ink
                    font.family: Type.glyphs
                    font.pixelSize: 26
                    Behavior on color { ColorAnimation { duration: Motion.durFast } }
                }
                Text {
                    textFormat: Text.PlainText
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: icon.bottom
                    anchors.topMargin: 8
                    text: tile.modelData.name
                    color: tile.armed ? view.urgent : tile.current ? view.fg : view.muted
                    font.family: Type.sans
                    font.pixelSize: Type.caption
                    font.weight: tile.current ? Type.strong : Font.Normal
                    Behavior on color { ColorAnimation { duration: Motion.durFast } }
                }
                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPositionChanged: if (pointer.ready) view.select(tile.index)
                    onClicked: view.choose(tile.index)
                }
            }
        }
    }

    // How to answer; once asked, what choosing it again does
    Item {
        id: hint
        anchors.top: tiles.bottom
        anchors.topMargin: 12
        width: parent.width
        height: hintText.implicitHeight
        opacity: arrival.at(128, 190)
        Text {
            textFormat: Text.PlainText
            id: hintText
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: view.armed !== "" ? "Unsaved work will be lost. Choose it again to " + (view.choices[view.selected]?.asks ?? "")
                                    : "Arrows to move, Enter to choose"
            color: view.armed !== "" ? view.urgent : view.muted
            font.family: Type.sans
            font.pixelSize: Type.caption
            Behavior on color { ColorAnimation { duration: Motion.durFast } }
        }
    }
}
