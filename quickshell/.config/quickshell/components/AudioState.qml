pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

// The default output's volume, apart from how it is shown. levelChanged fires when its volume
// or mute changes, whatever changed it (a key, a slider, another app), but not when the
// default output itself is swapped. sink can be set (tests); it follows Pipewire's otherwise.
Singleton {
    id: audio

    property PwNode sink: Pipewire.defaultAudioSink

    PwObjectTracker {
        objects: [audio.sink]
    }

    readonly property bool ready: sink?.audio !== undefined && sink?.audio !== null
    readonly property real volume: sink?.audio?.volume ?? 0
    readonly property bool muted: sink?.audio?.muted ?? false

    signal levelChanged()

    // The output last seen: a change of output is not a change of level
    property var seen: null
    Connections {
        target: audio.sink?.audio ?? null
        function onVolumeChanged(): void {
            audio.changedBy(audio.sink);
        }
        function onMutedChanged(): void {
            audio.changedBy(audio.sink);
        }
    }
    onSinkChanged: seen = sink
    function changedBy(node): void {
        if (node === seen) levelChanged();
        seen = node;
    }

    Process {
        id: fallback
    }

    // Each action changes the output once; wpctl only when Pipewire's node isn't there
    function setVolume(value: real): void {
        const v = Math.max(0, Math.min(UserSettings.volumeLimit, value));
        if (ready) sink.audio.volume = v;
        else run(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", v.toFixed(2)]);
    }
    function step(delta: int): void {
        if (ready) sink.audio.volume = UserSettings.stepVolume(sink.audio.volume, delta);
        else run(["wpctl", "set-volume", "-l", UserSettings.volumeLimit.toFixed(1), "@DEFAULT_AUDIO_SINK@", delta > 0 ? "5%+" : "5%-"]);
    }
    function toggleMute(): void {
        if (ready) sink.audio.muted = !sink.audio.muted;
        else run(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"]);
    }
    function run(command): void {
        fallback.command = command;
        fallback.running = false;
        fallback.running = true;
    }
}
