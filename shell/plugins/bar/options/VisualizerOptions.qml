import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

// Audio visualizer per-instance options (D4i).
ColumnLayout {
    id: root

    property var page: null

    spacing: 0

    PreferenceHeader {
        first: true
        text: I18n.tr("Audio visualizer")
    }

    PreferenceToggle {
        first: true
        text: I18n.tr("Hide when idle")
        checked: root.page.value("hideWhenIdle")
        onToggled: checked => root.page.set("hideWhenIdle", checked || undefined)
    }

    PreferenceToggle {
        text: I18n.tr("Mirror spectrum")
        checked: root.page.value("spectrumMirrored")
        onToggled: checked => root.page.set("spectrumMirrored", checked || undefined)
    }

    PreferenceSlider {
        label: I18n.tr("Bar count")
        value: root.page.value("barCount")
        valueLabel: String(Math.round(root.page.value("barCount")))
        from: 8
        to: 36
        stepSize: 2
        onMoved: value => root.page.set("barCount", Math.round(value) === 20 ? undefined : Math.round(value))
    }

    PreferenceSlider {
        label: I18n.tr("Dot size")
        value: root.page.value("dotSize")
        valueLabel: Math.round(root.page.value("dotSize")) + " px"
        from: 2
        to: 8
        stepSize: 1
        onMoved: value => root.page.set("dotSize", Math.round(value) === 3 ? undefined : Math.round(value))
    }

    PreferenceSlider {
        last: true
        label: I18n.tr("Dot spacing")
        value: root.page.value("dotSpacing")
        valueLabel: Math.round(root.page.value("dotSpacing")) + " px"
        from: 1
        to: 8
        stepSize: 1
        onMoved: value => root.page.set("dotSpacing", Math.round(value) === 3 ? undefined : Math.round(value))
    }
}
