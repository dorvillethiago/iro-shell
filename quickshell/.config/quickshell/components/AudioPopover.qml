import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import "."
import "audio"

// Glassmorphic Audio Popovers (3 Modular Stacked Panels: Volume, Output, Input)
// Complete system volume management, sink/device switching, and microphone control
Item {
    id: audioCard

    signal requestClose()
    property alias cardItem: card
    property alias volCard: volPanel
    property alias outCard: outPanel
    property alias inCard: inPanel

    property color bgColor: Defaults.popoverBackground
    property real bgOpacity: 0.92
    property string glassSource: ""
    property color borderColor: Defaults.border
    property color fgColor: Defaults.foreground
    property color mutedColor: Defaults.foregroundMuted
    property color accentColor: Defaults.accent
    property color supportColor: accentColor   // the levels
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

    // Without a microphone its panel is hidden, and with it the switch to turn this off.
    onSourceChanged: if (!source) MicMonitor.turnOff()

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

    function setSinkVolume(val): void {
        let clamped = Math.max(0.0, Math.min(UserSettings.volumeLimit, val));
        if (sink && sink.audio) {
            sink.audio.volume = clamped;
        }
        setVolProc.exec(clamped);
    }

    function stepSinkVolume(delta): void {
        const next = UserSettings.stepVolume(sinkVolume, delta);
        if (next !== sinkVolume) setSinkVolume(next);
    }

    // Turning it off brings a louder volume back to 100%.
    function toggleVolumeBoost(): void {
        UserSettings.set("volume_boost", !UserSettings.volumeBoost);
        if (UserSettings.ready && !UserSettings.volumeBoost && sinkVolume > 1) setSinkVolume(1);
    }

    function toggleSinkMute(): void {
        // One toggle only: doing both would flip it back.
        if (sink && sink.audio) {
            sink.audio.muted = !sink.audio.muted;
        } else {
            setMuteProc.running = true;
        }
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
        // One toggle only: doing both would flip it back.
        if (source && source.audio) {
            source.audio.muted = !source.audio.muted;
        } else {
            setSourceMuteProc.running = true;
        }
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
            duration: Motion.durFast
            easing.type: Motion.easeStandard
        }

        onFinished: {
            audioCard.visible = false;
        }
    }

    // Main Container holding the 3 separate modular panels
    Item {
        id: card
        x: -8 * (1 - opacity)   // out of the sidebar as it fades in, back as it fades out (as the hub's card)
        width: 320
        height: cardCol.implicitHeight

        CardShadow { target: volPanel; via: cardCol }
        CardShadow { target: outPanel; via: cardCol }
        CardShadow { target: inPanel; via: cardCol }
        WallpaperGlass { target: volPanel; via: cardCol; source: audioCard.glassSource; originX: audioCard.x + card.x; originY: audioCard.y + card.y }
        WallpaperGlass { target: outPanel; via: cardCol; source: audioCard.glassSource; originX: audioCard.x + card.x; originY: audioCard.y + card.y }
        WallpaperGlass { target: inPanel; via: cardCol; source: audioCard.glassSource; originX: audioCard.x + card.x; originY: audioCard.y + card.y }
        Column {
            id: cardCol
            width: parent.width
            spacing: 10

            // ==========================================
            // PANEL 1: MASTER VOLUME & CONTROLS
            // ==========================================
            VolumePanel {
                id: volPanel
                page: audioCard // qmllint disable incompatible-type
                width: parent.width
            }

            // ==========================================
            // PANEL 2: OUTPUT DEVICES SWITCHER
            // ==========================================
            OutputDevicesPanel {
                id: outPanel
                page: audioCard // qmllint disable incompatible-type
                width: parent.width
            }

            // ==========================================
            // PANEL 3: INPUT DEVICE (MICROPHONE)
            // ==========================================
            InputDevicePanel {
                id: inPanel
                page: audioCard // qmllint disable incompatible-type
                width: parent.width
            }
        }
    }
}
