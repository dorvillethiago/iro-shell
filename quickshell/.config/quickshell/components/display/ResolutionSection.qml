pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../settings"

SettingsSection {
    id: section
    required property DisplayPage page
    theme: page.themeData
    title: "Resolution"
    visible: sizes.length > 0

    readonly property var active: page.activeMode
    // One mode per size. The script lists the largest first.
    readonly property var sizes: page.activeModes.filter((m, i, all) => all.findIndex(o => o.width === m.width && o.height === m.height) === i)
    function isSmall(m: var): bool { return m.width < 1280 || m.height < 720; }
    function isActive(m: var): bool { return active !== null && m.width === active.width && m.height === active.height; }
    readonly property var small: sizes.filter(m => isSmall(m))
    property bool showSmall: false

    component Sizes: Flow {
        id: flow
        property alias sizes: repeater.model
        width: parent?.width ?? 0
        spacing: 8
        Repeater {
            id: repeater
            OptionButton {
                required property var modelData
                theme: section.page.themeData
                width: (flow.width - 24) / 4
                face: "mono"
                text: modelData.width + " × " + modelData.height
                selected: section.isActive(modelData)
                onClicked: section.page.setDraftSize(modelData)
            }
        }
    }

    Column {
        width: parent.width
        Sizes { sizes: section.sizes.filter(m => !section.isSmall(m)) }
        Unfold {
            open: section.showSmall || section.small.some(m => section.isActive(m))
            Sizes { sizes: section.small }
        }
    }
    SettingsButton {
        theme: section.page.themeData
        visible: section.small.length > 0 && !section.small.some(m => section.isActive(m))
        text: section.showSmall ? "Hide smaller sizes" : "Show smaller sizes"
        onClicked: section.showSmall = !section.showSmall
    }
}
