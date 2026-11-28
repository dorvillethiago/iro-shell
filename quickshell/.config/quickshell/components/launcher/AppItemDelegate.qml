import QtQuick
import Quickshell
import ".."

Rectangle {
    id: delegateRoot

    property var appEntry: null
    property int appIndex: -1
    property bool isSelected: false
    property string fontFamily: ""
    property color fgColor: Defaults.foreground
    property color mutedColor: Defaults.foregroundMuted
    property color accentColor: Defaults.accent
    property int itemRadius: 10
    property real animYOffset: 0

    signal activated()
    signal hovered()

    width: ListView.view ? ListView.view.width : 540
    height: 42
    radius: itemRadius
    opacity: 0.0

    Behavior on radius {
        NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
    }

    color: isSelected
        ? Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.16)
        : (itemMouse.containsMouse ? Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.06) : "transparent")
    border.width: isSelected ? 1 : 0
    border.color: isSelected ? Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.35) : "transparent"

    Behavior on color {
        ColorAnimation { duration: Motion.durFast; easing.type: Motion.easeSnappy }
    }

    function triggerEnterAnim(): void {
        if (Motion.speedFactor === 0) {
            enterAnim.stop();
            delegateRoot.opacity = 1.0;
            animYOffset = 0;
        } else {
            delegateRoot.opacity = 0.0;
            animYOffset = 6;
            enterAnim.restart();
        }
    }

    Component.onCompleted: triggerEnterAnim()
    onAppEntryChanged: triggerEnterAnim()

    SequentialAnimation {
        id: enterAnim

        PauseAnimation {
            duration: Motion.speedFactor === 0 ? 0 : Math.min(Math.max(0, delegateRoot.appIndex) * 15, 60)
        }

        ParallelAnimation {
            NumberAnimation {
                target: delegateRoot
                property: "opacity"
                from: 0.0
                to: 1.0
                duration: Motion.durFast
                easing.type: Motion.easeStandard
            }

            NumberAnimation {
                target: delegateRoot
                property: "animYOffset"
                from: 6
                to: 0
                duration: Motion.durFast
                easing.type: Motion.easeStandard
            }
        }
    }

    // Inner Content Container with smooth entrance slide
    Item {
        id: contentContainer
        anchors.fill: parent
        y: delegateRoot.animYOffset

        // Active Left Indicator Pill
        Rectangle {
            width: 3
            height: 18
            radius: 1.5
            anchors.left: parent.left
            anchors.leftMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            color: delegateRoot.accentColor
            visible: delegateRoot.isSelected
        }

        // App Icon Container
        Item {
            id: iconBox
            width: 28
            height: 28
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter

            Image {
                id: iconImage
                anchors.fill: parent
                source: appEntry?.icon ? Quickshell.iconPath(appEntry.icon, true) : ""
                sourceSize.width: 56
                sourceSize.height: 56
                smooth: true
                asynchronous: true
                fillMode: Image.PreserveAspectFit
                visible: status === Image.Ready
            }

            // Fallback letter avatar if icon cannot be loaded
            Rectangle {
                anchors.fill: parent
                radius: delegateRoot.itemRadius === 0 ? 0 : 6
                visible: iconImage.status !== Image.Ready
                color: Qt.rgba(delegateRoot.accentColor.r, delegateRoot.accentColor.g, delegateRoot.accentColor.b, 0.14)
                border.width: 1
                border.color: Qt.rgba(delegateRoot.accentColor.r, delegateRoot.accentColor.g, delegateRoot.accentColor.b, 0.3)

                Behavior on radius {
                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                }

                Text {
                    anchors.centerIn: parent
                    text: (appEntry?.name && appEntry.name.length > 0) ? appEntry.name.charAt(0).toUpperCase() : "?"
                    font.family: delegateRoot.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.Bold
                    color: delegateRoot.accentColor
                }
            }
        }

        // App Information Column
        Column {
            anchors.left: iconBox.right
            anchors.leftMargin: 12
            anchors.right: actionBadge.left
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1

            // App Name
            Text {
                width: parent.width
                text: appEntry?.name ?? ""
                font.family: delegateRoot.fontFamily
                font.pixelSize: 13
                font.weight: delegateRoot.isSelected ? Font.Bold : Font.DemiBold
                color: delegateRoot.isSelected ? delegateRoot.fgColor : Qt.rgba(delegateRoot.fgColor.r, delegateRoot.fgColor.g, delegateRoot.fgColor.b, 0.90)
                elide: Text.ElideRight

                Behavior on color {
                    ColorAnimation { duration: Motion.durFast }
                }
            }

            // App Generic Name or Description
            Text {
                width: parent.width
                text: {
                    if (!appEntry) return "";
                    if (appEntry.genericName && appEntry.genericName.trim().length > 0) return appEntry.genericName;
                    if (appEntry.comment && appEntry.comment.trim().length > 0) return appEntry.comment;
                    if (appEntry.categories && appEntry.categories.length > 0) return appEntry.categories[0];
                    return appEntry.id ?? "";
                }
                font.family: delegateRoot.fontFamily
                font.pixelSize: 11
                color: delegateRoot.mutedColor
                elide: Text.ElideRight
                visible: text.length > 0
            }
        }

        // Right-aligned "↵ Open" Badge (Visible on Active Selection)
        Rectangle {
            id: actionBadge
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            height: 20
            width: actionRow.implicitWidth + 10
            radius: delegateRoot.itemRadius === 0 ? 0 : 4
            color: Qt.rgba(delegateRoot.accentColor.r, delegateRoot.accentColor.g, delegateRoot.accentColor.b, 0.18)
            border.width: 1
            border.color: Qt.rgba(delegateRoot.accentColor.r, delegateRoot.accentColor.g, delegateRoot.accentColor.b, 0.35)
            visible: delegateRoot.isSelected

            Behavior on radius {
                NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
            }

            Row {
                id: actionRow
                anchors.centerIn: parent
                spacing: 3

                Text {
                    text: "↵"
                    font.family: delegateRoot.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    color: delegateRoot.accentColor
                }

                Text {
                    text: "Open"
                    font.family: delegateRoot.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Medium
                    color: delegateRoot.accentColor
                }
            }
        }
    }

    MouseArea {
        id: itemMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: delegateRoot.hovered()
        onClicked: delegateRoot.activated()
    }
}
