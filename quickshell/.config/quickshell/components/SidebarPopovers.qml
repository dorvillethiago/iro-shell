import QtQuick
import Quickshell
import Quickshell.Wayland
import "."

// Unified Sidebar Popover Manager (Calendar, Notifications, Audio, Bluetooth, Brightness & Internet)
// Guarantees single-popup mutual exclusion, bounds checking, and graceful exit animations
PanelWindow {
    id: overlayRoot

    property var themeData: ({})
    property var targetScreen: null

    screen: targetScreen ?? (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "shell-popovers"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: (activePopup !== "") ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    // Active popup state: "" | "calendar" | "notifications" | "audio" | "bluetooth" | "brightness" | "network"
    property string activePopup: ""

    readonly property int screenHeight: screen ? screen.height : (overlayRoot.height > 0 ? overlayRoot.height : 1080)
    readonly property int screenWidth: screen ? screen.width : (overlayRoot.width > 0 ? overlayRoot.width : 1920)

    readonly property bool isAnimating: calendarCard.animating || notificationsCard.animating || audioCard.animating || bluetoothCard.animating || brightnessCard.animating || networkCard.animating
    visible: activePopup !== "" || isAnimating

    // Theme Tokens
    readonly property real chassisOpacity: Glass.opacity(themeData.chassis_opacity ?? 0.92, colBg, false)
    readonly property color colBg: themeData.background ?? Defaults.background
    readonly property color colBorder: themeData.border ?? Defaults.border
    readonly property color colFg: themeData.foreground ?? Defaults.foreground
    readonly property color colMuted: themeData.foreground_muted ?? Defaults.foregroundMuted
    readonly property color colAccent: themeData.accent ?? Defaults.accent
    // Levels and counts take the support color (the accent when there is none)
    readonly property color colSupport: themeData.support_color ?? colAccent
    readonly property color colUrgent: themeData.urgent ?? Defaults.urgent
    readonly property int cornerRadius: themeData.container_radius ?? 14
    readonly property int pad: themeData.outer_padding ?? 14
    readonly property int internalPad: themeData.internal_padding ?? 12
    readonly property int sideWidth: themeData.sidebar_width ?? 50
    readonly property int popupGap: 10
    readonly property int popupX: pad + sideWidth + popupGap

    // Popover Anchoring (Approach A: Unified Bottom Baseline)
    readonly property int bottomMargin: pad + popupGap
    readonly property int unifiedBottomY: screenHeight - bottomMargin

    function getPopoverY(itemHeight): int {
        return Math.max(pad, unifiedBottomY - itemHeight);
    }

    // The blurred wallpaper the cards' glass shows (see WallpaperGlass), shell.qml's backdropSource
    property string glassSource: ""

    // Input masking: Leave sidebar interactive by punching it out from the overlay mask
    Rectangle {
        id: sidebarArea
        x: 0
        y: 0
        width: overlayRoot.popupX
        height: overlayRoot.screenHeight
        visible: false
    }

    Rectangle {
        id: overlayFull
        anchors.fill: parent
        visible: false
    }

    mask: Region {
        item: overlayFull
        Region {
            item: sidebarArea
            intersection: Intersection.Subtract
        }
    }

    property real calendarTargetY: pad + (pad * 2) + 12

    readonly property var cards: ({ calendar: calendarCard, notifications: notificationsCard, audio: audioCard,
                                    bluetooth: bluetoothCard, brightness: brightnessCard, network: networkCard })

    function closeOthers(name: string): void {
        if (activePopup !== name) cards[activePopup]?.closeInstant();
    }

    function toggleCalendar(screen, targetY): void {
        if (activePopup === "calendar") {
            close();
        } else {
            openCalendar(screen, targetY);
        }
    }

    function toggleNotifications(screen): void {
        if (activePopup === "notifications") {
            close();
        } else {
            openNotifications(screen);
        }
    }

    function toggleAudio(screen): void {
        if (activePopup === "audio") {
            close();
        } else {
            openAudio(screen);
        }
    }

    function openCalendar(screen, targetY): void {
        targetScreen = screen ?? targetScreen ?? (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null);
        if (typeof targetY === "number" && targetY > 0) {
            calendarTargetY = targetY;
        } else {
            calendarTargetY = pad + (pad * 2) + 12;
        }
        closeOthers("calendar");
        activePopup = "calendar";
        calendarCard.open();
    }

    function openNotifications(screen): void {
        targetScreen = screen ?? targetScreen ?? (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null);
        closeOthers("notifications");
        activePopup = "notifications";
        notificationsCard.open();
    }

    function openAudio(screen): void {
        targetScreen = screen ?? targetScreen ?? (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null);
        closeOthers("audio");
        activePopup = "audio";
        audioCard.open();
    }

    function toggleBluetooth(screen): void {
        if (activePopup === "bluetooth") {
            close();
        } else {
            openBluetooth(screen);
        }
    }

    function openBluetooth(screen): void {
        targetScreen = screen ?? targetScreen ?? (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null);
        closeOthers("bluetooth");
        activePopup = "bluetooth";
        bluetoothCard.open();
    }

    function toggleBrightness(screen): void {
        if (activePopup === "brightness") {
            close();
        } else {
            openBrightness(screen);
        }
    }

    function openBrightness(screen): void {
        targetScreen = screen ?? targetScreen ?? (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null);
        closeOthers("brightness");
        activePopup = "brightness";
        brightnessCard.open();
    }

    function toggleNetwork(screen): void {
        if (activePopup === "network") {
            close();
        } else {
            openNetwork(screen);
        }
    }

    function openNetwork(screen): void {
        targetScreen = screen ?? targetScreen ?? (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null);
        closeOthers("network");
        activePopup = "network";
        networkCard.open();
    }

    function close(): void {
        cards[activePopup]?.close();
        activePopup = "";
    }

    // Dismiss MouseArea: Clicks in the desktop area dismiss the active popup
    MouseArea {
        anchors {
            top: parent.top
            bottom: parent.bottom
            left: parent.left
            right: parent.right
            leftMargin: overlayRoot.popupX
        }
        z: 0
        onClicked: overlayRoot.close()
    }

    // Calendar Popover Card
    CalendarPopover {
        id: calendarCard
        z: 1
        visible: false
        x: overlayRoot.popupX
        y: overlayRoot.calendarTargetY

        bgColor: overlayRoot.colBg
        bgOpacity: overlayRoot.chassisOpacity
        glassSource: overlayRoot.glassSource
        borderColor: overlayRoot.colBorder
        fgColor: overlayRoot.colFg
        mutedColor: overlayRoot.colMuted
        accentColor: overlayRoot.colAccent
        cornerRadius: overlayRoot.cornerRadius
        internalPadding: overlayRoot.internalPad
    }

    // Notification Center Popover Card
    NotificationPopover {
        id: notificationsCard
        z: 1
        visible: false
        x: overlayRoot.popupX
        y: overlayRoot.getPopoverY(height)

        bgColor: overlayRoot.colBg
        bgOpacity: overlayRoot.chassisOpacity
        glassSource: overlayRoot.glassSource
        borderColor: overlayRoot.colBorder
        fgColor: overlayRoot.colFg
        mutedColor: overlayRoot.colMuted
        accentColor: overlayRoot.colAccent
        supportColor: overlayRoot.colSupport
        urgentColor: overlayRoot.colUrgent
        cornerRadius: overlayRoot.cornerRadius
        internalPadding: overlayRoot.internalPad
        onRequestClose: overlayRoot.close()
    }

    // Audio Popover Card
    AudioPopover {
        id: audioCard
        z: 1
        visible: false
        x: overlayRoot.popupX
        y: overlayRoot.getPopoverY(height)

        bgColor: overlayRoot.colBg
        bgOpacity: overlayRoot.chassisOpacity
        glassSource: overlayRoot.glassSource
        borderColor: overlayRoot.colBorder
        fgColor: overlayRoot.colFg
        mutedColor: overlayRoot.colMuted
        accentColor: overlayRoot.colAccent
        supportColor: overlayRoot.colSupport
        urgentColor: overlayRoot.colUrgent
        cornerRadius: overlayRoot.cornerRadius
        internalPadding: overlayRoot.internalPad
        onRequestClose: overlayRoot.close()
    }

    // Bluetooth Popover Card
    BluetoothPopover {
        id: bluetoothCard
        z: 1
        visible: false
        x: overlayRoot.popupX
        y: overlayRoot.getPopoverY(height)
        maxHeight: overlayRoot.unifiedBottomY - overlayRoot.pad

        bgColor: overlayRoot.colBg
        bgOpacity: overlayRoot.chassisOpacity
        glassSource: overlayRoot.glassSource
        borderColor: overlayRoot.colBorder
        fgColor: overlayRoot.colFg
        mutedColor: overlayRoot.colMuted
        accentColor: overlayRoot.colAccent
        urgentColor: overlayRoot.colUrgent
        cornerRadius: overlayRoot.cornerRadius
        internalPadding: overlayRoot.internalPad
        onRequestClose: overlayRoot.close()
    }

    // Brightness Popover Card
    BrightnessPopover {
        id: brightnessCard
        z: 1
        visible: false
        x: overlayRoot.popupX
        y: overlayRoot.getPopoverY(height)

        bgColor: overlayRoot.colBg
        bgOpacity: overlayRoot.chassisOpacity
        glassSource: overlayRoot.glassSource
        borderColor: overlayRoot.colBorder
        fgColor: overlayRoot.colFg
        mutedColor: overlayRoot.colMuted
        accentColor: overlayRoot.colAccent
        supportColor: overlayRoot.colSupport
        urgentColor: overlayRoot.colUrgent
        cornerRadius: overlayRoot.cornerRadius
        internalPadding: overlayRoot.internalPad
        onRequestClose: overlayRoot.close()
    }

    // Internet Popover Card
    NetworkPopover {
        id: networkCard
        z: 1
        visible: false
        x: overlayRoot.popupX
        y: overlayRoot.getPopoverY(height)
        maxHeight: overlayRoot.unifiedBottomY - overlayRoot.pad

        bgColor: overlayRoot.colBg
        bgOpacity: overlayRoot.chassisOpacity
        glassSource: overlayRoot.glassSource
        borderColor: overlayRoot.colBorder
        fgColor: overlayRoot.colFg
        mutedColor: overlayRoot.colMuted
        accentColor: overlayRoot.colAccent
        urgentColor: overlayRoot.colUrgent
        cornerRadius: overlayRoot.cornerRadius
        internalPadding: overlayRoot.internalPad
        onRequestClose: overlayRoot.close()
    }
}
