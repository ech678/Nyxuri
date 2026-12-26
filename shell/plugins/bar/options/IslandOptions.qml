import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.preferences

// Island entry options (D4e e5): delegates core / media / filter / lyrics
// controls to the shared IslandCoreSection and adds quick links to the
// horizontal clock style subpage and keyboard indicators / recording page.
ColumnLayout {
    id: root

    property var page: null

    spacing: NexusStyle.padding.extraSmall / 2

    IslandCoreSection {
        Layout.fillWidth: true
        page: root.page
        standaloneMode: false
    }

    PreferenceHeader {
        text: I18n.tr("Related")
    }

    PreferenceGroup {
        PreferenceAction {
            icon: "schedule"
            text: I18n.tr("Horizontal clock style")
            subtext: I18n.tr("Font, digit positions, and colors")
            onClicked: root.page.openRoute("island-clock")
        }

        PreferenceAction {
            icon: "keyboard"
            text: I18n.tr("Keyboard indicators & recording")
            subtext: I18n.tr("Panel indicators, popups, and save directories")
            onClicked: root.page.openRoute("island")
        }
    }
}
