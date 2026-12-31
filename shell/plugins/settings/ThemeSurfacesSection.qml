pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.surfaces
import qs.ui
import qs.commons.i18n
import qs.ui.preferences

ColumnLayout {
    id: root

    readonly property bool anyModified: Math.abs(PersonalizationConfig.shellContentTransparency - 0.9) > 0.005
        || Math.abs(PersonalizationConfig.shellCornerRadiusScale - 1.0) > 0.01
        || PersonalizationConfig.shellGlobalBorderEnabled
        || Math.abs(PersonalizationConfig.shellGlobalBorderOpacity - 0.35) > 0.01

    Layout.fillWidth: true
    spacing: M3Tokens.dp(2)

    PreferenceHeader {
        text: I18n.tr("Shape and surfaces")
        showReset: root.anyModified
        resetText: I18n.tr("Reset to default")
        onResetRequested: {
            PersonalizationConfig.setShellContentTransparency(0.9, true);
            PersonalizationConfig.setShellCornerRadiusScale(1.0, true);
            PersonalizationConfig.setShellGlobalBorderEnabled(false);
            PersonalizationConfig.setShellGlobalBorderOpacity(0.35, true);
        }
    }

    PreferenceGroup {
        PreferenceSlider {
            id: contrastSlider

            icon: "contrast"
            label: I18n.tr("Foreground layer contrast")
            valueLabel: Math.round((1 - PersonalizationConfig.shellContentTransparency) * 100) + " %"
            value: Math.round((1 - PersonalizationConfig.shellContentTransparency) * 100)
            from: 5
            to: 100
            stepSize: 5
            modified: Math.abs(PersonalizationConfig.shellContentTransparency - 0.9) > 0.005
            onMoved: value => PersonalizationConfig.setShellContentTransparency(1 - Math.round(value) / 100, false)
            onCommitted: value => PersonalizationConfig.setShellContentTransparency(1 - Math.round(value) / 100, true)
            onResetRequested: PersonalizationConfig.setShellContentTransparency(0.9, true)

            SettingsSearchAnchor {
                target: contrastSlider
                anchorId: "theme.section.surfaces"
            }
        }

        PreferenceSlider {
            icon: "rounded_corner"
            label: I18n.tr("Corner roundness")
            valueLabel: PersonalizationConfig.shellCornerRadiusScale === 0 ? I18n.tr("Square") : Math.round(PersonalizationConfig.shellCornerRadiusScale * 100) + " %"
            value: Math.round(PersonalizationConfig.shellCornerRadiusScale * 100)
            from: 0
            to: 200
            stepSize: 10
            modified: Math.abs(PersonalizationConfig.shellCornerRadiusScale - 1.0) > 0.01
            onMoved: value => PersonalizationConfig.setShellCornerRadiusScale(Math.round(value) / 100, false)
            onCommitted: value => PersonalizationConfig.setShellCornerRadiusScale(Math.round(value) / 100, true)
            onResetRequested: PersonalizationConfig.setShellCornerRadiusScale(1.0, true)
        }

        PreferenceToggle {
            icon: "border_style"
            text: I18n.tr("Surface borders")
            checked: PersonalizationConfig.shellGlobalBorderEnabled
            modified: PersonalizationConfig.shellGlobalBorderEnabled
            onToggled: PersonalizationConfig.setShellGlobalBorderEnabled(checked)
            onResetRequested: PersonalizationConfig.setShellGlobalBorderEnabled(false)
        }

        PreferenceSlider {
            visible: PersonalizationConfig.shellGlobalBorderEnabled
            icon: "line_weight"
            label: I18n.tr("Border opacity")
            valueLabel: Math.round(PersonalizationConfig.shellGlobalBorderOpacity * 100) + " %"
            value: Math.round(PersonalizationConfig.shellGlobalBorderOpacity * 100)
            from: 0
            to: 100
            stepSize: 5
            modified: Math.abs(PersonalizationConfig.shellGlobalBorderOpacity - 0.35) > 0.01
            onMoved: value => PersonalizationConfig.setShellGlobalBorderOpacity(Math.round(value) / 100, false)
            onCommitted: value => PersonalizationConfig.setShellGlobalBorderOpacity(Math.round(value) / 100, true)
            onResetRequested: PersonalizationConfig.setShellGlobalBorderOpacity(0.35, true)
        }
    }
}
