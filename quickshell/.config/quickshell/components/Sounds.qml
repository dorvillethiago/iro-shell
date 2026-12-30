pragma Singleton

import QtQuick
import Quickshell

// Plays Iro's own sounds (sounds/NAME.flac), unless they are turned off in General. What they
// are played for is in SoundMoments.qml; the lock screen, a process of its own, plays one too,
// so nothing here may load the shell's services.
Singleton {
    id: sounds

    // Its stream's name, by which the visualizer leaves it out (AudioSpectrum)
    readonly property string nodeName: "iro-sound"
    readonly property bool on: UserSettings.values.sound_effects ?? true

    // Starts and forgets: nothing waits for a sound, and without pw-play there is just none
    function play(name: string): void {
        if (!on) return;
        Quickshell.execDetached(["pw-play", "--media-role", "Notification",
            "-P", "{ node.name=" + nodeName + " node.description=\"Iro\" state.restore-props=false }",
            file(name)]);
    }
    function file(name: string): string {
        return Quickshell.shellPath("sounds/" + name + ".flac");
    }
}
