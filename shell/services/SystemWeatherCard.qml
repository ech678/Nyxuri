import QtQuick
import QtQuick.Effects
import M3Shapes
import qs.commons
import qs.ui
import qs.services
import qs.commons.i18n

Item {
    id: root

    property string weatherLeaseId: ""
    Component.onCompleted: {
        weatherLeaseId = WeatherService.allocateLeaseId("system-weather-card");
        WeatherService.acquire(weatherLeaseId);
    }
    Component.onDestruction: {
        if (weatherLeaseId !== "")
            WeatherService.release(weatherLeaseId);
    }

    readonly property bool dataAvailable: WeatherService.hasValidData
    readonly property string temperature: root.dataAvailable && isFinite(Number(
                                                                             WeatherService.currentTemperatureC))
                                          ? Math.round(UiPreferences.weatherTemperature(
                                                           WeatherService.currentTemperatureC)) + "°" : "--°"
    readonly property string weatherIcon: root.dataAvailable && String(WeatherService.currentIconName
                                                                       || "").length > 0
                                          ? WeatherService.currentIconName : "cloud"

    implicitWidth: backgroundShape.implicitWidth
    implicitHeight: backgroundShape.implicitHeight
    Accessible.name: I18n.tr("Weather,") + root.temperature + "，" + (root.dataAvailable
                                                                     ? WeatherService.currentWeatherText :
                                                                       I18n.tr("Weather unavailable"))

    MaterialShape {
        id: backgroundShape

        anchors.centerIn: parent
        width: implicitWidth
        height: implicitHeight
        shape: MaterialShape.Pill
        color: Appearance.colors.colPrimaryContainer
        implicitSize: 200
        layer.enabled: true

        Text {
            text: root.temperature
            color: Appearance.colors.colPrimary
            renderType: Fonts.renderType
            font.hintingPreference: Fonts.hintingPreference

            anchors {
                top: parent.top
                right: parent.right
                topMargin: 20
                rightMargin: 16
            }

            font {
                family: Fonts.expressive
                pixelSize: NexusStyle.font.displayLarge
                weight: Font.Medium
            }
        }

        MaterialSymbol {
            text: root.weatherIcon
            iconSize: 80
            color: Appearance.colors.colOnPrimaryContainer

            anchors {
                left: parent.left
                bottom: parent.bottom
                leftMargin: 16
                bottomMargin: 20
            }
        }

        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Appearance.colors.colShadow
            shadowBlur: 0.8
            shadowVerticalOffset: 4
            shadowHorizontalOffset: 0
            autoPaddingEnabled: true
        }
    }
}
