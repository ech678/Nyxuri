// Fork & Trim: end4-pC modules/ii/background/widgets/usercard/UserCardWidget.qml
// Wired to Nyxuri SystemIdentityService + AvatarService + leased WeatherService (zero Process).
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

    readonly property bool showWeather: widgetConfig.showWeather !== false
    readonly property bool showUptime: widgetConfig.showUptime !== false
    property string _weatherLeaseId: ""

    function syncWeatherLease() {
        if (root.showWeather && _weatherLeaseId === "") {
            _weatherLeaseId = WeatherService.allocateLeaseId("desktop-widgets-usercard");
            WeatherService.acquire(_weatherLeaseId);
        } else if (!root.showWeather && _weatherLeaseId !== "") {
            WeatherService.release(_weatherLeaseId);
            _weatherLeaseId = "";
        }
    }

    onShowWeatherChanged: syncWeatherLease()

    Component.onCompleted: {
        SystemIdentityService.setUptimeConsumer("desktop-widgets:usercard", true);
        syncWeatherLease();
    }

    Component.onDestruction: {
        SystemIdentityService.setUptimeConsumer("desktop-widgets:usercard", false);
        if (_weatherLeaseId !== "") {
            WeatherService.release(_weatherLeaseId);
            _weatherLeaseId = "";
        }
    }

    readonly property string greeting: {
        const h = new Date().getHours();
        if (h < 6) return I18n.tr("Good night");
        if (h < 12) return I18n.tr("Good morning");
        if (h < 18) return I18n.tr("Good afternoon");
        return I18n.tr("Good evening");
    }

    implicitWidth: 276
    implicitHeight: 152

    WidgetCard {
        anchors.fill: parent
        showSurface: root.showSurface
        surfaceColor: Appearance.m3colors.m3surfaceContainerHigh
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: NexusStyle.padding.large
        spacing: NexusStyle.spacing.medium

        RowLayout {
            Layout.fillWidth: true
            spacing: NexusStyle.spacing.medium

            Rectangle {
                width: 56
                height: 56
                radius: NexusStyle.rounding.full
                color: Appearance.m3colors.m3primaryContainer
                clip: true

                Image {
                    id: avatarImg

                    anchors.fill: parent
                    source: AvatarService.avatarUrl
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    visible: status === Image.Ready
                }

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "person"
                    iconSize: NexusStyle.icon.large
                    color: Appearance.m3colors.m3onPrimaryContainer
                    visible: avatarImg.status !== Image.Ready
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                StyledText {
                    text: root.greeting
                    font.pixelSize: NexusStyle.font.labelMedium
                    color: Appearance.m3colors.m3primary
                }

                StyledText {
                    Layout.fillWidth: true
                    text: SystemIdentityService.accountName
                    font.pixelSize: NexusStyle.font.titleLarge
                    font.weight: NexusStyle.font.titleWeight
                    color: Appearance.m3colors.m3onSurface
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.fillWidth: true
                    text: SystemIdentityService.hostName + " · " + SystemIdentityService.distroName
                    font.pixelSize: NexusStyle.font.bodySmall
                    color: Appearance.m3colors.m3onSurfaceVariant
                    elide: Text.ElideRight
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: NexusStyle.spacing.small

            Rectangle {
                visible: root.showUptime
                height: 28
                width: upRow.implicitWidth + NexusStyle.padding.medium * 2
                radius: NexusStyle.rounding.full
                color: Appearance.m3colors.m3surfaceContainerHighest

                RowLayout {
                    id: upRow

                    anchors.centerIn: parent
                    spacing: NexusStyle.spacing.extraSmall

                    MaterialSymbol {
                        text: "schedule"
                        iconSize: 14
                        color: Appearance.m3colors.m3primary
                    }

                    StyledText {
                        text: SystemIdentityService.uptimeCompactText || "—"
                        font.family: Fonts.mono
                        font.pixelSize: NexusStyle.font.labelSmall
                        color: Appearance.m3colors.m3onSurface
                    }
                }
            }

            Rectangle {
                visible: root.showWeather && WeatherService.hasValidData
                height: 28
                width: wxRow.implicitWidth + NexusStyle.padding.medium * 2
                radius: NexusStyle.rounding.full
                color: Appearance.m3colors.m3secondaryContainer

                RowLayout {
                    id: wxRow

                    anchors.centerIn: parent
                    spacing: NexusStyle.spacing.extraSmall

                    MaterialSymbol {
                        text: String(WeatherService.currentIconName || "cloud")
                        iconSize: 14
                        color: Appearance.m3colors.m3secondary
                    }

                    StyledText {
                        text: Math.round(UiPreferences.weatherTemperature(WeatherService.currentTemperatureC)) + "°"
                        font.family: Fonts.mono
                        font.pixelSize: NexusStyle.font.labelSmall
                        color: Appearance.m3colors.m3onSecondaryContainer
                    }
                }
            }

            Item { Layout.fillWidth: true }
        }
    }
}
