pragma ComponentBehavior: Bound

import QtQuick
import ".."

// The password as dots. They stay inside however many there are: the newest is always in
// view and older ones fade out on the left.
Rectangle {
    id: field
    required property var themeData
    required property var auth    // LockAuth, or anything with its password, message, checking and failed() (and passed)
    property bool capsLock: false
    readonly property color accent: themeData.accent ?? Defaults.accent
    readonly property color urgent: themeData.urgent ?? Defaults.urgent
    readonly property color fg: themeData.foreground ?? Defaults.foreground
    readonly property bool square: (themeData.border_radius ?? 16) === 0
    readonly property bool passed: auth.passed ?? false     // its dots stay while it leaves
    readonly property bool wrong: auth.message !== "" && !auth.checking
    readonly property int pitch: 16    // from one dot to the next

    width: 340
    height: 52
    radius: square ? 0 : Math.min(16, themeData.container_radius ?? 16)
    color: Qt.rgba(0, 0, 0, 0.42)
    border.width: 1
    border.color: wrong ? urgent : Qt.alpha(fg, 0.16)
    Behavior on border.color { ColorAnimation { duration: Motion.durNormal } }
    transform: Translate { id: shake }

    function countDots(): void {
        if (passed) return;
        while (dots.count > auth.password.length) dots.remove(dots.count - 1);
        while (dots.count < auth.password.length) dots.append({});
    }
    Component.onCompleted: countDots()
    Connections {
        target: field.auth
        function onPasswordChanged(): void { field.countDots(); }
        function onFailed(): void { shaking.restart(); }
    }
    ListModel { id: dots }

    Text {
        id: mark
        anchors.left: parent.left
        anchors.leftMargin: 18
        anchors.verticalCenter: parent.verticalCenter
        width: 18
        horizontalAlignment: Text.AlignHCenter
        text: field.auth.checking ? "󰑐" : field.wrong ? "󰀦" : "󰌾"
        color: field.wrong ? field.urgent : field.accent
        font.family: Type.glyphs
        font.pixelSize: 16
        Behavior on color { ColorAnimation { duration: Motion.durNormal } }
        RotationAnimation on rotation {
            running: field.auth.checking && Motion.speedFactor > 0
            from: 0
            to: 360
            duration: 900
            loops: Animation.Infinite
            onRunningChanged: if (!running) mark.rotation = 0
        }
    }

    Text {
        anchors.left: mark.right
        anchors.leftMargin: 14
        anchors.right: parent.right
        anchors.rightMargin: 18
        anchors.verticalCenter: parent.verticalCenter
        visible: field.auth.password === "" && !field.passed
        text: field.auth.message !== "" ? field.auth.message : "Password"
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: field.wrong ? field.urgent : Qt.alpha(field.fg, 0.5)
        font.family: Type.sans
        font.pixelSize: 14
    }

    Text {
        anchors.right: parent.right
        anchors.rightMargin: 18
        anchors.verticalCenter: parent.verticalCenter
        visible: field.capsLock
        text: "󰪛"
        color: field.accent
        font.family: Type.glyphs
        font.pixelSize: 18
    }

    Item {
        id: lane
        anchors.left: mark.right
        anchors.leftMargin: 14
        anchors.right: parent.right
        anchors.rightMargin: field.capsLock ? 48 : 18
        height: parent.height
        clip: true

        Item {
            id: strip
            height: parent.height
            width: dots.count * field.pitch
            x: Math.min(0, lane.width - width)
            opacity: field.auth.checking ? 0.5 : 1
            Behavior on x { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeEmphasized } }
            Behavior on opacity { NumberAnimation { duration: Motion.durNormal } }

            Repeater {
                model: dots
                Rectangle {
                    id: dot
                    required property int index
                    readonly property real place: x + strip.x    // in the lane
                    x: index * field.pitch + 4
                    anchors.verticalCenter: parent.verticalCenter
                    width: 8
                    height: 8
                    radius: field.square ? 0 : 4
                    color: field.fg
                    opacity: strip.x < 0 ? Math.max(0, Math.min(1, place / 56)) : 1
                    scale: 0
                    Component.onCompleted: scale = 1
                    Behavior on scale { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeSpring; easing.overshoot: Motion.overshootBounce } }
                }
            }
        }
    }

    SequentialAnimation {
        id: shaking
        NumberAnimation { target: shake; property: "x"; to: -10; duration: Motion.durInstant * 0.7 }
        NumberAnimation { target: shake; property: "x"; to: 8; duration: Motion.durInstant }
        NumberAnimation { target: shake; property: "x"; to: -4; duration: Motion.durInstant }
        NumberAnimation { target: shake; property: "x"; to: 0; duration: Motion.durInstant }
    }
}
