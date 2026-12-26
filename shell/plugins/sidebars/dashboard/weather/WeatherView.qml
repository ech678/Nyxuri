import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.services
import qs.commons.i18n
import "../../common"
import "WeatherChartMath.js" as WeatherChartMath
import "AirQualityMath.js" as AirQualityMath
import "WeatherViewMath.js" as WeatherViewMath

Item {
    id: root

    property string weatherLeaseId: ""
    Component.onCompleted: {
        weatherLeaseId = WeatherService.allocateLeaseId("weather-view");
        WeatherService.acquire(weatherLeaseId);
    }
    Component.onDestruction: {
        if (weatherLeaseId !== "")
            WeatherService.release(weatherLeaseId);
    }

    property bool foreground: false
    property bool presentationActive: false
    property bool embedded: false
    property real topChromeInset: 0
    property var weatherSourceOverride: null
    readonly property var weatherSource: weatherSourceOverride || WeatherService
    readonly property bool weatherAnimationActive: weatherBackground.animationTimerRunning
    readonly property int weatherTargetFps: weatherBackground.targetFps
    readonly property int weatherFrameInterval: weatherBackground.sceneFrameInterval
    readonly property string weatherSceneType: weatherBackground.weatherType
    readonly property int weatherSimulationFrameCount: weatherBackground.simulationFrameCount
    readonly property int weatherPaintCount: weatherBackground.paintCount
    readonly property real effectiveDpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
    property int contentMargin: 16
    property int headerHeight: 62
    property bool lightHeaderPalette: currentIsNight()
    property color headerInk: lightHeaderPalette ? Qt.rgba(0.96, 0.98, 1, 0.94) : Qt.rgba(0.09, 0.14, 0.2, 0.88)

    property color headerInkMuted: lightHeaderPalette ? Qt.rgba(0.87, 0.91, 0.98, 0.76) : Qt.rgba(0.2, 0.28, 0.38, 0.62)
    property color headerErrorInk: lightHeaderPalette ? Qt.rgba(1, 0.79, 0.82, 0.96) : Qt.rgba(0.62, 0.14, 0.18, 0.88)
    property real currentEpoch: Math.floor(Date.now() / 1000)

    function modelCount(model) {
        return WeatherChartMath.modelCount(model);
    }

    function fmtTemp(value) {
        return WeatherChartMath.finiteNumber(value) ? Math.round(UiPreferences.weatherTemperature(value)) + "°" : "--";
    }

    function fmtTempPlain(value) {
        return WeatherChartMath.finiteNumber(value) ? Math.round(UiPreferences.weatherTemperature(value)).toString() : "--";
    }

    function fmtTime(epoch) {
        if (!epoch)
            return "--";

        return UiPreferences.shortTime(new Date(epoch * 1000));
    }

    function fmtSpeed(ms) {
        return WeatherViewMath.fmtSpeed(ms);
    }

    function fmtPercent(value) {
        return WeatherViewMath.fmtPercent(value);
    }

    function fmtDistance(meters) {
        return WeatherViewMath.fmtDistance(meters);
    }

    function currentHour() {
        return new Date(root.currentEpoch * 1000).getHours();
    }

    function updatedText() {
        if (root.weatherSource.loading)
            return I18n.tr("Refreshing");

        if (root.weatherSource.status === "fresh" || root.weatherSource.status === "partial") {
            const date = new Date(root.weatherSource.lastUpdated);
            if (!isNaN(date.getTime()))
                return I18n.tr("Updated ") + UiPreferences.shortTime(date);
            return I18n.tr("Update pending");
        }
        if (root.weatherSource.status === "stale")
            return I18n.tr("Data is old");

        if (root.weatherSource.status === "error")
            return I18n.tr("Update failed");

        return I18n.tr("Update pending");
    }

    function dayLabel(index, epoch) {
        if (index === 0)
            return I18n.tr("Today");

        if (index === 1)
            return I18n.tr("Tomorrow");

        return epoch ? Qt.formatDateTime(new Date(epoch * 1000), "ddd") : "--";
    }

    function uvLevel(value) {
        return WeatherViewMath.uvLevel(value, text => I18n.tr(text));
    }

    function uvIndexBucket(value) {
        return WeatherViewMath.uvIndexBucket(value);
    }

    function windAccent(ms) {
        return WeatherViewMath.windAccent(ms);
    }

    function directionLabel(degree) {
        return WeatherViewMath.directionLabel(degree);
    }

    function activeHalfDay() {
        const day = today();
        const hour = currentHour();
        if (hour < 5)
            return day.night || ({});

        if (hour < 17)
            return day.day || ({});

        return day.night || ({});
    }

    function precipitationValueText() {
        return WeatherViewMath.precipitationValueText(root.activeHalfDay());
    }

    function precipitationDescriptionText() {
        return WeatherViewMath.precipitationDescriptionText(root.activeHalfDay(), root.currentHour(), text => I18n.tr(text));
    }

    function humidityWaveAccent() {
        return WeatherViewMath.humidityWaveAccent();
    }

    function visibilityDescription(meters) {
        return WeatherViewMath.visibilityDescription(meters, text => I18n.tr(text));
    }

    function aqiThresholds() {
        return AirQualityMath.thresholds();
    }

    function pollutantIndex(value, thresholds) {
        return AirQualityMath.pollutantIndex(value, thresholds);
    }

    function aqiLevelIndex(value) {
        return AirQualityMath.levelIndex(value);
    }

    function aqiPalette(level) {
        return AirQualityMath.palette(level);
    }

    function aqiLevelName(level) {
        return WeatherViewMath.aqiLevelName(level, text => I18n.tr(text));
    }

    function aqiSummary() {
        const air = root.weatherSource.currentAirQuality || ({});
        const value = AirQualityMath.aqiValue(air);
        if (isNaN(value))
            return ({
                    "value": NaN,
                    "level": "--",
                    "color": "#00e59b"
                });
        const level = aqiLevelIndex(value);
        return ({
                "value": value,
                "level": aqiLevelName(level),
                "color": aqiPalette(level)
            });
    }

    function pressureValueText(value) {
        return WeatherChartMath.finiteNumber(value) ? Number(value).toLocaleString(Qt.locale(), "f", 1) : "--";
    }

    function today() {
        return modelCount(root.weatherSource.dailyForecast) > 0 ? root.weatherSource.dailyForecast.get(0) : ({});
    }

    function currentIsNight() {
        const day = today();
        const sunrise = day.sunrise || 0;
        const sunset = day.sunset || 0;
        if (sunrise > 0 && sunset > 0) {
            const now = Math.floor(root.currentEpoch);
            return now < sunrise || now >= sunset;
        }
        const current = root.weatherSource.current();
        if (current && current.isDaylight !== undefined)
            return !current.isDaylight;

        const nextHour = modelCount(root.weatherSource.hourlyForecast) > 0 ? root.weatherSource.hourlyForecast.get(0) : ({});
        if (nextHour && nextHour.isDaylight !== undefined)
            return !nextHour.isDaylight;

        const name = (root.weatherSource.currentIconName || "").toLowerCase();
        if (name.indexOf("night") >= 0 || name.indexOf("_night") >= 0)
            return true;

        if (name.indexOf("day") >= 0 || name.indexOf("_day") >= 0)
            return false;

        return false;
    }

    onForegroundChanged: {
        if (root.foreground)
            root.currentEpoch = Math.floor(Date.now() / 1000);
    }

    Timer {
        interval: 60000
        running: root.foreground
        repeat: true
        onTriggered: root.currentEpoch = Math.floor(Date.now() / 1000)
    }

    Rectangle {
        id: weatherPanel

        anchors.fill: parent
        radius: root.embedded ? 0 : 30
        clip: true
        color: "transparent"

        Item {
            id: weatherBackgroundClip

            anchors.fill: parent
            layer.enabled: !root.embedded

            WeatherBackground {
                id: weatherBackground

                anchors.fill: parent
                weatherCode: root.weatherSource.currentWeatherCode
                iconName: root.weatherSource.currentIconName
                windSpeedMs: root.weatherSource.currentWindSpeedMs
                windGustsMs: root.weatherSource.currentWindGustsMs
                night: root.currentIsNight()
                rainBounceY: flick.y + dailyForecastCard.y - flick.contentY
                scrollProgress: Math.max(0, Math.min(1, flick.contentY / 340))
                animate: root.presentationActive
            }

            layer.effect: OpacityMask {

                maskSource: Rectangle {
                    width: weatherPanel.width
                    height: weatherPanel.height
                    radius: weatherPanel.radius
                }
            }
        }

        WeatherHeader {
            id: fixedHeader

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: root.topChromeInset
            locationText: root.weatherSource.locationName
            status: root.weatherSource.status
            loading: root.weatherSource.loading
            updatedText: root.updatedText()
            headerInk: root.headerInk
            headerInkMuted: root.headerInkMuted
            headerErrorInk: root.headerErrorInk
            headerHeight: root.headerHeight
            contentMargin: root.contentMargin
            onEditRequested: ActionGateway.requestSettingsOpen("language-region.section.region-weather-location")
            onRefreshRequested: root.weatherSource.refresh()
        }

        SidebarFlickable {
            id: flick
            refreshEnabled: root.foreground && !root.weatherSource.loading
            refreshing: root.weatherSource.loading
            onRefreshRequested: root.weatherSource.refresh()

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: fixedHeader.bottom
            anchors.bottom: parent.bottom
            anchors.topMargin: root.contentMargin
            anchors.leftMargin: root.contentMargin
            anchors.rightMargin: root.contentMargin
            anchors.bottomMargin: root.contentMargin
            maskCornerRadius: 26
            maskTopCorners: true
            maskBottomCorners: true
            contentWidth: width
            contentHeight: contentColumn.implicitHeight + 4 + flick.contentTopInset

            Column {
                id: contentColumn
                y: flick.contentTopInset

                width: flick.width
                spacing: 14 + flick.sectionExpansion

                WeatherCurrentSummary {
                    id: currentSummary

                    width: parent.width
                    weatherText: root.weatherSource.currentWeatherText
                    temperatureText: root.fmtTempPlain(root.weatherSource.currentTemperatureC)
                    feelsLikeText: I18n.tr("Feels like: ") + root.fmtTemp(root.weatherSource.currentFeelsLikeC)
                    highLowText: I18n.tr("High ") + root.fmtTemp(root.today().temperatureMaxC) + I18n.tr(" · Low ") + root.fmtTemp(root.today().temperatureMinC)
                    weatherCode: root.weatherSource.currentWeatherCode
                    iconName: root.weatherSource.currentIconName
                    night: root.currentIsNight()
                    presentationActive: root.presentationActive
                    viewportContentY: flick.contentY
                    viewportHeight: flick.height
                    detailExpansion: flick.detailExpansion
                    headerInk: root.headerInk
                }

                DailyForecastTrendCard {
                    id: dailyForecastCard

                    width: parent.width
                    height: 452
                    sourceModel: root.weatherSource.dailyTrendForecast
                    normalsSource: root.weatherSource
                    foreground: root.presentationActive && dailyForecastCard.y + dailyForecastCard.height >= flick.contentY && dailyForecastCard.y <= flick.contentY + flick.height
                }

                HourlyForecastTrendCard {
                    id: hourlyForecastCard

                    width: parent.width
                    height: 340
                    sourceModel: root.weatherSource.hourlyForecast
                    normalsSource: root.weatherSource
                    foreground: root.presentationActive && hourlyForecastCard.y + hourlyForecastCard.height >= flick.contentY && hourlyForecastCard.y <= flick.contentY + flick.height
                }

                WeatherDetailsGrid {
                    id: detailsGrid

                    width: parent.width
                    weatherSource: root.weatherSource
                    today: root.today()
                    currentEpoch: root.currentEpoch
                    presentationActive: root.presentationActive
                    viewportContentY: flick.contentY
                    viewportHeight: flick.height
                    sectionExpansion: flick.sectionExpansion
                    precipitationValue: root.precipitationValueText()
                    precipitationDescription: root.precipitationDescriptionText()
                    windValue: root.fmtSpeed(root.weatherSource.currentWindSpeedMs)
                    windDetail: I18n.tr("Gusts ") + root.fmtSpeed(root.weatherSource.currentWindGustsMs) + " · " + root.directionLabel(root.weatherSource.currentWindDirection)
                    windAccent: root.windAccent(root.weatherSource.currentWindSpeedMs)
                    aqiSummary: root.aqiSummary()
                    humidityText: root.fmtPercent(root.weatherSource.currentRelativeHumidity)
                    dewPointText: root.fmtTemp(root.weatherSource.currentDewPointC)
                    humidityAccent: root.humidityWaveAccent()
                    uvLevelText: root.uvLevel(root.weatherSource.currentUvIndex)
                    uvBucket: root.uvIndexBucket(root.weatherSource.currentUvIndex)
                    pressureText: root.pressureValueText(root.weatherSource.currentPressureHpa)
                    sunRiseText: root.fmtTime(root.today().sunrise)
                    sunSetText: root.fmtTime(root.today().sunset)
                    moonRiseText: root.fmtTime(root.today().moonrise)
                    moonSetText: root.fmtTime(root.today().moonset)
                }

                Item {

                    width: 1
                    height: 26
                }
            }
        }
    }

    // Keep the one-pixel outline outside the OpacityMask texture. Rendering it
    // into the masked layer made the already antialiased stroke pass through a
    // second alpha resampling step, which softened the stable rounded edge.
    Rectangle {
        anchors.fill: weatherPanel
        visible: !root.embedded
        color: "transparent"
        radius: weatherPanel.radius
        border.width: 1 / root.effectiveDpr
        border.color: Qt.rgba(Appearance.colors.colOutlineVariant.r, Appearance.colors.colOutlineVariant.g, Appearance.colors.colOutlineVariant.b, 0.34)
    }
}
