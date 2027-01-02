pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import ".."
import "../settings"

// The Collections tab: every collection as a stack; one opened shows its pictures, with the way
// back, its name to change and its removal, which never touches the pictures. Clicking a picture
// switches to it, as in Downloaded.
Item {
    id: board

    required property WallpaperPage page
    readonly property var theme: page.themeData
    readonly property var store: page.collections
    property string opened: ""            // the one shown, by name
    property string shownName: ""         // the last one opened: it stays while it fades out
    property bool renaming: false
    property bool confirming: false
    property bool taken: false            // the new name is another one's
    readonly property var items: page.picturesOf(shownName)
    readonly property bool inside: opened !== ""
    readonly property string every: UserSettings.values.wallpaper_every ?? "day"
    readonly property string rotating: store.rotates === null ? "" : store.rotates === "" ? "all your wallpapers" : store.rotates

    function open(name: string): void {
        renaming = false;
        confirming = false;
        pictures.contentY = 0;
        shownName = name;
        opened = name;
    }
    // One step back; false when there is nowhere to go
    function back(): bool {
        if (renaming || confirming) {
            renaming = false;
            confirming = false;
            return true;
        }
        if (!inside) return false;
        opened = "";
        return true;
    }
    function startRenaming(): void {
        nameField.text = shownName;
        taken = false;
        renaming = true;
        nameField.forceActiveFocus();
        nameField.selectAll();
    }
    function rename(): void {
        const name = nameField.text.trim();
        if (name === "") return;
        if (!store.rename(shownName, name)) {
            taken = true;
            return;
        }
        shownName = name;
        opened = name;
        renaming = false;
    }
    // It may go from the file by another hand too
    Connections {
        target: board.store
        function onListChanged(): void {
            if (board.inside && !board.store.find(board.opened)) board.opened = "";
        }
    }

    // ---- All of them
    Item {
        anchors.fill: parent
        enabled: !board.inside
        opacity: board.inside ? 0 : 1
        visible: opacity > 0.001
        Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }

        // How often it changes: only while one rotates
        Item {
            id: often
            readonly property bool shown: board.store.rotates !== null
            property string from: ""      // stays while it folds away
            readonly property string to: board.rotating
            onToChanged: if (to !== "") from = to
            Component.onCompleted: from = to
            width: parent.width
            height: shown ? section.implicitHeight + 16 : 0
            opacity: shown ? 1 : 0
            visible: height > 0
            enabled: shown
            clip: true
            Behavior on height { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
            Behavior on opacity { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
            ChoiceSection {
                id: section
                width: parent.width
                theme: board.theme
                title: "Change the wallpaper"
                description: "From " + often.from + (board.every === "hour" ? ", as each hour begins"
                    : board.every === "week" ? ", when you first unlock in the week" : ", when you first unlock in the day")
                choices: [{ label: "Off", value: "" }, { label: "Every hour", value: "hour" }, { label: "Every day", value: "day" }, { label: "Every week", value: "week" }]
                current: board.store.rotates === null ? "" : board.every
                onChosen: value => {
                    if (value === "") board.store.rotate(board.store.rotates);
                    else UserSettings.set("wallpaper_every", value);
                }
            }
        }

        Flickable {
            id: stacks
            layer.enabled: visibleArea.heightRatio < 1.0
            layer.effect: ScrollFade { view: stacks }
            anchors.top: often.bottom
            anchors.bottom: parent.bottom
            width: parent.width
            contentWidth: width
            contentHeight: flow.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Flow {
                id: flow
                readonly property int cardWidth: Math.floor((width - spacing) / 2)
                width: parent.width
                spacing: 10
                move: Transition {
                    NumberAnimation { properties: "x,y"; duration: Motion.durNormal; easing.type: Motion.easeEmphasized }
                }

                Repeater {
                    model: ScriptModel {
                        values: board.store.list
                        objectProp: "name"
                    }

                    CollectionStack {
                        id: stack
                        required property var modelData
                        theme: board.theme
                        name: modelData.name
                        pictures: board.page.picturesOf(modelData.name)
                        radius: board.page.cardRadius
                        rotates: board.store.rotates === modelData.name
                        hovered: stackMouse.containsMouse || KeyStop.within(stack)
                        width: flow.cardWidth
                        height: Math.round(flow.cardWidth * 9 / 16) + 13
                        MouseArea {
                            id: stackMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: board.open(stack.modelData.name)
                        }
                    }
                }
            }
        }

        ScrollPill {
            anchors.right: parent.right
            anchors.rightMargin: -12   // in the dialog's gutter
            view: stacks
            theme: board.theme
        }

        Column {
            anchors.centerIn: parent
            spacing: 6
            visible: board.store.list.length === 0
            Label { theme: board.theme; role: "heading"; anchors.horizontalCenter: parent.horizontalCenter; text: "No collections yet" }
            Label { theme: board.theme; role: "caption"; anchors.horizontalCenter: parent.horizontalCenter; text: "The folder on a wallpaper in Downloaded puts it in one" }
        }
    }

    // ---- One of them
    Item {
        anchors.fill: parent
        enabled: board.inside
        opacity: board.inside ? 1 : 0
        visible: opacity > 0.001
        Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }

        Item {
            id: bar
            width: parent.width
            height: 28

            Rectangle {
                id: wayBack
                x: -6
                height: parent.height
                width: Math.min(title.implicitWidth + 30 + amount.width + 16, parent.width - actions.width - 8)
                radius: board.page.themeRadius === 0 ? 0 : 8
                readonly property color fill: Lit.tile(board.theme)
                color: backMouse.containsMouse ? fill : Qt.rgba(fill.r, fill.g, fill.b, 0)
                Behavior on color { ColorAnimation { duration: Motion.durFast } }
                enabled: !board.renaming
                opacity: board.renaming ? 0 : 1
                visible: opacity > 0.001
                Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
                Label { theme: board.theme; face: "glyphs"; role: "icon"; muted: true; x: 4; anchors.verticalCenter: parent.verticalCenter; text: "󰅁" }
                Label {
                    id: title
                    theme: board.theme
                    role: "heading"
                    x: 24
                    width: Math.min(implicitWidth, wayBack.width - 30 - amount.width - 10)
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText
                    text: board.shownName
                }
                Label { id: amount; theme: board.theme; role: "caption"; anchors.left: title.right; anchors.leftMargin: 7; anchors.baseline: title.baseline; text: String(board.items.length) }
                MouseArea {
                    id: backMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: board.opened = ""
                }
            }

            Rectangle {
                width: 220
                height: parent.height
                radius: board.page.themeRadius === 0 ? 0 : 8
                color: board.theme.background ?? Defaults.background
                border.width: 1
                border.color: board.taken ? (board.theme.urgent ?? Defaults.urgent) : (board.theme.accent ?? Defaults.accent)
                Behavior on border.color { ColorAnimation { duration: Motion.durFast } }
                opacity: board.renaming ? 1 : 0
                visible: opacity > 0.001
                Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
                TextInput {
                    id: nameField
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    enabled: board.renaming
                    verticalAlignment: TextInput.AlignVCenter
                    maximumLength: board.store.longest
                    font.family: Type.sans
                    font.pixelSize: Type.body
                    color: board.theme.foreground ?? Defaults.foreground
                    selectByMouse: true
                    clip: true
                    onTextEdited: board.taken = false
                    Keys.onReturnPressed: board.rename()
                    Keys.onEnterPressed: board.rename()
                }
            }

            Row {
                id: actions
                anchors.right: parent.right
                spacing: 8
                Label {
                    theme: board.theme
                    role: "caption"
                    anchors.verticalCenter: parent.verticalCenter
                    visible: board.confirming || board.taken && board.renaming
                    text: board.confirming ? "The pictures stay" : "Already a collection"
                }
                SettingsButton {
                    id: turns
                    readonly property bool on: board.store.rotates === board.shownName
                    readonly property color accent: board.theme.accent ?? Defaults.accent
                    theme: board.theme
                    visible: !board.confirming && !board.renaming
                    icon: "󰑐"
                    text: on ? ({ hour: "Every hour", day: "Every day", week: "Every week" })[board.every] : "Change " + ({ hour: "Every hour", day: "Every day", week: "Every week" })[board.every].toLowerCase()
                    ink: on ? accent : fg
                    onClicked: board.store.rotate(board.shownName)
                }
                SettingsButton {
                    theme: board.theme
                    visible: !board.confirming
                    text: board.renaming ? "Save" : "Rename"
                    onClicked: board.renaming ? board.rename() : board.startRenaming()
                }
                // Cancel takes Delete's place, so a double-click can't confirm
                SettingsButton {
                    theme: board.theme
                    visible: board.confirming
                    kind: "danger"
                    text: "Delete"
                    onClicked: {
                        const name = board.shownName;
                        board.confirming = false;
                        board.opened = "";
                        board.store.remove(name);
                    }
                }
                SettingsButton {
                    theme: board.theme
                    text: board.confirming || board.renaming ? "Cancel" : "Delete"
                    onClicked: {
                        if (board.confirming || board.renaming) board.back();
                        else board.confirming = true;
                    }
                }
            }
        }

        Flickable {
            id: pictures
            layer.enabled: visibleArea.heightRatio < 1.0
            layer.effect: ScrollFade { view: pictures }
            anchors.top: bar.bottom
            anchors.topMargin: 12
            anchors.bottom: parent.bottom
            width: parent.width
            contentWidth: width
            contentHeight: grid.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Flow {
                id: grid
                readonly property int cardWidth: Math.floor((width - spacing) / 2)
                width: parent.width
                spacing: 10
                move: Transition {
                    NumberAnimation { properties: "x,y"; duration: Motion.durNormal; easing.type: Motion.easeEmphasized }
                }

                Repeater {
                    model: ScriptModel {
                        values: board.items
                        objectProp: "path"
                    }

                    WallpaperCard {
                        page: board.page // qmllint disable incompatible-type
                        width: grid.cardWidth
                        height: Math.round(grid.cardWidth * 9 / 16)
                    }
                }
            }
        }

        ScrollPill {
            anchors.right: parent.right
            anchors.rightMargin: -12   // in the dialog's gutter
            view: pictures
            theme: board.theme
        }

        Column {
            anchors.centerIn: parent
            spacing: 6
            visible: board.inside && board.items.length === 0
            Label { theme: board.theme; role: "heading"; anchors.horizontalCenter: parent.horizontalCenter; text: "Nothing in it" }
            Label { theme: board.theme; role: "caption"; anchors.horizontalCenter: parent.horizontalCenter; text: "The folder on a wallpaper in Downloaded puts it here" }
        }
    }
}
