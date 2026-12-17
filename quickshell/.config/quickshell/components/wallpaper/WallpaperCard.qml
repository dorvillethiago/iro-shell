import QtQuick
import QtQuick.Effects
import ".."
import "../settings"

// One gallery thumbnail: badges, its name while hovered, and click to apply.
// State and actions stay in WallpaperPage; this is its layout.
Item {
    id: wpCard

    required property WallpaperPage page
    required property var modelData

    // The name and the shade under it come together, on hover only.
    readonly property bool hovered: cardMouse.containsMouse || star.containsMouse || trash.containsMouse
    property real nameOpacity: hovered ? 1 : 0
    Behavior on nameOpacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }

    // While a change runs the others can't be picked, and say so by fading back.
    readonly property bool locked: page.changing && !isSelected
    property real lockFade: locked ? 0.6 : 1
    Behavior on lockFade { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
    // 0 to 1 as it comes into the gallery (the gallery's add and move transitions).
    property real entered: 1
    opacity: lockFade * entered
    scale: 0.94 + 0.06 * entered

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
        source: wpCard.modelData.thumb ? ("file://" + wpCard.modelData.thumb) : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        smooth: true
        sourceSize.width: 540
        sourceSize.height: 304
        // Decoded in the background: it fades in once ready, instead of popping in.
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }

        layer.enabled: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: cardMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }

        // The desktop over it, in the colors it would give
        LookOverlay {
            anchors.fill: parent
            themeData: wpCard.page.themeData
            measured: wpCard.modelData.look ?? null
        }
    }

    // Bottom Gradient for Label Readability
    Rectangle {
        opacity: wpCard.nameOpacity
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: 46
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

    // The desktop shows still pictures, so a video, GIF or animated WebP shows as one frame.
    Rectangle {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: 8
        visible: wpCard.modelData.still ?? false
        height: 18
        width: stillText.implicitWidth + 12
        radius: wpCard.page.themeRadius === 0 ? 0 : 5
        color: Qt.rgba(0, 0, 0, 0.65)

        Label { id: stillText; theme: wpCard.page.themeData; role: "badge"; text: "Still frame"; color: Defaults.white; anchors.centerIn: parent }
    }

    // Top-Left Active Checkmark Badge with smooth spring animation
    Rectangle {
        id: activeCheckBadge
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: 8   // the same inset as the star and the trash
        width: 20
        height: 20
        radius: wpCard.page.themeRadius === 0 ? 0 : 10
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

        Label {
            theme: wpCard.page.themeData
            role: "badge"
            anchors.centerIn: parent
            face: "glyphs"
            text: "✓"
            color: Defaults.accentText
        }
    }

    Label {
        theme: wpCard.page.themeData
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 10
        text: wpCard.modelData.name
        opacity: wpCard.nameOpacity
        visible: opacity > 0.001
        textFormat: Text.PlainText
        font.weight: wpCard.isSelected ? Type.strong : Font.Normal
        color: wpCard.isSelected ? (wpCard.page.themeData.accent ?? Defaults.accent) : Defaults.white

        Behavior on color { ColorAnimation { duration: Motion.durFast } }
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
                     : (wpCard.hovered ? (wpCard.page.themeData.accent ?? Defaults.accent) : Qt.rgba(1, 1, 1, 0.2))
        opacity: wpCard.isSelected ? 1.0 : (wpCard.hovered ? 0.8 : 0.0)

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
        hoverEnabled: !wpCard.page.changing
        cursorShape: wpCard.page.changing ? Qt.ArrowCursor : Qt.PointingHandCursor
        onClicked: {
            wpCard.page.selectWallpaper(wpCard.modelData.path);
        }
    }

    StarButton {
        id: star
        page: wpCard.page // qmllint disable incompatible-type
        path: wpCard.modelData.path
        cardHovered: wpCard.hovered
    }

    TrashButton {
        id: trash
        page: wpCard.page // qmllint disable incompatible-type
        path: wpCard.modelData.path
        cardHovered: wpCard.hovered
        anchors.top: parent.top
        anchors.right: star.left
        anchors.margins: 8
        anchors.rightMargin: 6
    }
}
