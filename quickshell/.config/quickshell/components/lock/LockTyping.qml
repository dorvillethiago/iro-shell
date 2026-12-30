import QtQuick
import ".."

// The island while the password is typed: the time and the date, small, over the field.
Item {
    id: view
    required property var auth
    property bool active: false
    property bool capsLock: false
    property var theme: ({})
    property string time: ""
    property string half: ""         // AM or PM; "" with the 24-hour clock
    property string date: ""

    implicitWidth: 340
    implicitHeight: 34 + 16 + field.height
    width: implicitWidth
    height: implicitHeight
    enabled: active

    // It leaves as a whole; the time arrives first, then the field
    opacity: active ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity {
        id: fade
        NumberAnimation { duration: fade.targetValue === 0 ? Motion.durInstant : 0; easing.type: Motion.easeExit }
    }
    Arrival { id: arrival; shown: view.active; lead: 80 }

    Text {
        id: clock
        height: 34
        verticalAlignment: Text.AlignVCenter
        opacity: arrival.at(0, 210)
        transform: Translate { y: 6 * (1 - arrival.at(0, 210)) }
        text: view.time
        textFormat: Text.PlainText
        color: view.theme.foreground ?? Defaults.foreground
        font.family: Type.sans
        font.pixelSize: 30
        font.weight: Type.strong
        font.features: { "tnum": 1 }
        // As beside the island's other clocks: small and quiet
        Text {
            objectName: "typingHalf"
            anchors.left: parent.right
            anchors.leftMargin: 6
            anchors.baseline: parent.baseline
            visible: text !== ""
            text: view.half
            textFormat: Text.PlainText
            color: view.theme.foreground_muted ?? Defaults.foregroundMuted
            font.family: Type.sans
            font.pixelSize: Type.heading
        }
    }
    Text {
        anchors.right: parent.right
        anchors.baseline: clock.baseline
        opacity: arrival.at(30, 210)
        transform: Translate { y: 6 * (1 - arrival.at(30, 210)) }
        text: view.date
        textFormat: Text.PlainText
        color: view.theme.foreground_muted ?? Defaults.foregroundMuted
        font.family: Type.sans
        font.pixelSize: Type.heading
    }
    PasswordField {
        id: field
        anchors.bottom: parent.bottom
        width: parent.width
        opacity: arrival.at(60, 210)
        themeData: view.theme
        auth: view.auth
        capsLock: view.capsLock
    }
}
