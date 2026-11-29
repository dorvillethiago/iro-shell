pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "."

// Floating Heads-Up Toast Notifications Overlay
// Displays transient notification banners at the top-right corner of the desktop
PanelWindow {
    id: toastRoot

    property var themeData: ({})
    property var targetScreen: null

    screen: targetScreen ?? (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "shell-notification-toasts"
    WlrLayershell.layer: WlrLayer.Overlay

    anchors {
        top: true
        right: true
    }

    // Offset from screen edges = chassis outer_padding + margin from the inner chassis border
    readonly property int chassisMargin: themeData.gaps ?? 16

    margins {
        top: (themeData.outer_padding ?? 14) + chassisMargin - 8
        right: (themeData.outer_padding ?? 14) + chassisMargin - 8
    }

    width: 360
    height: Math.max(1, toastColumn.implicitHeight + 10)
    visible: activeToasts.length > 0

    // Theme Tokens
    readonly property real chassisOpacity: themeData.chassis_opacity ?? 0.92
    readonly property color colBg: themeData.background ?? Defaults.background
    readonly property color colBorder: themeData.border ?? Defaults.border
    readonly property color colFg: themeData.foreground ?? Defaults.foreground
    readonly property color colMuted: themeData.foreground_muted ?? Defaults.foregroundMuted
    readonly property color colAccent: themeData.accent ?? Defaults.accent
    readonly property color colUrgent: themeData.urgent ?? Defaults.urgent
    readonly property int cornerRadius: themeData.container_radius ?? 14
    readonly property int internalPad: themeData.internal_padding ?? 12

    // Active toast items: [{ notif, duration, isCritical, created }]
    property var activeToasts: []

    Connections {
        target: Notifications
        function onToastRequested(notif) {
            toastRoot.addToast(notif);
        }
    }

    function addToast(notif): void {
        if (!notif) return;

        // Determine display duration in ms
        let dur = 1000 * (UserSettings.values.toast_seconds ?? 5);
        if (notif.expireTimeout > 0) {
            dur = notif.expireTimeout;
        } else if (notif.urgency === 2) {
            dur = 0; // Critical: persistent until explicitly dismissed
        } else if (notif.urgency === 0) {
            dur = Math.round(dur * 0.7); // Low urgency
        }

        const isCrit = (notif.urgency === 2);

        // Update if already in list
        let arr = activeToasts.slice();
        for (let i = 0; i < arr.length; i++) {
            if (arr[i].notif.id === notif.id) {
                arr[i] = { notif: notif, duration: dur, isCritical: isCrit, created: Date.now() };
                activeToasts = arr;
                return;
            }
        }

        // Limit concurrent on-screen toasts to 4
        if (arr.length >= 4) {
            arr.shift();
        }

        arr.push({ notif: notif, duration: dur, isCritical: isCrit, created: Date.now() });
        activeToasts = arr;
    }

    function removeToast(id): void {
        activeToasts = activeToasts.filter(t => t.notif.id !== id);
    }

    Column {
        id: toastColumn
        width: parent.width
        spacing: 10

        Repeater {
            model: toastRoot.activeToasts

            Item {
                id: toastWrapper
                required property var modelData
                width: toastColumn.width
                height: toastCard.height

                Behavior on y {
                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                }

                Rectangle {
                    id: toastCard
                    width: parent.width
                    height: contentCol.implicitHeight + (toastWrapper.modelData.duration > 0 ? (toastRoot.internalPad * 2 + 2) : (toastRoot.internalPad * 2 - 4))
                    radius: toastRoot.cornerRadius
                    color: {
                        let base = Qt.color(toastRoot.colBg);
                        return Qt.rgba(base.r, base.g, base.b, 0.95);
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

                    Component.onCompleted: {
                        enterAnim.restart();
                        if (toastWrapper.modelData.duration > 0) {
                            progressAnim.restart();
                            if (hoverArea.containsMouse) {
                                progressAnim.pause();
                            }
                        }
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
                        NumberAnimation { target: trans; property: "x"; to: 25; duration: Motion.durExit; easing.type: Motion.easeExit }
                        NumberAnimation { target: trans; property: "y"; to: -6; duration: Motion.durExit; easing.type: Motion.easeExit }
                        onFinished: {
                            toastRoot.removeToast(toastWrapper.modelData.notif.id);
                        }
                    }

                    // Linear Countdown Animation for the Progress Bar & Lifetime
                    NumberAnimation {
                        id: progressAnim
                        target: toastCard
                        property: "progress"
                        from: 1.0
                        to: 0.0
                        duration: Math.max(1, toastWrapper.modelData.duration)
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
                        anchors.bottomMargin: toastWrapper.modelData.duration > 0 ? (toastRoot.internalPad + 6) : toastRoot.internalPad
                        width: 3
                        radius: 1.5
                        color: {
                            if (toastWrapper.modelData.isCritical) return toastRoot.colUrgent;
                            if (toastWrapper.modelData.notif.urgency === 0) return toastRoot.colMuted;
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

                                    readonly property string iconSrc: Notifications.resolveIcon(toastWrapper.modelData.notif.appIcon, toastWrapper.modelData.notif.image)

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
                                    text: toastWrapper.modelData.notif.appName || "Notification"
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
                            text: toastWrapper.modelData.notif.summary || ""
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
                            visible: toastWrapper.modelData.notif.body && toastWrapper.modelData.notif.body.length > 0
                            width: parent.width
                            textFormat: Text.StyledText
                            text: Notifications.safeMarkup(toastWrapper.modelData.notif.body)
                            font.family: Type.sans
                            font.pixelSize: Type.caption
                            color: toastRoot.colMuted
                            wrapMode: Text.Wrap
                            maximumLineCount: 3
                            elide: Text.ElideRight
                        }

                        // Actions Row
                        Row {
                            visible: toastWrapper.modelData.notif.actions && toastWrapper.modelData.notif.actions.length > 0
                            width: parent.width
                            spacing: 6
                            topPadding: 3

                            Repeater {
                                model: toastWrapper.modelData.notif.actions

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
                                            Notifications.invokeAction(toastWrapper.modelData.notif, parent.modelData);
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
                        visible: toastWrapper.modelData.duration > 0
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
                            color: toastWrapper.modelData.isCritical ? toastRoot.colUrgent : toastRoot.colAccent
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
                            if (toastWrapper.modelData.duration > 0 && progressAnim.running) {
                                if (containsMouse) {
                                    progressAnim.pause();
                                } else {
                                    progressAnim.resume();
                                }
                            }
                        }
                        onClicked: {
                            const acts = toastWrapper.modelData.notif.actions;
                            if (acts && acts.length > 0) {
                                for (let i = 0; i < acts.length; i++) {
                                    if (acts[i].identifier === "default") {
                                        Notifications.invokeAction(toastWrapper.modelData.notif, acts[i]);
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
