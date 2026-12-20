import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.SystemTray
import "."
import "pages"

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

    readonly property bool isAnimating: calendarCard.animating || notificationsCard.animating || audioCard.animating || bluetoothCard.animating || brightnessCard.animating || networkCard.animating || mediaCard.animating
    visible: activePopup !== "" || isAnimating
    // The apps in the tray; tests give stand-ins
    property var trayItems: SystemTray.items.values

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
    readonly property int popupGap: 10

    // Where each popover opens on this screen, as the layout says (Frame.popoverAnchor): beside
    // the edge at x, with its top or its bottom line at y, popupGap away from both, or its middle
    // at y (align "center", beside the button that opened it), kept between the anchor's top and
    // bottom (the side bar's ends), or the screen's padding if it is taller than that. Null: the
    // layout has no such part, and it doesn't open.
    readonly property string screenName: screen?.name ?? ""
    function anchorOf(name: string): var {
        return Frame.popoverAnchor(screenName, name);
    }
    function popoverX(name: string): int {
        return (anchorOf(name)?.x ?? 0) + popupGap;
    }
    function popoverY(name: string, itemHeight: real): int {
        const a = anchorOf(name) ?? { y: pad, align: "top" };
        if (a.align === "center") {
            let top = a.top ?? pad, bottom = a.bottom ?? screenHeight - pad;
            if (bottom - top < itemHeight) {
                top = pad;
                bottom = screenHeight - pad;
            }
            return Math.round(Math.max(top, Math.min(bottom - itemHeight, a.y - itemHeight / 2)));
        }
        return a.align === "bottom" ? Math.max(pad, a.y - popupGap - itemHeight) : a.y;
    }
    // The tallest a popover on the bottom line may grow
    function popoverMaxHeight(name: string): int {
        const a = anchorOf(name);
        return a?.align === "bottom" ? a.y - popupGap - pad : screenHeight - 2 * pad;
    }
    // The edge every popover opens beside: the side bar stays usable up to it
    readonly property int popupX: popoverX("")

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

    readonly property var cards: ({ calendar: calendarCard, notifications: notificationsCard, audio: audioCard,
                                    bluetooth: bluetoothCard, brightness: brightnessCard, network: networkCard,
                                    media: mediaCard })

    function closeOthers(name: string): void {
        if (activePopup !== name) cards[activePopup]?.closeInstant();
    }

    function toggleCalendar(screen): void {
        if (activePopup === "calendar") {
            close();
        } else {
            openCalendar(screen);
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

    function openCalendar(screen): void {
        targetScreen = screen ?? targetScreen ?? (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null);
        if (!anchorOf("calendar"))
            return;
        closeOthers("calendar");
        activePopup = "calendar";
        calendarCard.open();
    }

    function openNotifications(screen): void {
        targetScreen = screen ?? targetScreen ?? (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null);
        if (!anchorOf("notifications"))
            return;
        closeOthers("notifications");
        activePopup = "notifications";
        notificationsCard.open();
    }

    function openAudio(screen): void {
        targetScreen = screen ?? targetScreen ?? (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null);
        if (!anchorOf("audio"))
            return;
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
        if (!anchorOf("bluetooth"))
            return;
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
        if (!anchorOf("brightness"))
            return;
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
        if (!anchorOf("network"))
            return;
        closeOthers("network");
        activePopup = "network";
        networkCard.open();
    }

    function toggleMedia(screen): void {
        if (activePopup === "media") close();
        else openMedia(screen);
    }
    function openMedia(screen): void {
        targetScreen = screen ?? targetScreen ?? (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null);
        if (!anchorOf("media"))
            return;
        closeOthers("media");
        activePopup = "media";
        mediaCard.open();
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
        x: overlayRoot.popoverX("calendar")
        y: overlayRoot.popoverY("calendar", height)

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
    PagePopover {
        id: notificationsCard
        z: 1
        visible: false
        x: overlayRoot.popoverX("notifications")
        y: overlayRoot.popoverY("notifications", height)
        maxHeight: overlayRoot.popoverMaxHeight("notifications")
        theme: overlayRoot.themeData
        bgColor: overlayRoot.colBg
        bgOpacity: overlayRoot.chassisOpacity
        glassSource: overlayRoot.glassSource
        borderColor: overlayRoot.colBorder
        cornerRadius: overlayRoot.cornerRadius
        internalPadding: overlayRoot.internalPad
        onRequestClose: overlayRoot.close()
        // The tray's apps under the notifications, as in the island's inbox (passive ones have nothing to show)
        host.trayApps: overlayRoot.trayItems.filter(i => i && i.status !== Status.Passive)
        InboxPage { host: notificationsCard.host }
    }

    // Audio Popover Card
    PagePopover {
        id: audioCard
        z: 1
        visible: false
        x: overlayRoot.popoverX("audio")
        y: overlayRoot.popoverY("audio", height)
        maxHeight: overlayRoot.popoverMaxHeight("audio")
        theme: overlayRoot.themeData
        bgColor: overlayRoot.colBg
        bgOpacity: overlayRoot.chassisOpacity
        glassSource: overlayRoot.glassSource
        borderColor: overlayRoot.colBorder
        cornerRadius: overlayRoot.cornerRadius
        internalPadding: overlayRoot.internalPad
        onRequestClose: overlayRoot.close()
        bare: true
        cardColumn: audioCardPage.cardColumn
        SoundPage { id: audioCardPage; host: audioCard.host }
    }

    // Bluetooth Popover Card
    PagePopover {
        id: bluetoothCard
        z: 1
        visible: false
        x: overlayRoot.popoverX("bluetooth")
        y: overlayRoot.popoverY("bluetooth", height)
        maxHeight: overlayRoot.popoverMaxHeight("bluetooth")
        theme: overlayRoot.themeData
        bgColor: overlayRoot.colBg
        bgOpacity: overlayRoot.chassisOpacity
        glassSource: overlayRoot.glassSource
        borderColor: overlayRoot.colBorder
        cornerRadius: overlayRoot.cornerRadius
        internalPadding: overlayRoot.internalPad
        onRequestClose: overlayRoot.close()
        bare: true
        cardColumn: bluetoothCardPage.cardColumn
        BluetoothPage { id: bluetoothCardPage; host: bluetoothCard.host }
    }

    // Brightness Popover Card
    PagePopover {
        id: brightnessCard
        z: 1
        visible: false
        x: overlayRoot.popoverX("brightness")
        y: overlayRoot.popoverY("brightness", height)
        maxHeight: overlayRoot.popoverMaxHeight("brightness")
        theme: overlayRoot.themeData
        bgColor: overlayRoot.colBg
        bgOpacity: overlayRoot.chassisOpacity
        glassSource: overlayRoot.glassSource
        borderColor: overlayRoot.colBorder
        cornerRadius: overlayRoot.cornerRadius
        internalPadding: overlayRoot.internalPad
        onRequestClose: overlayRoot.close()
        bare: true
        cardColumn: brightnessCardPage.cardColumn
        BrightnessPage { id: brightnessCardPage; host: brightnessCard.host }
    }

    // Internet Popover Card
    PagePopover {
        id: networkCard
        z: 1
        visible: false
        x: overlayRoot.popoverX("network")
        y: overlayRoot.popoverY("network", height)
        maxHeight: overlayRoot.popoverMaxHeight("network")
        theme: overlayRoot.themeData
        bgColor: overlayRoot.colBg
        bgOpacity: overlayRoot.chassisOpacity
        glassSource: overlayRoot.glassSource
        borderColor: overlayRoot.colBorder
        cornerRadius: overlayRoot.cornerRadius
        internalPadding: overlayRoot.internalPad
        onRequestClose: overlayRoot.close()
        bare: true
        cardColumn: networkCardPage.cardColumn
        NetworkPage { id: networkCardPage; host: networkCard.host }
    }

    // The music: the cover on the side bar opens it
    PagePopover {
        id: mediaCard
        z: 1
        visible: false
        x: overlayRoot.popoverX("media")
        y: overlayRoot.popoverY("media", height)
        maxHeight: overlayRoot.popoverMaxHeight("media")
        theme: overlayRoot.themeData
        bgColor: overlayRoot.colBg
        bgOpacity: overlayRoot.chassisOpacity
        glassSource: overlayRoot.glassSource
        borderColor: overlayRoot.colBorder
        cornerRadius: overlayRoot.cornerRadius
        internalPadding: overlayRoot.internalPad
        onRequestClose: overlayRoot.close()
        MediaCenter { theme: overlayRoot.themeData; active: mediaCard.host.active; tabbed: true }
    }
}
