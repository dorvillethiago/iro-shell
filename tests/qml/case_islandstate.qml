import QtQuick
import Quickshell
import "components/island"

// How long a notification stays in the island (IslandState), without the island itself
ShellRoot {
    id: root
    readonly property var note: ({ kind: "notification", data: { notification: { summary: "Held", body: "", appName: "Test" } } })
    function showing(): bool { return island.moment?.kind === "notification"; }
    function reset(): void {
        island.hovered = false;
        island.endMoment();
    }

    FloatingWindow {
        id: win
        IslandState { id: island }
        MomentView {
            id: moments
            active: island.view === "moment"
            moment: island.moment
            expanded: island.hovered
            timeLeft: island.timeLeft
            counting: island.counting
        }
        Harness {
            id: t
            cases: ({
                "a notification stays while the pointer is on it, and a steady while after it leaves": function () {
                    root.reset();
                    island.present(root.note, 300);
                    island.hovered = true;
                    t.wait(700);
                    t.ok(root.showing(), "it stays past its time under the pointer");
                    island.hovered = false;
                    const left = Date.now();
                    t.wait(() => !root.showing());
                    const after = Date.now() - left;
                    t.ok(after >= 1400 && after < 2500, "it goes a steady while after: " + after + " ms");
                },
                "a pointer passing over a notification doesn't cut its time short": function () {
                    root.reset();
                    island.present(root.note, 2600);
                    island.hovered = true;
                    island.hovered = false;
                    t.wait(2000);
                    t.ok(root.showing(), "it keeps the time it had left");
                    t.wait(() => !root.showing());
                },
                "a notification that comes, or comes back after a level, under the pointer stays": function () {
                    root.reset();
                    island.hovered = true;
                    island.present(root.note, 300);
                    t.wait(600);
                    t.ok(root.showing(), "one that comes under the pointer");
                    island.show("volume", { value: 0.5, muted: false });
                    t.eq(island.moment.kind, "volume", "a level still shows over it");
                    t.wait(root.showing);
                    t.wait(1800);
                    t.ok(root.showing(), "and it comes back to stay");
                    island.hovered = false;
                    t.wait(() => !root.showing());
                },
                "a line under a notification runs down with its time, and hides while the pointer is on it": function () {
                    root.reset();
                    const line = moments.children.find(c => c.objectName === "momentBody").children.find(c => c.objectName === "momentTime");
                    const end = () => line.x + line.width;
                    island.present(root.note, 4000);
                    t.wait(() => line.visible);
                    const full = end();
                    t.ok(island.timeLeft > 0.9 && Math.abs(full - (moments.implicitWidth - 10)) < 0.1 * moments.implicitWidth, "full as it comes");
                    t.wait(1000);
                    t.ok(island.timeLeft > 0.6 && island.timeLeft < 0.8, "a quarter gone after a second: " + island.timeLeft);
                    t.ok(end() < full - 20, "and the line is shorter");
                    island.hovered = true;
                    t.wait(() => !line.visible);
                    const held = island.timeLeft;
                    t.wait(200);
                    t.eq(island.timeLeft, held, "nothing runs under the pointer");
                    island.endsAt = Date.now();
                    island.hovered = false;
                    t.wait(() => line.visible);
                    t.ok(island.timeLeft > 0.3 && island.timeLeft <= 0.375, "back, with the time it stays: " + island.timeLeft);
                    island.show("volume", { value: 0.5, muted: false });
                    t.wait(() => !line.visible);
                }
            })
        }
    }
}
