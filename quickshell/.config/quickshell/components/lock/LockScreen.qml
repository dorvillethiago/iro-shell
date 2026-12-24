pragma ComponentBehavior: Bound

import QtQuick
import ".."

// What one monitor shows while locked: the wallpaper and the island, nothing of the desktop. The
// island comes as the desktop left it, at rest, and grows to hold the time; typing blurs the
// wallpaper and turns the island into the password's. Unlocked, it goes home to rest first.
Item {
    id: screen
    required property var themeData
    required property LockAuth auth
    required property var info
    property url wallpaper
    property url original
    property url blurred
    property bool leaving: false
    property bool shown: false
    readonly property bool asking: auth.password !== "" || auth.checking || auth.message !== ""
    property string hour: ""
    property string minute: ""
    property string half: ""
    property string date: ""
    property date today             // changes with the day, not every second
    readonly property bool roomy: width >= 800 && height >= 400     // for what plays and notifications
    readonly property alias island: island      // for the tests

    Component.onCompleted: input.forceActiveFocus()
    // Its first frame is the cover's last, with the island at rest; it grows from there
    Connections {
        target: screen.Window.window
        enabled: !screen.shown
        ignoreUnknownSignals: true
        function onFrameSwapped(): void { screen.shown = true; }
    }
    Timer {
        interval: 250
        running: !screen.shown
        onTriggered: screen.shown = true
    }

    function tick(now): void {
        const h = now.getHours();
        hour = String(UserSettings.clock24 ? h : h % 12 || 12).padStart(2, "0");
        minute = Qt.formatDateTime(now, "mm");
        half = UserSettings.clock24 ? "" : h < 12 ? "AM" : "PM";
        date = Qt.formatDateTime(now, "dddd, d MMMM");
        if (today.toDateString() !== now.toDateString())
            today = now;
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

    LockScene {
        anchors.fill: parent
        themeData: screen.themeData
        wallpaper: screen.wallpaper
        original: screen.original
        blurred: screen.blurred
        asking: screen.asking
    }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.ArrowCursor
        onPressed: input.forceActiveFocus()
    }

    LockIsland {
        id: island
        anchors.fill: parent
        themeData: screen.themeData
        auth: screen.auth
        info: screen.info
        roomy: screen.roomy
        stage: !screen.shown || screen.leaving ? "rest" : screen.asking ? "typing" : "locked"
        time: screen.hour + ":" + screen.minute
        half: screen.half
        date: screen.date
        today: screen.today
    }

    LockInput {
        id: input
        auth: screen.auth
    }
}
