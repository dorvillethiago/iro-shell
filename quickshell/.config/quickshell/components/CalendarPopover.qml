pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "."

Item {
    id: popoverCard

    signal requestClose()
    property alias cardItem: card

    property color bgColor: Defaults.popoverBackground
    property real bgOpacity: 0.92
    property string glassSource: ""
    property color borderColor: Defaults.border
    property color fgColor: Defaults.foreground
    property color mutedColor: Defaults.foregroundMuted
    property color accentColor: Defaults.accent
    property int cornerRadius: 16
    property int internalPadding: 12

    implicitWidth: card.width
    implicitHeight: card.height
    width: implicitWidth
    height: implicitHeight

    readonly property bool animating: openAnim.running || closeAnim.running

    // Date & Time State
    property var now: new Date()
    property int viewYear: now.getFullYear()
    property int viewMonth: now.getMonth()
    property int selectedDay: now.getDate()
    property var daysModel: []

    readonly property var monthNames: [
        "January", "February", "March", "April", "May", "June",
        "July", "August", "September", "October", "November", "December"
    ]
    readonly property bool sundayFirst: UserSettings.values.week_start === "sunday"
    readonly property var weekdayNames: sundayFirst ? ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"] : ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
    onSundayFirstChanged: updateDaysModel()
    readonly property bool isCurrentMonth: (viewYear === now.getFullYear() && viewMonth === now.getMonth())

    Timer {
        interval: 60000
        running: popoverCard.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            popoverCard.now = new Date();
        }
    }

    function getContrastColor(hex): color {
        if (!hex) return Defaults.white;
        let c = Qt.color(hex);
        let lum = 0.299 * c.r + 0.587 * c.g + 0.114 * c.b;
        return lum > 0.55 ? Defaults.accentText : Defaults.white;
    }

    function getWeekNumber(d): int {
        let date = new Date(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()));
        let dayNum = date.getUTCDay() || 7;
        date.setUTCDate(date.getUTCDate() + 4 - dayNum);
        let yearStart = new Date(Date.UTC(date.getUTCFullYear(), 0, 1));
        return Math.ceil((((date - yearStart) / 86400000) + 1) / 7);
    }

    function updateDaysModel(): void {
        let todayYear = now.getFullYear();
        let todayMonth = now.getMonth();
        let todayDate = now.getDate();

        let daysInMonth = new Date(viewYear, viewMonth + 1, 0).getDate();
        let firstDayOfWeek = new Date(viewYear, viewMonth, 1).getDay();
        let offset = sundayFirst ? firstDayOfWeek : (firstDayOfWeek + 6) % 7;
        let daysInPrevMonth = new Date(viewYear, viewMonth, 0).getDate();

        let list = [];

        // Trailing days from previous month
        for (let i = offset - 1; i >= 0; i--) {
            list.push({
                day: daysInPrevMonth - i,
                isCurrentMonth: false,
                isToday: false,
                monthOffset: -1
            });
        }

        // Days in active view month
        for (let d = 1; d <= daysInMonth; d++) {
            let isToday = (viewYear === todayYear && viewMonth === todayMonth && d === todayDate);
            list.push({
                day: d,
                isCurrentMonth: true,
                isToday: isToday,
                monthOffset: 0
            });
        }

        // Leading days for next month to complete 6 weeks (42 slots)
        let remaining = 42 - list.length;
        for (let d = 1; d <= remaining; d++) {
            list.push({
                day: d,
                isCurrentMonth: false,
                isToday: false,
                monthOffset: 1
            });
        }

        popoverCard.daysModel = list;
    }

    function nextMonth(): void {
        monthTransitionAnim.stop();
        if (viewMonth === 11) {
            viewMonth = 0;
            viewYear++;
        } else {
            viewMonth++;
        }
        updateDaysModel();

        if (Motion.speedFactor === 0) {
            daysGrid.x = 0;
            daysGrid.opacity = 1.0;
            monthTitleText.opacity = 1.0;
        } else {
            daysGrid.x = 24;
            daysGrid.opacity = 0.0;
            monthTitleText.opacity = 0.2;
            monthTransitionAnim.restart();
        }
    }

    function prevMonth(): void {
        monthTransitionAnim.stop();
        if (viewMonth === 0) {
            viewMonth = 11;
            viewYear--;
        } else {
            viewMonth--;
        }
        updateDaysModel();

        if (Motion.speedFactor === 0) {
            daysGrid.x = 0;
            daysGrid.opacity = 1.0;
            monthTitleText.opacity = 1.0;
        } else {
            daysGrid.x = -24;
            daysGrid.opacity = 0.0;
            monthTitleText.opacity = 0.2;
            monthTransitionAnim.restart();
        }
    }

    function goToToday(): void {
        let n = new Date();
        let targetYear = n.getFullYear();
        let targetMonth = n.getMonth();
        let isFuture = (targetYear > viewYear) || (targetYear === viewYear && targetMonth > viewMonth);
        let isPast = (targetYear < viewYear) || (targetYear === viewYear && targetMonth < viewMonth);

        viewYear = targetYear;
        viewMonth = targetMonth;
        selectedDay = n.getDate();
        updateDaysModel();

        if (Motion.speedFactor === 0 || (!isFuture && !isPast)) {
            daysGrid.x = 0;
            daysGrid.opacity = 1.0;
            monthTitleText.opacity = 1.0;
        } else {
            monthTransitionAnim.stop();
            daysGrid.x = isFuture ? 24 : -24;
            daysGrid.opacity = 0.0;
            monthTitleText.opacity = 0.2;
            monthTransitionAnim.restart();
        }
    }

    function open(): void {
        closeAnim.stop();
        visible = true;
        goToToday();
        card.opacity = 0.0;
        card.forceActiveFocus();
        if (Motion.speedFactor === 0) {
            card.opacity = 1.0;
        } else {
            openAnim.restart();
        }
    }

    function close(): void {
        if (!visible || closeAnim.running) return;
        if (Motion.speedFactor === 0) {
            visible = false;
            return;
        }
        openAnim.stop();
        closeAnim.restart();
    }

    function closeInstant(): void {
        openAnim.stop();
        closeAnim.stop();
        visible = false;
    }

    // Modal Entrance Animation (Fade in)
    ParallelAnimation {
        id: openAnim

        NumberAnimation {
            target: card
            property: "opacity"
            from: 0.0
            to: 1.0
            duration: Motion.durFast
            easing.type: Motion.easeStandard
        }
    }

    // Modal Exit Animation (Fade out)
    ParallelAnimation {
        id: closeAnim

        NumberAnimation {
            target: card
            property: "opacity"
            from: 1.0
            to: 0.0
            duration: Motion.durFast
            easing.type: Motion.easeStandard
        }

        onFinished: {
            popoverCard.visible = false;
        }
    }

    // Month Transition Slide & Fade Animation
    ParallelAnimation {
        id: monthTransitionAnim

        NumberAnimation {
            target: daysGrid
            property: "x"
            to: 0
            duration: Motion.durFast
            easing.type: Motion.easeStandard
        }

        NumberAnimation {
            target: daysGrid
            property: "opacity"
            to: 1.0
            duration: Motion.durFast
            easing.type: Motion.easeStandard
        }

        NumberAnimation {
            target: monthTitleText
            property: "opacity"
            to: 1.0
            duration: Motion.durFast
            easing.type: Motion.easeStandard
        }
    }

    // Main Floating Calendar Card
    CardShadow { target: card }
    WallpaperGlass { target: card; source: popoverCard.glassSource; originX: popoverCard.x; originY: popoverCard.y }
    Rectangle {
        id: card
        x: -8 * (1 - opacity)   // out of the sidebar as it fades in, back as it fades out (as the other popovers)
        width: 290
        height: cardCol.implicitHeight + (popoverCard.internalPadding * 2)
        radius: popoverCard.cornerRadius
        color: {
            let base = Qt.color(popoverCard.bgColor);
            return Qt.rgba(base.r, base.g, base.b, popoverCard.bgOpacity);
        }
        border.width: 1
        border.color: popoverCard.borderColor

        focus: true
        Keys.onEscapePressed: popoverCard.requestClose()
        Keys.onLeftPressed: popoverCard.prevMonth()
        Keys.onRightPressed: popoverCard.nextMonth()

        Column {
            id: cardCol
            anchors.centerIn: parent
            width: parent.width - (popoverCard.internalPadding * 2)
            spacing: 10

            // 1. Month / Year Header & Month Navigation
            Row {
                id: headerRow
                width: parent.width
                height: 28

                // Left side: Month & Year title + Week badge
                Row {
                    id: headerLeft
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Text {
                        id: monthTitleText
                        anchors.verticalCenter: parent.verticalCenter
                        text: popoverCard.monthNames[popoverCard.viewMonth] + " " + popoverCard.viewYear
                        font.family: Type.sans
                        font.pixelSize: 14
                        font.weight: Type.strong
                        color: popoverCard.fgColor
                    }

                    // Week number badge
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: weekText.implicitWidth + 8
                        height: 18
                        radius: popoverCard.cornerRadius === 0 ? 0 : 4
                        color: Qt.rgba(popoverCard.fgColor.r, popoverCard.fgColor.g, popoverCard.fgColor.b, 0.08)
                        border.width: 1
                        border.color: Qt.rgba(popoverCard.borderColor.r, popoverCard.borderColor.g, popoverCard.borderColor.b, 0.6)

                        Behavior on radius { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }

                        Text {
                            id: weekText
                            anchors.centerIn: parent
                            text: "W" + popoverCard.getWeekNumber(popoverCard.now)
                            font.family: Type.mono
                            font.pixelSize: Type.badge
                            font.weight: Font.DemiBold
                            color: popoverCard.mutedColor
                        }
                    }
                }

                // Flexible Spacer
                Item {
                    width: Math.max(8, headerRow.width - headerLeft.implicitWidth - headerRight.implicitWidth)
                    height: 1
                }

                // Right side: Return to Today button + Nav buttons
                Row {
                    id: headerRight
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    // Return to Today button (shown when viewing a different month)
                    Rectangle {
                        id: todayBtn
                        anchors.verticalCenter: parent.verticalCenter
                        width: todayText.implicitWidth + 10
                        height: 22
                        radius: popoverCard.cornerRadius === 0 ? 0 : 4
                        visible: !popoverCard.isCurrentMonth
                        color: todayMouse.containsMouse ? Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.20) : Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.10)
                        border.width: 1
                        border.color: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.35)

                        Behavior on radius { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }

                        Text {
                            id: todayText
                            anchors.centerIn: parent
                            text: "Today"
                            font.family: Type.sans
                            font.pixelSize: Type.badge
                            font.weight: Type.strong
                            color: popoverCard.accentColor
                        }

                        MouseArea {
                            id: todayMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: popoverCard.goToToday()
                        }
                    }

                    // Previous Month Button
                    Rectangle {
                        width: 24
                        height: 24
                        radius: popoverCard.cornerRadius === 0 ? 0 : 6
                        color: prevMouse.containsMouse ? Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.10) : "transparent"

                        Behavior on radius {
                            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                        }
                        Behavior on color {
                            ColorAnimation { duration: Motion.durFast }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: "‹"
                            font.family: Type.glyphs
                            font.pixelSize: 16
                            font.weight: Font.Bold
                            color: prevMouse.containsMouse ? popoverCard.fgColor : popoverCard.mutedColor
                        }

                        MouseArea {
                            id: prevMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: popoverCard.prevMonth()
                        }
                    }

                    // Next Month Button
                    Rectangle {
                        width: 24
                        height: 24
                        radius: popoverCard.cornerRadius === 0 ? 0 : 6
                        color: nextMouse.containsMouse ? Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.10) : "transparent"

                        Behavior on radius {
                            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                        }
                        Behavior on color {
                            ColorAnimation { duration: Motion.durFast }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: "›"
                            font.family: Type.glyphs
                            font.pixelSize: 16
                            font.weight: Font.Bold
                            color: nextMouse.containsMouse ? popoverCard.fgColor : popoverCard.mutedColor
                        }

                        MouseArea {
                            id: nextMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: popoverCard.nextMonth()
                        }
                    }
                }
            }

            // 2. Weekday Header Labels (Mo, Tu, We, Th, Fr, Sa, Su)
            Row {
                width: parent.width
                spacing: 2

                Repeater {
                    model: popoverCard.weekdayNames

                    Item {
                        required property var modelData
                        required property int index
                        width: Math.floor((cardCol.width - (6 * 2)) / 7)
                        height: 20

                        Text {
                            anchors.centerIn: parent
                            text: modelData
                            font.family: Type.sans
                            font.pixelSize: Type.badge
                            font.weight: Type.strong
                            color: modelData.startsWith("S") ? Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.85) : popoverCard.mutedColor
                        }
                    }
                }
            }

            // 3. Days Grid Wrapper with Smooth Slide/Fade Month Transition
            Item {
                id: gridWrapper
                width: parent.width
                implicitHeight: daysGrid.implicitHeight > 0 ? daysGrid.implicitHeight : 190
                height: implicitHeight
                clip: true

                Grid {
                    id: daysGrid
                    width: parent.width
                    columns: 7
                    spacing: 2

                    Repeater {
                        model: popoverCard.daysModel

                        Rectangle {
                            id: dayCell
                            required property var modelData
                            width: Math.floor((cardCol.width - (6 * 2)) / 7)
                            height: 30
                            radius: popoverCard.cornerRadius === 0 ? 0 : Math.min(6, Math.round(popoverCard.cornerRadius * 0.4))

                            property bool isToday: modelData.isToday
                            property bool isCurrent: modelData.isCurrentMonth

                            color: isToday
                                ? popoverCard.accentColor
                                : (cellMouse.containsMouse ? Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.08) : "transparent")

                            Behavior on radius {
                                NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                            }
                            Behavior on color {
                                ColorAnimation { duration: Motion.durFast; easing.type: Motion.easeSnappy }
                            }

                            Text {
                                anchors.centerIn: parent
                                text: modelData.day
                                font.family: Type.mono
                                font.pixelSize: Type.body
                                font.weight: dayCell.isToday ? Font.Bold : (dayCell.isCurrent ? Font.Medium : Font.Normal)
                                color: dayCell.isToday
                                    ? popoverCard.getContrastColor(popoverCard.accentColor)
                                    : (dayCell.isCurrent ? popoverCard.fgColor : popoverCard.mutedColor)
                                opacity: dayCell.isCurrent || dayCell.isToday ? 1.0 : 0.35
                            }

                            MouseArea {
                                id: cellMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (modelData.monthOffset === -1) {
                                        popoverCard.prevMonth();
                                    } else if (modelData.monthOffset === 1) {
                                        popoverCard.nextMonth();
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
