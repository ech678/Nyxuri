import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.preferences

// Spacer entry options: fixed pixel size OR flexible lane fill (`expand`).
ColumnLayout {
    id: root

    property var page: null

    spacing: M3Tokens.dp(2)

    PreferenceHeader {
        first: true
        text: I18n.tr("Spacer")
    }

    PreferenceGroup {
        PreferenceToggle {
            icon: "unfold_more"
            text: I18n.tr("Expand to fill space")
            subtext: I18n.tr("Stretch automatically to push neighboring widgets apart in start/end lanes")
            checked: root.page.value("expand") === true
            modified: root.page.isModified("expand")
            onToggled: checked => root.page.set("expand", checked)
            onResetRequested: root.page.reset("expand")
        }

        PreferenceSlider {
            visible: root.page.value("expand") !== true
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
