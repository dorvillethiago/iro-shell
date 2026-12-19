pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "."
import "power"

// Lock, log out, restart and shut down. What can lose work asks first, in place.
PanelWindow {
    id: dialog
    property var themeData: ({})
    property var targetScreen: null
    property bool isOpen: false
    property int selected: 0
    property string armed: ""       // the choice that has been asked about
    property double armedAt: 0
    readonly property int pad: 16
    readonly property int tileWidth: 148
    readonly property int tileHeight: 156
    readonly property int themeRadius: themeData.border_radius ?? 16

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

    screen: targetScreen ?? (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "shell-power-dialog"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: isOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    visible: isOpen || backdrop.opacity > 0.001

    // niri blurs everything behind the dimmed backdrop
    BackgroundEffect.blurRegion: Region {
        item: backdrop
    }

    function open(scr): void {
        if (scr) targetScreen = scr;
        armed = "";
        selected = 0;
        isOpen = true;
        keys.forceActiveFocus();
    }
    function close(): void {
        armed = "";
        isOpen = false;
    }
    function toggle(scr): void {
        if (isOpen) close();
        else open(scr);
    }

    function select(index): void {
        const i = Math.max(0, Math.min(choices.length - 1, index));
        if (i === selected) return;
        selected = i;
        armed = "";
    }
    function choose(index): void {
        if (!isOpen) return;
        select(index);
        const choice = choices[selected];
        if (choice.asks !== "") {
            if (armed !== choice.id) {
                armed = choice.id;
                armedAt = Date.now();
                return;
            }
            // The second click of a double-click isn't an answer.
            if (Date.now() - armedAt < 500) return;
        }
        close();
        run(choice.id);
    }
    // Runs a choice at once, no questions: for a layout that asks in its own place (the island)
    function run(id: string): void {
        if (commands[id])
            Quickshell.execDetached(commands[id]);
    }
    Timer {
        interval: 6000
        running: dialog.armed !== ""
        onTriggered: dialog.armed = ""
    }

    Scrim {
        id: backdrop
        dim: 0.4
        opacity: dialog.isOpen ? 1 : 0
        onClicked: dialog.close()
        Behavior on opacity { NumberAnimation { duration: dialog.isOpen ? Motion.durNormal : Motion.durExit; easing.type: dialog.isOpen ? Motion.easeStandard : Motion.easeExit } }
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: event => {
            event.accepted = true;
            if (event.isAutoRepeat && event.key !== Qt.Key_Left && event.key !== Qt.Key_Right) return;   // a held key doesn't answer its own question
            const letter = dialog.choices.findIndex(c => c.key === event.text.toUpperCase());
            if (event.key === Qt.Key_Escape) dialog.close();
            else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab) dialog.select(dialog.selected - 1);
            else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab) dialog.select(dialog.selected + 1);
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) dialog.choose(dialog.selected);
            else if (letter >= 0) dialog.choose(letter);
        }
    }

    CardShadow { target: card }
    Rectangle {
        id: card
        anchors.centerIn: parent
        anchors.verticalCenterOffset: dialog.isOpen ? 0 : 24
        width: tiles.width + 2 * dialog.pad
        height: tiles.height + hint.height + 2 * dialog.pad
        radius: dialog.themeData.container_radius ?? 16
        color: dialog.themeData.surface ?? Defaults.surface
        border.width: 1
        border.color: dialog.themeData.border ?? Defaults.border
        opacity: dialog.isOpen ? 1 : 0
        enabled: dialog.isOpen
        Behavior on opacity { NumberAnimation { duration: dialog.isOpen ? Motion.durFast : Motion.durExit; easing.type: dialog.isOpen ? Motion.easeStandard : Motion.easeExit } }
        Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: dialog.isOpen ? Motion.durNormal : Motion.durExit; easing.type: dialog.isOpen ? Motion.easeStandard : Motion.easeExit } }

        MouseArea { anchors.fill: parent }   // a click beside a tile doesn't close it

        // Glides to the selected tile
        Rectangle {
            readonly property color tone: dialog.armed !== "" ? (dialog.themeData.urgent ?? Defaults.urgent) : (dialog.themeData.accent ?? Defaults.accent)
            x: tiles.x + dialog.selected * (dialog.tileWidth + tiles.spacing)
            y: tiles.y
            width: dialog.tileWidth
            height: dialog.tileHeight
            radius: dialog.themeRadius === 0 ? 0 : Math.max(8, card.radius - 4)
            color: Qt.alpha(tone, 0.10)
            border.width: 1
            border.color: Qt.alpha(tone, 0.55)
            Behavior on x { enabled: dialog.isOpen; NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }
            Behavior on color { ColorAnimation { duration: Motion.durFast } }
            Behavior on border.color { ColorAnimation { duration: Motion.durFast } }
        }
        Row {
            id: tiles
            x: dialog.pad
            y: dialog.pad
            spacing: 8
            Repeater {
                model: dialog.choices
                PowerTile {
                    id: tile
                    required property int index
                    width: dialog.tileWidth
                    height: dialog.tileHeight
                    theme: dialog.themeData
                    current: dialog.selected === index
                    armed: dialog.armed === modelData.id
                    onHovered: dialog.select(index)
                    onClicked: dialog.choose(index)
                }
            }
        }
        Item {
            id: hint
            anchors.top: tiles.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: 44
            Text {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: 8
                readonly property string asks: dialog.choices[dialog.selected].asks
                text: dialog.armed !== "" ? "Unsaved work will be lost. Choose it again to " + asks : "Arrows to move, Enter to choose, Escape to close"
                color: dialog.armed !== "" ? (dialog.themeData.urgent ?? Defaults.urgent) : (dialog.themeData.foreground_muted ?? Defaults.foregroundMuted)
                font.family: Type.sans
                font.pixelSize: Type.body
                Behavior on color { ColorAnimation { duration: Motion.durFast } }
            }
        }
    }
}
