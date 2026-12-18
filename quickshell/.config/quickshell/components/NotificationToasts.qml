pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "."

// Floating Heads-Up Toast Notifications Overlay
// Displays transient notification banners at the top middle of the desktop
PanelWindow {
    id: toastRoot

    property var themeData: ({})
    property var targetScreen: null
    // The blurred wallpaper behind the cards (see WallpaperGlass), shell.qml's glassSource
    property string glassSource: ""

    screen: targetScreen ?? (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "shell-notification-toasts"
    WlrLayershell.layer: WlrLayer.Overlay

    anchors {
        top: true
        left: true
    }

    // Room between the frame's edge and the toasts
    readonly property int chassisMargin: themeData.gaps ?? 16

    // At the top middle of the desktop, on the launcher's line: between the frame's edges as the
    // layout reports them (Frame.insets, which the hub's bar doesn't move), not the screen's.
    // Over a fullscreen window, which covers the frame, the middle of the screen. Decided when the
    // first toast of a stack comes, so a stack never moves while it shows.
    property bool overFullscreen: false
    readonly property var insets: Frame.insets(screen?.name ?? "")
    readonly property int baseTop: insets.top + chassisMargin - 8
    readonly property int baseLeft: Math.round(((screen?.width ?? 1920) + (overFullscreen ? 0 : insets.left - insets.right) - toastWidth) / 2)
    readonly property int toastWidth: 360
    // Room around the toasts for their shadow, which takes no clicks (the mask).
    readonly property int shadowRoom: 80
    readonly property int windowLeft: baseLeft - shadowRoom

    margins {
        top: 0
        left: windowLeft
    }

    width: toastWidth + 2 * shadowRoom
    height: baseTop + toastColumn.implicitHeight + shadowRoom
    mask: Region { item: toastColumn }
    visible: toastModel.count > 0

    // Theme Tokens
    readonly property color colBg: themeData.background ?? Defaults.background
    // Over the glass as see-through as the launcher's card, whose text it shares the middle with
    readonly property real chassisOpacity: Glass.opacity(themeData.chassis_opacity ?? 0.92, colBg, true)
    readonly property color colBorder: themeData.border ?? Defaults.border
    readonly property color colFg: themeData.foreground ?? Defaults.foreground
    readonly property color colMuted: themeData.foreground_muted ?? Defaults.foregroundMuted
    readonly property color colAccent: themeData.accent ?? Defaults.accent
    readonly property color colUrgent: themeData.urgent ?? Defaults.urgent
    readonly property int cornerRadius: themeData.container_radius ?? 14
    readonly property int internalPad: themeData.internal_padding ?? 12

    // Active toasts, one row each: toastId, notif, duration, isCritical, created. A ListModel and
    // not a JS array, so a card is not rebuilt (losing its fade and timer) when another comes or
    // goes. The id is kept apart: the notification object is destroyed when it is closed.
    ListModel { id: toastModel }
    readonly property alias toasts: toastModel

    Connections {
        target: Notifications
        function onToastRequested(notif) {
            toastRoot.addToast(notif);
        }
    }

    function addToast(notif): void {
        if (!notif) return;
        if (Frame.ownsToasts(toastRoot.screen?.name ?? "")) return;   // the layout shows them itself

        // Determine display duration in ms
        let dur = 1000 * (UserSettings.values.toast_seconds ?? 5);
        if (notif.expireTimeout > 0) {
            dur = notif.expireTimeout;
        } else if (notif.urgency === 2) {
            dur = 0; // Critical: persistent until explicitly dismissed
        } else if (notif.urgency === 0) {
            dur = Math.round(dur * 0.7); // Low urgency
        }

        const row = { toastId: notif.id, notif: notif, duration: dur, isCritical: notif.urgency === 2, created: Date.now() };

        // Update if already in list
        const i = indexOf(notif.id);
        if (i >= 0) {
            toastModel.set(i, row);
            return;
        }

        if (toastModel.count === 0)
            overFullscreen = Niri.fullscreenOn(screen);

        // Limit concurrent on-screen toasts to 4
        if (toastModel.count >= 4) {
            toastModel.remove(0);
        }

        toastModel.append(row);
    }

    function indexOf(id): int {
        for (let i = 0; i < toastModel.count; i++) {
            if (toastModel.get(i).toastId === id) return i;
        }
        return -1;
    }

    function removeToast(id): void {
        const i = indexOf(id);
        if (i >= 0) toastModel.remove(i);
    }

    Column {
        id: toastColumn
        x: toastRoot.shadowRoom
        y: toastRoot.baseTop
        width: toastRoot.toastWidth
        spacing: 10

        Repeater {
            model: toastModel

            Item {
                id: toastWrapper
                required property int toastId
                required property var notif
                required property int duration
                required property bool isCritical
                required property real created
                width: toastColumn.width
                height: toastCard.height

                // What the card shows: the live notification, or a copy taken as it closes,
                // so the card keeps its text while it fades out.
                property var frozen: null
                readonly property var shown: frozen ?? notif

                Connections {
                    target: typeof toastWrapper.notif?.closed === "function" ? toastWrapper.notif : null   // tests pass plain objects
                    function onClosed() {
                        const n = toastWrapper.notif;
                        toastWrapper.frozen = { appName: n.appName, appIcon: n.appIcon, image: n.image, summary: n.summary,
                                                body: n.body, urgency: n.urgency, actions: [] };
                        toastCard.dismiss();
                    }
                }

                // The same notification sent again: its timer starts over.
                onCreatedChanged: toastCard.startTimer()

                Behavior on y {
                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                }

                CardShadow { target: toastCard; transform: trans }
                // It slides with the card (trans), so the picture moves back by as much and stays put.
                WallpaperGlass {
                    target: toastCard
                    transform: trans
                    source: toastRoot.glassSource
                    originX: toastRoot.windowLeft + toastColumn.x + toastWrapper.x
                    originY: toastColumn.y + toastWrapper.y + trans.y
                    screenWidth: toastRoot.screen?.width ?? 1920
                    screenHeight: toastRoot.screen?.height ?? 1080
                }
                Rectangle {
                    id: toastCard
                    width: parent.width
                    height: contentCol.implicitHeight + (toastWrapper.duration > 0 ? (toastRoot.internalPad * 2 + 2) : (toastRoot.internalPad * 2 - 4))
                    radius: toastRoot.cornerRadius
                    color: {
                        let base = Qt.color(toastRoot.colBg);
                        return Qt.rgba(base.r, base.g, base.b, toastRoot.chassisOpacity);
                    }
                    border.width: 1
                    border.color: hoverArea.containsMouse ? Qt.rgba(255, 255, 255, 0.16) : toastRoot.colBorder

                    Behavior on border.color { ColorAnimation { duration: Motion.durFast } }

                    property real progress: 1.0
                    property bool isClosing: false

                    function dismiss(): void {
                        if (isClosing) return;
                        isClosing = true;
                        progressAnim.stop();
                        exitAnim.restart();
                    }

                    // Entrance Animation
                    opacity: 0.0
                    transform: Translate { id: trans; x: 0; y: -10 }

                    function startTimer(): void {
                        if (isClosing || toastWrapper.duration <= 0) return;
                        progressAnim.restart();
                        if (hoverArea.containsMouse) {
                            progressAnim.pause();
                        }
                    }

                    Component.onCompleted: {
                        enterAnim.restart();
                        startTimer();
                    }

                    ParallelAnimation {
                        id: enterAnim
                        NumberAnimation { target: toastCard; property: "opacity"; to: 1.0; duration: Motion.durNormal; easing.type: Motion.easeStandard }
                        NumberAnimation { target: trans; property: "y"; to: 0; duration: Motion.durNormal; easing.type: Motion.easeSpring; easing.overshoot: Motion.overshootBounce }
                    }

                    // Exit Animation (Graceful fade & slide-out)
                    ParallelAnimation {
                        id: exitAnim
                        NumberAnimation { target: toastCard; property: "opacity"; to: 0.0; duration: Motion.durExit; easing.type: Motion.easeExit }
                        NumberAnimation { target: trans; property: "y"; to: -10; duration: Motion.durExit; easing.type: Motion.easeExit }
                        onFinished: {
                            toastRoot.removeToast(toastWrapper.toastId);
                        }
                    }

                    // Linear Countdown Animation for the Progress Bar & Lifetime
                    NumberAnimation {
                        id: progressAnim
                        target: toastCard
                        property: "progress"
                        from: 1.0
                        to: 0.0
                        duration: Math.max(1, toastWrapper.duration)
                        easing.type: Easing.Linear
                        onFinished: {
                            if (!toastCard.isClosing) {
                                toastCard.dismiss();
                            }
                        }
                    }

                    // Left Urgency Accent Bar (Pill positioned neatly inside without touching borders)
                    Rectangle {
                        anchors.left: parent.left
                        anchors.leftMargin: Math.max(4, toastRoot.internalPad - 4)
                        anchors.top: parent.top
                        anchors.topMargin: toastRoot.internalPad
                        anchors.bottomMargin: toastWrapper.duration > 0 ? (toastRoot.internalPad + 6) : toastRoot.internalPad
                        width: 3
                        radius: 1.5
                        color: {
                            if (toastWrapper.isCritical) return toastRoot.colUrgent;
                            if (toastWrapper.shown?.urgency === 0) return toastRoot.colMuted;
                            return toastRoot.colAccent;
                        }
                    }

                    // Card Content
                    Column {
                        id: contentCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.leftMargin: toastRoot.internalPad + 6
                        anchors.rightMargin: toastRoot.internalPad
                        anchors.topMargin: Math.max(6, toastRoot.internalPad - 2)
                        spacing: 4

                        // Header Row: Icon, App Name & Close Button
                        Item {
                            width: parent.width
                            height: 18

                            Row {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 6

                                Item {
                                    width: 14
                                    height: 14
                                    anchors.verticalCenter: parent.verticalCenter

                                    readonly property string iconSrc: Notifications.resolveIcon(toastWrapper.shown?.appIcon, toastWrapper.shown?.image)

                                    Image {
                                        visible: parent.iconSrc !== ""
                                        anchors.fill: parent
                                        source: parent.iconSrc
                                        fillMode: Image.PreserveAspectFit
                                        smooth: true
                                        asynchronous: true
                                    }

                                    Text {
                                        visible: parent.iconSrc === ""
                                        anchors.centerIn: parent
                                        text: "󰂚"
                                        font.family: Type.glyphs
                                        font.pixelSize: 11
                                        color: toastRoot.colAccent
                                    }
                                }

                                Text {
                                    text: toastWrapper.shown?.appName || "Notification"
                                    textFormat: Text.PlainText
                                    font.family: Type.sans
                                    font.pixelSize: Type.badge
                                    font.weight: Type.strong
                                    color: toastRoot.colAccent
                                    elide: Text.ElideRight
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                Text {
                                    text: "• Just now"
                                    font.family: Type.mono
                                    font.pixelSize: 9
                                    color: toastRoot.colMuted
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            // Close Button (✕)
                            Rectangle {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                width: 18
                                height: 18
                                radius: 9
                                color: closeMouse.containsMouse ? Qt.rgba(255, 255, 255, 0.12) : "transparent"

                                Text {
                                    anchors.centerIn: parent
                                    text: "✕"
                                    font.family: Type.glyphs
                                    font.pixelSize: 9
                                    font.bold: true
                                    color: closeMouse.containsMouse ? toastRoot.colUrgent : toastRoot.colMuted
                                }

                                MouseArea {
                                    id: closeMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: toastCard.dismiss()
                                }
                            }
                        }

                        // Summary
                        Text {
                            width: parent.width
                            text: toastWrapper.shown?.summary || ""
                            textFormat: Text.PlainText
                            font.family: Type.sans
                            font.pixelSize: Type.body
                            font.weight: Type.strong
                            color: toastRoot.colFg
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }

                        // Body
                        Text {
                            visible: (toastWrapper.shown?.body ?? "").length > 0
                            width: parent.width
                            textFormat: Text.StyledText
                            text: Notifications.safeMarkup(toastWrapper.shown?.body)
                            font.family: Type.sans
                            font.pixelSize: Type.caption
                            color: toastRoot.colMuted
                            wrapMode: Text.Wrap
                            maximumLineCount: 3
                            elide: Text.ElideRight
                        }

                        // Actions Row
                        Row {
                            visible: (toastWrapper.shown?.actions ?? []).length > 0
                            width: parent.width
                            spacing: 6
                            topPadding: 3

                            Repeater {
                                model: toastWrapper.shown?.actions ?? []

                                Rectangle {
                                    required property var modelData
                                    height: 22
                                    width: actionLabel.implicitWidth + 14
                                    radius: 4
                                    color: actMouse.containsMouse ? toastRoot.colAccent : Qt.rgba(255, 255, 255, 0.08)

                                    Behavior on color { ColorAnimation { duration: Motion.durFast } }

                                    Text {
                                        id: actionLabel
                                        anchors.centerIn: parent
                                        text: parent.modelData.text
                                        textFormat: Text.PlainText
                                        font.family: Type.sans
                                        font.pixelSize: Type.badge
                                        font.weight: Type.strong
                                        color: actMouse.containsMouse ? Defaults.accentText : toastRoot.colFg
                                    }

                                    MouseArea {
                                        id: actMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            Notifications.invokeAction(toastWrapper.notif, parent.modelData);
                                            toastCard.dismiss();
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Progress Bar Countdown Line along Bottom (with track and margin away from curved corners)
                    Rectangle {
                        id: progressBarTrack
                        visible: toastWrapper.duration > 0
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 7
                        anchors.left: parent.left
                        anchors.leftMargin: 16
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        height: 2
                        radius: 1
                        color: Qt.rgba(255, 255, 255, 0.08)

                        Rectangle {
                            id: progressBar
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.left: parent.left
                            radius: 1
                            width: Math.max(0, progressBarTrack.width * toastCard.progress)
                            color: toastWrapper.isCritical ? toastRoot.colUrgent : toastRoot.colAccent
                            opacity: 0.85
                        }
                    }

                    // Card Click Area (invoke default action if present, otherwise close toast)
                    MouseArea {
                        id: hoverArea
                        anchors.fill: parent
                        hoverEnabled: true
                        z: -1
                        onContainsMouseChanged: {
                            if (toastWrapper.duration > 0 && progressAnim.running) {
                                if (containsMouse) {
                                    progressAnim.pause();
                                } else {
                                    progressAnim.resume();
                                }
                            }
                        }
                        onClicked: {
                            const acts = toastWrapper.shown?.actions ?? [];
                            if (acts && acts.length > 0) {
                                for (let i = 0; i < acts.length; i++) {
                                    if (acts[i].identifier === "default") {
                                        Notifications.invokeAction(toastWrapper.notif, acts[i]);
                                        toastCard.dismiss();
                                        return;
                                    }
                                }
                            }
                            toastCard.dismiss();
                        }
                    }
                }
            }
        }
    }
}
