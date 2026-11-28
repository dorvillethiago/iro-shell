import QtQuick
import Quickshell.Io
import "."

Item {
    id: wsRoot

    required property string screenName
    property color accentColor: root.themeData.accent ?? "#e0e0e0"
    property color urgentColor: root.themeData.urgent ?? "#e06c75"
    property color mutedColor: root.themeData.foreground_muted ?? "#777777"
    property color inactiveColor: "#383838"
    property color surfaceColor: (typeof root !== "undefined" && root.themeData) ? (root.themeData.surface_variant ?? "#222222") : "#222222"
    property color borderColor: (typeof root !== "undefined" && root.themeData) ? (root.themeData.border ?? "#2a2a2a") : "#2a2a2a"
    property int cornerRadius: (typeof root !== "undefined" && root.themeData) ? (root.themeData.container_radius ?? 16) : 16
    property int capsuleWidth: (typeof root !== "undefined" && root.themeData) ? Math.max(36, (root.themeData.sidebar_width ?? 50) - 8) : 42
    property int verticalPad: 12
    property int themeRadius: cornerRadius

    // Motion - dynamically scaled by speedFactor
    property int addDuration: Motion.speedFactor === 0 ? 0 : Math.round(340 * Motion.speedFactor)
    property int removeDuration: Motion.speedFactor === 0 ? 0 : Math.round(240 * Motion.speedFactor)
    property int shiftDuration: Motion.speedFactor === 0 ? 0 : Math.round(260 * Motion.speedFactor)
    property int gap: 10                // space between pills (part of each slot)

    // False until shortly after the first workspace list arrives, so the initial
    // population doesn't animate. (Qt.callLater is too early: delegates are created
    // after it runs, so startup pills would still count as "added".)
    property bool ready: false
    Timer {
        id: readyTimer
        interval: 400
        onTriggered: wsRoot.ready = true
    }

    // Size to content so the sidebar can stack the pills directly under the kanji.
    implicitWidth: capsuleWidth
    implicitHeight: containerCard.height

    ListModel {
        id: wsModel
    }


    // Diff niri's workspace list into the model *in place* (remove / insert / move
    // only what changed) so the ListView can animate pills appearing and dying.
    // Rebuilding the whole model would recreate every delegate and just "pop".
    function syncModel(myWs) {
        const newIds = myWs.map(w => w.id);

        // 1. Drop workspaces that no longer exist (back to front keeps indices valid).
        for (let i = wsModel.count - 1; i >= 0; i--) {
            if (!newIds.includes(wsModel.get(i).wsId))
                wsModel.remove(i);
        }

        // 2. Insert new ones / move reordered ones into place, refresh state.
        for (let i = 0; i < myWs.length; i++) {
            const w = myWs[i];
            const data = {
                wsId: w.id,
                wsIdx: w.idx,
                isActive: w.is_active,
                isUrgent: w.is_urgent || false
            };
            let cur = -1;
            for (let j = i; j < wsModel.count; j++) {
                if (wsModel.get(j).wsId === w.id) {
                    cur = j;
                    break;
                }
            }
            if (cur === -1) {
                wsModel.insert(i, data);
            } else {
                if (cur !== i)
                    wsModel.move(cur, i, 1);
                wsModel.set(i, data);
            }
        }

        if (!ready && !readyTimer.running)
            readyTimer.start();
    }

    // Connect to Niri event-stream for dynamic workspace tracking
    Process {
        id: wsStream
        command: ["niri", "msg", "--json", "event-stream"]
        running: true
        stdout: SplitParser {
            onRead: data => {
                try {
                    let evt = JSON.parse(data);
                    if (evt.WorkspacesChanged) {
                        let myWs = evt.WorkspacesChanged.workspaces.filter(w => w.output === wsRoot.screenName);
                        myWs.sort((a, b) => a.idx - b.idx);
                        wsRoot.syncModel(myWs);
                    } else if (evt.WorkspaceActivated) {
                        let actId = evt.WorkspaceActivated.id;
                        let isMine = false;
                        for (let i = 0; i < wsModel.count; i++) {
                            if (wsModel.get(i).wsId === actId) {
                                isMine = true;
                                break;
                            }
                        }
                        if (isMine) {
                            for (let i = 0; i < wsModel.count; i++) {
                                let active = (wsModel.get(i).wsId === actId);
                                wsModel.setProperty(i, "isActive", active);
                            }
                        }
                    } else if (evt.WorkspaceUrgencyChanged) {
                        let urgId = evt.WorkspaceUrgencyChanged.id;
                        let urgent = evt.WorkspaceUrgencyChanged.urgent;
                        for (let i = 0; i < wsModel.count; i++) {
                            if (wsModel.get(i).wsId === urgId) {
                                wsModel.setProperty(i, "isUrgent", urgent);
                                break;
                            }
                        }
                    }
                } catch (e) {
                    console.warn("Workspaces: bad event:", e);
                }
            }
        }
        // If niri restarts or the stream dies, reconnect; niri replays its state.
        onExited: wsRestartTimer.start()
    }

    Timer {
        id: wsRestartTimer
        interval: 1000
        onTriggered: wsStream.running = true
    }

    Process {
        id: wsSwitcher
        property string targetWs: "1"
        property string targetScreen: wsRoot.screenName
        command: ["sh", "-c", "niri msg action focus-monitor " + targetScreen + " && niri msg action focus-workspace " + targetWs]
    }

    Rectangle {
        id: containerCard
        width: wsRoot.capsuleWidth
        height: wsModel.count > 0 ? Math.max(0, wsList.contentHeight - wsRoot.gap + (wsRoot.verticalPad * 2)) : 0
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        radius: wsRoot.cornerRadius === 0 ? 0 : Math.min(width / 2, wsRoot.cornerRadius)
        color: wsRoot.surfaceColor
        border.width: 1
        border.color: wsRoot.borderColor
        clip: true

        Behavior on color {
            ColorAnimation { duration: Motion.durFast }
        }
        Behavior on border.color {
            ColorAnimation { duration: Motion.durFast }
        }
        Behavior on radius {
            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }
        Behavior on height {
            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }

        ListView {
            id: wsList
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: wsRoot.verticalPad
            // Viewport taller than the content: ListView only instantiates delegates inside
            // its visible area, so a pill appended at the end must already be "in view" to
            // run its appear animation. wsRoot.implicitHeight still reports contentHeight.
            height: Math.max(contentHeight, 2000)
            spacing: 0                      // the gap lives inside each slot so it can animate
            interactive: false
            model: wsModel

        // Reordered workspaces slide to their new position.
        move: Transition {
            NumberAnimation { property: "y"; duration: wsRoot.shiftDuration; easing.type: Easing.OutCubic }
        }
        moveDisplaced: Transition {
            NumberAnimation { property: "y"; duration: wsRoot.shiftDuration; easing.type: Easing.OutCubic }
        }

        // Each pill owns its *slot* (pill + gap). Appearing/dying animates `appear`
        // 0 <-> 1, which scales the slot height, so the space opens/closes smoothly and
        // everything below glides instead of jumping (matters when a workspace in the
        // middle dies); the dot scales and fades with it.
        delegate: Item {
            id: wsItem
            required property int wsId
            required property int wsIdx
            required property bool isActive
            required property bool isUrgent

            property real appear: 1

            width: ListView.view.width
            height: Math.max(0, (pill.height + wsRoot.gap) * appear)

            ListView.onAdd: {
                if (!wsRoot.ready) return;   // initial population: no animation
                appear = 0;
                appearAnim.start();
            }
            ListView.onRemove: {
                appearAnim.stop();
                ListView.delayRemove = true;  // keep the delegate alive while it collapses
                disappearAnim.start();
            }

            NumberAnimation {
                id: appearAnim
                target: wsItem
                property: "appear"
                to: 1
                duration: wsRoot.addDuration
                easing.type: Easing.OutBack
                easing.overshoot: 1.3
            }

            SequentialAnimation {
                id: disappearAnim
                NumberAnimation {
                    target: wsItem
                    property: "appear"
                    to: 0
                    duration: wsRoot.removeDuration
                    easing.type: Easing.InOutCubic
                }
                PropertyAction { target: wsItem; property: "ListView.delayRemove"; value: false }
            }

            Rectangle {
                id: pill
                width: 9
                height: wsItem.isActive ? 28 : 10
                radius: wsRoot.themeRadius === 0 ? 0 : 5
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                scale: Math.max(0, wsItem.appear)
                opacity: Math.max(0, Math.min(1, wsItem.appear * 1.5))
                color: wsItem.isUrgent ? wsRoot.urgentColor : (wsItem.isActive ? wsRoot.accentColor : (wsMouseArea.containsMouse ? wsRoot.mutedColor : wsRoot.inactiveColor))

                Behavior on height {
                    NumberAnimation {
                        duration: Motion.durNormal
                        easing.type: Motion.easeStandard
                    }
                }

                Behavior on radius {
                    NumberAnimation {
                        duration: Motion.durNormal
                        easing.type: Motion.easeStandard
                    }
                }

                Behavior on color {
                    ColorAnimation {
                        duration: Motion.durFast
                        easing.type: Motion.easeSnappy
                    }
                }
            }

            MouseArea {
                id: wsMouseArea
                width: 28
                height: pill.height
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    wsSwitcher.targetWs = String(wsItem.wsIdx);
                    wsSwitcher.targetScreen = wsRoot.screenName;
                    wsSwitcher.running = false;
                    wsSwitcher.running = true;
                }
            }
        }
    }
}
}
