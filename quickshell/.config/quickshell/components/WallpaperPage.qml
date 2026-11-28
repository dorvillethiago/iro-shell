import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import "."

// Wallpaper Page: Live Gallery, Hero Preview, and IPC Controller for Appearance Dialog
Item {
    id: wpPage

    property var themeData: ({})
    property string fontFamily: ""

    // -------------------------------------------------------------
    // Dynamic Theme Geometry & Radius Tokens
    // -------------------------------------------------------------
    readonly property int themeRadius: wpPage.themeData.border_radius ?? 16
    // Hero preview banner radius: smoothly scales with theme border_radius
    readonly property int heroRadius: themeRadius === 0 ? 0 : Math.max(4, Math.round(themeRadius * 0.85))
    // Gallery card radius: smoothly scales with theme border_radius
    readonly property int cardRadius: themeRadius === 0 ? 0 : Math.max(4, Math.round(themeRadius * 0.70))
    // Small pill / button radius
    readonly property int badgeRadius: themeRadius === 0 ? 0 : Math.min(8, Math.round(themeRadius * 0.50))

    property var wallpapersList: []

    // -----------------------------------------------------------------------
    // Active path: reactive from themeData.wallpaper (ground truth from
    // theme.json), with an *optimistic* local override applied immediately
    // on click so the UI feels instant without waiting for the script to
    // finish and theme.json to reload.
    //
    // Design rules:
    //   - themeData.wallpaper is the ONLY persistent source of truth.
    //   - optimisticPath is set on click and cleared once themeData catches up.
    //   - No PersistentProperties → no stale data across modal re-openings.
    // -----------------------------------------------------------------------
    property string optimisticPath: ""
    property string errorMessage: ""
    property bool superseding: false

    readonly property string activePath: {
        if (optimisticPath !== "") return optimisticPath;
        const tw = themeData?.wallpaper ?? "";
        if (tw !== "") return tw;
        return wallpapersList.length > 0 ? wallpapersList[0].path : "";
    }

    // Clear optimistic override once the persistent source confirms the change
    onThemeDataChanged: {
        const tw = themeData?.wallpaper ?? "";
        if (optimisticPath !== "" && tw === optimisticPath) {
            optimisticPath = "";
        }
    }

    // Static FileView for wallpapers cache (read on init / explicit refresh)
    FileView {
        id: wallpapersFile
        path: Quickshell.env("HOME") + "/.cache/theme/wallpapers.json"
        watchChanges: true
        blockLoading: true
        onFileChanged: wallpapersFile.reload()
        onLoaded: wpPage.parseWallpapers()
    }

    // Static FileView for live state (read on init / modal open)
    FileView {
        id: stateFile
        path: Quickshell.env("HOME") + "/.cache/theme/state.json"
        watchChanges: true
        blockLoading: true
        onFileChanged: {
            stateFile.reload();
        }
    }

    function parseWallpapers(): void {
        try {
            const data = JSON.parse(wallpapersFile.text());
            if (data && data.wallpapers && data.wallpapers.length > 0) {
                wpPage.wallpapersList = data.wallpapers;
            }
        } catch (e) {}
    }

    // Currently active wallpaper item metadata
    readonly property var activeItem: {
        const cur = wpPage.activePath;
        const curBase = cur.split("/").pop();
        for (let i = 0; i < wallpapersList.length; i++) {
            if (wallpapersList[i].path === cur) return wallpapersList[i];
            if (wallpapersList[i].filename === curBase) return wallpapersList[i];
        }
        return wallpapersList.length > 0 ? wallpapersList[0] : null;
    }

    // Subprocess execution for live wallpaper switching
    // Intentionally DOES NOT reload the gallery list on exit:
    // Wallpaper switching is an instant local state change + swww transition animation.
    // Preserving the card delegates in place guarantees ZERO visual flickering and NO bouncing.
    Process {
        id: setProc
        stderr: StdioCollector {
            id: setErr
        }
        onExited: (code) => {
            if (wpPage.superseding) {   // a newer pick killed this run
                wpPage.superseding = false;
                return;
            }
            if (code !== 0) {
                wpPage.optimisticPath = "";
                wpPage.errorMessage = "Error: " + (setErr.text.trim().split("\n").pop() || "couldn't switch wallpaper (exit " + code + ")");
            }
        }
    }

    // Subprocess execution for rescan / refresh
    Process {
        id: refreshProc
        command: ["python3", Quickshell.env("HOME") + "/dotfiles/theme/wallpaper.py", "--list"]
        stdout: SplitParser {
            onRead: (line) => {
                try {
                    const res = JSON.parse(line.trim());
                    if (res && res.wallpapers && res.wallpapers.length > 0) {
                        wpPage.wallpapersList = res.wallpapers;
                    }
                } catch (e) {}
            }
        }
    }

    // Subprocess to open ~/Wallpapers folder in Nautilus
    Process {
        id: openFolderProc
        command: ["nautilus", Quickshell.env("HOME") + "/Wallpapers"]
    }

    readonly property bool isRefreshing: refreshProc.running

    function openFolder(): void {
        openFolderProc.running = false;
        openFolderProc.running = true;
    }

    function selectWallpaper(path): void {
        if (!path || path === wpPage.activePath) return;
        wpPage.optimisticPath = path;  // Instant optimistic UI update
        wpPage.errorMessage = "";
        wpPage.superseding = setProc.running;
        setProc.command = ["python3", Quickshell.env("HOME") + "/dotfiles/theme/wallpaper.py", "--set", path];
        setProc.running = false;
        setProc.running = true;
    }

    function refresh(): void {
        refreshProc.running = false;
        refreshProc.running = true;
    }

    Component.onCompleted: {
        parseWallpapers();
        if (wpPage.wallpapersList.length === 0) {
            refresh();
        }
    }

    onVisibleChanged: {
        if (visible) {
            wallpapersFile.reload();
            parseWallpapers();
            if (wpPage.wallpapersList.length === 0) {
                refresh();
            }
        }
    }

    // -------------------------------------------------------------
    // 1. Hero Preview Banner (Current Active Wallpaper)
    // -------------------------------------------------------------
    Rectangle {
        id: heroBanner
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 2
        anchors.rightMargin: 2
        height: 84
        radius: wpPage.heroRadius
        color: wpPage.themeData.surface_variant ?? Defaults.surfaceVariant

        Behavior on radius {
            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }

        // activeThumb drives the cross-fade. It is a computed string so QML
        // tracks it as a binding — changes automatically propagate.
        readonly property string activeThumb: wpPage.activeItem?.thumb ? ("file://" + wpPage.activeItem.thumb) : ""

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
            radius: wpPage.heroRadius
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
            radius: wpPage.heroRadius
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
                radius: wpPage.themeRadius === 0 ? 0 : 3.5
                color: wpPage.themeData.accent ?? Defaults.accent
                anchors.verticalCenter: parent.verticalCenter
            }

            Text {
                text: "ACTIVE WALLPAPER"
                font.family: wpPage.fontFamily
                font.pixelSize: 10
                font.bold: true
                font.letterSpacing: 0.8
                color: wpPage.themeData.accent ?? Defaults.accent
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        // Auto-Accent status pill at top-right of hero banner
        Rectangle {
            visible: Boolean(wpPage.themeData.auto_accent)
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: 10
            height: 18
            width: autoAccentPillRow.implicitWidth + 14
            radius: wpPage.badgeRadius > 0 ? 9 : 0
            color: Qt.rgba(0, 0, 0, 0.65)
            border.color: wpPage.themeData.accent ?? Defaults.accent
            border.width: 1

            Row {
                id: autoAccentPillRow
                anchors.centerIn: parent
                spacing: 4

                Text {
                    text: "󰸉"
                    font.family: wpPage.fontFamily
                    font.pixelSize: 10
                    color: wpPage.themeData.accent ?? Defaults.accent
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    text: "AUTO ACCENT"
                    font.family: wpPage.fontFamily
                    font.pixelSize: 10
                    font.bold: true
                    font.letterSpacing: 0.8
                    color: wpPage.themeData.accent ?? Defaults.accent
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
                text: wpPage.activeItem?.name ?? "No Wallpaper Selected"
                font.family: wpPage.fontFamily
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
                radius: wpPage.badgeRadius > 0 ? 9 : 0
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
                        const isVid = wpPage.activeItem?.type === "video";
                        const fmt = wpPage.activeItem?.format ?? "";
                        return (isVid ? "󰕧 " : "󰋩 ") + fmt;
                    }
                    font.family: wpPage.fontFamily
                    font.pixelSize: 9
                    font.bold: true
                    color: Defaults.softWhite
                }
            }
        }

        // Dedicated Border Overlay (Rendered ON TOP so border is never clipped by image)
        Rectangle {
            anchors.fill: parent
            radius: wpPage.heroRadius
            color: "transparent"
            border.color: wpPage.themeData.border ?? Defaults.border
            border.width: 1

            Behavior on radius {
                NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
            }
            Behavior on border.color {
                ColorAnimation { duration: Motion.durFast }
            }
        }
    }

    // -------------------------------------------------------------
    // 2. Section Header: Standardized Section Label & In-Content Actions
    // -------------------------------------------------------------
    Item {
        id: sectionHeader
        anchors.top: heroBanner.bottom
        anchors.topMargin: 12
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 2
        anchors.rightMargin: 2
        height: 26

        // Left: Section Category & Count
        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Text {
                text: "WALLPAPERS"
                font.family: wpPage.fontFamily
                font.pixelSize: 10
                font.bold: true
                font.letterSpacing: 0.8
                color: wpPage.themeData.foreground_muted ?? Defaults.foregroundMuted
                anchors.verticalCenter: parent.verticalCenter

                Behavior on color {
                    ColorAnimation { duration: Motion.durFast }
                }
            }

            Text {
                text: "•  " + wpPage.wallpapersList.length + " available"
                font.family: wpPage.fontFamily
                font.pixelSize: 10
                font.bold: true
                color: wpPage.themeData.accent ?? Defaults.accent
                anchors.verticalCenter: parent.verticalCenter

                Behavior on color {
                    ColorAnimation { duration: Motion.durFast }
                }
            }
        }

        // Right: In-Content Action Buttons (Open Folder & Rescan)
        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            // Open ~/Wallpapers Folder Button
            Rectangle {
                width: folderRow.implicitWidth + 14
                height: 26
                radius: wpPage.badgeRadius
                color: folderMouse.containsMouse ? (wpPage.themeData.surface_variant ?? Defaults.surfaceVariant) : "transparent"
                border.width: 1
                border.color: folderMouse.containsMouse ? (wpPage.themeData.foreground_muted ?? Defaults.foregroundMuted) : (wpPage.themeData.border ?? Defaults.border)

                Behavior on radius {
                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                }
                Behavior on color {
                    ColorAnimation { duration: Motion.durFast }
                }

                Row {
                    id: folderRow
                    anchors.centerIn: parent
                    spacing: 5

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "󰉋"
                        font.family: wpPage.fontFamily
                        font.pixelSize: 12
                        color: folderMouse.containsMouse ? (wpPage.themeData.accent ?? Defaults.accent) : (wpPage.themeData.foreground ?? Defaults.foreground)
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Folder"
                        font.family: wpPage.fontFamily
                        font.pixelSize: 11
                        font.bold: true
                        color: folderMouse.containsMouse ? (wpPage.themeData.accent ?? Defaults.accent) : (wpPage.themeData.foreground ?? Defaults.foreground)
                    }
                }

                MouseArea {
                    id: folderMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: wpPage.openFolder()
                }
            }

            // Rescan / Refresh Button
            Rectangle {
                width: 26
                height: 26
                radius: wpPage.badgeRadius
                color: refreshMouse.containsMouse ? (wpPage.themeData.surface_variant ?? Defaults.surfaceVariant) : "transparent"
                border.width: 1
                border.color: refreshMouse.containsMouse ? (wpPage.themeData.foreground_muted ?? Defaults.foregroundMuted) : (wpPage.themeData.border ?? Defaults.border)

                Behavior on radius {
                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                }
                Behavior on color {
                    ColorAnimation { duration: Motion.durFast }
                }

                Text {
                    anchors.centerIn: parent
                    text: "󰑐"
                    font.family: wpPage.fontFamily
                    font.pixelSize: 12
                    color: wpPage.isRefreshing ? (wpPage.themeData.accent ?? Defaults.accent) : (refreshMouse.containsMouse ? (wpPage.themeData.accent ?? Defaults.accent) : (wpPage.themeData.foreground ?? Defaults.foreground))
                    rotation: wpPage.isRefreshing ? 360 : 0
                    Behavior on rotation {
                        NumberAnimation { duration: 600; easing.type: Easing.Linear }
                    }
                }

                MouseArea {
                    id: refreshMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: wpPage.refresh()
                }
            }
        }
    }

    // -------------------------------------------------------------
    // 3. Scrollable Wallpaper Gallery Grid (Dynamic Vertical Space)
    // -------------------------------------------------------------
    Flickable {
        id: galleryFlickable
        anchors.top: sectionHeader.bottom
        anchors.topMargin: 10
        anchors.bottom: footerHint.top
        anchors.bottomMargin: 10
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 2
        anchors.rightMargin: 2
        flickableDirection: Flickable.VerticalFlick
        contentWidth: width
        contentHeight: galleryFlow.implicitHeight + 10
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Flow {
            id: galleryFlow
            width: parent.width
            spacing: 10

            Repeater {
                model: wpPage.wallpapersList

                Item {
                    id: wpCard
                    required property var modelData
                    width: Math.max(100, Math.floor((galleryFlow.width - 20) / 3))
                    height: 90

                    readonly property bool isSelected: {
                        const cur = wpPage.activePath;
                        if (wpCard.modelData.path === cur) return true;
                        // Basename fallback: handles state.json storing full path
                        // while wallpapers.json may differ by realpath resolution
                        const curBase = cur.split("/").pop();
                        return wpCard.modelData.filename === curBase;
                    }

                    // Card Base Background
                    Rectangle {
                        anchors.fill: parent
                        radius: wpPage.cardRadius
                        color: wpPage.themeData.surface_variant ?? Defaults.surfaceVariant

                        Behavior on radius {
                            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                        }
                    }

                    // Mask for Card Thumbnail Image
                    Rectangle {
                        id: cardMask
                        anchors.fill: parent
                        radius: wpPage.cardRadius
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
                        bottomLeftRadius: wpPage.cardRadius
                        bottomRightRadius: wpPage.cardRadius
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
                        radius: wpPage.badgeRadius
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
                            font.family: wpPage.fontFamily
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
                        radius: wpPage.themeRadius === 0 ? 0 : 9
                        color: wpPage.themeData.accent ?? Defaults.accent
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
                        font.family: wpPage.fontFamily
                        font.pixelSize: 11
                        font.bold: wpCard.isSelected
                        color: wpCard.isSelected ? (wpPage.themeData.accent ?? Defaults.accent) : Defaults.white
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
                        radius: wpPage.cardRadius
                        color: "transparent"
                        border.width: wpCard.isSelected ? 2 : 1.5
                        border.color: wpCard.isSelected ? (wpPage.themeData.accent ?? Defaults.accent)
                                     : (cardMouse.containsMouse ? (wpPage.themeData.accent ?? Defaults.accent) : Qt.rgba(1, 1, 1, 0.2))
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
                            wpPage.selectWallpaper(wpCard.modelData.path);
                        }
                    }
                }
            }
            }
        }

    // Subtle Scroll Indicator Pill (Visible when wallpapers list overflows)
    Rectangle {
        id: scrollIndicator
        anchors.right: parent.right
        anchors.rightMargin: 2
        y: galleryFlickable.y + (galleryFlickable.visibleArea.yPosition * galleryFlickable.height)
        width: 3
        height: Math.max(16, galleryFlickable.visibleArea.heightRatio * galleryFlickable.height)
        radius: 1.5
        color: wpPage.themeData.accent ?? Defaults.accent
        opacity: (galleryFlickable.moving || galleryFlickable.dragging) ? 0.7 : (galleryFlickable.visibleArea.heightRatio < 1.0 ? 0.25 : 0.0)
        visible: opacity > 0.001

        Behavior on opacity {
            NumberAnimation { duration: Motion.durFast }
        }
    }

    // -------------------------------------------------------------
    // 4. Subtle Helpful Footer Hint
    // -------------------------------------------------------------
    Row {
        id: footerHint
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 2
        anchors.rightMargin: 2
        height: 16
        spacing: 6
        opacity: 0.65

        Text {
            text: "󰋼"
            font.family: wpPage.fontFamily
            font.pixelSize: 11
            color: wpPage.themeData.foreground_muted ?? Defaults.foregroundMuted
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            text: "Drop videos (.mp4, .webm) or images (.png, .webp, .jpg) into ~/Wallpapers"
            font.family: wpPage.fontFamily
            font.pixelSize: 10
            color: wpPage.themeData.foreground_muted ?? Defaults.foregroundMuted
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
