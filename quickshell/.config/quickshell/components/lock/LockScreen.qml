pragma ComponentBehavior: Bound

import QtQuick
import ".."

// What one monitor shows while locked: the desktop's own frame, closed. The wallpaper is sharp
// and the clock sits in the corner; typing blurs the one and lifts the other for the password.
Item {
    id: screen
    required property var themeData
    required property LockAuth auth
    required property var info
    property url wallpaper
    property url blurred
    property bool leaving: false
    property bool shown: false
    readonly property color accent: themeData.accent ?? Defaults.accent
    readonly property color fg: themeData.foreground ?? Defaults.foreground
    readonly property bool asking: auth.password !== "" || auth.checking || auth.message !== ""
    property string hour: ""
    property string minute: ""
    property string half: ""
    property string date: ""
    property var today: new Date()     // changes once a day
    readonly property bool roomy: width >= 1100 && height >= 620    // for the right side

    // The desktop's geometry, so the frame doesn't move when the screen locks.
    readonly property int pad: themeData.outer_padding ?? 14
    readonly property int side: themeData.sidebar_width ?? 50
    readonly property int inset: Math.round(Math.max(36, Math.min(72, height * 0.06)))
    readonly property int digits: Math.round(Math.max(96, Math.min(240, height * 0.19)))

    Component.onCompleted: {
        shown = true;
        input.forceActiveFocus();
    }

    function tick(now): void {
        const h = now.getHours();
        hour = String(UserSettings.clock24 ? h : h % 12 || 12).padStart(2, "0");
        minute = Qt.formatDateTime(now, "mm");
        half = UserSettings.clock24 ? "" : h < 12 ? "AM" : "PM";
        date = Qt.formatDateTime(now, "dddd, d MMMM");
        if (now.toDateString() !== today.toDateString()) today = now;
    }
    Connections {
        target: UserSettings
        function onClock24Changed(): void { screen.tick(new Date()); }
    }
    Timer {
        interval: 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: screen.tick(new Date())
    }
    // An unfinished password or an old message doesn't stay on screen.
    Timer {
        interval: 15000
        running: screen.asking && !screen.auth.checking
        onTriggered: screen.auth.forget()
        readonly property string typed: screen.auth.password + screen.auth.message
        onTypedChanged: if (running) restart()
    }

    FontLoader {
        id: cjkFont
        source: "file:///usr/share/fonts/google-noto-sans-cjk-vf-fonts/NotoSansCJK-VF.ttc"
    }

    Rectangle {
        anchors.fill: parent
        color: screen.themeData.surface ?? Defaults.surface
    }
    Image {
        anchors.fill: parent
        source: screen.blurred
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }
    Image {
        id: sharp
        anchors.fill: parent
        source: screen.wallpaper
        // Large pictures are read at the size they are shown.
        sourceSize.width: screen.width
        sourceSize.height: screen.height
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        opacity: status === Image.Ready && !screen.asking ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.durSlow; easing.type: Motion.easeInOut } }
    }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.ArrowCursor
        onPressed: input.forceActiveFocus()
    }
    // Keeps the corners readable on any picture
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, screen.asking ? 0.32 : 0.10)
        Behavior on color { ColorAnimation { duration: Motion.durSlow } }
    }
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: parent.height * 0.65
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0) }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.72) }
        }
    }

    Column {
        id: corner
        x: screen.side + screen.pad + screen.inset
        anchors.bottom: parent.bottom
        anchors.bottomMargin: screen.pad + screen.inset + (screen.shown && !screen.leaving ? 0 : -24)
        opacity: screen.shown && !screen.leaving ? 1 : 0
        Behavior on anchors.bottomMargin { NumberAnimation { duration: Motion.durSlow; easing.type: Motion.easeEmphasized } }
        Behavior on opacity { NumberAnimation { duration: Motion.durSlow; easing.type: Motion.easeStandard } }

        component Digits: Text {
            font.family: Type.mono
            font.pixelSize: screen.digits
            font.weight: Font.ExtraBold
            font.letterSpacing: -screen.digits * 0.05
            lineHeight: 0.82
            leftPadding: -screen.digits * 0.075   // the digits have air around them; this lines them up
        }
        Digits {
            text: screen.hour
            color: screen.fg
            height: Math.round(screen.digits * 0.82)
        }
        Row {
            height: Math.round(screen.digits * 0.98)
            spacing: 14
            Digits {
                id: minutes
                text: screen.minute
                color: screen.accent
            }
            Text {
                anchors.baseline: minutes.baseline
                visible: text !== ""
                text: screen.half
                color: Qt.alpha(screen.fg, 0.7)
                font.family: Type.mono
                font.pixelSize: 22
                font.bold: true
            }
        }
        Text {
            topPadding: 24
            text: screen.date
            color: Qt.alpha(screen.fg, 0.85)
            font.family: Type.sans
            font.pixelSize: 20
            font.weight: Font.Medium
        }

        // Room for the password, made when it is needed
        Item {
            width: field.width
            height: screen.asking ? field.height + 28 : 0
            opacity: screen.asking ? 1 : 0
            Behavior on height { NumberAnimation { duration: Motion.durSlow; easing.type: Motion.easeEmphasized } }
            Behavior on opacity { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }

            PasswordField {
                id: field
                themeData: screen.themeData
                auth: screen.auth
                capsLock: screen.info.capsLock
                anchors.bottom: parent.bottom
            }
        }
    }

    // The other corner: notifications over what is playing. Typing a password puts it aside.
    Column {
        id: aside
        readonly property bool shown: screen.shown && !screen.leaving && !screen.asking
        visible: screen.roomy && opacity > 0.001
        enabled: shown
        anchors.right: parent.right
        anchors.rightMargin: screen.pad + screen.inset
        anchors.bottom: parent.bottom
        anchors.bottomMargin: screen.pad + screen.inset + (shown ? 0 : -24)
        spacing: 28
        opacity: shown ? 1 : 0
        Behavior on anchors.bottomMargin { NumberAnimation { duration: Motion.durSlow; easing.type: Motion.easeEmphasized } }
        Behavior on opacity { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }

        LockNotices {
            anchors.right: parent.right
            visible: list.length > 0
            themeData: screen.themeData
            list: screen.info.notices
        }
        LockMedia {
            anchors.right: parent.right
            visible: player !== null
            themeData: screen.themeData
            player: screen.info.player
            maxWidth: Math.min(620, screen.width * 0.42)
        }
    }

    // The desktop's frame
    ChassisCutout {
        cutoutX: screen.side + screen.pad
        cutoutY: screen.pad
        cutoutW: screen.width - screen.side - 2 * screen.pad
        cutoutH: screen.height - 2 * screen.pad
        cornerR: screen.themeData.container_radius ?? 16
        chassisBg: screen.themeData.background ?? Defaults.background
    }
    LockRail {
        width: screen.side + screen.pad
        height: parent.height
        themeData: screen.themeData
        info: screen.info
        today: screen.today
        kanjiFont: cjkFont.name
        leaving: screen.leaving
    }

    // Never shown, so the password can't be selected or read from the screen.
    TextInput {
        id: input
        width: 1
        height: 1
        opacity: 0
        font.family: Type.sans
        echoMode: TextInput.NoEcho
        maximumLength: 512
        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
        text: screen.auth.password
        readOnly: screen.auth.checking
        onTextEdited: screen.auth.password = text
        onAccepted: screen.auth.submit()
        Keys.onEscapePressed: if (!screen.auth.checking) screen.auth.forget()
        onActiveFocusChanged: if (!activeFocus) forceActiveFocus()
    }
}
