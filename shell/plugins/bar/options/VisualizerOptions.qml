import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.preferences

// Audio visualizer per-instance options (D4i).
ColumnLayout {
    id: root

    property var page: null

    spacing: NexusStyle.padding.extraSmall / 2

    PreferenceHeader {
        first: true
        text: I18n.tr("Audio visualizer")
    }

    PreferenceGroup {
        PreferenceToggle {
            text: I18n.tr("Hide when idle")
            checked: root.page.value("hideWhenIdle")
            modified: root.page.isModified("hideWhenIdle")
            onToggled: checked => root.page.set("hideWhenIdle", checked)
            onResetRequested: root.page.reset("hideWhenIdle")
        }

        PreferenceToggle {
            text: I18n.tr("Mirror spectrum")
            checked: root.page.value("spectrumMirrored")
            modified: root.page.isModified("spectrumMirrored")
            onToggled: checked => root.page.set("spectrumMirrored", checked)
            onResetRequested: root.page.reset("spectrumMirrored")
        }

        PreferenceSlider {
            label: I18n.tr("Bar count")
            value: root.page.value("barCount")
            valueLabel: String(Math.round(root.page.value("barCount")))
            from: 8
            to: 36
            stepSize: 2
            modified: root.page.isModified("barCount")
            onMoved: value => root.page.set("barCount", Math.round(value))
            onResetRequested: root.page.reset("barCount")
        }

        PreferenceSlider {
            label: I18n.tr("Dot size")
            value: root.page.value("dotSize")
            valueLabel: Math.round(root.page.value("dotSize")) + " px"
            from: 2
            to: 8
            stepSize: 1
            modified: root.page.isModified("dotSize")
            onMoved: value => root.page.set("dotSize", Math.round(value))
            onResetRequested: root.page.reset("dotSize")
        }

        PreferenceSlider {
            label: I18n.tr("Dot spacing")
            value: root.page.value("dotSpacing")
            valueLabel: Math.round(root.page.value("dotSpacing")) + " px"
            from: 1
            to: 8
            stepSize: 1
            modified: root.page.isModified("dotSpacing")
            onMoved: value => root.page.set("dotSpacing", Math.round(value))
            onResetRequested: root.page.reset("dotSpacing")
        }
    }
}
