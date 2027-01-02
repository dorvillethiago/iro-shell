import QtQuick
import QtQuick.Effects
import ".."
import "../settings"

// One Wallhaven or Bing picture: whether it's installed or in use, its collections, and its size while
// hovered. Clicking it previews it; the folder puts one you have in a collection.
Item {
    id: card

    required property WallpaperPage page
    required property var modelData
    readonly property real radius: page.cardRadius   // for the keys' ring too (KeyNav)
    property int thumbWidth: 540   // the size its picture is decoded at
    signal picked(var item)

    readonly property string installedPath: page.installedPath(modelData.id)
    readonly property bool installed: installedPath !== ""
    readonly property bool inUse: page.inUse(modelData.id)
    readonly property color accent: page.themeData.accent ?? Defaults.accent

    property real hoverOpacity: mouse.containsMouse || collect.containsMouse || KeyStop.within(card) ? 1 : 0
    Behavior on hoverOpacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }

    Rectangle {
        anchors.fill: parent
        radius: card.page.cardRadius
        color: card.page.themeData.surface_variant ?? Defaults.surfaceVariant
    }

    Rectangle {
        id: mask
        anchors.fill: parent
        radius: card.page.cardRadius
        visible: false
        layer.enabled: true
    }

    Image {
        anchors.fill: parent
        source: card.modelData.thumb ?? ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        smooth: true
        sourceSize.width: card.thumbWidth
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }

        layer.enabled: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: mask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }
    }

    // The wallpaper in use is outlined, as in the Downloaded tab.
    Rectangle {
        anchors.fill: parent
        radius: card.page.cardRadius
        color: "transparent"
        border.width: 2
        border.color: card.accent
        opacity: card.inUse ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
    }

    Rectangle {
        opacity: card.hoverOpacity
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: 46
        bottomLeftRadius: card.page.cardRadius
        bottomRightRadius: card.page.cardRadius
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.0) }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.85) }
        }

        Label {
            theme: card.page.themeData
            role: "caption"
            face: "mono"
            color: Defaults.white
            text: (card.modelData.resolution ?? "").replace("x", " × ")
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.margins: 10
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: card.picked(card.modelData)
    }

    Rectangle {
        visible: card.installed || card.inUse   // a tried one is in use, not installed
        x: 8
        y: 8
        height: 22
        width: badge.implicitWidth + 30
        radius: card.page.themeRadius === 0 ? 0 : 11
        color: card.inUse ? card.accent : Qt.rgba(0, 0, 0, 0.65)
        Behavior on color { ColorAnimation { duration: Motion.durNormal } }
        Label { theme: card.page.themeData; role: "badge"; face: "glyphs"; text: "✓"; x: 9; anchors.verticalCenter: parent.verticalCenter; color: card.inUse ? (card.page.themeData.accent_text ?? Defaults.accentText) : Defaults.white }
        Label { id: badge; theme: card.page.themeData; role: "badge"; text: card.inUse ? "In use" : "Installed"; x: 22; anchors.verticalCenter: parent.verticalCenter; color: card.inUse ? (card.page.themeData.accent_text ?? Defaults.accentText) : Defaults.white }
    }

    CollectionButton {
        id: collect
        page: card.page // qmllint disable incompatible-type
        path: card.installedPath
        cardHovered: mouse.containsMouse || collect.containsMouse || KeyStop.within(card)
    }
}
