pragma Singleton
import QtQuick
import Quickshell
import ".."

// As another page of Settings comes, its sections arrive from the top down, by this one clock:
// each reads its own time from where it stands on the page (SettingsSection).
Singleton {
    id: clock
    property real top: 0            // where the page starts, in the window
    signal started()
    function start(from: real): void {
        top = from;
        arrival.shown = false;
        arrival.shown = true;
        started();
    }
    function at(place: real): real { return arrival.at(place, 210); }
    Arrival { id: arrival }
}
