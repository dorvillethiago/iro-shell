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
    readonly property real chassisOpacity: themeData.chassis_opacity ?? 0.92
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

    // Background blur effect matching the chassis. Only while a card can be seen: blur can't
    // fade, so at the start of a fade-in and the end of a fade-out it would show on its own.
    function seen(popover): bool {
        return (popover.visible || popover.animating) && popover.cardItem.opacity > 0.01;
    }
    BackgroundEffect.blurRegion: Region {
        // Never empty while the window is up: with no card seen, the whole screen blinked (an
        // empty blur region seems to count as none set, which blurs all of this full-screen
        // window). One pixel on the frame's corner, under the chassis, keeps it non-empty.
        Region {
            x: 0
            y: 0
            width: 1
            height: 1
        }
        // By position: a region doesn't notice its item moving along with a parent, and the
        // panels move with their card as it slides.
        Region {
            x: networkCard.x + networkCard.cardItem.x + networkCard.wifiCard.x
            y: networkCard.y + networkCard.wifiCard.y
            width: overlayRoot.seen(networkCard) && networkCard.wifiCard.visible ? networkCard.wifiCard.width : 0
            height: overlayRoot.seen(networkCard) && networkCard.wifiCard.visible ? networkCard.wifiCard.height : 0
            radius: overlayRoot.cornerRadius
        }
        Region {
            x: networkCard.x + networkCard.cardItem.x + networkCard.wiredCard.x
            y: networkCard.y + networkCard.wiredCard.y
            width: overlayRoot.seen(networkCard) && networkCard.wiredCard.visible ? networkCard.wiredCard.width : 0
            height: overlayRoot.seen(networkCard) && networkCard.wiredCard.visible ? networkCard.wiredCard.height : 0
            radius: overlayRoot.cornerRadius
        }
        Region {
            x: networkCard.x + networkCard.cardItem.x + networkCard.noteCard.x
            y: networkCard.y + networkCard.noteCard.y
            width: overlayRoot.seen(networkCard) && networkCard.noteCard.visible ? networkCard.noteCard.width : 0
            height: overlayRoot.seen(networkCard) && networkCard.noteCard.visible ? networkCard.noteCard.height : 0
            radius: overlayRoot.cornerRadius
        }
        Region {
            x: audioCard.x + audioCard.cardItem.x + audioCard.volCard.x
            y: audioCard.y + audioCard.volCard.y
            width: overlayRoot.seen(audioCard) ? audioCard.volCard.width : 0
            height: overlayRoot.seen(audioCard) ? audioCard.volCard.height : 0
            radius: overlayRoot.cornerRadius
        }
        Region {
            x: audioCard.x + audioCard.cardItem.x + audioCard.outCard.x
            y: audioCard.y + audioCard.outCard.y
            width: overlayRoot.seen(audioCard) ? audioCard.outCard.width : 0
            height: overlayRoot.seen(audioCard) ? audioCard.outCard.height : 0
            radius: overlayRoot.cornerRadius
        }
        Region {
            x: audioCard.x + audioCard.cardItem.x + audioCard.inCard.x
            y: audioCard.y + audioCard.inCard.y
            width: overlayRoot.seen(audioCard) && audioCard.inCard.visible ? audioCard.inCard.width : 0
            height: overlayRoot.seen(audioCard) && audioCard.inCard.visible ? audioCard.inCard.height : 0
            radius: overlayRoot.cornerRadius
        }
        Region {
            item: {
                if (overlayRoot.seen(calendarCard)) return calendarCard.cardItem;
                if (overlayRoot.seen(notificationsCard)) return notificationsCard.cardItem;
                if (overlayRoot.seen(bluetoothCard)) return bluetoothCard.cardItem;
                if (overlayRoot.seen(brightnessCard)) return brightnessCard.cardItem;
                return null;
            }
            radius: overlayRoot.cornerRadius
        }
    }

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
