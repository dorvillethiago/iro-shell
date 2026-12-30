pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

// One audio analyzer for the whole shell, however many screens show the line. It runs only
// while something plays into the default output, so when all is quiet nothing listens and
// the output may sleep; and not on a laptop's battery, where the line doesn't show.
Singleton {
    id: spectrum

    property real bass: 0                  // raw strength, 30-150 Hz; the reader scales it
    property real mids: 0                  // raw strength, 150-2000 Hz
    property real snare: 0                 // raw strength, 1800-5000 Hz: where a snare cracks
    readonly property bool running: proc.running
    property int restartDelay: 1000        // ms; doubles while the analyzer keeps failing

    readonly property PwNode sink: Pipewire.defaultAudioSink
    // A stream that plays has an active link into the output; a paused one sits at init. Iro's
    // own sounds don't count.
    property bool playing: heard(links.linkGroups, sink)
    function heard(groups: var, output: var): bool {
        return groups.some(g => g.target?.id === output?.id && g.state === PwLinkState.Active && g.source?.name !== Sounds.nodeName);
    }
    readonly property bool wanted: playing && !BatteryState.onBattery

    PwNodeLinkTracker {
        id: links
        node: spectrum.sink
    }
    // Without this the link states stay at "unlinked".
    PwObjectTracker {
        objects: spectrum.sink ? [spectrum.sink, ...links.linkGroups] : []
    }

    onWantedChanged: {
        restartTimer.stop();
        if (wanted) {
            restartDelay = 1000;
            proc.running = true;
        } else {
            proc.running = false;
            quiet();
        }
    }
    Component.onCompleted: if (wanted) proc.running = true

    function quiet(): void {
        bass = 0;
        mids = 0;
        snare = 0;
    }

    Process {
        id: proc
        command: ["python3", Quickshell.env("HOME") + "/dotfiles/quickshell/.config/quickshell/scripts/audio-spectrum.py"]
        stdout: SplitParser {
            onRead: line => {
                const parts = line.trim().split(" ");
                if (parts.length < 3) return;
                spectrum.restartDelay = 1000;
                spectrum.bass = parseFloat(parts[0]) || 0;
                spectrum.mids = parseFloat(parts[1]) || 0;
                spectrum.snare = parseFloat(parts[2]) || 0;
            }
        }
        // The analyzer exits if the audio server goes away, so start it again while sound plays.
        onExited: {
            spectrum.quiet();
            if (!spectrum.wanted) return;
            restartTimer.interval = spectrum.restartDelay;
            spectrum.restartDelay = Math.min(spectrum.restartDelay * 2, 30000);
            restartTimer.start();
        }
    }

    Timer {
        id: restartTimer
        onTriggered: if (spectrum.wanted) proc.running = true
    }
}
