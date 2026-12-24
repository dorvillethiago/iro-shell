pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import ".."

// What plays, large: a page of the open island. Its cover, title and artist; how far along, to
// seek in; shuffle, back, play or pause, on, repeat.
Item {
    id: center

    property var theme: ({})
    // The theme's corners at 0: every corner here square, not only the big ones
    readonly property bool square: (theme.container_radius ?? 16) === 0
    function rr(r: real): real { return square ? 0 : r; }
    property bool active: false
    property bool tabbed: false      // a tab of the open island: no way back of its own
    signal backRequested()
    // Arriving: the cover settles in, the words follow, the line runs up to where the song is, and
    // the buttons come from play outward
    property int lead: 70
    Arrival { id: arrival; shown: center.active; lead: center.lead }

    readonly property color fg: theme.foreground ?? Defaults.foreground
    readonly property color muted: theme.foreground_muted ?? Defaults.foregroundMuted
    readonly property color accent: theme.accent ?? Defaults.accent
    readonly property color surface: theme.surface_variant ?? Defaults.surfaceVariant
    readonly property color ink: theme.background ?? Defaults.background
    readonly property int coverRadius: square ? 0 : Math.max(8, Math.min(14, (theme.container_radius ?? 16) - 4))

    // The player that counts
    property var player: MediaState.player

    function clock(seconds: real): string {
        const s = Math.max(0, Math.floor(seconds));
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
    }

    // How far along: players don't announce it while playing, so it is read while shown
    property real position: 0
    // A seek, until the player reports it (it takes a moment): the bar keeps the time chosen
    property real sought: -1
    property double soughtAt: 0
    readonly property real length: MediaState.timed(player) ? player.length : 0
    Timer {
        interval: 500
        repeat: true
        triggeredOnStart: true
        running: center.active && center.player !== null
        onTriggered: {
            if (seek.pressed || send.running)
                return;
            const now = center.player?.position ?? 0;
            if (center.sought >= 0) {
                if (Math.abs(now - center.sought) > 1.5 && Date.now() - center.soughtAt < 3000)
                    return;
                center.sought = -1;
            }
            center.position = now;
        }
    }

    implicitWidth: 380      // a little wider than the control center, like the inbox
    // A tab has no top row: there is nothing to go back to
    // ---- The keys (the island's music tab). Space plays or pauses; Down brings a ring to the
    // buttons and Left and Right move it, Up to the line where Left and Right seek 5 s; Enter or
    // Space presses. Escape takes the ring away, and so does Down from the buttons. False for a key it leaves to what shows it.
    property string keyId: ""
    onVisibleChanged: if (!visible) keyId = ""
    readonly property var keyButtons: ["shuffle", "previous", "toggle", "next", "loop"]
    readonly property bool seekable: length > 0 && (player?.canSeek ?? false)
    function key(event): bool {
        const k = event.key;
        if (k === Qt.Key_Escape) {
            if (keyId === "") return false;
            keyId = "";
            return true;
        }
        if (k === Qt.Key_Down) {
            if (keyId === "seek") keyId = "toggle";
            else if (!event.isAutoRepeat) keyId = keyId === "" ? "toggle" : "";     // held down, it stops at the buttons
            return true;
        }
        if (k === Qt.Key_Up) {
            keyId = keyId === "" ? "toggle" : seekable ? "seek" : keyId;
            return true;
        }
        if (k === Qt.Key_Space && keyId === "" || keyId === "toggle" && (k === Qt.Key_Space || k === Qt.Key_Return || k === Qt.Key_Enter)) {
            player?.togglePlaying();
            return true;
        }
        if (keyId === "") return false;
        if (k === Qt.Key_Left || k === Qt.Key_Right) {
            const dx = k === Qt.Key_Left ? -1 : 1;
            if (keyId === "seek") seekBy(5 * dx);
            else keyId = keyButtons[Math.max(0, Math.min(keyButtons.length - 1, keyButtons.indexOf(keyId) + dx))];
            return true;
        }
        if (k === Qt.Key_Space || k === Qt.Key_Return || k === Qt.Key_Enter) {
            press(keyId);
            return true;
        }
        return false;
    }
    function seekBy(seconds: real): void {
        if (!seekable) return;
        position = Math.max(0, Math.min(length, position + seconds));
        sought = position;
        soughtAt = Date.now();
        send.restart();
    }
    function press(id: string): void {
        const p = player;
        if (!p) return;
        if (id === "previous" || id === "next")
            MediaState.turned(id === "previous");
        if (id === "shuffle" && p.shuffleSupported) p.shuffle = !p.shuffle;
        else if (id === "previous" && p.canGoPrevious) p.previous();
        else if (id === "next" && p.canGoNext) p.next();
        else if (id === "loop" && p.loopSupported) {
            const loop = p.loopState;
            p.loopState = loop === MprisLoopState.None ? MprisLoopState.Playlist
                : loop === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None;
        }
    }
    readonly property real topRoom: tabbed ? 0 : header.height + 14
    implicitHeight: topRoom + body.height

    // Back
    Item {
        id: header
        visible: !center.tabbed
        width: parent.width
        height: 28
        Text {
            textFormat: Text.PlainText
            visible: !center.tabbed
            anchors.verticalCenter: parent.verticalCenter
            text: "󰅁"
            color: backArea.containsMouse ? center.fg : center.muted
            font.family: Type.glyphs
            font.pixelSize: 15
            Behavior on color { ColorAnimation { duration: Motion.durFast } }
            MouseArea {
                id: backArea
                anchors.fill: parent
                anchors.margins: -8
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: center.backRequested()
            }
        }
    }

    Item {
        id: body
        y: center.topRoom
        width: parent.width
        height: 112

        // Another track: the covers pass, then its title and artist drop in
        PassingCover {
            id: cover
            objectName: "mediaCover"
            width: body.height
            height: body.height
            radius: center.coverRadius
            color: Qt.rgba(center.muted.r, center.muted.g, center.muted.b, 0.25)
            tint: center.accent
            source: center.player?.trackArtUrl ?? ""
            back: MediaState.back
            instant: !center.active
            opacity: arrival.at(25, 210)
            scale: 0.92 + 0.08 * arrival.at(25, 260)
        }

        Item {
            anchors.left: cover.right
            anchors.leftMargin: 18
            anchors.right: parent.right
            height: parent.height

            // Title and artist
            Column {
                width: parent.width
                spacing: 2
                Item {
                    width: parent.width
                    height: title.height
                    visible: title.value !== ""
                    opacity: arrival.at(40, 210)
                    transform: Translate { y: 6 * (1 - arrival.at(40, 210)) }
                SwapText {
                    id: title
                    objectName: "mediaTitle"
                    width: parent.width
                    visible: value !== ""
                    elide: Text.ElideRight
                    value: center.player?.trackTitle ?? ""
                    delay: 40
                    away: 8
                    from: 12
                    instant: !center.active
                    color: center.fg
                    font.pixelSize: 17
                    font.weight: Type.strong
                }
                }
                Item {
                    width: parent.width
                    height: artist.height
                    visible: artist.value !== ""
                    opacity: arrival.at(60, 210)
                    transform: Translate { y: 6 * (1 - arrival.at(60, 210)) }
                SwapText {
                    id: artist
                    width: parent.width
                    visible: value !== ""
                    elide: Text.ElideRight
                    value: center.player?.trackArtist ?? ""
                    delay: 110
                    away: 8
                    from: 12
                    instant: !center.active
                    color: center.muted
                    font.pixelSize: Type.body
                }
                }
            }
            // How far along, to seek in where the player allows it
            Item {
                id: seek
                readonly property bool pressed: seekArea.pressed
                y: 46
                width: parent.width
                height: 28
                visible: center.length > 0
                opacity: arrival.at(80, 210)
                readonly property real k: arrival.at(90, 340)
                readonly property real at: center.length > 0 ? Math.max(0, Math.min(1, center.position / center.length)) : 0
                Rectangle {
                    width: parent.width
                    height: 4
                    radius: center.rr(2)
                    color: Qt.rgba(center.muted.r, center.muted.g, center.muted.b, 0.3)
                    KeyRing { shown: center.keyId === "seek"; around: 6; radius: center.rr(8); ringColor: center.accent }
                    Rectangle {
                        width: parent.width * seek.at * seek.k
                        height: parent.height
                        radius: center.rr(2)
                        color: center.fg
                        Behavior on width { enabled: !seek.pressed && seek.k === 1; NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
                    }
                }
                Text {
                    textFormat: Text.PlainText
                    y: 10
                    text: center.clock(center.position)
                    color: center.muted
                    font.family: Type.sans
                    font.pixelSize: Type.caption
                    font.features: { "tnum": 1 }
                }
                Text {
                    textFormat: Text.PlainText
                    anchors.right: parent.right
                    y: 10
                    text: "-" + center.clock(center.length - center.position)
                    color: center.muted
                    font.family: Type.sans
                    font.pixelSize: Type.caption
                    font.features: { "tnum": 1 }
                }
                MouseArea {
                    id: seekArea
                    width: parent.width
                    height: 16
                    y: -6
                    enabled: center.player?.canSeek ?? false
                    cursorShape: Qt.PointingHandCursor
                    function at(x: real): real { return Math.max(0, Math.min(1, x / width)) * center.length; }
                    onPressed: mouse => center.position = at(mouse.x)
                    onPositionChanged: mouse => center.position = at(mouse.x)
                    onReleased: {
                        center.sought = center.position;
                        center.soughtAt = Date.now();
                        send.restart();
                    }
                    // Clicks in quick succession make one seek, to the last: a player handed
                    // seeks faster than it makes them drops some, and answers the rest out of order
                    Timer {
                        id: send
                        interval: 250
                        onTriggered: {
                            if (center.player && center.sought >= 0) {
                                center.player.position = center.sought;
                                center.soughtAt = Date.now();
                            }
                        }
                    }
                }
            }

            // Shuffle, back, play or pause, on, repeat
            Item {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 36
                readonly property var p: center.player
                Control {
                    keyName: "shuffle"
                    anchors.left: parent.left
                    glyph: "󰒝"
                    lit: center.player?.shuffle ?? false
                    enabled: center.player?.shuffleSupported ?? false
                    onClicked: center.player.shuffle = !center.player.shuffle
                }
                Control {
                    keyName: "previous"
                    x: parent.width * 0.3 - width / 2
                    glyph: "󰒮"
                    size: 19
                    enabled: center.player?.canGoPrevious ?? false
                    onClicked: center.press("previous")
                }
                // Play or pause, the one that matters most: a filled round button
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    width: 36
                    height: 36
                    radius: center.rr(18)
                    color: center.fg
                    opacity: arrival.at(110, 210)
                    transform: Scale {
                        origin.x: 18
                        origin.y: 18
                        xScale: 0.8 + 0.2 * arrival.at(110, 210)
                        yScale: xScale
                    }
                    scale: playArea.pressed ? Motion.scalePress : 1
                    Behavior on scale { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
                    Text {
                        textFormat: Text.PlainText
                        anchors.centerIn: parent
                        text: center.player?.isPlaying ? "󰏤" : "󰐊"
                        color: center.ink
                        font.family: Type.glyphs
                        font.pixelSize: 19
                    }
                    KeyRing { shown: center.keyId === "toggle"; radius: center.rr(21); ringColor: center.accent }
                    MouseArea {
                        id: playArea
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: center.player?.togglePlaying()
                    }
                }
                Control {
                    keyName: "next"
                    x: parent.width * 0.7 - width / 2
                    glyph: "󰒭"
                    size: 19
                    enabled: center.player?.canGoNext ?? false
                    onClicked: center.press("next")
                }
                Control {
                    keyName: "loop"
                    anchors.right: parent.right
                    readonly property int loop: center.player?.loopState ?? MprisLoopState.None
                    glyph: loop === MprisLoopState.Track ? "󰑘" : "󰑖"
                    lit: loop !== MprisLoopState.None
                    enabled: center.player?.loopSupported ?? false
                    onClicked: center.player.loopState = loop === MprisLoopState.None ? MprisLoopState.Playlist
                        : loop === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None
                }
            }
        }
    }

    // A small button: its glyph, in the accent while on; faint when the player can't
    component Control: Item {
        id: control
        property string glyph
        property bool lit: false
        property int size: 16
        property string keyName: ""
        signal clicked()
        anchors.verticalCenter: parent.verticalCenter
        width: 30
        height: 30
        // the ones beside play first
        readonly property real k: arrival.at(keyName === "previous" || keyName === "next" ? 148 : 186, 210)
        opacity: (enabled ? 1 : 0.35) * k
        scale: 0.8 + 0.2 * k
        Text {
            textFormat: Text.PlainText
            anchors.centerIn: parent
            text: control.glyph
            color: control.lit ? center.accent : controlArea.containsMouse ? center.fg : Qt.tint(center.muted, Qt.rgba(center.fg.r, center.fg.g, center.fg.b, 0.5))
            font.family: Type.glyphs
            font.pixelSize: control.size
            Behavior on color { ColorAnimation { duration: Motion.durFast } }
        }
        KeyRing { shown: center.keyId !== "" && center.keyId === control.keyName; radius: center.rr(18); ringColor: center.accent }
        MouseArea {
            id: controlArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: control.clicked()
        }
    }
}
