import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import "."

// Glassmorphic Audio Popovers (3 Modular Stacked Panels: Volume, Output, Input)
// Complete system volume management, sink/device switching, and microphone control
Item {
    id: audioCard

    signal requestClose()
    property alias cardItem: card
    property alias volCard: volPanel
    property alias outCard: outPanel
    property alias inCard: inPanel

    property string fontFamily: ""
    property color bgColor: Defaults.popoverBackground
    property real bgOpacity: 0.92
    property color borderColor: Defaults.border
    property color fgColor: Defaults.foreground
    property color mutedColor: Defaults.foregroundMuted
    property color accentColor: Defaults.accent
    property color urgentColor: Defaults.urgent
    property int cornerRadius: 16
    property int internalPadding: 12

    implicitWidth: card.width
    implicitHeight: card.height
    width: implicitWidth
    height: implicitHeight

    property bool isDraggingSink: false
    property bool isDraggingSource: false

    readonly property bool animating: openAnim.running || closeAnim.running

    // Default Audio Sink & Source nodes
    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property PwNode source: Pipewire.defaultAudioSource

    // Hardware Audio Sinks list
    readonly property var availableSinks: {
        let list = [];
        if (Pipewire.nodes && Pipewire.nodes.values) {
            for (let n of Pipewire.nodes.values) {
                if (n && n.isSink && !n.isStream) {
                    list.push(n);
                }
            }
        }
        return list;
    }

    // Bind objects so volume and muted properties are valid and reactive
    PwObjectTracker {
        objects: {
            let objs = [];
            if (audioCard.sink) objs.push(audioCard.sink);
            if (audioCard.source) objs.push(audioCard.source);
            if (audioCard.availableSinks) {
                for (let s of audioCard.availableSinks) {
                    objs.push(s);
                }
            }
            return objs;
        }
    }

    readonly property real sinkVolume: sink?.audio?.volume ?? 0.0
    readonly property bool sinkMuted: sink?.audio?.muted ?? false
    readonly property real sourceVolume: source?.audio?.volume ?? 0.0
    readonly property bool sourceMuted: source?.audio?.muted ?? false

    // System processes for WirePlumber integration & persistence
    Process {
        id: setVolProc
        function exec(val) {
            command = ["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", Math.round(val * 100) + "%"];
            running = true;
        }
    }

    Process {
        id: setMuteProc
        command: ["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"]
    }

    Process {
        id: setSourceVolProc
        function exec(val) {
            command = ["wpctl", "set-volume", "@DEFAULT_AUDIO_SOURCE@", Math.round(val * 100) + "%"];
            running = true;
        }
    }

    Process {
        id: setSourceMuteProc
        command: ["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle"]
    }

    Process {
        id: setDefaultSinkProc
        function exec(nodeId) {
            command = ["wpctl", "set-default", nodeId.toString()];
            running = true;
        }
    }

    function open(): void {
        closeAnim.stop();
        visible = true;
        card.opacity = 0.0;
        card.x = 0;
        card.forceActiveFocus();
        if (Motion.speedFactor === 0) {
            card.opacity = 1.0;
            card.x = 0;
        } else {
            openAnim.restart();
        }
    }

    function close(): void {
        if (!visible || closeAnim.running) return;
        if (Motion.speedFactor === 0) {
            card.x = 0;
            visible = false;
            return;
        }
        openAnim.stop();
        closeAnim.restart();
    }

    function closeInstant(): void {
        openAnim.stop();
        closeAnim.stop();
        card.x = 0;
        visible = false;
    }

    function setSinkVolume(val): void {
        let clamped = Math.max(0.0, Math.min(1.0, val));
        if (sink && sink.audio) {
            sink.audio.volume = clamped;
        }
        setVolProc.exec(clamped);
    }

    function stepSinkVolume(delta): void {
        setSinkVolume(sinkVolume + delta);
    }

    function toggleSinkMute(): void {
        if (sink && sink.audio) {
            sink.audio.muted = !sink.audio.muted;
        }
        setMuteProc.running = true;
    }

    function setSourceVolume(val): void {
        let clamped = Math.max(0.0, Math.min(1.0, val));
        if (source && source.audio) {
            source.audio.volume = clamped;
        }
        setSourceVolProc.exec(clamped);
    }

    function stepSourceVolume(delta): void {
        setSourceVolume(sourceVolume + delta);
    }

    function toggleSourceMute(): void {
        if (source && source.audio) {
            source.audio.muted = !source.audio.muted;
        }
        setSourceMuteProc.running = true;
    }

    function setDefaultSink(node): void {
        if (!node) return;
        try {
            Pipewire.preferredDefaultAudioSink = node;
        } catch (e) {}
        if (node.id !== undefined) {
            setDefaultSinkProc.exec(node.id);
        }
    }

    function getDeviceIcon(desc, isSink): string {
        let lower = (desc || "").toLowerCase();
        if (!isSink) {
            if (lower.includes("cam")) return "󰄀";
            if (lower.includes("piano") || lower.includes("midi")) return "󰘚";
            return "󰍬";
        }
        if (lower.includes("headphone") || lower.includes("headset")) return "󰋋";
        if (lower.includes("tv") || lower.includes("hdmi") || lower.includes("displayport")) return "󰡁";
        if (lower.includes("piano") || lower.includes("midi")) return "󰘚";
        return "󰓃";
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
            duration: Motion.durExit
            easing.type: Motion.easeExit
        }

        onFinished: {
            card.x = 0;
            audioCard.visible = false;
        }
    }

    // Main Container holding the 3 separate modular panels
    Item {
        id: card
        width: 320
        height: cardCol.implicitHeight

        Column {
            id: cardCol
            width: parent.width
            spacing: 10

            // ==========================================
            // PANEL 1: MASTER VOLUME & CONTROLS
            // ==========================================
            Rectangle {
                id: volPanel
                width: parent.width
                height: volCol.implicitHeight + (audioCard.internalPadding * 2)
                radius: audioCard.cornerRadius
                color: {
                    let base = Qt.color(audioCard.bgColor);
                    return Qt.rgba(base.r, base.g, base.b, audioCard.bgOpacity);
                }
                border.color: audioCard.borderColor
                border.width: 1
                clip: true

                Column {
                    id: volCol
                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                        margins: audioCard.internalPadding
                    }
                    spacing: 10

                    // 1.1 Header: Icon, Title & Mute Badge
                    Item {
                        width: parent.width
                        height: 24

                        Row {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "󰕾"
                                font.family: audioCard.fontFamily
                                font.pixelSize: 16
                                color: audioCard.accentColor
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Volume"
                                font.family: audioCard.fontFamily
                                font.pixelSize: 13
                                font.bold: true
                                color: audioCard.fgColor
                            }
                        }

                        MouseArea {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: 100
                            cursorShape: Qt.PointingHandCursor
                            onClicked: audioCard.toggleSinkMute()
                        }
                    }

                    // 1.2 Capsule Volume Slider Track
                    Rectangle {
                        id: sinkSliderTrack
                        width: parent.width
                        height: 32
                        radius: audioCard.cornerRadius === 0 ? 0 : Math.min(16, audioCard.cornerRadius)
                        color: Qt.rgba(255, 255, 255, 0.05)
                        border.color: sinkSliderMouse.containsMouse ? audioCard.accentColor : audioCard.borderColor
                        border.width: 1
                        clip: true

                        Behavior on radius {
                            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                        }
                        Behavior on border.color {
                            ColorAnimation { duration: Motion.durFast }
                        }

                        // Progress Fill Bar
                        Rectangle {
                            id: sinkFillBar
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: Math.max(0, Math.min(parent.width, parent.width * audioCard.sinkVolume))
                            radius: audioCard.cornerRadius === 0 ? 0 : Math.min(16, audioCard.cornerRadius)
                            color: audioCard.sinkMuted ? audioCard.mutedColor : audioCard.accentColor
                            opacity: audioCard.sinkMuted ? 0.35 : 0.85

                            Behavior on radius {
                                NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                            }

                            Behavior on width {
                                enabled: !audioCard.isDraggingSink
                                NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard }
                            }
                            Behavior on color {
                                ColorAnimation { duration: Motion.durFast }
                            }
                        }

                        // Slider Text & Icon Overlay
                        Item {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12

                            Text {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                text: audioCard.sinkMuted ? "󰝟" :
                                      (audioCard.sinkVolume < 0.01 ? "󰝟" :
                                      (audioCard.sinkVolume < 0.33 ? "󰕿" :
                                      (audioCard.sinkVolume < 0.66 ? "󰖀" : "󰕾")))
                                font.family: audioCard.fontFamily
                                font.pixelSize: 13
                                color: audioCard.sinkMuted ? audioCard.urgentColor :
                                       (audioCard.sinkVolume > 0.15 ? Defaults.accentText : audioCard.fgColor)
                            }

                            Text {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: Math.round(audioCard.sinkVolume * 100) + "%"
                                font.family: audioCard.fontFamily
                                font.pixelSize: 11
                                font.bold: true
                                color: audioCard.sinkMuted ? audioCard.mutedColor :
                                       (audioCard.sinkVolume > 0.85 ? Defaults.accentText : audioCard.fgColor)
                            }
                        }

                        MouseArea {
                            id: sinkSliderMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor

                            function updateFromMouse(mouseX) {
                                let ratio = Math.max(0.0, Math.min(1.0, mouseX / sinkSliderTrack.width));
                                audioCard.setSinkVolume(ratio);
                            }

                            onPressed: mouse => {
                                audioCard.isDraggingSink = true;
                                updateFromMouse(mouse.x);
                            }
                            onPositionChanged: mouse => {
                                if (pressed) {
                                    updateFromMouse(mouse.x);
                                }
                            }
                            onReleased: {
                                audioCard.isDraggingSink = false;
                            }
                            onWheel: wheel => {
                                if (wheel.angleDelta.y > 0) {
                                    audioCard.stepSinkVolume(0.05);
                                } else if (wheel.angleDelta.y < 0) {
                                    audioCard.stepSinkVolume(-0.05);
                                }
                            }
                        }
                    }

                }
            }

            // ==========================================
            // PANEL 2: OUTPUT DEVICES SWITCHER
            // ==========================================
            Rectangle {
                id: outPanel
                width: parent.width
                height: outCol.implicitHeight + (audioCard.internalPadding * 2)
                radius: audioCard.cornerRadius
                color: {
                    let base = Qt.color(audioCard.bgColor);
                    return Qt.rgba(base.r, base.g, base.b, audioCard.bgOpacity);
                }
                border.color: audioCard.borderColor
                border.width: 1
                clip: true

                Column {
                    id: outCol
                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                        margins: audioCard.internalPadding
                    }
                    spacing: 8

                    // 2.1 Section Label & Count
                    Item {
                        width: parent.width
                        height: 16

                        Row {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "󰓃"
                                font.family: audioCard.fontFamily
                                font.pixelSize: 12
                                color: audioCard.accentColor
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "OUTPUT DEVICES"
                                font.family: audioCard.fontFamily
                                font.pixelSize: 10
                                font.bold: true
                                color: audioCard.mutedColor
                            }
                        }

                        Text {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: audioCard.availableSinks.length.toString()
                            font.family: audioCard.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                            color: audioCard.mutedColor
                        }
                    }

                    // 2.2 Device Items
                    Repeater {
                        model: audioCard.availableSinks

                        Rectangle {
                            id: sinkItem
                            required property var modelData
                            width: parent.width
                            height: 34
                            radius: audioCard.cornerRadius === 0 ? 0 : Math.min(8, Math.round(audioCard.cornerRadius * 0.5))

                            readonly property bool isSelected: (audioCard.sink && audioCard.sink.id === modelData.id)

                            color: isSelected ?
                                   Qt.rgba(audioCard.accentColor.r, audioCard.accentColor.g, audioCard.accentColor.b, 0.12) :
                                   (sinkItemMouse.containsMouse ? Qt.rgba(255, 255, 255, 0.05) : "transparent")
                            border.color: isSelected ? audioCard.accentColor : "transparent"
                            border.width: 1

                            Behavior on radius {
                                NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                            }
                            Behavior on color {
                                ColorAnimation { duration: Motion.durFast }
                            }
                            Behavior on border.color {
                                ColorAnimation { duration: Motion.durFast }
                            }

                            Item {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10

                                Row {
                                    anchors.left: parent.left
                                    anchors.right: checkmarkText.visible ? checkmarkText.left : parent.right
                                    anchors.rightMargin: checkmarkText.visible ? 8 : 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 8

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: audioCard.getDeviceIcon(sinkItem.modelData.description || sinkItem.modelData.name, true)
                                        font.family: audioCard.fontFamily
                                        font.pixelSize: 14
                                        color: sinkItem.isSelected ? audioCard.accentColor : audioCard.mutedColor
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - 24
                                        text: sinkItem.modelData.description || sinkItem.modelData.name || "Output Device"
                                        textFormat: Text.PlainText
                                        font.family: audioCard.fontFamily
                                        font.pixelSize: 11
                                        font.bold: sinkItem.isSelected
                                        color: sinkItem.isSelected ? audioCard.fgColor : audioCard.mutedColor
                                        elide: Text.ElideRight

                                        Behavior on color {
                                            ColorAnimation { duration: Motion.durFast }
                                        }
                                    }
                                }

                                Text {
                                    id: checkmarkText
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "󰄬"
                                    font.family: audioCard.fontFamily
                                    font.pixelSize: 13
                                    font.bold: true
                                    color: audioCard.accentColor
                                    visible: sinkItem.isSelected
                                }
                            }

                            MouseArea {
                                id: sinkItemMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: audioCard.setDefaultSink(sinkItem.modelData)
                            }
                        }
                    }
                }
            }

            // ==========================================
            // PANEL 3: INPUT DEVICE (MICROPHONE)
            // ==========================================
            Rectangle {
                id: inPanel
                width: parent.width
                height: inCol.implicitHeight + (audioCard.internalPadding * 2)
                radius: audioCard.cornerRadius
                color: {
                    let base = Qt.color(audioCard.bgColor);
                    return Qt.rgba(base.r, base.g, base.b, audioCard.bgOpacity);
                }
                border.color: audioCard.borderColor
                border.width: 1
                clip: true
                visible: audioCard.source !== null

                Column {
                    id: inCol
                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                        margins: audioCard.internalPadding
                    }
                    spacing: 8

                    // 3.1 Section Label & Mic Mute Toggle
                    Item {
                        width: parent.width
                        height: 20

                        Row {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "󰍬"
                                font.family: audioCard.fontFamily
                                font.pixelSize: 12
                                color: audioCard.accentColor
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "INPUT DEVICE"
                                font.family: audioCard.fontFamily
                                font.pixelSize: 10
                                font.bold: true
                                color: audioCard.mutedColor
                            }
                        }

                        // Mic Mute Button
                        Rectangle {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            height: 20
                            width: 24
                            radius: audioCard.cornerRadius === 0 ? 0 : 4
                            color: audioCard.sourceMuted ?
                                   Qt.rgba(audioCard.urgentColor.r, audioCard.urgentColor.g, audioCard.urgentColor.b, 0.2) :
                                   (micMuteMouse.containsMouse ? Qt.rgba(255, 255, 255, 0.08) : "transparent")
                            border.color: audioCard.sourceMuted ? audioCard.urgentColor : audioCard.borderColor
                            border.width: 1

                            Behavior on radius {
                                NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                            }

                            Text {
                                anchors.centerIn: parent
                                text: audioCard.sourceMuted ? "󰍭" : "󰍬"
                                font.family: audioCard.fontFamily
                                font.pixelSize: 11
                                color: audioCard.sourceMuted ? audioCard.urgentColor : audioCard.fgColor
                            }

                            MouseArea {
                                id: micMuteMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: audioCard.toggleSourceMute()
                            }
                        }
                    }

                    // 3.2 Active Source Name
                    Row {
                        width: parent.width
                        spacing: 8

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: audioCard.getDeviceIcon(audioCard.source?.description, false)
                            font.family: audioCard.fontFamily
                            font.pixelSize: 13
                            color: audioCard.mutedColor
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 24
                            text: audioCard.source?.description || "Microphone"
                            textFormat: Text.PlainText
                            font.family: audioCard.fontFamily
                            font.pixelSize: 11
                            font.bold: true
                            color: audioCard.fgColor
                            elide: Text.ElideRight
                        }
                    }

                    // 3.3 Microphone Slider Track
                    Rectangle {
                        id: sourceSliderTrack
                        width: parent.width
                        height: 24
                        radius: audioCard.cornerRadius === 0 ? 0 : Math.min(12, audioCard.cornerRadius)
                        color: Qt.rgba(255, 255, 255, 0.05)
                        border.color: sourceSliderMouse.containsMouse ? audioCard.accentColor : audioCard.borderColor
                        border.width: 1
                        clip: true

                        Behavior on radius {
                            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                        }

                        // Progress Fill Bar
                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: Math.max(0, Math.min(parent.width, parent.width * audioCard.sourceVolume))
                            radius: audioCard.cornerRadius === 0 ? 0 : Math.min(12, audioCard.cornerRadius)
                            color: audioCard.sourceMuted ? audioCard.mutedColor : audioCard.accentColor
                            opacity: audioCard.sourceMuted ? 0.35 : 0.85

                            Behavior on radius {
                                NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                            }

                            Behavior on width {
                                enabled: !audioCard.isDraggingSource
                                NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard }
                            }
                        }

                        // Slider Text Overlay
                        Item {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10

                            Text {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                text: audioCard.sourceMuted ? "󰍭" : "󰍬"
                                font.family: audioCard.fontFamily
                                font.pixelSize: 11
                                color: audioCard.sourceMuted ? audioCard.urgentColor :
                                       (audioCard.sourceVolume > 0.15 ? Defaults.accentText : audioCard.fgColor)
                            }

                            Text {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: Math.round(audioCard.sourceVolume * 100) + "%"
                                font.family: audioCard.fontFamily
                                font.pixelSize: 10
                                font.bold: true
                                color: audioCard.sourceMuted ? audioCard.mutedColor :
                                       (audioCard.sourceVolume > 0.85 ? Defaults.accentText : audioCard.fgColor)
                            }
                        }

                        MouseArea {
                            id: sourceSliderMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor

                            function updateFromMouse(mouseX) {
                                let ratio = Math.max(0.0, Math.min(1.0, mouseX / sourceSliderTrack.width));
                                audioCard.setSourceVolume(ratio);
                            }

                            onPressed: mouse => {
                                audioCard.isDraggingSource = true;
                                updateFromMouse(mouse.x);
                            }
                            onPositionChanged: mouse => {
                                if (pressed) {
                                    updateFromMouse(mouse.x);
                                }
                            }
                            onReleased: {
                                audioCard.isDraggingSource = false;
                            }
                            onWheel: wheel => {
                                if (wheel.angleDelta.y > 0) {
                                    audioCard.stepSourceVolume(0.05);
                                } else if (wheel.angleDelta.y < 0) {
                                    audioCard.stepSourceVolume(-0.05);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
