import QtQuick
import QtQuick.Effects
import ".."

// One gallery thumbnail: selection badge, name and click to apply.
// State and actions stay in WallpaperPage; this is its layout.
Item {
    id: wpCard

    required property WallpaperPage page
    required property var modelData
    height: 90

    readonly property bool isSelected: {
        const cur = wpCard.page.activePath;
        if (wpCard.modelData.path === cur) return true;
        // Basename fallback: handles state.json storing full path
        // while wallpapers.json may differ by realpath resolution
        const curBase = cur.split("/").pop();
        return wpCard.modelData.filename === curBase;
    }

    // Card Base Background
    Rectangle {
        anchors.fill: parent
        radius: wpCard.page.cardRadius
        color: wpCard.page.themeData.surface_variant ?? Defaults.surfaceVariant

        Behavior on radius {
            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }
    }

    // Mask for Card Thumbnail Image
    Rectangle {
        id: cardMask
        anchors.fill: parent
        radius: wpCard.page.cardRadius
        visible: false
        layer.enabled: true

        Behavior on radius {
            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }
    }

    // Thumbnail Image with MultiEffect rounded corner mask
    Image {
        id: cardThumb
        anchors.fill: parent
        source: modelData.thumb ? ("file://" + modelData.thumb) : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        smooth: true
        sourceSize.width: 320
        sourceSize.height: 180

        layer.enabled: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: cardMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }
    }

    // Bottom Gradient for Label Readability
    Rectangle {
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: 38
        bottomLeftRadius: wpCard.page.cardRadius
        bottomRightRadius: wpCard.page.cardRadius
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.0) }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.85) }
        }

        Behavior on bottomLeftRadius {
            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }
        Behavior on bottomRightRadius {
            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }
    }

    // Top-Right Format Badge
    Rectangle {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: 6
        height: 16
        width: cardBadgeText.implicitWidth + 8
        radius: wpCard.page.badgeRadius
        color: Qt.rgba(0, 0, 0, 0.65)
        border.color: Qt.rgba(255, 255, 255, 0.15)
        border.width: 1

        Behavior on radius {
            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }

        Text {
            id: cardBadgeText
            anchors.centerIn: parent
            text: (modelData.type === "video" ? "󰕧 " : "󰋩 ") + modelData.format
            font.family: wpCard.page.fontFamily
            font.pixelSize: 8
            font.bold: true
            color: Defaults.white
        }
    }

    // Top-Left Active Checkmark Badge with smooth spring animation
    Rectangle {
        id: activeCheckBadge
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: 6
        width: 18
        height: 18
        radius: wpCard.page.themeRadius === 0 ? 0 : 9
        color: wpCard.page.themeData.accent ?? Defaults.accent
        opacity: wpCard.isSelected ? 1.0 : 0.0
        scale: wpCard.isSelected ? 1.0 : 0.6
        visible: opacity > 0.001

        Behavior on radius {
            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }
        Behavior on opacity {
            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }
        Behavior on scale {
            NumberAnimation {
                duration: Motion.durNormal
                easing.type: Motion.easeSpring
                easing.overshoot: Motion.overshootBounce
            }
        }

        Text {
            anchors.centerIn: parent
            text: "✓"
            font.pixelSize: 10
            font.bold: true
            color: Defaults.accentText
        }
    }

    // Bottom Title
    Text {
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 8
        text: modelData.name
        font.family: wpCard.page.fontFamily
        font.pixelSize: 11
        font.bold: wpCard.isSelected
        color: wpCard.isSelected ? (wpCard.page.themeData.accent ?? Defaults.accent) : Defaults.white
        elide: Text.ElideRight

        Behavior on color {
            ColorAnimation { duration: Motion.durFast }
        }
    }

    // Dedicated Border Overlay (Rendered ON TOP of image and gradients)
    // Provides crisp borders with smooth fade-in animation on hover & select
    Rectangle {
        id: borderOverlay
        anchors.fill: parent
        radius: wpCard.page.cardRadius
        color: "transparent"
        border.width: wpCard.isSelected ? 2 : 1.5
        border.color: wpCard.isSelected ? (wpCard.page.themeData.accent ?? Defaults.accent)
                     : (cardMouse.containsMouse ? (wpCard.page.themeData.accent ?? Defaults.accent) : Qt.rgba(1, 1, 1, 0.2))
        opacity: wpCard.isSelected ? 1.0 : (cardMouse.containsMouse ? 0.8 : 0.0)

        Behavior on radius {
            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }
        Behavior on opacity {
            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }
        Behavior on border.color {
            ColorAnimation { duration: Motion.durFast }
        }
    }

    // Click Interaction
    MouseArea {
        id: cardMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            wpCard.page.selectWallpaper(wpCard.modelData.path);
        }
    }
}
