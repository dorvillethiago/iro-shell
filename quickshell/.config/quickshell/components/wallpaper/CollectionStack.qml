pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import ".."
import "../settings"

// A collection as a stack: its first picture with the name on it, and the next two behind. The ones
// behind have a light rim, or dark pictures would be lost on a dark card.
Item {
    id: stack

    required property var theme
    property string name: ""
    property var pictures: []        // wallpapers, as WallpaperLibrary lists them
    property int radius: 11          // for the keys' ring too (KeyNav)
    property bool hovered: false
    property bool rotates: false
    readonly property int behind: Math.min(2, Math.max(0, pictures.length - 1))

    component Sheet: Item {
        id: sheet
        property int place: 0                // 0 in front, then back
        property int corner: stack.radius
        property real rim: 0
        readonly property string thumb: stack.pictures[place]?.thumb ?? ""
        Rectangle {
            anchors.fill: parent
            radius: sheet.corner
            color: stack.theme.surface_variant ?? Defaults.surfaceVariant
        }
        Rectangle {
            id: shape
            anchors.fill: parent
            radius: sheet.corner
            visible: false
            layer.enabled: true
        }
        Image {
            anchors.fill: parent
            source: sheet.thumb !== "" ? "file://" + sheet.thumb : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: 540
            sourceSize.height: 304
            opacity: status === Image.Ready ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
            layer.enabled: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: shape
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }
        }
        // Further back, further from the light
        Rectangle {
            anchors.fill: parent
            radius: sheet.corner
            color: stack.theme.background ?? Defaults.background
            opacity: 0.22 * sheet.place
        }
        Rectangle {
            anchors.fill: parent
            radius: sheet.corner
            color: "transparent"
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, sheet.rim)
        }
    }

    Sheet {
        visible: stack.behind > 1
        place: 2
        rim: 0.2
        x: 20
        width: parent.width - 40
        height: 40
    }
    Sheet {
        visible: stack.behind > 0
        place: 1
        rim: 0.26
        x: 10
        y: 6
        width: parent.width - 20
        height: 40
    }
    // The card's own colour between the front and what is behind it
    Rectangle {
        visible: stack.behind > 0
        anchors.fill: front
        anchors.margins: -2
        radius: stack.radius === 0 ? 0 : stack.radius + 2
        color: stack.theme.background ?? Defaults.background
    }
    Sheet {
        id: front
        y: 13
        width: parent.width
        height: parent.height - y
        rim: 0.08
    }
    Rectangle {
        anchors.fill: front
        anchors.topMargin: front.height / 2
        bottomLeftRadius: stack.radius
        bottomRightRadius: stack.radius
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.0) }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.8) }
        }
    }
    Label {
        id: words
        theme: stack.theme
        anchors.left: front.left
        anchors.bottom: front.bottom
        anchors.leftMargin: 12
        anchors.bottomMargin: 9
        width: Math.min(implicitWidth, front.width - 24 - count.width - 6 - (stack.rotates ? 22 : 0))
        textFormat: Text.PlainText
        text: stack.name
        font.weight: Type.strong
        color: Defaults.white
    }
    Label {
        id: count
        theme: stack.theme
        role: "caption"
        anchors.left: words.right
        anchors.leftMargin: 6
        anchors.baseline: words.baseline
        text: stack.pictures.length === 0 ? "Empty" : String(stack.pictures.length)
        color: Qt.rgba(1, 1, 1, 0.72)
    }
    Label {
        theme: stack.theme
        face: "glyphs"
        role: "icon"
        anchors.right: front.right
        anchors.rightMargin: 12
        anchors.verticalCenter: words.verticalCenter
        text: "󰑐"
        color: stack.theme.accent ?? Defaults.accent
        opacity: stack.rotates ? 1 : 0
        visible: opacity > 0.001
        Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
    }
    Rectangle {
        anchors.fill: front
        radius: stack.radius
        color: "transparent"
        border.width: 1.5
        border.color: stack.theme.accent ?? Defaults.accent
        opacity: stack.hovered ? 0.8 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
    }
}
