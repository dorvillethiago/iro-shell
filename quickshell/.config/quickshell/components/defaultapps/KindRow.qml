pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../settings"

// One kind of thing and the app that opens it. Clicking it unfolds the other choices.
// State and actions stay in DefaultAppsPage; this is its layout.
Column {
    id: row
    required property DefaultAppsPage page
    required property var modelData
    readonly property var theme: page.themeData
    readonly property var apps: modelData.apps
    readonly property var app: apps.find(a => a.id === modelData.current) ?? null
    readonly property bool selectable: apps.length > 1 || (apps.length === 1 && !app)
    readonly property bool open: selectable && page.openKind === modelData.kind

    width: parent?.width ?? 0

    Item {
        width: parent.width
        height: 48

        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10
            Label { theme: row.theme; role: "heading"; text: row.modelData.title; anchors.verticalCenter: parent.verticalCenter }
            Label { theme: row.theme; role: "caption"; face: "mono"; text: row.page.shortcuts[row.modelData.kind] ?? ""; visible: text !== ""; anchors.verticalCenter: parent.verticalCenter }
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10
            AppIcon { theme: row.theme; app: row.app; visible: row.app !== null; anchors.verticalCenter: parent.verticalCenter }
            Label {
                theme: row.theme
                text: row.app?.name ?? (row.selectable ? "Not set" : "None installed")
                textFormat: Text.PlainText
                muted: row.app === null
                width: Math.min(implicitWidth, 240)
                anchors.verticalCenter: parent.verticalCenter
            }
            Label {   // keeps its place when there is nothing to unfold, so the names line up
                theme: row.theme
                face: "glyphs"
                text: "󰅀"
                muted: !mouse.containsMouse && !row.open
                opacity: row.selectable ? 1 : 0
                rotation: row.open ? 180 : 0
                anchors.verticalCenter: parent.verticalCenter
                Behavior on color { ColorAnimation { duration: Motion.durFast } }
                Behavior on rotation { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
            }
        }

        MouseArea {
            id: mouse
            anchors.fill: parent
            enabled: row.selectable
            hoverEnabled: true
            cursorShape: row.selectable ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: row.page.openKind = row.open ? "" : row.modelData.kind
        }
    }

    Unfold {
        open: row.open
        gap: 8

        Grid {
            width: parent?.width ?? 0
            columns: 2
            spacing: 8
            bottomPadding: 12

            Repeater {
                model: row.apps
                OptionButton {
                    id: choice
                    required property var modelData
                    theme: row.theme
                    width: (row.width - 8) / 2
                    height: 40
                    text: ""
                    selected: modelData.id === row.modelData.current
                    onClicked: row.page.choose(row.modelData.kind, modelData.id)

                    AppIcon {
                        id: icon
                        theme: row.theme
                        app: choice.modelData
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Label {
                        theme: row.theme
                        text: choice.modelData.name
                        textFormat: Text.PlainText
                        font.weight: choice.selected ? Type.strong : Font.Normal
                        muted: !choice.selected
                        anchors.left: icon.right
                        anchors.leftMargin: 10
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }
        }
    }
}
