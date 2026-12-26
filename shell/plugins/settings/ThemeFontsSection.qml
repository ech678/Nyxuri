pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.preferences

ColumnLayout {
    id: root

    Layout.fillWidth: true
    spacing: M3Tokens.dp(2)

    // Fonts
    PreferenceHeader {
        text: I18n.tr("Fonts")
    }

    PreferenceSelect {
        id: uiFontSelect

        first: true
        label: I18n.tr("UI font")
        subtext: I18n.tr("Regular headings, body text, and controls")
        model: FontService.fontOptions
        currentValue: PersonalizationConfig.uiFontFamily
        searchable: true
        inputRegionService: PopupInputRegionService
        onSelected: value => PersonalizationConfig.setFontFamily("ui", value)

        SettingsSearchAnchor {
            target: uiFontSelect
            anchorId: "theme.section.fonts"
        }
    }

    PreferenceSelect {
        label: I18n.tr("Monospace font")
        subtext: I18n.tr("Commands, paths, and technical information")
        model: FontService.fontOptions
        currentValue: PersonalizationConfig.monoFontFamily
        searchable: true
        inputRegionService: PopupInputRegionService
        onSelected: value => PersonalizationConfig.setFontFamily("mono", value)
    }

    PreferenceSelect {
        label: I18n.tr("Numeric font")
        subtext: I18n.tr("Time, percentages, and system values")
        model: FontService.fontOptions
        currentValue: PersonalizationConfig.numericFontFamily
        searchable: true
        inputRegionService: PopupInputRegionService
        onSelected: value => PersonalizationConfig.setFontFamily("numeric", value)
    }

    PreferenceSelect {
        label: I18n.tr("Expressive font")
        subtext: I18n.tr("Expressive visual components such as weather")
        model: FontService.fontOptions
        currentValue: PersonalizationConfig.expressiveFontFamily
        searchable: true
        inputRegionService: PopupInputRegionService
        onSelected: value => PersonalizationConfig.setFontFamily("expressive", value)
    }

    PreferenceSelect {
        label: I18n.tr("Text renderer")
        subtext: I18n.tr("Rasterizer for UI text (changes apply immediately)")
        model: [
            {
                "value": "native",
                "label": I18n.tr("Native (FreeType)")
            },
            {
                "value": "curve",
                "label": I18n.tr("Curve (GPU Vector)")
            },
            {
                "value": "qt",
                "label": I18n.tr("Qt (Distance Field)")
            }
        ]
        currentValue: PersonalizationConfig.fontRenderType
        searchable: false
        inputRegionService: PopupInputRegionService
        onSelected: value => PersonalizationConfig.setFontRenderType(value)
    }

    PreferenceSelect {
        label: I18n.tr("Font hinting")
        subtext: I18n.tr("Grid fitting for native text rendering")
        model: [
            {
                "value": "default",
                "label": I18n.tr("Default (Fontconfig)")
            },
            {
                "value": "vertical",
                "label": I18n.tr("Slight (Vertical)")
            },
            {
                "value": "none",
                "label": I18n.tr("None (Smooth)")
            }
        ]
        currentValue: PersonalizationConfig.fontHinting
        searchable: false
        inputRegionService: PopupInputRegionService
        onSelected: value => PersonalizationConfig.setFontHinting(value)
    }

    PreferenceSelect {
        last: true
        label: I18n.tr("UI font weight")
        subtext: I18n.tr("Adjust stroke thickness for regular interface text")
        model: [
            {
                "value": "regular",
                "label": I18n.tr("Regular (Default)")
            },
            {
                "value": "medium",
                "label": I18n.tr("Medium (Thicker)")
            }
        ]
        currentValue: PersonalizationConfig.fontUiWeight
        searchable: false
        inputRegionService: PopupInputRegionService
        onSelected: value => PersonalizationConfig.setFontUiWeight(value)
    }
}
