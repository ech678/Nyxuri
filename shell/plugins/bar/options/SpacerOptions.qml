import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.preferences

// Spacer entry options (D4b): the slot's fixed size.
ColumnLayout {
    id: root

    property var page: null

    spacing: NexusStyle.padding.extraSmall / 2

    PreferenceHeader {
        first: true
        text: I18n.tr("Spacer")
    }

    PreferenceGroup {
        PreferenceSlider {
            label: I18n.tr("Size")
            value: root.page.value("size")
            valueLabel: Math.round(root.page.value("size")) + " px"
            from: 4
            to: 200
            stepSize: 2
            modified: root.page.isModified("size")
            onMoved: value => root.page.set("size", Math.round(value))
            onResetRequested: root.page.reset("size")
        }
    }
}
