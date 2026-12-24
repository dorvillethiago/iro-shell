pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../island"

// The island on the lock screen. At rest it is the desktop's own, in the same place and size, so
// it seems to stay while the windows fade; locked it grows to hold the time, what plays and who
// sent notifications, and typing turns it into the password's.
Item {
    id: lockIsland
    required property var themeData
    required property var auth
    property var info: null             // LockInfo; the covers show only the resting island
    property string stage: "rest"       // "rest", "locked" or "typing"
    property bool roomy: true           // wide enough for what plays and notifications
    property string time: ""
    property string half: ""
    property string date: ""
    property date today
    readonly property alias shape: shape    // for the tests

    // As in Settings > Island
    readonly property string edge: UserSettings.values.island_edge ?? "top"
    readonly property bool notch: (UserSettings.values.island_shape ?? "notch") === "notch"
    readonly property int cornerR: themeData.container_radius ?? 16

    CardShadow {
        target: shape.body
    }
    IslandShape {
        id: shape
        // At rest, IslandWindow's numbers (case_shell compares the two)
        readonly property bool atRest: lockIsland.stage === "rest"
        readonly property Item current: atRest ? rest : lockIsland.stage === "typing" ? typing : face
        edge: lockIsland.edge
        notch: lockIsland.notch && atRest
        margin: Math.round(Defaults.windowGaps * 0.6)
        radius: lockIsland.cornerR === 0 ? 0 : Math.max(10, Math.min(28, lockIsland.cornerR + 6))
        color: lockIsland.themeData.background ?? Defaults.background
        borderColor: lockIsland.themeData.border ?? Defaults.border
        contentWidth: current.implicitWidth
        contentHeight: atRest ? 20 : current.implicitHeight
        padding: atRest ? 14 : 24
        verticalPadding: atRest ? 7 : 24
        centerX: width / 2
        resting: atRest
        page: atRest ? "" : lockIsland.stage

        // Each keeps its own distance to the screen's edge while another has another height
        function standing(view: Item): real {
            return edge === "bottom" ? view.parent.height - view.height : 0;
        }

        Item {
            id: rest
            anchors.horizontalCenter: parent.horizontalCenter
            y: shape.standing(this)
            implicitWidth: restTime.implicitWidth
            width: implicitWidth
            height: 20
            opacity: restIn.k
            scale: 0.96 + 0.04 * restIn.k
            visible: opacity > 0.01
            Stagger { id: restIn; shown: shape.atRest; delay: 200 }
            RestTime {
                id: restTime
                anchors.centerIn: parent
                theme: lockIsland.themeData
            }
        }
        LockFace {
            id: face
            anchors.horizontalCenter: parent.horizontalCenter
            y: shape.standing(this)
            active: lockIsland.stage === "locked"
            theme: lockIsland.themeData
            time: lockIsland.time
            half: lockIsland.half
            today: lockIsland.today
            player: lockIsland.roomy ? lockIsland.info?.player ?? null : null
            notices: lockIsland.roomy ? lockIsland.info?.notices ?? [] : []
        }
        LockTyping {
            id: typing
            anchors.horizontalCenter: parent.horizontalCenter
            y: shape.standing(this)
            active: lockIsland.stage === "typing"
            theme: lockIsland.themeData
            auth: lockIsland.auth
            capsLock: lockIsland.info?.capsLock ?? false
            time: lockIsland.time + (lockIsland.half !== "" ? " " + lockIsland.half : "")
            date: lockIsland.date
        }
    }
}
