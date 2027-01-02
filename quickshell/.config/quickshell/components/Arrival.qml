import QtQuick

// A page's arrival: one clock that starts as the page shows, from which each of its parts reads
// how far in it is. A part made while it runs (a list's row) is on time too, and nothing runs once
// all are there.
//     Arrival { id: arrival; shown: page.active; lead: 70 }
//     Text { opacity: arrival.at(40, 210) }      // from 40 ms on, over 210 ms
// Leaving, the parts stay as they are: the page fades as a whole.
Item {
    id: arrival
    visible: false
    property bool shown: false
    property int lead: 0            // ms before the first part, read as it starts
    property int led: lead          // the one it started with
    readonly property int length: 640
    property real t: length         // ms since the first part's start

    function at(start: real, duration: real): real {
        const u = 1 - Math.max(0, Math.min(1, (t - start) / duration));
        return 1 - u * u * u * u;
    }
    // The same, a little too far first
    function spring(start: real, duration: real): real {
        const u = Math.max(0, Math.min(1, (t - start) / duration)) - 1;
        return 1 + 2.4 * u * u * u + 1.4 * u * u;
    }

    onShownChanged: {
        clock.stop();
        if (shown)
            run(lead);
    }
    // Once more, at once: what the page holds has changed for something else
    function again(): void {
        clock.stop();
        run(0);
    }
    function run(wait: int): void {
        led = wait;
        t = -led;
        clock.from = -led;
        clock.start();
    }
    NumberAnimation {
        id: clock
        target: arrival
        property: "t"
        to: arrival.length
        duration: (arrival.length + arrival.led) * Motion.speedFactor
    }
}
