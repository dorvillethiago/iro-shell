import QtQuick
import ".."

// One of the popover's cards, as tall as what is in it.
Rectangle {
    id: panel
    required property NetworkPopover page
    default property alias content: col.data

    width: 320
    height: col.implicitHeight + page.internalPadding * 2
    radius: page.cornerRadius
    color: Qt.alpha(page.bgColor, page.bgOpacity)
    border.color: page.borderColor
    border.width: 1
    clip: true

    MouseArea { anchors.fill: parent }   // or a click on the card closes it

    Column {
        id: col
        x: panel.page.internalPadding
        y: panel.page.internalPadding
        width: parent.width - panel.page.internalPadding * 2
    }
}
