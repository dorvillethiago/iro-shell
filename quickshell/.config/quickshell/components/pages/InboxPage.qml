pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import ".."
import "../hub" as H
import "../settings"

// The island's inbox tab: the notifications (Clear All, Do Not Disturb; each one a card with its
// app's picture, its time, its text, a picture it brings and its actions, dismissed by the × on
// hover), and under them the tray's apps in one capsule. A right click on an app shows its menu
// here, in a card, with the way back.
Item {
    id: page

    required property var host       // the control panel: its colours, sizes and the tray's state

    property var notes: Notifications.notificationList    // tests give stand-ins
    readonly property alias noteList: list // scrolls by the wheel itself, when it is long

    // The list or an app's menu: one fades out, the other in with a small drop
    // (set, never bound: a binding would switch it before the fade could)
    property bool menuShown: false
    Component.onCompleted: menuShown = host.trayMenu
    Connections {
        target: page.host
        function onTrayMenuChanged() {
            if (page.host.trayMenu === page.menuShown)
                return;
            if (!page.visible) {
                swap.stop();
                page.menuShown = page.host.trayMenu;
                page.opacity = 1;
                drop.y = 0;
            } else {
                swap.restart();
            }
        }
    }
    SequentialAnimation {
        id: swap
        NumberAnimation { target: page; property: "opacity"; to: 0; duration: Motion.durInstant; easing.type: Motion.easeExit }
        PropertyAction { target: page; property: "menuShown"; value: page.host.trayMenu }
        PropertyAction { target: drop; property: "y"; value: -4 }
        ParallelAnimation {
            NumberAnimation { target: page; property: "opacity"; to: 1; duration: Motion.durNormal; easing.type: Motion.easeStandard }
            NumberAnimation { target: drop; property: "y"; to: 0; duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }
    }
    transform: Translate { id: drop }
    readonly property color urgent: host.theme.urgent ?? Defaults.urgent
    readonly property color faint: Qt.rgba(host.fg.r, host.fg.g, host.fg.b, 0.1)

    implicitWidth: host.contentWidth
    implicitHeight: menuShown ? menuView.y + menuView.height : list.y + list.height + (tray.visible ? 16 + tray.height : 0)
    width: implicitWidth
    height: implicitHeight

    // "4m", "1h", "Now": the time since, short
    property int tick: 0
    Timer {
        interval: 30000
        repeat: true
        running: page.visible && page.notes.length > 0
        onTriggered: page.tick++
    }
    function since(n: var): string {
        void tick;
        const t = Notifications.formatRelativeTime(Notifications.timestamps[n?.id]);
        return t === "Just now" ? "Now" : t.replace(/ ago$/, "");
    }

    // ---- Notifications, Clear All, Do Not Disturb
    Item {
        id: head
        visible: !page.menuShown
        width: parent.width
        height: 28
        Text {
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            text: "Notifications"
            color: page.host.fg
            font.family: Type.sans
            font.pixelSize: Type.body
            font.weight: Type.strong
        }
        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10
            Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                visible: page.notes.length > 0
                text: "Clear All"
                color: clearArea.containsMouse ? page.host.fg : page.host.muted
                font.family: Type.sans
                font.pixelSize: Type.caption
                Behavior on color { ColorAnimation { duration: Motion.durFast } }
                MouseArea {
                    id: clearArea
                    anchors.fill: parent
                    anchors.margins: -6
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Notifications.dismissAll()
                }
            }
            Rectangle {
                width: 28
                height: 28
                radius: page.host.rr(14)
                color: Notifications.dnd ? page.host.accent : dndArea.containsMouse ? page.host.cardHover : page.host.surface
                Behavior on color { ColorAnimation { duration: Motion.durFast } }
                SwapText {
                    anchors.centerIn: parent
                    value: Notifications.dnd ? "󰂛" : "󰂚"
                    color: Notifications.dnd ? page.host.accentInk : page.host.fg
                    font.family: Type.glyphs
                    font.pixelSize: 14
                    Behavior on color { ColorAnimation { duration: Motion.durFast } }
                }
                MouseArea {
                    id: dndArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Notifications.toggleDnd()
                }
            }
        }
    }

    // ---- The cards; none: why it is quiet. It fades in and out, and its words change with a drop
    Item {
        id: quiet
        objectName: "inboxQuiet"
        readonly property bool shown: !page.menuShown && page.notes.length === 0
        y: head.height + 10
        width: parent.width
        height: 64
        opacity: shown ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: quiet.shown ? Motion.durNormal : Motion.durFast; easing.type: Motion.easeStandard } }
        SwapText {
            anchors.fill: parent
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            value: Notifications.dnd ? "Do Not Disturb is on" : "No notifications"
            color: page.host.muted
            font.pixelSize: Type.caption
        }
    }
    ListView {
        id: list
        visible: !page.menuShown
        y: head.height + 10
        width: parent.width
        height: page.notes.length === 0 ? 64 : Math.min(contentHeight, 380)
        spacing: 8
        clip: true
        interactive: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds
        model: page.notes
        layer.enabled: contentHeight > height
        layer.effect: ScrollFade { view: list }

        delegate: Rectangle {
            id: note
            required property var modelData
            readonly property string image: modelData?.image ?? ""
            readonly property string appIcon: modelData?.appIcon ?? ""
            // A picture it brings goes beside the text; without an app icon it is the icon
            readonly property bool thumb: image !== "" && appIcon !== ""
            readonly property var actions: (modelData?.actions ?? []).filter(a => a && (a.text ?? "") !== "" && a.identifier !== "default")
            width: list.width
            height: body.height + 24
            radius: page.host.tileRadius
            color: noteArea.containsMouse ? page.host.cardHover : page.host.surface
            border.color: modelData?.urgency === 2 ? page.urgent : page.host.border
            Behavior on color { ColorAnimation { duration: Motion.durFast } }

            MouseArea {
                id: noteArea
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.NoButton
            }

            RoundedPicture {
                id: icon
                x: 12
                y: 12
                width: 32
                height: 32
                radius: page.host.rr(Math.max(6, page.host.tileRadius - 8))
                color: page.faint
                inset: note.thumb || note.image === "" ? 5 : 0
                source: Notifications.resolveIcon(note.appIcon, note.thumb ? "" : note.image)
                Text {
                    textFormat: Text.PlainText
                    visible: icon.status !== Image.Ready
                    anchors.centerIn: parent
                    text: "󰂚"
                    color: page.host.muted
                    font.family: Type.glyphs
                    font.pixelSize: 14
                }
            }

            Column {
                id: body
                x: icon.x + icon.width + 12
                y: 12
                width: note.width - x - 12 - (note.thumb ? shot.width + 12 : 0)
                spacing: 2
                Item {
                    width: parent.width
                    height: title.height
                    Text {
                        id: title
                        width: parent.width - when.width - 8
                        text: note.modelData?.summary || note.modelData?.appName || ""
                        textFormat: Text.PlainText   // a sender's markup could fetch pictures from the web
                        color: page.host.fg
                        font.family: Type.sans
                        font.pixelSize: Type.body
                        font.weight: Type.strong
                        elide: Text.ElideRight
                    }
                    // The time; on hover, the × that dismisses it
                    Item {
                        id: when
                        anchors.right: parent.right
                        width: Math.max(stamp.implicitWidth, 16)
                        height: title.height
                        Text {
                            textFormat: Text.PlainText
                            id: stamp
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: page.since(note.modelData)
                            color: page.host.muted
                            font.family: Type.sans
                            font.pixelSize: Type.caption
                            opacity: noteArea.containsMouse || closeArea.containsMouse ? 0 : 1
                            Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
                        }
                        Text {
                            textFormat: Text.PlainText
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: "󰅖"
                            color: closeArea.containsMouse ? page.host.fg : page.host.muted
                            font.family: Type.glyphs
                            font.pixelSize: 14
                            opacity: 1 - stamp.opacity
                        }
                        MouseArea {
                            id: closeArea
                            anchors.fill: parent
                            anchors.margins: -6
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Notifications.dismiss(note.modelData)
                        }
                    }
                }
                Text {
                    width: parent.width
                    visible: text !== ""
                    text: Notifications.safeMarkup(note.modelData?.body ?? "")
                    textFormat: Text.StyledText
                    color: page.host.muted
                    font.family: Type.sans
                    font.pixelSize: Type.caption
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    lineHeight: 1.1
                }
                Row {
                    visible: note.actions.length > 0
                    topPadding: 8
                    spacing: 6
                    Repeater {
                        model: note.actions.slice(0, 3)
                        Rectangle {
                            id: pill
                            required property var modelData
                            width: label.implicitWidth + 24
                            height: 28
                            radius: page.host.rr(14)
                            color: pillArea.containsMouse ? Qt.rgba(page.host.fg.r, page.host.fg.g, page.host.fg.b, 0.16) : page.faint
                            Behavior on color { ColorAnimation { duration: Motion.durFast } }
                            Text {
                                id: label
                                anchors.centerIn: parent
                                text: pill.modelData.text
                                textFormat: Text.PlainText   // a sender's markup could fetch pictures from the web
                                color: page.host.fg
                                font.family: Type.sans
                                font.pixelSize: Type.caption
                                font.weight: Type.strong
                            }
                            MouseArea {
                                id: pillArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Notifications.invokeAction(note.modelData, pill.modelData)
                            }
                        }
                    }
                }
            }

            RoundedPicture {
                id: shot
                visible: note.thumb
                anchors.right: parent.right
                anchors.rightMargin: 12
                y: 12
                width: 58
                height: 40
                radius: page.host.rr(Math.max(4, page.host.tileRadius - 10))
                color: page.faint
                source: note.thumb ? Notifications.resolveIcon("", note.image) : ""
                sourceWidth: 128
            }
        }
    }

    // ---- The tray's apps, in one capsule: one app with its name; one that asks for attention
    // with a dot. A click opens it, a middle click does its second thing, a right click its menu.
    Rectangle {
        id: tray
        visible: !page.menuShown && page.host.trayApps.length > 0
        anchors.horizontalCenter: parent.horizontalCenter
        y: list.y + list.height + 16
        width: apps.implicitWidth + 12
        height: 40
        radius: page.host.rr(20)
        color: page.host.surface
        border.color: page.host.border
        readonly property bool single: page.host.trayApps.length === 1

        Row {
            id: apps
            anchors.centerIn: parent
            spacing: 2
            Repeater {
                model: page.host.trayApps
                Rectangle {
                    id: app
                    required property var modelData
                    readonly property string name: modelData.tooltipTitle || modelData.title || modelData.id || ""
                    width: tray.single ? appName.x + appName.implicitWidth + 12 : 30
                    height: 30
                    radius: page.host.rr(15)
                    // fades in and out (from "transparent", a colour would pass through black)
                    color: page.host.cardHover
                    opacity: 1
                    Rectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        color: page.host.surface
                        opacity: appArea.containsMouse ? 0 : 1
                        Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
                    }
                    Image {
                        id: appIcon
                        x: 6
                        anchors.verticalCenter: parent.verticalCenter
                        width: 18
                        height: 18
                        sourceSize: Qt.size(36, 36)
                        source: app.modelData.icon ?? ""
                    }
                    Rectangle {
                        visible: app.modelData.status === Status.NeedsAttention
                        x: appIcon.x + appIcon.width - 4
                        y: appIcon.y - 2
                        width: 7
                        height: 7
                        radius: page.host.rr(3.5)
                        color: page.host.accent
                        border.width: 1
                        border.color: page.host.surface
                    }
                    Text {
                        id: appName
                        visible: tray.single
                        x: appIcon.x + appIcon.width + 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: app.name
                        textFormat: Text.PlainText   // a sender's markup could fetch pictures from the web
                        color: page.host.fg
                        font.family: Type.sans
                        font.pixelSize: Type.caption
                    }
                    MouseArea {
                        id: appArea
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            const item = app.modelData;
                            if (mouse.button === Qt.MiddleButton) {
                                item.secondaryActivate();
                            } else if (mouse.button === Qt.RightButton || item.onlyMenu) {
                                if (item.hasMenu) {
                                    page.host.trayItem = item;
                                    page.host.trayMenu = true;
                                }
                            } else {
                                item.activate();
                            }
                        }
                    }
                }
            }
        }
    }

    // ---- An app's menu: its name with the way back, the menu in a card
    Item {
        id: menuHead
        visible: page.menuShown
        width: parent.width
        height: 24
        Row {
            spacing: 10
            anchors.verticalCenter: parent.verticalCenter
            Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: "󰅁"
                color: backArea.containsMouse ? page.host.fg : page.host.muted
                font.family: Type.glyphs
                font.pixelSize: 15
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: page.host.trayItem?.tooltipTitle || page.host.trayItem?.title || page.host.trayItem?.id || ""
                textFormat: Text.PlainText   // a sender's markup could fetch pictures from the web
                color: page.host.fg
                font.family: Type.sans
                font.pixelSize: Type.body
                font.weight: Type.strong
            }
        }
        MouseArea {
            id: backArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: page.host.trayMenu = false
        }
    }
    Rectangle {
        id: menuView
        visible: page.menuShown
        y: menuHead.height + 12
        width: parent.width
        height: menuLoader.height + 12
        radius: page.host.tileRadius
        color: page.host.surface
        border.color: page.host.border
        Loader {
            id: menuLoader
            x: 6
            y: 6
            active: (page.host.trayMenu || page.menuShown) && page.host.trayItem !== null && page.visible
            sourceComponent: H.TrayMenu {
                width: menuView.width - 12
                item: page.host.trayItem
                maxHeight: 400
                showTitle: false
                fgColor: page.host.fg
                mutedColor: page.host.muted
                accentColor: page.host.accent
                hoverColor: page.host.cardHover
                borderColor: page.host.border
                onDone: page.host.done()
            }
        }
    }
}
