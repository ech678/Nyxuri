pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.shell
import qs.services.surfaces
import qs.commons.i18n
import qs.ui
import qs.ui.preferences
import "../sections"

// Language & region page: balanced into 3 PreferenceGroups:
// Language & time | Units | Weather location (flattened LocationPicker).
NexusPageBase {
    id: root

    title: SpotlightCatalog.title("language-region")

    readonly property Item searchLeaf: root.flickable

    property var parentModal: null
    property bool presentationActive: false

    signal navigateRequested(string pageId)

    function closeChildWindows() {
        locationPicker.closeChildWindows();
    }

    readonly property var languageOptions: I18nService.supportedLanguages.map(lang => ({
                "label": lang.label,
                "value": lang.code
            }))
    readonly property var temperatureOptions: [
        {
            "label": "°C",
            "value": "celsius"
        },
        {
            "label": "°F",
            "value": "fahrenheit"
        }
    ]
    readonly property var clockOptions: [
        {
            "label": I18n.tr("24-hour"),
            "value": "24"
        },
        {
            "label": I18n.tr("12-hour"),
            "value": "12"
        }
    ]

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: M3Tokens.dp(2)

        // 1. Language & time
        PreferenceHeader {
            first: true
            text: I18n.tr("Language & time")
        }

        PreferenceGroup {
            PreferenceSelect {
                id: languageSelect

                icon: "language"
                label: I18n.tr("Interface language")
                subtext: I18n.tr("The language used in the shell UI")
                model: root.languageOptions
                currentValue: UiPreferences.language
                inputRegionService: PopupInputRegionService
                onSelected: value => UiPreferences.setLanguage(value)

                SettingsSearchAnchor {
                    target: languageSelect
                    anchorId: "language-region.section.language"
                }
            }

            PreferenceSelect {
                id: clockSelect

                icon: "schedule"
                label: I18n.tr("Clock format")
                subtext: I18n.tr("How times are shown across the shell")
                model: root.clockOptions
                currentValue: UiPreferences.useTwelveHourClock ? "12" : "24"
                inputRegionService: PopupInputRegionService
                onSelected: value => UiPreferences.setUseTwelveHourClock(value === "12")

                SettingsSearchAnchor {
                    target: clockSelect
                    anchorId: "language-region.section.time-date"
                }
            }
        }

        // 2. Units
        PreferenceHeader {
            text: I18n.tr("Units")
        }

        PreferenceGroup {
            PreferenceSelect {
                id: weatherUnitsSelect

                icon: "thermostat"
                label: I18n.tr("Weather temperature")
                subtext: I18n.tr("Units for weather temperatures")
                model: root.temperatureOptions
                currentValue: UiPreferences.weatherTemperatureUnit
                inputRegionService: PopupInputRegionService
                onSelected: value => UiPreferences.setWeatherTemperatureUnit(value)

                SettingsSearchAnchor {
                    target: weatherUnitsSelect
                    anchorId: "language-region.section.units"
                }
            }

            PreferenceSelect {
                icon: "device_thermostat"
                label: I18n.tr("Hardware temperature")
                subtext: I18n.tr("Units for CPU and GPU temperatures")
                model: root.temperatureOptions
                currentValue: UiPreferences.systemTemperatureUnit
                inputRegionService: PopupInputRegionService
                onSelected: value => UiPreferences.setSystemTemperatureUnit(value)
            }
        }

        // 3. Weather location (flattened card, zero nesting)
        PreferenceHeader {
            text: I18n.tr("Region & weather location")
        }

        PreferenceGroup {
            ConnectedRect {
                id: locationCard

                Layout.fillWidth: true
                implicitHeight: locationPicker.implicitHeight + M3Tokens.padding.large * 2

                LocationPicker {
                    id: locationPicker

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: M3Tokens.padding.largeIncreased
                    anchors.rightMargin: M3Tokens.padding.largeIncreased
                    parentModal: root.parentModal
                    active: root.presentationActive && root.visible
                }

                SettingsSearchAnchor {
                    target: locationCard
                    anchorId: "language-region.section.region-weather-location"
                }
            }
        }
    }
}
