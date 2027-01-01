pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.shell
import qs.services.surfaces
import qs.services.theme
import qs.ui
import qs.commons.i18n
import qs.ui.preferences

ColumnLayout {
    id: root

    Layout.fillWidth: true
    spacing: M3Tokens.dp(2)

    PreferenceHeader {
        text: I18n.tr("Fonts")
    }

    PreferenceGroup {
        PreferenceSelect {
            id: uiFontSelect

            icon: "text_fields"
            label: I18n.tr("UI font")
            subtext: I18n.tr("Regular headings, body text, and controls")
            model: FontService.fontOptions
            currentValue: PersonalizationConfig.uiFontFamily
            searchable: true
            modified: PersonalizationConfig.uiFontFamily !== "Noto Sans"
            inputRegionService: PopupInputRegionService
            onSelected: value => PersonalizationConfig.setFontFamily("ui", value)
            onResetRequested: PersonalizationConfig.setFontFamily("ui", "Noto Sans")

            SettingsSearchAnchor {
                target: uiFontSelect
                anchorId: "theme.section.fonts"
            }
        }

        PreferenceSelect {
            icon: "terminal"
            label: I18n.tr("Monospace font")
            subtext: I18n.tr("Commands, paths, and technical information")
            model: FontService.fontOptions
            currentValue: PersonalizationConfig.monoFontFamily
            searchable: true
            modified: PersonalizationConfig.monoFontFamily !== "JetBrainsMono Nerd Font"
            inputRegionService: PopupInputRegionService
            onSelected: value => PersonalizationConfig.setFontFamily("mono", value)
            onResetRequested: PersonalizationConfig.setFontFamily("mono", "JetBrainsMono Nerd Font")
        }

        PreferenceSelect {
            icon: "pin"
            label: I18n.tr("Numeric font")
            subtext: I18n.tr("Time, percentages, and system values")
            model: FontService.fontOptions
            currentValue: PersonalizationConfig.numericFontFamily
            searchable: true
            modified: PersonalizationConfig.numericFontFamily !== "JetBrainsMono Nerd Font"
            inputRegionService: PopupInputRegionService
            onSelected: value => PersonalizationConfig.setFontFamily("numeric", value)
            onResetRequested: PersonalizationConfig.setFontFamily("numeric", "JetBrainsMono Nerd Font")
        }

        PreferenceSelect {
            icon: "title"
            label: I18n.tr("Expressive font")
            subtext: I18n.tr("Expressive visual components such as weather")
            model: FontService.fontOptions
            currentValue: PersonalizationConfig.expressiveFontFamily
            searchable: true
            modified: PersonalizationConfig.expressiveFontFamily !== "Google Sans Flex"
            inputRegionService: PopupInputRegionService
            onSelected: value => PersonalizationConfig.setFontFamily("expressive", value)
            onResetRequested: PersonalizationConfig.setFontFamily("expressive", "Google Sans Flex")
        }
    }

    // Progressive disclosure for expert rasterizer knobs.
    PreferenceCollapsibleGroup {
        title: I18n.tr("Font rendering")
        subtitle: I18n.tr("Rasterizer, hinting, and UI font weight")
        icon: "tune"
        expanded: false

        bodyComponent: Component {
            PreferenceGroup {
                connectTop: false

                PreferenceSelect {
                    icon: "display_settings"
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
                    icon: "grid_on"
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
                    icon: "format_bold"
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
        }
    }
}
