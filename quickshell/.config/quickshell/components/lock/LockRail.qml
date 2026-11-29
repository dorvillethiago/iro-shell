pragma ComponentBehavior: Bound

import QtQuick
import ".."

// The side bar while locked: the same capsules, showing the week and what helps to unlock.
Item {
    id: rail
    required property var themeData
    required property var info
    property var today: new Date()
    property string kanjiFont: ""
    property bool leaving: false
    readonly property color accent: themeData.accent ?? Defaults.accent
    readonly property color fg: themeData.foreground ?? Defaults.foreground
    readonly property color muted: themeData.foreground_muted ?? Defaults.foregroundMuted
    readonly property int pad: themeData.outer_padding ?? 14
    readonly property int capsule: Math.max(36, (themeData.sidebar_width ?? 50) - 8)
    readonly property int round: (themeData.border_radius ?? 16) === 0 ? 0 : Math.min(capsule / 2, themeData.container_radius ?? 16)
    readonly property bool sundayFirst: UserSettings.values.week_start === "sunday"

    // The seven days of this week.
    readonly property var week: {
        const back = sundayFirst ? today.getDay() : (today.getDay() + 6) % 7;
        return Array.from({ length: 7 }, (_, i) => {
            const d = new Date(today.getFullYear(), today.getMonth(), today.getDate() - back + i);
            return { letter: "SMTWTFS"[d.getDay()], day: d.getDate(), today: i === back, weekend: d.getDay() % 6 === 0 };
        });
    }

    component Capsule: Rectangle {
        anchors.horizontalCenter: parent?.horizontalCenter
        width: rail.capsule
        radius: rail.round
        color: rail.themeData.surface_variant ?? Defaults.surfaceVariant
        border.width: 1
        border.color: rail.themeData.border ?? Defaults.border
    }

    KanjiMark {
        id: kanji
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(rail.pad * 2 - height / 2)
        family: rail.kanjiFont
        color: rail.accent
    }

    Capsule {
        id: weekCapsule
        y: rail.pad * 3 + 12
        height: days.height + 20
        visible: rail.height >= 560
        Column {
            id: days
            anchors.centerIn: parent
            spacing: 2
            Repeater {
                model: rail.week
                Rectangle {
                    id: day
                    required property var modelData
                    width: rail.capsule - 10
                    height: 36
                    radius: rail.round === 0 ? 0 : 10
                    color: modelData.today ? rail.accent : "transparent"
                    Column {
                        anchors.centerIn: parent
                        spacing: -1
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: day.modelData.letter
                            color: day.modelData.today ? Defaults.accentText : Qt.alpha(day.modelData.weekend ? rail.accent : rail.muted, 0.8)
                            font.family: Type.mono
                            font.pixelSize: 9
                            font.bold: true
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: String(day.modelData.day).padStart(2, "0")
                            color: day.modelData.today ? Defaults.accentText : rail.fg
                            font.family: Type.mono
                            font.pixelSize: 13
                            font.bold: true
                        }
                    }
                }
            }
        }
    }

    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: rail.pad
        spacing: 12

        Capsule {
            height: status.height + 24
            visible: rail.info.layout !== "" || rail.info.unread > 0
            Column {
                id: status
                anchors.centerIn: parent
                spacing: 10
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: text !== ""
                    text: rail.info.layout
                    textFormat: Text.PlainText
                    color: rail.muted
                    font.family: Type.mono
                    font.pixelSize: 12
                    font.bold: true
                }
                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 24
                    height: 24
                    visible: rail.info.unread > 0
                    Text {
                        anchors.centerIn: parent
                        text: "󰂚"
                        color: rail.fg
                        font.family: Type.glyphs
                        font.pixelSize: 20
                    }
                    Rectangle {
                        x: parent.width - 6
                        y: -1
                        width: 7
                        height: 7
                        radius: rail.round === 0 ? 0 : 3.5
                        color: rail.accent
                    }
                }
            }
        }
        Capsule {
            height: rail.capsule
            Text {
                anchors.centerIn: parent
                text: rail.leaving ? "󰌿" : "󰌾"
                color: rail.accent
                font.family: Type.glyphs
                font.pixelSize: 20
            }
        }
    }
}
