pragma ComponentBehavior: Bound

import QtQuick
import ".."

Item {
    id: listRoot

    property var apps: []
    property int selectedIndex: 0
    property string fontFamily: ""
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
        anchors.fill: parent
        anchors.margins: Math.max(2, Math.round(internalPadding / 3))
        spacing: 2
        clip: true
        visible: listRoot.apps.length > 0

        model: listRoot.apps

        delegate: AppItemDelegate {
            required property var modelData
            required property int index

            appEntry: modelData
            appIndex: index
            width: listView.width
            fontFamily: listRoot.fontFamily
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
            font.family: listRoot.fontFamily
            font.pixelSize: 32
            color: listRoot.mutedColor
            opacity: 0.6
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "No applications found"
            font.family: listRoot.fontFamily
            font.pixelSize: 14
            font.weight: Font.Medium
            color: listRoot.fgColor
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "Try searching with a different name or category"
            font.family: listRoot.fontFamily
            font.pixelSize: 12
            color: listRoot.mutedColor
        }
    }
}
