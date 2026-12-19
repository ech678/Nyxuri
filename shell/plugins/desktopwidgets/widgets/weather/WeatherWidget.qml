// Fork & Trim: end4-pC modules/ii/background/widgets/weather/WeatherWidget.qml
// Wired to Nyxuri WeatherService with explicit acquire/release lease.
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.services
import qs.commons.i18n
import "../.."

Item {
    id: root

    property var instanceData: null
    property var widgetConfig: ({})
    property bool showSurface: true
    property Item frameItem: null

    readonly property string sizeMode: String(widgetConfig.sizeMode || "1x2")
    readonly property bool hasData: WeatherService.hasValidData
    readonly property string tempText: hasData && isFinite(Number(WeatherService.currentTemperatureC))
        ? Math.round(UiPreferences.weatherTemperature(WeatherService.currentTemperatureC)) + "°"
        : "--°"
    readonly property string feelsLikeText: hasData && isFinite(Number(WeatherService.currentFeelsLikeC))
        ? I18n.tr("Feels ") + Math.round(UiPreferences.weatherTemperature(WeatherService.currentFeelsLikeC)) + "°"
        : ""
    readonly property string iconName: hasData && String(WeatherService.currentIconName || "").length > 0
        ? WeatherService.currentIconName
        : "cloud"
    readonly property var forecastSlice: Array.isArray(WeatherService.dailyForecast)
        ? WeatherService.dailyForecast.slice(0, 4)
        : []

    property string _leaseId: ""

    Component.onCompleted: {
        _leaseId = WeatherService.allocateLeaseId("desktop-widgets-weather");
        WeatherService.acquire(_leaseId);
    }

    Component.onDestruction: {
        if (_leaseId !== "")
            WeatherService.release(_leaseId);
    }

    implicitWidth: sizeMode === "1x1" ? 156 : 276
    implicitHeight: sizeMode === "2x2" ? 240 : 148

    WidgetCard {
        anchors.fill: parent
        showSurface: root.showSurface
        surfaceColor: Appearance.m3colors.m3secondaryContainer
    }

    // 1x1 compact layout
    ColumnLayout {
        anchors.centerIn: parent
        visible: root.sizeMode === "1x1"
        spacing: NexusStyle.spacing.extraSmall

        MaterialSymbol {
            Layout.alignment: Qt.AlignHCenter
            text: root.iconName
            iconSize: NexusStyle.icon.large
            color: Appearance.m3colors.m3secondary
        }

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: root.tempText
            font.pixelSize: NexusStyle.font.headlineMedium
            font.weight: NexusStyle.font.headlineWeight
            color: Appearance.m3colors.m3onSecondaryContainer
        }

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: root.hasData ? WeatherService.locationName : I18n.tr("Offline")
            font.pixelSize: NexusStyle.font.labelSmall
            color: Appearance.m3colors.m3onSecondaryContainer
            opacity: 0.78
            elide: Text.ElideRight
        }
    }

    // 1x2 wide & 2x2 forecast layouts
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: NexusStyle.padding.large
        visible: root.sizeMode !== "1x1"
        spacing: NexusStyle.spacing.small

        RowLayout {
            Layout.fillWidth: true
            spacing: NexusStyle.spacing.medium

            MaterialSymbol {
                text: root.iconName
                iconSize: NexusStyle.icon.extraLarge
                color: Appearance.m3colors.m3secondary
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                StyledText {
                    text: root.tempText
                    font.pixelSize: NexusStyle.font.headlineLarge
                    font.weight: NexusStyle.font.headlineWeight
                    color: Appearance.m3colors.m3onSecondaryContainer
                }

                StyledText {
                    Layout.fillWidth: true
                    text: root.hasData
                        ? (WeatherService.currentWeatherText + (root.feelsLikeText ? " · " + root.feelsLikeText : ""))
                        : I18n.tr("Weather unavailable")
                    font.pixelSize: NexusStyle.font.bodySmall
                    color: Appearance.m3colors.m3onSecondaryContainer
                    opacity: 0.85
                    elide: Text.ElideRight
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: NexusStyle.spacing.small

            StyledText {
                Layout.fillWidth: true
                text: root.hasData ? WeatherService.locationName : ""
                font.pixelSize: NexusStyle.font.labelMedium
                font.weight: NexusStyle.font.labelMediumWeight
                color: Appearance.m3colors.m3secondary
                elide: Text.ElideRight
            }

            StyledText {
                visible: root.hasData && isFinite(Number(WeatherService.currentRelativeHumidity))
                text: Math.round(Number(WeatherService.currentRelativeHumidity)) + "%"
                font.pixelSize: NexusStyle.font.labelSmall
                color: Appearance.m3colors.m3onSecondaryContainer
                opacity: 0.75
            }
        }

        // Daily forecast strip (2x2 only)
        Rectangle {
            visible: root.sizeMode === "2x2"
            Layout.fillWidth: true
            height: 1
            color: Appearance.applyAlpha(Appearance.m3colors.m3onSecondaryContainer, 0.14)
        }

        RowLayout {
            visible: root.sizeMode === "2x2" && root.forecastSlice.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: NexusStyle.spacing.small

            Repeater {
                model: root.forecastSlice

                delegate: ColumnLayout {
                    required property var modelData
                    readonly property string dayLabel: modelData.date
                        ? Qt.formatDate(new Date(String(modelData.date) + "T12:00:00"), "ddd")
                        : "—"
                    readonly property real maxC: Number(modelData.maxTempC ?? modelData.temperatureMaxC ?? NaN)
                    readonly property real minC: Number(modelData.minTempC ?? modelData.temperatureMinC ?? NaN)

                    Layout.fillWidth: true
                    spacing: 2

                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: dayLabel
                        font.pixelSize: NexusStyle.font.labelSmall
                        color: Appearance.m3colors.m3onSecondaryContainer
                        opacity: 0.78
                    }

                    MaterialSymbol {
                        Layout.alignment: Qt.AlignHCenter
                        text: String(modelData.iconName || "cloud")
                        iconSize: NexusStyle.icon.small
                        color: Appearance.m3colors.m3secondary
                    }

                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: isFinite(maxC) ? Math.round(UiPreferences.weatherTemperature(maxC)) + "°" : "—"
                        font.pixelSize: NexusStyle.font.labelMedium
                        font.weight: NexusStyle.font.labelMediumWeight
                        color: Appearance.m3colors.m3onSecondaryContainer
                    }

                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: isFinite(minC) ? Math.round(UiPreferences.weatherTemperature(minC)) + "°" : ""
                        font.pixelSize: NexusStyle.font.labelSmall
                        color: Appearance.m3colors.m3onSecondaryContainer
                        opacity: 0.65
                    }
                }
            }
        }
    }
}
