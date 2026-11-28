import QtQuick
import ".."

Item {
    id: footerRoot

    property int count: 0
    property int totalCount: 0
    property bool hasQuery: false
    property string fontFamily: ""
    property color fgColor: Defaults.foreground
    property color mutedColor: Defaults.foregroundMuted
    property color accentColor: Defaults.accent
    property color borderColor: Defaults.border
    property int internalPadding: 12

    implicitHeight: Math.max(32, 14 + internalPadding * 2)
    height: implicitHeight

    // Separator line
    Rectangle {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 1
        color: Qt.rgba(footerRoot.borderColor.r, footerRoot.borderColor.g, footerRoot.borderColor.b, 0.45)
    }

    Row {
        anchors.left: parent.left
        anchors.leftMargin: footerRoot.internalPadding + 4
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: {
                if (!footerRoot.hasQuery) {
                    return footerRoot.totalCount + " applications";
                }
                if (footerRoot.count === 0) {
                    return "0 results";
                }
                return footerRoot.count + (footerRoot.count === 1 ? " match" : " matches");
            }
            font.family: footerRoot.fontFamily
            font.pixelSize: 11
            font.weight: Font.Medium
            color: footerRoot.mutedColor
        }
    }

    // Right-hand keyboard shortcut legends
    Row {
        anchors.right: parent.right
        anchors.rightMargin: footerRoot.internalPadding + 4
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12

        // Navigate badge
        Row {
            spacing: 5
            anchors.verticalCenter: parent.verticalCenter

            Rectangle {
                width: navKeyText.implicitWidth + 8
                height: 18
                radius: 3
                color: Qt.rgba(footerRoot.borderColor.r, footerRoot.borderColor.g, footerRoot.borderColor.b, 0.25)
                border.width: 1
                border.color: Qt.rgba(footerRoot.borderColor.r, footerRoot.borderColor.g, footerRoot.borderColor.b, 0.5)

                Text {
                    id: navKeyText
                    anchors.centerIn: parent
                    text: "↑↓"
                    font.family: footerRoot.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    color: footerRoot.mutedColor
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Navigate"
                font.family: footerRoot.fontFamily
                font.pixelSize: 11
                color: footerRoot.mutedColor
            }
        }

        // Open badge
        Row {
            spacing: 5
            anchors.verticalCenter: parent.verticalCenter

            Rectangle {
                width: 18
                height: 18
                radius: 3
                color: Qt.rgba(footerRoot.borderColor.r, footerRoot.borderColor.g, footerRoot.borderColor.b, 0.25)
                border.width: 1
                border.color: Qt.rgba(footerRoot.borderColor.r, footerRoot.borderColor.g, footerRoot.borderColor.b, 0.5)

                Text {
                    anchors.centerIn: parent
                    text: "↵"
                    font.family: footerRoot.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    color: footerRoot.mutedColor
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Open"
                font.family: footerRoot.fontFamily
                font.pixelSize: 11
                color: footerRoot.mutedColor
            }
        }

        // Close badge
        Row {
            spacing: 5
            anchors.verticalCenter: parent.verticalCenter

            Rectangle {
                width: escKeyText.implicitWidth + 8
                height: 18
                radius: 3
                color: Qt.rgba(footerRoot.borderColor.r, footerRoot.borderColor.g, footerRoot.borderColor.b, 0.25)
                border.width: 1
                border.color: Qt.rgba(footerRoot.borderColor.r, footerRoot.borderColor.g, footerRoot.borderColor.b, 0.5)

                Text {
                    id: escKeyText
                    anchors.centerIn: parent
                    text: "ESC"
                    font.family: footerRoot.fontFamily
                    font.pixelSize: 9
                    font.weight: Font.DemiBold
                    color: footerRoot.mutedColor
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Close"
                font.family: footerRoot.fontFamily
                font.pixelSize: 11
                color: footerRoot.mutedColor
            }
        }
    }
}
