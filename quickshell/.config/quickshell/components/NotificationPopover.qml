pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "."
import "settings"

// Notification Center Popover Card
// Elegant floating glassmorphic panel listing all active desktop notifications
Item {
    id: popoverCard

    signal requestClose()
    property alias cardItem: card

    property color bgColor: Defaults.popoverBackground
    property real bgOpacity: 0.92
    property string glassSource: ""
    property color borderColor: Defaults.border
    property color fgColor: Defaults.foreground
    property color mutedColor: Defaults.foregroundMuted
    property color accentColor: Defaults.accent
    property color supportColor: accentColor   // the count and the unread marks
    property color urgentColor: Defaults.urgent
    property int cornerRadius: 14
    property int internalPadding: 12
    property int maxHeight: 480          // past it, the list scrolls
    property bool scrollPill: true       // beside the list, in the padding: off where there is none

    implicitWidth: card.width
    implicitHeight: card.height
    width: implicitWidth
    height: implicitHeight

    readonly property bool animating: openAnim.running || closeAnim.running

    function open(): void {
        closeAnim.stop();
        visible = true;
        card.opacity = 0.0;
        card.forceActiveFocus();
        if (Motion.speedFactor === 0) {
            card.opacity = 1.0;
        } else {
            openAnim.restart();
        }
    }

    function close(): void {
        if (!visible || closeAnim.running) return;
        if (Motion.speedFactor === 0) {
            visible = false;
            return;
        }
        openAnim.stop();
        closeAnim.restart();
    }

    function closeInstant(): void {
        openAnim.stop();
        closeAnim.stop();
        visible = false;
    }

    // Modal Entrance Animation (Fade in)
    ParallelAnimation {
        id: openAnim

        NumberAnimation {
            target: card
            property: "opacity"
            from: 0.0
            to: 1.0
            duration: Motion.durFast
            easing.type: Motion.easeStandard
        }
    }

    // Modal Exit Animation (Fade out)
    ParallelAnimation {
        id: closeAnim

        NumberAnimation {
            target: card
            property: "opacity"
            from: 1.0
            to: 0.0
            duration: Motion.durFast
            easing.type: Motion.easeStandard
        }

        onFinished: {
            popoverCard.visible = false;
        }
    }

    CardShadow { target: card }
    WallpaperGlass { target: card; source: popoverCard.glassSource; originX: popoverCard.x; originY: popoverCard.y }
    Rectangle {
        id: card
        x: -8 * (1 - opacity)   // out of the sidebar as it fades in, back as it fades out (as the hub's card)
        width: 350
        height: Notifications.count === 0 ? 180 : Math.min(popoverCard.maxHeight, 58 + notifList.contentHeight + 16)
        radius: popoverCard.cornerRadius
        color: {
            let base = Qt.color(popoverCard.bgColor);
            return Qt.rgba(base.r, base.g, base.b, popoverCard.bgOpacity);
        }
        border.width: 1
        border.color: popoverCard.borderColor
        clip: true

        Behavior on height {
            NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard }
        }

        focus: true
        Keys.onEscapePressed: popoverCard.requestClose()

        Column {
            anchors.fill: parent
            anchors.margins: popoverCard.internalPadding
            spacing: 10

            // 1. Header Row (Title, Count Badge, DND Toggle & Clear All)
            Item {
                width: parent.width
                height: 26

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Text {
                        text: Notifications.dnd ? "󰂛" : "󰂚"
                        font.family: Type.glyphs
                        font.pixelSize: 14
                        color: Notifications.dnd ? popoverCard.mutedColor : popoverCard.accentColor
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: "Notifications"
                        font.family: Type.sans
                        font.pixelSize: Type.body
                        font.weight: Type.strong
                        font.letterSpacing: 0.8
                        color: popoverCard.fgColor
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    // Count Badge Pill
                    Rectangle {
                        visible: Notifications.count > 0
                        width: badgeTxt.implicitWidth + 10
                        height: 16
                        radius: popoverCard.cornerRadius === 0 ? 0 : 8
                        color: Notifications.dnd ? popoverCard.mutedColor : popoverCard.supportColor
                        anchors.verticalCenter: parent.verticalCenter

                        Text {
                            id: badgeTxt
                            anchors.centerIn: parent
                            text: Notifications.count.toString()
                            font.family: Type.mono
                            font.pixelSize: 9
                            font.bold: true
                            color: Defaults.accentText
                        }
                    }
                }

                // Action Controls on Right (DND & Clear All)
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    // Do Not Disturb (DND) Toggle Button
                    Rectangle {
                        width: 26
                        height: 24
                        radius: popoverCard.cornerRadius === 0 ? 0 : 6
                        color: Notifications.dnd ? popoverCard.accentColor : (dndMouse.containsMouse ? Qt.rgba(255, 255, 255, 0.08) : "transparent")
                        border.width: 1
                        border.color: Notifications.dnd ? "transparent" : (dndMouse.containsMouse ? popoverCard.borderColor : "transparent")
                        anchors.verticalCenter: parent.verticalCenter

                        Behavior on color { ColorAnimation { duration: Motion.durFast } }
                        Behavior on radius { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }

                        Text {
                            anchors.centerIn: parent
                            text: Notifications.dnd ? "󰂛" : "󰂚"
                            font.family: Type.glyphs
                            font.pixelSize: 12
                            color: Notifications.dnd ? Defaults.accentText : (dndMouse.containsMouse ? popoverCard.fgColor : popoverCard.mutedColor)
                        }

                        MouseArea {
                            id: dndMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Notifications.toggleDnd()
                        }
                    }

                    // Clear All Notifications Button
                    Rectangle {
                        visible: Notifications.count > 0
                        width: 26
                        height: 24
                        radius: popoverCard.cornerRadius === 0 ? 0 : 6
                        color: clearMouse.containsMouse ? Qt.rgba(255, 255, 255, 0.08) : "transparent"
                        border.width: 1
                        border.color: clearMouse.containsMouse ? popoverCard.borderColor : "transparent"
                        anchors.verticalCenter: parent.verticalCenter

                        Behavior on color { ColorAnimation { duration: Motion.durFast } }
                        Behavior on radius { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }

                        Text {
                            anchors.centerIn: parent
                            text: "󰆴"
                            font.family: Type.glyphs
                            font.pixelSize: 12
                            color: clearMouse.containsMouse ? popoverCard.urgentColor : popoverCard.mutedColor
                        }

                        MouseArea {
                            id: clearMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Notifications.dismissAll()
                        }
                    }
                }
            }

            // Divider Line
            Rectangle {
                width: parent.width
                height: 1
                color: Qt.rgba(255, 255, 255, 0.07)
            }

            // 2. Empty State View
            Item {
                visible: Notifications.count === 0
                width: parent.width
                height: 110

                Column {
                    anchors.centerIn: parent
                    spacing: 6

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "󰂚"
                        font.family: Type.glyphs
                        font.pixelSize: 32
                        color: popoverCard.mutedColor
                        opacity: 0.35
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Not much going on ;)"
                        font.family: Type.sans
                        font.pixelSize: Type.body
                        font.weight: Type.strong
                        color: popoverCard.mutedColor
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Notifications.dnd ? "Do Not Disturb is turned ON" : "You're all caught up"
                        font.family: Type.sans
                        font.pixelSize: Type.badge
                        color: popoverCard.mutedColor
                        opacity: 0.65
                    }
                }
            }

            // 3. Active Notification List
            Item {
                visible: Notifications.count > 0
                width: parent.width
                height: parent.height - 40

                ListView {
                    id: notifList
                    layer.enabled: visibleArea.heightRatio < 1.0
                    layer.effect: ScrollFade { view: notifList }
                    anchors.fill: parent
                    clip: true
                    spacing: 8
                    boundsBehavior: Flickable.StopAtBounds
                    model: Notifications.notificationList

                    delegate: Rectangle {
                        id: notifCard
                        required property var modelData
                        width: notifList.width
                        height: cardContent.implicitHeight + 18
                        radius: popoverCard.cornerRadius === 0 ? 0 : Math.max(4, popoverCard.cornerRadius - 4)
                        color: cardMouse.containsMouse ? Qt.rgba(255, 255, 255, 0.06) : Qt.rgba(255, 255, 255, 0.03)
                        border.width: 1
                        border.color: cardMouse.containsMouse ? Qt.rgba(255, 255, 255, 0.12) : Qt.rgba(255, 255, 255, 0.05)

                        Behavior on radius { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
                        Behavior on color { ColorAnimation { duration: Motion.durFast } }
                        Behavior on border.color { ColorAnimation { duration: Motion.durFast } }

                        // Left Urgency Accent Indicator Bar (Clean inner pill)
                        Rectangle {
                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            anchors.top: parent.top
                            anchors.topMargin: 10
                            anchors.bottomMargin: 10
                            width: 3
                            radius: 1.5
                            color: {
                                if (notifCard.modelData.urgency === 2) return popoverCard.urgentColor;
                                if (notifCard.modelData.urgency === 0) return popoverCard.mutedColor;
                                return popoverCard.supportColor;
                            }
                        }

                        Column {
                            id: cardContent
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 18
                            anchors.rightMargin: 10
                            anchors.topMargin: 9
                            spacing: 4

                            // Header: Icon, App Name, Relative Timestamp & Dismiss button
                            Item {
                                width: parent.width
                                height: 18

                                Row {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 6

                                    // App Icon or fallback glyph
                                    Item {
                                        width: 14
                                        height: 14
                                        anchors.verticalCenter: parent.verticalCenter

                                        readonly property string iconSrc: Notifications.resolveIcon(notifCard.modelData.appIcon, notifCard.modelData.image)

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
                                            color: popoverCard.accentColor
                                        }
                                    }

                                    Text {
                                        text: notifCard.modelData.appName || "System"
                                        textFormat: Text.PlainText
                                        font.family: Type.sans
                                        font.pixelSize: Type.badge
                                        font.weight: Type.strong
                                        color: popoverCard.accentColor
                                        elide: Text.ElideRight
                                        anchors.verticalCenter: parent.verticalCenter
                                    }

                                    Text {
                                        text: "• " + Notifications.formatRelativeTime(Notifications.timestamps[notifCard.modelData.id])
                                        font.family: Type.mono
                                        font.pixelSize: 9
                                        color: popoverCard.mutedColor
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }

                                // Dismiss (✕) Button
                                Rectangle {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 16
                                    height: 16
                                    radius: popoverCard.cornerRadius === 0 ? 0 : 8
                                    color: dismissMouse.containsMouse ? Qt.rgba(255, 255, 255, 0.12) : "transparent"

                                    Text {
                                        anchors.centerIn: parent
                                        text: "✕"
                                        font.family: Type.glyphs
                                        font.pixelSize: 9
                                        font.bold: true
                                        color: dismissMouse.containsMouse ? popoverCard.urgentColor : popoverCard.mutedColor
                                    }

                                    MouseArea {
                                        id: dismissMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: notifCard.modelData.dismiss()
                                    }
                                }
                            }

                            // Summary (Title)
                            Text {
                                width: parent.width
                                text: notifCard.modelData.summary || ""
                                textFormat: Text.PlainText
                                font.family: Type.sans
                                font.pixelSize: Type.body
                                font.weight: Type.strong
                                color: popoverCard.fgColor
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }

                            // Body Text
                            Text {
                                visible: notifCard.modelData.body && notifCard.modelData.body.length > 0
                                width: parent.width
                                textFormat: Text.StyledText
                                text: Notifications.safeMarkup(notifCard.modelData.body)
                                font.family: Type.sans
                                font.pixelSize: Type.caption
                                color: popoverCard.mutedColor
                                wrapMode: Text.Wrap
                                maximumLineCount: 3
                                elide: Text.ElideRight
                            }

                            // Action Buttons Row (if notification provided actions)
                            Row {
                                visible: notifCard.modelData.actions && notifCard.modelData.actions.length > 0
                                width: parent.width
                                spacing: 6
                                topPadding: 3

                                Repeater {
                                    model: notifCard.modelData.actions

                                    Rectangle {
                                        required property var modelData
                                        height: 22
                                        width: actionLabel.implicitWidth + 14
                                        radius: popoverCard.cornerRadius === 0 ? 0 : 4
                                        color: actMouse.containsMouse ? popoverCard.accentColor : Qt.rgba(255, 255, 255, 0.08)

                                        Behavior on color { ColorAnimation { duration: Motion.durFast } }

                                        Text {
                                            id: actionLabel
                                            anchors.centerIn: parent
                                            text: parent.modelData.text
                                            textFormat: Text.PlainText
                                            font.family: Type.sans
                                            font.pixelSize: Type.badge
                                            font.weight: Type.strong
                                            color: actMouse.containsMouse ? Defaults.accentText : popoverCard.fgColor
                                        }

                                        MouseArea {
                                            id: actMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: Notifications.invokeAction(notifCard.modelData, parent.modelData)
                                        }
                                    }
                                }
                            }
                        }

                        MouseArea {
                            id: cardMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            z: -1
                        }
                    }
                }

                ScrollPill {
                    visible: popoverCard.scrollPill && opacity > 0.001   // (ScrollPill hides itself when nothing scrolls)
                    anchors.right: parent.right
                    anchors.rightMargin: -Math.round(popoverCard.internalPadding / 2 + 1.5)   // in the card's padding
                    grabWidth: popoverCard.internalPadding - 2
                    view: notifList
                    theme: ({ accent: popoverCard.accentColor })
                }
            }
        }
    }
}
