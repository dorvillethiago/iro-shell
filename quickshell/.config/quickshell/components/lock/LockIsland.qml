pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../island"

// The island on the lock screen: the time, what plays and who sent notifications, or the
// password's while one is typed. It comes in whole from the screen's edge and leaves into it, as
// the desktop's does around a full-screen window.
Item {
    id: lockIsland
    required property var themeData
    required property var auth
    required property var info          // LockInfo
    property bool here: false           // on the screen, or on its way
    property bool asking: false         // the password, else the time
    property bool roomy: true           // wide enough for what plays and notifications
    property string time: ""
    property string half: ""
    property string date: ""
    property date today
    readonly property alias shape: shape    // for the tests

    // As in Settings > Island
    readonly property string edge: UserSettings.values.island_edge ?? "top"
    readonly property int cornerR: themeData.container_radius ?? 16

    property real come: here ? 1 : 0
    Behavior on come {
        id: coming
        NumberAnimation {
            readonly property bool inward: coming.targetValue === 1
            duration: inward ? Motion.durSlow + 100 : Motion.durNormal
            easing.type: inward ? Motion.easeSpring : Motion.easeStandard
            easing.overshoot: Motion.overshootReturn
        }
    }
    opacity: Math.min(1, come)
    visible: come > 0.001
    enabled: here
    transform: Translate { y: (lockIsland.edge === "top" ? -34 : 34) * (1 - lockIsland.come) }

    CardShadow {
        target: shape.body
    }
    IslandShape {
        id: shape
        readonly property Item current: lockIsland.asking ? typing : face
        edge: lockIsland.edge
        notch: false
        margin: Math.round(Defaults.windowGaps * 0.6)
        radius: lockIsland.cornerR === 0 ? 0 : Math.max(10, Math.min(28, lockIsland.cornerR + 6))
        color: lockIsland.themeData.background ?? Defaults.background
        borderColor: lockIsland.themeData.border ?? Defaults.border
        litTheme: lockIsland.themeData      // the desktop island's light
        fading: lockIsland.opacity < 1
        contentWidth: current.implicitWidth
        contentHeight: current.implicitHeight
        padding: 24
        verticalPadding: 24
        centerX: width / 2
        page: lockIsland.asking ? "typing" : "locked"

        // Each keeps its own distance to the screen's edge while another has another height
        function standing(view: Item): real {
            return edge === "bottom" ? view.parent.height - view.height : 0;
        }

        LockFace {
            id: face
            anchors.horizontalCenter: parent.horizontalCenter
            y: shape.standing(this)
            active: !lockIsland.asking
            theme: lockIsland.themeData
            time: lockIsland.time
            half: lockIsland.half
            today: lockIsland.today
            player: lockIsland.roomy ? lockIsland.info.player : null
            notices: lockIsland.roomy ? lockIsland.info.notices : []
        }
        LockTyping {
            id: typing
            anchors.horizontalCenter: parent.horizontalCenter
            y: shape.standing(this)
            active: lockIsland.asking
            theme: lockIsland.themeData
            auth: lockIsland.auth
            capsLock: lockIsland.info.capsLock
            time: lockIsland.time
            half: lockIsland.half
            date: lockIsland.date
        }
    }
}
