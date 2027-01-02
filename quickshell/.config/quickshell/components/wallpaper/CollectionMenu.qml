pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import ".."
import "../settings"

// Which collections a picture is in: a click puts it in one or takes it out, and the menu stays
// for the next. "New collection" turns into a field, and Enter makes one with the picture in it.
// It lies over all of its parent, so a click or the wheel anywhere else closes it.
Item {
    id: over

    required property WallpaperPage page
    readonly property var theme: page.themeData
    property bool isOpen: false
    property string path: ""
    property rect from: Qt.rect(0, 0, 0, 0)   // the button it was opened from, where it was then: it may go
    property bool naming: false
    readonly property alias panel: card       // what the keys move in
    readonly property bool none: page.collections.list.length === 0
    readonly property color hoverFill: Lit.tile(theme)
    readonly property color hoverClear: Qt.rgba(hoverFill.r, hoverFill.g, hoverFill.b, 0)
    readonly property int rowRadius: page.themeRadius === 0 ? 0 : 8

    function openFor(path: string, button: Item): void {
        if (path === "") return;
        over.path = path;
        from = button.mapToItem(over, 0, 0, button.width, button.height);
        field.text = "";
        naming = false;
        isOpen = true;
        if (none) startNaming();   // nothing to choose from yet
    }
    function close(): bool {
        if (!isOpen) return false;
        isOpen = false;
        return true;
    }
    function startNaming(): void {
        naming = true;
        field.forceActiveFocus();
    }
    function make(): void {
        if (!page.collections.create(field.text, path)) return;
        field.text = "";
        naming = false;
        rows.positionViewAtEnd();
    }

    anchors.fill: parent
    visible: card.opacity > 0.001

    MouseArea {
        anchors.fill: parent
        enabled: over.isOpen
        onClicked: over.close()
        onWheel: over.close()
    }

    Rectangle {
        id: card
        readonly property real below: over.from.bottom + 6
        readonly property bool under: below + height <= over.height
        x: Math.max(0, Math.min(over.from.right - width, over.width - width))
        // 4 px into place as it comes, away from its button
        y: (under ? below : Math.max(0, over.from.y - 6 - height)) + Math.round((1 - opacity) * 4) * (under ? -1 : 1)
        width: 210
        height: body.implicitHeight + 16
        radius: over.page.themeRadius === 0 ? 0 : 12
        color: over.theme.surface ?? Defaults.surface
        border.width: 1
        border.color: over.theme.border ?? Defaults.border
        opacity: over.isOpen ? 1 : 0
        enabled: over.isOpen
        Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }

        MouseArea {   // clicks between the rows stay here
            anchors.fill: parent
            onWheel: wheel => wheel.accepted = true
        }

        Column {
            id: body
            x: 8
            y: 8
            width: parent.width - 16

            ListView {
                id: rows
                width: parent.width
                height: Math.min(contentHeight, 6 * 32)
                visible: !over.none
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                layer.enabled: visibleArea.heightRatio < 1.0
                layer.effect: ScrollFade { view: rows }
                model: ScriptModel {
                    values: over.page.collections.list
                    objectProp: "name"
                }
                delegate: Rectangle {
                    id: row
                    required property var modelData
                    readonly property bool chosen: over.page.collections.has(modelData.name, over.path)
                    width: rows.width
                    height: 32
                    radius: over.rowRadius
                    color: rowMouse.containsMouse ? over.hoverFill : over.hoverClear
                    Behavior on color { ColorAnimation { duration: Motion.durFast } }

                    Label {
                        theme: over.theme
                        face: "glyphs"
                        x: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: "✓"
                        color: over.theme.accent ?? Defaults.accent
                        opacity: row.chosen ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
                    }
                    Label {
                        theme: over.theme
                        x: 30
                        width: parent.width - 40
                        anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.PlainText
                        text: row.modelData.name
                        muted: !row.chosen && !rowMouse.containsMouse
                        Behavior on color { ColorAnimation { duration: Motion.durFast } }
                    }
                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: over.page.collections.toggle(row.modelData.name, over.path)
                    }
                }
            }

            Item {
                width: parent.width
                height: 11
                visible: !over.none
                Rectangle { y: 5; width: parent.width; height: 1; color: Lit.filmEdge(over.theme) }
            }

            Item {
                width: parent.width
                height: 32

                Rectangle {
                    anchors.fill: parent
                    radius: over.rowRadius
                    color: newMouse.containsMouse ? over.hoverFill : over.hoverClear
                    opacity: over.naming ? 0 : 1
                    visible: opacity > 0.001
                    Behavior on color { ColorAnimation { duration: Motion.durFast } }
                    Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
                    Label { theme: over.theme; face: "glyphs"; muted: !newMouse.containsMouse; x: 10; anchors.verticalCenter: parent.verticalCenter; text: "󰐕" }
                    Label { theme: over.theme; muted: !newMouse.containsMouse; x: 30; anchors.verticalCenter: parent.verticalCenter; text: "New collection" }
                    MouseArea {
                        id: newMouse
                        anchors.fill: parent
                        enabled: !over.naming
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: over.startNaming()
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: over.rowRadius
                    color: over.theme.background ?? Defaults.background
                    border.width: 1
                    border.color: field.activeFocus ? (over.theme.accent ?? Defaults.accent) : (over.theme.border ?? Defaults.border)
                    opacity: over.naming ? 1 : 0
                    visible: opacity > 0.001
                    Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
                    TextInput {
                        id: field
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        enabled: over.naming
                        verticalAlignment: TextInput.AlignVCenter
                        maximumLength: over.page.collections.longest
                        font.family: Type.sans
                        font.pixelSize: Type.body
                        color: over.theme.foreground ?? Defaults.foreground
                        selectByMouse: true
                        clip: true
                        Keys.onReturnPressed: over.make()
                        Keys.onEnterPressed: over.make()
                        Label { theme: over.theme; muted: true; anchors.fill: parent; verticalAlignment: Text.AlignVCenter; text: "Name, then Enter"; visible: field.text === "" }
                    }
                }
            }
        }
    }
}
