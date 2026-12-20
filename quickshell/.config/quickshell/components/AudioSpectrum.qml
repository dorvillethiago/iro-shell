pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

// One audio analyzer for the whole shell, however many screens show the bars. It runs only
// while something plays into the default output, so when all is quiet nothing listens and
// the output may sleep.
Singleton {
    id: spectrum

    property var levels: [0.0, 0.0, 0.0, 0.0]
    property var bars: [0, 0, 0, 0, 0, 0]  // raw loudness, bass to treble; the reader scales it
    property real bass: 0                  // raw strength, 30-150 Hz; the reader scales it
    property real mids: 0                  // raw strength, 150-2000 Hz
    property real snare: 0                 // raw strength, 1800-5000 Hz: where a snare cracks
    // LineDebug: property bool debugView: false   // the island's line debug window (see components/island/LineDebug.qml)
    property bool active: false            // sound was heard within the last 800ms
    readonly property bool running: proc.running
    property int restartDelay: 1000        // ms; doubles while the analyzer keeps failing

    readonly property PwNode sink: Pipewire.defaultAudioSink
    // A stream that plays has an active link into the output; a paused one sits at init.
    property bool playing: links.linkGroups.some(g => g.target?.id === spectrum.sink?.id && g.state === PwLinkState.Active)

    PwNodeLinkTracker {
        id: links
        node: spectrum.sink
    }
    // Without this the link states stay at "unlinked".
    PwObjectTracker {
        objects: spectrum.sink ? [spectrum.sink, ...links.linkGroups] : []
    }

    onPlayingChanged: {
        restartTimer.stop();
        if (playing) {
            restartDelay = 1000;
            proc.running = true;
        } else {
            proc.running = false;
            quiet();
        }
    }
    Component.onCompleted: if (playing) proc.running = true

    function quiet(): void {
        silenceTimer.stop();
        active = false;
        levels = [0.0, 0.0, 0.0, 0.0];
        bars = [0, 0, 0, 0, 0, 0];
        bass = 0;
        mids = 0;
        snare = 0;
    }

    Timer {
        id: silenceTimer
        interval: 800
        onTriggered: spectrum.active = false
    }

    Process {
        id: proc
        command: ["python3", Quickshell.env("HOME") + "/dotfiles/quickshell/.config/quickshell/scripts/audio-spectrum.py"]
        stdout: SplitParser {
            onRead: line => {
                const parts = line.trim().split(" ");
                if (parts.length < 4) return;
                spectrum.restartDelay = 1000;
                const parsed = parts.slice(0, 4).map(p => parseFloat(p) || 0.0);
                spectrum.levels = parsed;
                if (parts.length >= 10)
                    spectrum.bars = parts.slice(4, 10).map(p => parseFloat(p) || 0);
                if (parts.length >= 12) {
                    spectrum.bass = parseFloat(parts[10]) || 0;
                    spectrum.mids = parseFloat(parts[11]) || 0;
                    spectrum.snare = parseFloat(parts[12]) || 0;
                }
                if (parsed.some(v => v > 0.03)) {
                    spectrum.active = true;
                    silenceTimer.stop();
                } else if (spectrum.active && !silenceTimer.running) {
                    silenceTimer.start();
                }
            }
        }
        // The analyzer exits if the audio server goes away, so start it again while sound plays.
        onExited: {
            spectrum.quiet();
            if (!spectrum.playing) return;
            restartTimer.interval = spectrum.restartDelay;
            spectrum.restartDelay = Math.min(spectrum.restartDelay * 2, 30000);
            restartTimer.start();
        }
    }

    Timer {
        id: restartTimer
        onTriggered: if (spectrum.playing) proc.running = true
    }
}
