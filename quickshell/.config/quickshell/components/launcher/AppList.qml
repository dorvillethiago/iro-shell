pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../settings"

Item {
    id: listRoot

    property var apps: []
    property int selectedIndex: 0
    property color fgColor: Defaults.foreground
    property color mutedColor: Defaults.foregroundMuted
    property color accentColor: Defaults.accent
    property int itemRadius: 10
    property int internalPadding: 12
    property int maxHeight: 316
    property bool animateHeight: true

    signal appActivated(var app)
    signal selectIndex(int idx)

    implicitHeight: apps.length === 0 ? 120 : Math.min(maxHeight, apps.length * 44 + 8)
    height: implicitHeight

    Behavior on height {
        enabled: listRoot.animateHeight && Motion.speedFactor > 0
        NumberAnimation {
            duration: Motion.durNormal
            easing.type: Motion.easeStandard
        }
    }

    function positionViewAtIndex(index, mode): void {
        listView.positionViewAtIndex(index, mode);
    }

    ListView {
        id: listView
        layer.enabled: visibleArea.heightRatio < 1.0
        layer.effect: ScrollFade { view: listView }
        anchors.fill: parent
        anchors.margins: Math.max(2, Math.round(internalPadding / 3))
        // While it can scroll, room for the scroll pill and a gap before it.
        anchors.rightMargin: visibleArea.heightRatio < 1.0 ? 12 : anchors.margins
        spacing: 2

        Behavior on anchors.rightMargin {
            enabled: Motion.speedFactor > 0
            NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard }
        }
        clip: true
        visible: listRoot.apps.length > 0

        model: listRoot.apps

        delegate: AppItemDelegate {
            required property var modelData
            required property int index

            appEntry: modelData
            appIndex: index
            width: listView.width
            fgColor: listRoot.fgColor
            mutedColor: listRoot.mutedColor
            accentColor: listRoot.accentColor
            itemRadius: listRoot.itemRadius
            isSelected: listRoot.selectedIndex === index

            onHovered: listRoot.selectIndex(index)
            onActivated: listRoot.appActivated(modelData)
        }
    }

    // Empty State (When no results match the search query)
    Column {
        anchors.centerIn: parent
        spacing: 8
        visible: listRoot.apps.length === 0
        opacity: visible ? 1.0 : 0.0

        Behavior on opacity {
            enabled: Motion.speedFactor > 0
            NumberAnimation {
                duration: Motion.durFast
                easing.type: Motion.easeStandard
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "󰛵"
            font.family: Type.glyphs
            font.pixelSize: 32
            color: listRoot.mutedColor
            opacity: 0.6
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "No applications found"
            font.family: Type.sans
            font.pixelSize: 14
            font.weight: Font.Medium
            color: listRoot.fgColor
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "Try searching with a different name or category"
            font.family: Type.sans
            font.pixelSize: Type.body
            color: listRoot.mutedColor
        }
    }

    // In the list's margin, so it never covers an app.
    ScrollPill {
        anchors.right: parent.right
        anchors.rightMargin: 1
        wideWidth: 4
        grabWidth: 8
        view: listView
        theme: ({ accent: listRoot.accentColor })
    }
}
