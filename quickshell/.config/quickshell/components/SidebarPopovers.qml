import QtQuick
import Quickshell
import Quickshell.Wayland
import "."

// Unified Sidebar Popover Manager (Calendar, Power & System Dialogs)
// Guarantees single-popup mutual exclusion, bounds checking, and graceful exit animations
PanelWindow {
    id: overlayRoot

    property var themeData: ({})
    property string fontFamily: ""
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

    // Active popup state: "" | "calendar" | "power" | "notifications" | "audio"
    property string activePopup: ""

    readonly property int screenHeight: screen ? screen.height : (overlayRoot.height > 0 ? overlayRoot.height : 1080)
    readonly property int screenWidth: screen ? screen.width : (overlayRoot.width > 0 ? overlayRoot.width : 1920)

    readonly property bool isAnimating: calendarCard.animating || powerCard.animating || notificationsCard.animating || audioCard.animating
    visible: activePopup !== "" || isAnimating

    // Theme Tokens
    readonly property real chassisOpacity: themeData.chassis_opacity ?? 0.92
    readonly property color colBg: themeData.background ?? Defaults.background
    readonly property color colBorder: themeData.border ?? Defaults.border
    readonly property color colFg: themeData.foreground ?? Defaults.foreground
    readonly property color colMuted: themeData.foreground_muted ?? Defaults.foregroundMuted
    readonly property color colAccent: themeData.accent ?? Defaults.accent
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

    // Background blur effect matching the chassis
    BackgroundEffect.blurRegion: Region {
        Region {
            item: (audioCard.visible || audioCard.animating) ? audioCard.volCard : null
            radius: overlayRoot.cornerRadius
        }
        Region {
            item: (audioCard.visible || audioCard.animating) ? audioCard.outCard : null
            radius: overlayRoot.cornerRadius
        }
        Region {
            item: ((audioCard.visible || audioCard.animating) && audioCard.inCard && audioCard.inCard.visible) ? audioCard.inCard : null
            radius: overlayRoot.cornerRadius
        }
        Region {
            item: {
                if (calendarCard.visible || calendarCard.animating) return calendarCard.cardItem;
                if (powerCard.visible || powerCard.animating) return powerCard.cardItem;
                if (notificationsCard.visible || notificationsCard.animating) return notificationsCard.cardItem;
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

    function toggleCalendar(screen, targetY): void {
        if (activePopup === "calendar") {
            close();
        } else {
            openCalendar(screen, targetY);
        }
    }

    function togglePower(screen): void {
        if (activePopup === "power") {
            close();
        } else {
            openPower(screen);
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
        if (activePopup === "power") {
            powerCard.closeInstant();
        } else if (activePopup === "notifications") {
            notificationsCard.closeInstant();
        } else if (activePopup === "audio") {
            audioCard.closeInstant();
        }
        activePopup = "calendar";
        calendarCard.open();
    }

    function openPower(screen): void {
        targetScreen = screen ?? targetScreen ?? (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null);
        if (activePopup === "calendar") {
            calendarCard.closeInstant();
        } else if (activePopup === "notifications") {
            notificationsCard.closeInstant();
        } else if (activePopup === "audio") {
            audioCard.closeInstant();
        }
        activePopup = "power";
        powerCard.open();
    }

    function openNotifications(screen): void {
        targetScreen = screen ?? targetScreen ?? (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null);
        if (activePopup === "calendar") {
            calendarCard.closeInstant();
        } else if (activePopup === "power") {
            powerCard.closeInstant();
        } else if (activePopup === "audio") {
            audioCard.closeInstant();
        }
        activePopup = "notifications";
        notificationsCard.open();
    }

    function openAudio(screen): void {
        targetScreen = screen ?? targetScreen ?? (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null);
        if (activePopup === "calendar") {
            calendarCard.closeInstant();
        } else if (activePopup === "power") {
            powerCard.closeInstant();
        } else if (activePopup === "notifications") {
            notificationsCard.closeInstant();
        }
        activePopup = "audio";
        audioCard.open();
    }

    function close(): void {
        if (activePopup === "calendar") {
            calendarCard.close();
        } else if (activePopup === "power") {
            powerCard.close();
        } else if (activePopup === "notifications") {
            notificationsCard.close();
        } else if (activePopup === "audio") {
            audioCard.close();
        }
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

        fontFamily: overlayRoot.fontFamily
        bgColor: overlayRoot.colBg
        bgOpacity: overlayRoot.chassisOpacity
        borderColor: overlayRoot.colBorder
        fgColor: overlayRoot.colFg
        mutedColor: overlayRoot.colMuted
        accentColor: overlayRoot.colAccent
        cornerRadius: overlayRoot.cornerRadius
        internalPadding: overlayRoot.internalPad
    }

    // Power Popover Card
    PowerPopover {
        id: powerCard
        z: 1
        visible: false
        x: overlayRoot.popupX
        y: overlayRoot.getPopoverY(height)

        fontFamily: overlayRoot.fontFamily
        bgColor: overlayRoot.colBg
        bgOpacity: overlayRoot.chassisOpacity
        borderColor: overlayRoot.colBorder
        fgColor: overlayRoot.colFg
        mutedColor: overlayRoot.colMuted
        accentColor: overlayRoot.colAccent
        urgentColor: overlayRoot.colUrgent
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

        fontFamily: overlayRoot.fontFamily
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

    // Audio Popover Card
    AudioPopover {
        id: audioCard
        z: 1
        visible: false
        x: overlayRoot.popupX
        y: overlayRoot.getPopoverY(height)

        fontFamily: overlayRoot.fontFamily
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
