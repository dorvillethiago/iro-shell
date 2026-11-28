import QtQuick
import QtQuick.Effects
import ".."

// Large preview of the active wallpaper, cross-fading when it changes.
// State and actions stay in WallpaperPage; this is its layout.
Rectangle {
    id: heroBanner

    required property WallpaperPage page
    height: 84
    radius: heroBanner.page.heroRadius
    color: heroBanner.page.themeData.surface_variant ?? Defaults.surfaceVariant

    Behavior on radius {
        NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
    }

    // activeThumb drives the cross-fade. It is a computed string so QML
    // tracks it as a binding — changes automatically propagate.
    readonly property string activeThumb: heroBanner.page.activeItem?.thumb ? ("file://" + heroBanner.page.activeItem.thumb) : ""

    // showingA: which buffer is "front". Swapped eagerly (not waiting for
    // Image.Ready) so a rapid sequence of clicks never leaves a buffer frozen.
    property bool showingA: true

    onActiveThumbChanged: {
        if (!activeThumb) return;

        // First load — seed imageA directly (no transition needed)
        if (imageA.source.toString() === "") {
            imageA.source = activeThumb;
            showingA = true;
            return;
        }

        // Eager swap: load into the hidden buffer and immediately flip
        // visibility so the crossfade animation runs. No statusChanged
        // equality check → no race condition on fast clicks or cached images.
        if (showingA) {
            imageB.source = activeThumb;
            showingA = false;
        } else {
            imageA.source = activeThumb;
            showingA = true;
        }
    }

    // Rounded mask for smooth anti-aliased corners
    Rectangle {
        id: heroMask
        anchors.fill: parent
        radius: heroBanner.page.heroRadius
        visible: false
        layer.enabled: true

        Behavior on radius {
            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }
    }

    // Dual Cross-Fade Image Layers (Ping-Pong Buffer)
    // Prevents blank-frame flicker during asynchronous thumbnail transitions.
    // The swap happens eagerly: showingA is flipped before the image finishes
    // loading so the Behavior on opacity runs immediately. The hidden buffer
    // continues loading in the background at opacity 0.
    Image {
        id: imageA
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        smooth: true
        sourceSize.width: 640
        sourceSize.height: 360
        opacity: heroBanner.showingA ? 1.0 : 0.0
        visible: true  // always in tree so the layer mask stays active

        Behavior on opacity {
            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }

        layer.enabled: opacity > 0.001
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: heroMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }
    }

    Image {
        id: imageB
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        smooth: true
        sourceSize.width: 640
        sourceSize.height: 360
        opacity: heroBanner.showingA ? 0.0 : 1.0
        visible: true  // always in tree so the layer mask stays active

        Behavior on opacity {
            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }

        layer.enabled: opacity > 0.001
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: heroMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }
    }

    // Dark gradient overlay for typography readability
    Rectangle {
        anchors.fill: parent
        radius: heroBanner.page.heroRadius
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.45) }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.80) }
        }

        Behavior on radius {
            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }
    }

    // Top Status Badge: Pulsing dot + "ACTIVE WALLPAPER"
    Row {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: 10
        spacing: 6

        Rectangle {
            width: 7
            height: 7
            radius: heroBanner.page.themeRadius === 0 ? 0 : 3.5
            color: heroBanner.page.themeData.accent ?? Defaults.accent
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            text: "ACTIVE WALLPAPER"
            font.family: heroBanner.page.fontFamily
            font.pixelSize: 10
            font.bold: true
            font.letterSpacing: 0.8
            color: heroBanner.page.themeData.accent ?? Defaults.accent
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    // Auto-Accent status pill at top-right of hero banner
    Rectangle {
        visible: Boolean(heroBanner.page.themeData.auto_accent)
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: 10
        height: 18
        width: autoAccentPillRow.implicitWidth + 14
        radius: heroBanner.page.badgeRadius > 0 ? 9 : 0
        color: Qt.rgba(0, 0, 0, 0.65)
        border.color: heroBanner.page.themeData.accent ?? Defaults.accent
        border.width: 1

        Row {
            id: autoAccentPillRow
            anchors.centerIn: parent
            spacing: 4

            Text {
                text: "󰸉"
                font.family: heroBanner.page.fontFamily
                font.pixelSize: 10
                color: heroBanner.page.themeData.accent ?? Defaults.accent
                anchors.verticalCenter: parent.verticalCenter
            }

            Text {
                text: "AUTO ACCENT"
                font.family: heroBanner.page.fontFamily
                font.pixelSize: 10
                font.bold: true
                font.letterSpacing: 0.8
                color: heroBanner.page.themeData.accent ?? Defaults.accent
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    // Bottom Info: Title & Format Badge
    Row {
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 10
        spacing: 8

        Text {
            text: heroBanner.page.activeItem?.name ?? "No Wallpaper Selected"
            font.family: heroBanner.page.fontFamily
            font.pixelSize: 13
            font.bold: true
            color: Defaults.white
            elide: Text.ElideRight
            anchors.verticalCenter: parent.verticalCenter
        }

        // Format pill (e.g. "VIDEO • MP4" or "IMAGE • PNG")
        Rectangle {
            height: 18
            width: formatText.implicitWidth + 12
            radius: heroBanner.page.badgeRadius > 0 ? 9 : 0
            color: Qt.rgba(0, 0, 0, 0.6)
            border.color: Qt.rgba(255, 255, 255, 0.2)
            border.width: 1
            anchors.verticalCenter: parent.verticalCenter

            Behavior on radius {
                NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
            }

            Text {
                id: formatText
                anchors.centerIn: parent
                text: {
                    const isVid = heroBanner.page.activeItem?.type === "video";
                    const fmt = heroBanner.page.activeItem?.format ?? "";
                    return (isVid ? "󰕧 " : "󰋩 ") + fmt;
                }
                font.family: heroBanner.page.fontFamily
                font.pixelSize: 9
                font.bold: true
                color: Defaults.softWhite
            }
        }
    }

    // Dedicated Border Overlay (Rendered ON TOP so border is never clipped by image)
    Rectangle {
        anchors.fill: parent
        radius: heroBanner.page.heroRadius
        color: "transparent"
        border.color: heroBanner.page.themeData.border ?? Defaults.border
        border.width: 1

        Behavior on radius {
            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }
        Behavior on border.color {
            ColorAnimation { duration: Motion.durFast }
        }
    }
}
