pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../pages"

// What just happened, for a moment (IslandState.moment): a level, a notification, a new track,
// Caps Lock. Its size is the island's while it shows.
Item {
    id: view

    property bool active: false
    property var moment: null
    property var theme: ({})
    // The theme's corners at 0: every corner here square, not only the big ones
    readonly property bool square: (theme.container_radius ?? 16) === 0
    function rr(r: real): real { return square ? 0 : r; }
    // The pointer rests on a notification: it shows all of it, its actions and a way to dismiss it
    property bool expanded: false
    // The island's corner and the room inside it: a picture that far in curves with the corner
    property real outerRadius: 24
    property real pad: 14
    readonly property real innerRadius: square ? 0 : Math.max(6, outerRadius - pad)
    // A notification's time left, 1 to 0, and whether it is running down (IslandState)
    property real timeLeft: 1
    property bool counting: false
    signal dismissed()

    // What shows: kept while it fades out, so the island doesn't empty as it shrinks
    property var shown: null
    property var pending: null
    onMomentChanged: {
        if (!moment)
            return
        // One thing after another of the same kind (a new notification, the next track), or
        // another kind: the old fades out, the new comes in. A level or Caps Lock just updates.
        const replaces = shown && active && opacity > 0.5
            && (moment.kind !== shown.kind || ["notification", "track"].includes(moment.kind))
        if (!replaces) {
            swap.stop()
            body.opacity = 1
            shown = moment
            return
        }
        pending = moment
        if (!swap.running)
            swap.start()
    }
    readonly property string kind: shown?.kind ?? ""
    readonly property var info: shown?.data ?? ({})

    readonly property color fg: theme.foreground ?? Defaults.foreground
    readonly property color muted: theme.foreground_muted ?? Defaults.foregroundMuted
    readonly property color accent: theme.accent ?? Defaults.accent
    readonly property color support: theme.support_color ?? theme.accent ?? Defaults.accent   // amounts: a level's fill
    readonly property color surface: theme.surface_variant ?? Defaults.surfaceVariant

    opacity: active ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity {
        id: fade
        NumberAnimation {
            duration: fade.targetValue === 0 ? Motion.durLeave : 0
            easing.type: Motion.easeExit
        }
    }
    // Arriving: its picture lands as the island opens, and the words follow
    Arrival { id: arrival; shown: view.active && !view.swapping; lead: 50 }
    property bool swapping: false
    function words(start: real): real { return arrival.at(start, 210); }

    SequentialAnimation {
        id: swap
        NumberAnimation { target: body; property: "opacity"; to: 0; duration: Motion.durInstant; easing.type: Motion.easeExit }
        // The next one arrives as the first did
        ScriptAction { script: { view.swapping = true; view.shown = view.pending; view.swapping = false; body.opacity = 1; } }
    }

    readonly property Item current: ({ volume: level, brightness: level, notification: note, track: track, capslock: caps })[kind] ?? level
    implicitWidth: current.implicitWidth
    implicitHeight: current.implicitHeight

    Item {
        id: body
        objectName: "momentBody"

        // Volume or brightness: an icon, the level, the number
        Row {
            id: level
            visible: view.kind === "volume" || view.kind === "brightness"
            spacing: 12
            height: 22
            readonly property real value: view.kind === "volume" ? (view.info.value ?? 0) : (view.info.value ?? 0) / 100
            readonly property bool muted: view.kind === "volume" && (view.info.muted ?? false)
            Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                opacity: arrival.at(0, 150)
                scale: 0.6 + 0.4 * arrival.spring(0, 280)
                text: view.kind === "brightness" ? "󰃠" : level.muted ? "󰝟" : "󰕾"
                color: view.fg
                font.family: Type.glyphs
                font.pixelSize: Type.icon
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 140
                height: 4
                opacity: view.words(45)
                radius: view.rr(2)
                color: Qt.rgba(view.muted.r, view.muted.g, view.muted.b, 0.3)
                Rectangle {
                    width: parent.width * Math.max(0, Math.min(1, level.value))
                    height: parent.height
                    radius: view.rr(2)
                    color: level.muted ? view.muted : view.support
                    Behavior on width { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
                }
            }
            Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                width: 26
                opacity: view.words(80)
                horizontalAlignment: Text.AlignRight
                text: level.muted ? "off" : String(Math.round(level.value * 100))
                color: view.muted
                font.family: Type.mono
                font.pixelSize: Type.caption
            }
        }

        // A notification: its app's picture, who, the app, one line; while the pointer rests on
        // it, all of its text, its actions and a way to dismiss it
        Row {
            id: note
            visible: view.kind === "notification"
            readonly property var notif: view.info.notification ?? null
            readonly property bool open: view.expanded && visible
            readonly property var actions: (note.notif?.actions ?? []).filter(a => a && (a.text ?? "") !== "" && a.identifier !== "default")
            readonly property string text: (note.notif?.body ?? "").replace(/<[^>]*>/g, "")
            spacing: 14
            RoundedPicture {
                id: noteIcon
                opacity: arrival.at(0, 150)
                scale: 0.6 + 0.4 * arrival.spring(0, 280)
                width: 40
                height: 40
                radius: view.innerRadius
                color: view.surface
                inset: (note.notif?.image ?? "") !== "" ? 0 : 5   // an app icon sits inside, a picture fills it
                source: Notifications.resolveIcon(note.notif?.appIcon ?? "", note.notif?.image ?? "")
                Text {
                    textFormat: Text.PlainText
                    visible: noteIcon.status !== Image.Ready
                    anchors.centerIn: parent
                    text: "󰂚"
                    color: view.muted
                    font.family: Type.glyphs
                    font.pixelSize: Type.icon
                }
            }
            Column {
                id: noteText
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                // How open it is, 0 to 1: everything below follows it, so it all moves as one
                property real reveal: note.open ? 1 : 0
                Behavior on reveal { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
                // Open, it takes a steady width, so the text wraps in it instead of stretching it
                readonly property real openWidth: 300
                readonly property real closedWidth: Math.max(Math.min(noteSummary.implicitWidth, 180) + 6 + noteApp.implicitWidth,
                                                             Math.min(noteLine.implicitWidth, 260))
                readonly property real w: closedWidth + (Math.max(openWidth, closedWidth) - closedWidth) * reveal
                Item {
                    width: noteText.w
                    height: head.implicitHeight
                    opacity: view.words(60)
                    transform: Translate { y: 6 * (1 - view.words(60)) }
                    Row {
                        id: head
                        spacing: 6
                        Text {
                            textFormat: Text.PlainText
                            id: noteSummary
                            text: note.notif?.summary ?? ""
                            color: view.fg
                            font.family: Type.sans
                            font.pixelSize: Type.body
                            font.weight: Type.strong
                            elide: Text.ElideRight
                            width: Math.min(implicitWidth, 180 + 20 * noteText.reveal)
                        }
                        Text {
                            textFormat: Text.PlainText
                            id: noteApp
                            text: note.notif?.appName ?? ""
                            color: view.muted
                            font.family: Type.sans
                            font.pixelSize: Type.caption
                            anchors.baseline: noteSummary.baseline
                        }
                    }
                    // Dismiss it
                    Text {
                        textFormat: Text.PlainText
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: "󰅖"
                        color: closeArea.containsMouse ? view.fg : view.muted
                        font.family: Type.glyphs
                        font.pixelSize: 14
                        opacity: noteText.reveal
                        visible: opacity > 0.01
                        Behavior on color { ColorAnimation { duration: Motion.durFast } }
                        MouseArea {
                            id: closeArea
                            anchors.fill: parent
                            anchors.margins: -6
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Notifications.dismiss(note.notif);
                                view.dismissed();
                            }
                        }
                    }
                }
                // The text: one line, widening as it opens, which gives way to all of it as the
                // room grows downwards
                Item {
                    visible: note.text !== ""
                    opacity: view.words(95)
                    transform: Translate { y: 6 * (1 - view.words(95)) }
                    width: noteText.w
                    height: noteLine.height + Math.max(0, noteFull.height - noteLine.height) * noteText.reveal
                    clip: true
                    Text {
                        textFormat: Text.PlainText
                        id: noteLine
                        width: Math.min(implicitWidth, noteText.w)
                        text: note.text.split("\n")[0]
                        color: view.fg
                        font.family: Type.sans
                        font.pixelSize: Type.caption
                        elide: Text.ElideRight
                        opacity: 1 - noteText.reveal
                    }
                    Text {
                        textFormat: Text.PlainText
                        id: noteFull
                        width: noteText.openWidth
                        text: note.text
                        color: view.fg
                        font.family: Type.sans
                        font.pixelSize: Type.caption
                        wrapMode: Text.Wrap
                        maximumLineCount: 6
                        elide: Text.ElideRight
                        opacity: noteText.reveal
                        visible: opacity > 0.01
                    }
                }
                // Its actions, as the app names them, opening under the text
                Item {
                    visible: note.actions.length > 0 && noteText.reveal > 0.01
                    width: noteText.w
                    height: actionRow.implicitHeight * noteText.reveal
                    clip: true
                    opacity: noteText.reveal
                    Row {
                        id: actionRow
                        topPadding: 6
                        spacing: 6
                        Repeater {
                            model: note.actions.slice(0, 3)
                            Rectangle {
                                id: actionButton
                                required property var modelData
                                width: actionText.implicitWidth + 24
                                height: 28
                                radius: view.rr(14)
                                color: actionArea.containsMouse ? Qt.lighter(view.surface, 1.25) : view.surface
                                Behavior on color { ColorAnimation { duration: Motion.durFast } }
                                Text {
                                    textFormat: Text.PlainText
                                    id: actionText
                                    anchors.centerIn: parent
                                    text: actionButton.modelData.text
                                    color: view.fg
                                    font.family: Type.sans
                                    font.pixelSize: Type.caption
                                }
                                MouseArea {
                                    id: actionArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        Notifications.invokeAction(note.notif, actionButton.modelData);
                                        view.dismissed();
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // How long the notification still stays: a thin line in the room under it, gone while the
        // pointer holds it
        Rectangle {
            objectName: "momentTime"
            x: 10
            y: note.implicitHeight + Math.round((view.pad + 2) / 2)
            width: (note.implicitWidth - 20) * view.timeLeft
            height: 2
            radius: view.rr(1)
            color: view.muted
            property real on: view.counting ? 0.5 : 0
            opacity: on * view.words(95)
            visible: note.visible && opacity > 0.01
            Behavior on on { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
        }

        // A new track: the cover, the title, the artist
        Row {
            id: track
            visible: view.kind === "track"
            spacing: 14
            RoundedPicture {
                opacity: arrival.at(0, 150)
                scale: 0.6 + 0.4 * arrival.spring(0, 280)
                width: 40
                height: 40
                radius: view.innerRadius
                tint: view.accent
                color: view.surface
                // The player's cover while it is this track: browsers announce it a moment after the
                // title, so the one handed over with the change is often still empty
                source: MediaState.title === (view.info.title ?? "") && MediaState.artUrl !== "" ? MediaState.artUrl : (view.info.artUrl ?? "")
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                Text {
                    textFormat: Text.PlainText
                    text: view.info.title ?? ""
                    opacity: view.words(60)
                    transform: Translate { y: 6 * (1 - view.words(60)) }
                    color: view.fg
                    font.family: Type.sans
                    font.pixelSize: Type.body
                    elide: Text.ElideRight
                    width: Math.min(implicitWidth, 220)
                }
                Text {
                    textFormat: Text.PlainText
                    text: view.info.artist ?? ""
                    opacity: view.words(95)
                    transform: Translate { y: 6 * (1 - view.words(95)) }
                    visible: text !== ""
                    color: view.muted
                    font.family: Type.sans
                    font.pixelSize: Type.caption
                    elide: Text.ElideRight
                    width: Math.min(implicitWidth, 220)
                }
            }
        }

        // Caps Lock: a key that lights, its letter a or A, the words beside it. On each change the
        // key gives a small press, its letter turns over at the bottom of it, and it fills or empties.
        Row {
            id: caps
            visible: view.kind === "capslock"
            spacing: 10
            height: 22
            readonly property bool on: view.info.on ?? false
            // Moved only by the animation: a binding would put it at its end for a frame first
            property real lit: 0
            Component.onCompleted: lit = on ? 1 : 0
            function play(): void {
                litAnim.stop();
                litAnim.from = lit === (on ? 1 : 0) ? (on ? 0 : 1) : lit;   // from where it is, mid-way too
                litAnim.to = on ? 1 : 0;
                litAnim.restart();
                press.restart();
            }
            onOnChanged: if (visible) play()
            onVisibleChanged: if (visible) play()
            NumberAnimation { id: litAnim; target: caps; property: "lit"; duration: Motion.durNormal; easing.type: Motion.easeStandard }

            Rectangle {
                id: key
                anchors.verticalCenter: parent.verticalCenter
                opacity: arrival.at(0, 150)
                width: 22
                height: 22
                radius: view.rr(6)
                color: Qt.rgba(view.accent.r, view.accent.g, view.accent.b, caps.lit)
                border.width: 1.5
                border.color: Qt.rgba(view.accent.r * caps.lit + view.fg.r * (1 - caps.lit),
                                      view.accent.g * caps.lit + view.fg.g * (1 - caps.lit),
                                      view.accent.b * caps.lit + view.fg.b * (1 - caps.lit), 0.35 + 0.65 * caps.lit)
                SequentialAnimation {
                    id: press
                    NumberAnimation { target: key; property: "scale"; to: 0.84; duration: Motion.durInstant; easing.type: Motion.easeExit }
                    NumberAnimation { target: key; property: "scale"; to: 1; duration: Motion.durNormal; easing.type: Motion.easeSpring; easing.overshoot: 2 }
                }
                // a fades into A as the key fills (and back)
                Text {
                    textFormat: Text.PlainText
                    anchors.centerIn: parent
                    text: "a"
                    opacity: 1 - caps.lit
                    color: view.fg
                    font.family: Type.sans
                    font.weight: Type.strong
                    font.pixelSize: 13
                }
                Text {
                    textFormat: Text.PlainText
                    anchors.centerIn: parent
                    text: "A"
                    opacity: caps.lit
                    color: view.theme.background ?? Defaults.background
                    font.family: Type.sans
                    font.weight: Type.strong
                    font.pixelSize: 13
                }
            }
            Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: "Caps Lock"
                opacity: view.words(45)
                color: view.fg
                font.family: Type.sans
                font.pixelSize: Type.body
            }
            // On and Off cross over with the key: the new one drops in, the old one fades
            Item {
                anchors.verticalCenter: parent.verticalCenter
                opacity: view.words(80)
                width: Math.max(onWord.implicitWidth, offWord.implicitWidth)
                height: onWord.implicitHeight
                Text {
                    textFormat: Text.PlainText
                    id: onWord
                    y: -4 * (1 - caps.lit)
                    opacity: caps.lit
                    text: "On"
                    color: view.accent
                    font.family: Type.sans
                    font.pixelSize: Type.body
                }
                Text {
                    textFormat: Text.PlainText
                    id: offWord
                    y: -4 * caps.lit
                    opacity: 1 - caps.lit
                    text: "Off"
                    color: view.muted
                    font.family: Type.sans
                    font.pixelSize: Type.body
                }
            }
        }
    }
}
