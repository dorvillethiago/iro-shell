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

    // Active popup state: "" | "calendar" | "power" | "notifications"
    property string activePopup: ""
    property real targetCenterY: 0
    property real targetBottomY: 0

    readonly property bool isAnimating: calendarCard.animating || powerCard.animating || notificationsCard.animating
    visible: activePopup !== "" || isAnimating

    // Theme Tokens
    readonly property real chassisOpacity: themeData.chassis_opacity ?? 0.92
    readonly property color colBg: themeData.background ?? "#111111"
    readonly property color colBorder: themeData.border ?? "#2a2a2a"
    readonly property color colFg: themeData.foreground ?? "#e0e0e0"
    readonly property color colMuted: themeData.foreground_muted ?? "#888888"
    readonly property color colAccent: themeData.accent ?? "#90d5ff"
    readonly property color colUrgent: themeData.urgent ?? "#e06c75"
    readonly property int cornerRadius: themeData.container_radius ?? 14
    readonly property int pad: themeData.outer_padding ?? 14
    readonly property int sideWidth: themeData.sidebar_width ?? 50
    readonly property int popupX: pad + sideWidth + 10

    // Background blur effect matching the chassis
    readonly property Item activeCardItem: {
        if (calendarCard.visible || calendarCard.animating) return calendarCard.cardItem;
        if (powerCard.visible || powerCard.animating) return powerCard.cardItem;
        if (notificationsCard.visible || notificationsCard.animating) return notificationsCard.cardItem;
        return null;
    }

    BackgroundEffect.blurRegion: Region {
        item: overlayRoot.activeCardItem
        radius: overlayRoot.cornerRadius
    }

    // Input masking: Leave sidebar interactive by punching it out from the overlay mask
    Rectangle {
        id: sidebarArea
        x: 0
        y: 0
        width: overlayRoot.popupX
        height: overlayRoot.height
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

    function toggleCalendar(screen, centerY): void {
        if (activePopup === "calendar") {
            close();
        } else {
            openCalendar(screen, centerY);
        }
    }

    function togglePower(screen, bottomY): void {
        if (activePopup === "power") {
            close();
        } else {
            openPower(screen, bottomY);
        }
    }

    function toggleNotifications(screen, centerY): void {
        if (activePopup === "notifications") {
            close();
        } else {
            openNotifications(screen, centerY);
        }
    }

    function openCalendar(screen, centerY): void {
        targetScreen = screen;
        targetCenterY = centerY;
        if (activePopup === "power") {
            powerCard.closeInstant();
        } else if (activePopup === "notifications") {
            notificationsCard.closeInstant();
        }
        activePopup = "calendar";
        calendarCard.open();
    }

    function openPower(screen, bottomY): void {
        targetScreen = screen;
        targetBottomY = bottomY;
        if (activePopup === "calendar") {
            calendarCard.closeInstant();
        } else if (activePopup === "notifications") {
            notificationsCard.closeInstant();
        }
        activePopup = "power";
        powerCard.open();
    }

    function openNotifications(screen, centerY): void {
        targetScreen = screen;
        targetCenterY = centerY;
        if (activePopup === "calendar") {
            calendarCard.closeInstant();
        } else if (activePopup === "power") {
            powerCard.closeInstant();
        }
        activePopup = "notifications";
        notificationsCard.open();
    }

    function close(): void {
        if (activePopup === "calendar") {
            calendarCard.close();
        } else if (activePopup === "power") {
            powerCard.close();
        } else if (activePopup === "notifications") {
            notificationsCard.close();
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
        y: Math.max(overlayRoot.pad, Math.min(overlayRoot.height - height - overlayRoot.pad, overlayRoot.targetCenterY - height / 2))

        fontFamily: overlayRoot.fontFamily
        bgColor: overlayRoot.colBg
        bgOpacity: overlayRoot.chassisOpacity
        borderColor: overlayRoot.colBorder
        fgColor: overlayRoot.colFg
        mutedColor: overlayRoot.colMuted
        accentColor: overlayRoot.colAccent
        cornerRadius: overlayRoot.cornerRadius
    }

    // Power Popover Card
    PowerPopover {
        id: powerCard
        z: 1
        visible: false
        x: overlayRoot.popupX
        y: Math.max(overlayRoot.pad, overlayRoot.height - height - overlayRoot.pad) - 9

        fontFamily: overlayRoot.fontFamily
        bgColor: overlayRoot.colBg
        bgOpacity: overlayRoot.chassisOpacity
        borderColor: overlayRoot.colBorder
        fgColor: overlayRoot.colFg
        mutedColor: overlayRoot.colMuted
        accentColor: overlayRoot.colAccent
        urgentColor: overlayRoot.colUrgent
        cornerRadius: overlayRoot.cornerRadius
    }

    // Notification Center Popover Card
    NotificationPopover {
        id: notificationsCard
        z: 1
        visible: false
        x: overlayRoot.popupX
        y: Math.max(overlayRoot.pad, Math.min(overlayRoot.height - height - overlayRoot.pad, overlayRoot.targetCenterY - height / 2)) - 10

        fontFamily: overlayRoot.fontFamily
        bgColor: overlayRoot.colBg
        bgOpacity: overlayRoot.chassisOpacity
        borderColor: overlayRoot.colBorder
        fgColor: overlayRoot.colFg
        mutedColor: overlayRoot.colMuted
        accentColor: overlayRoot.colAccent
        urgentColor: overlayRoot.colUrgent
        cornerRadius: overlayRoot.cornerRadius
        onRequestClose: overlayRoot.close()
    }
}
