import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.ui
import qs.services
import qs.commons.i18n
import "../common"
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
        radius: 30
        clip: true
        color: "transparent"

        // Only the full-bleed background needs a rounded offscreen mask. The
        // scrolling cards stay on the normal scene-graph path.
        Item {
            id: weatherBackgroundClip

            anchors.fill: parent
            layer.enabled: true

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

        Rectangle {
            id: fixedHeader

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: root.headerHeight + root.contentMargin
            color: "transparent"
            border.width: 0

            ColumnLayout {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: root.contentMargin
                anchors.rightMargin: root.contentMargin
                anchors.topMargin: root.contentMargin
                height: root.headerHeight
                spacing: 5

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 7

                        Text {
                            text: "location_on"
                            renderType: Fonts.renderType === Text.CurveRendering ? Text.CurveRendering : Text.NativeRendering
                            font.hintingPreference: Font.PreferNoHinting
                            color: root.headerInkMuted
                            font.family: Fonts.materialSymbolsOutlined
                            font.pixelSize: NexusStyle.icon.small
                            Layout.preferredWidth: 20
                            Layout.alignment: Qt.AlignVCenter
                            horizontalAlignment: Text.AlignHCenter
                        }

                        Text {
                            text: root.weatherSource.locationName || I18n.tr("Weather")
                            renderType: Fonts.renderType
                            font.hintingPreference: Fonts.hintingPreference
                            color: root.headerInk
                            font.family: Fonts.ui
                            font.pixelSize: NexusStyle.font.bodyLarge
                            font.bold: true
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }

                    IconButton {
                        controlSize: 38
                        Layout.alignment: Qt.AlignVCenter
                        iconName: "edit"
                        iconSize: 22
                        iconColor: root.headerInk
                        accessibleName: I18n.tr("Edit weather location")
                        hoverStateLayerColor: Qt.rgba(root.headerInkMuted.r, root.headerInkMuted.g, root.headerInkMuted.b, 0.1)
                        pressedStateLayerColor: Qt.rgba(root.headerInkMuted.r, root.headerInkMuted.g, root.headerInkMuted.b, 0.18)
                        onClicked: ActionGateway.requestSettingsOpen("language-region.section.region-weather-location")
                    }

                    IconButton {
                        controlSize: 38
                        Layout.alignment: Qt.AlignVCenter
                        enabled: !root.weatherSource.loading
                        iconName: "refresh"
                        iconSize: 22
                        iconColor: root.headerInk
                        accessibleName: I18n.tr("Refresh weather")
                        hoverStateLayerColor: Qt.rgba(root.headerInkMuted.r, root.headerInkMuted.g, root.headerInkMuted.b, 0.1)
                        pressedStateLayerColor: Qt.rgba(root.headerInkMuted.r, root.headerInkMuted.g, root.headerInkMuted.b, 0.18)
                        onClicked: root.weatherSource.refresh()
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 7

                    Text {
                        text: "schedule"
                        renderType: Fonts.renderType === Text.CurveRendering ? Text.CurveRendering : Text.NativeRendering
                        font.hintingPreference: Font.PreferNoHinting
                        color: root.weatherSource.status === "stale" || root.weatherSource.status === "error" ? root.headerErrorInk : root.headerInkMuted
                        font.family: Fonts.materialSymbolsOutlined
                        font.pixelSize: NexusStyle.icon.small
                        Layout.preferredWidth: 20
                        Layout.alignment: Qt.AlignVCenter
                        horizontalAlignment: Text.AlignHCenter
                    }

                    Text {
                        text: updatedText()
                        renderType: Fonts.renderType
                        font.hintingPreference: Fonts.hintingPreference
                        color: root.weatherSource.status === "stale" || root.weatherSource.status === "error" ? root.headerErrorInk : root.headerInk
                        font.family: Fonts.mono
                        font.pixelSize: NexusStyle.font.monoSmall
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }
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
            contentWidth: width
            contentHeight: contentColumn.implicitHeight + 4 + flick.contentTopInset

            Column {
                id: contentColumn
                y: flick.contentTopInset

                width: flick.width
                spacing: 14 + flick.sectionExpansion

                Item {
                    id: currentSummary

                    width: parent.width
                    // Fixed design sizes give the full-height sidebar a balanced
                    // hero while preserving forecast density; shorter outputs simply scroll.
                    height: 408 + flick.detailExpansion * 4

                    Column {
                        id: currentConditionsColumn

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8 + flick.detailExpansion

                        Text {
                            width: parent.width
                            text: root.weatherSource.currentWeatherText || I18n.tr("Unknown")
                            renderType: Fonts.renderType
                            font.hintingPreference: Fonts.hintingPreference
                            color: root.headerInk
                            font.family: Fonts.ui
                            font.pixelSize: NexusStyle.font.headlineSmall
                            font.bold: true
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                        }

                        Item {
                            id: currentVisual

                            anchors.horizontalCenter: parent.horizontalCenter
                            width: tempText.implicitWidth + weatherHeroIcon.width - 18
                            height: Math.max(tempText.implicitHeight, weatherHeroIcon.height + 12)

                            Text {
                                id: tempText

                                renderType: Fonts.renderType
                                font.hintingPreference: Fonts.hintingPreference
                                anchors.left: parent.left
                                anchors.bottom: parent.bottom
                                text: fmtTempPlain(root.weatherSource.currentTemperatureC)
                                color: root.headerInk
                                font.family: Fonts.numeric
                                font.pixelSize: Math.min(132, currentSummary.width * 0.3)
                                font.bold: true
                                font.letterSpacing: 0
                            }

                            MeteoIcon {
                                id: weatherHeroIcon

                                width: Math.min(108, currentSummary.width * 0.25)
                                height: width
                                anchors.right: parent.right
                                anchors.top: parent.top
                                weatherCode: root.weatherSource.currentWeatherCode
                                iconName: root.weatherSource.currentIconName
                                night: root.currentIsNight()
                                color: root.headerInk
                                playing: root.presentationActive && currentSummary.y + currentSummary.height >= flick.contentY && currentSummary.y <= flick.contentY + flick.height
                            }
                        }

                        Text {
                            width: parent.width
                            text: I18n.tr("Feels like: ") + fmtTemp(root.weatherSource.currentFeelsLikeC)
                            renderType: Fonts.renderType
                            font.hintingPreference: Fonts.hintingPreference
                            color: root.headerInk
                            font.family: Fonts.ui
                            font.pixelSize: NexusStyle.font.bodyLarge
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            text: I18n.tr("High ") + fmtTemp(today().temperatureMaxC) + I18n.tr(" · Low ") + fmtTemp(today().temperatureMinC)
                            renderType: Fonts.renderType
                            font.hintingPreference: Fonts.hintingPreference
                            color: root.headerInk
                            font.family: Fonts.ui
                            font.pixelSize: NexusStyle.font.bodyLarge
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                        }
                    }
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

                RowLayout {
                    id: precipitationWindRow

                    width: parent.width
                    spacing: 10

                    WeatherRevealCard {
                        id: precipitationReveal

                        Layout.preferredWidth: (parent.width - parent.spacing) / 2
                        Layout.preferredHeight: Layout.preferredWidth
                        contentTop: precipitationWindRow.y
                        viewportContentY: flick.contentY
                        viewportHeight: flick.height
                        activationEnabled: root.presentationActive
                        staggerIndex: 0

                        WeatherPrecipitationCard {
                            anchors.fill: parent
                            valueText: precipitationValueText()
                            descriptionText: precipitationDescriptionText()
                            animationEnabled: true
                            animationActive: precipitationReveal.contentAnimationActive
                        }
                    }

                    WeatherRevealCard {
                        id: windReveal

                        Layout.preferredWidth: (parent.width - parent.spacing) / 2
                        Layout.preferredHeight: Layout.preferredWidth
                        contentTop: precipitationWindRow.y
                        viewportContentY: flick.contentY
                        viewportHeight: flick.height
                        activationEnabled: root.presentationActive
                        staggerIndex: 1

                        WeatherWindCard {
                            anchors.fill: parent
                            directionDegrees: root.weatherSource.currentWindDirection
                            valueText: fmtSpeed(root.weatherSource.currentWindSpeedMs)
                            detailText: I18n.tr("Gusts ") + fmtSpeed(root.weatherSource.currentWindGustsMs) + " · " + directionLabel(root.weatherSource.currentWindDirection)
                            accent: windAccent(root.weatherSource.currentWindSpeedMs)
                            animationEnabled: true
                            animationActive: windReveal.contentAnimationActive
                        }
                    }
                }

                RowLayout {
                    id: aqiHumidityRow

                    width: parent.width
                    spacing: 10

                    WeatherRevealCard {
                        id: aqiReveal

                        Layout.preferredWidth: (parent.width - parent.spacing) / 2
                        Layout.preferredHeight: Layout.preferredWidth
                        contentTop: aqiHumidityRow.y
                        viewportContentY: flick.contentY
                        viewportHeight: flick.height
                        activationEnabled: root.presentationActive
                        staggerIndex: 0

                        WeatherAqiCard {
                            anchors.fill: parent
                            aqiValue: aqiSummary().value
                            levelText: aqiSummary().level
                            accent: aqiSummary().color
                            animationEnabled: true
                            animationActive: aqiReveal.contentAnimationActive
                        }
                    }

                    WeatherRevealCard {
                        id: humidityReveal

                        Layout.preferredWidth: (parent.width - parent.spacing) / 2
                        Layout.preferredHeight: Layout.preferredWidth
                        contentTop: aqiHumidityRow.y
                        viewportContentY: flick.contentY
                        viewportHeight: flick.height
                        activationEnabled: root.presentationActive
                        staggerIndex: 1

                        WeatherHumidityCard {
                            anchors.fill: parent
                            humidityValue: root.weatherSource.currentRelativeHumidity
                            humidityText: fmtPercent(root.weatherSource.currentRelativeHumidity)
                            dewPointText: fmtTemp(root.weatherSource.currentDewPointC)
                            accent: humidityWaveAccent()
                            animationEnabled: true
                            animationActive: humidityReveal.contentAnimationActive
                        }
                    }
                }

                RowLayout {
                    id: uvVisibilityRow

                    width: parent.width
                    spacing: 10

                    WeatherRevealCard {
                        id: uvReveal

                        Layout.preferredWidth: (parent.width - parent.spacing) / 2
                        Layout.preferredHeight: Layout.preferredWidth
                        contentTop: uvVisibilityRow.y
                        viewportContentY: flick.contentY
                        viewportHeight: flick.height
                        activationEnabled: root.presentationActive
                        staggerIndex: 0

                        WeatherUvCard {
                            anchors.fill: parent
                            value: root.weatherSource.currentUvIndex
                            level: uvLevel(root.weatherSource.currentUvIndex)
                            activeIndex: uvIndexBucket(root.weatherSource.currentUvIndex)
                            animationEnabled: true
                            animationActive: uvReveal.contentAnimationActive
                        }
                    }

                    WeatherRevealCard {
                        id: visibilityReveal

                        Layout.preferredWidth: (parent.width - parent.spacing) / 2
                        Layout.preferredHeight: Layout.preferredWidth
                        contentTop: uvVisibilityRow.y
                        viewportContentY: flick.contentY
                        viewportHeight: flick.height
                        activationEnabled: root.presentationActive
                        staggerIndex: 1

                        WeatherVisibilityCard {
                            anchors.fill: parent
                            visibilityMeters: root.weatherSource.currentVisibilityM
                            animationEnabled: true
                            animationActive: visibilityReveal.contentAnimationActive
                        }
                    }
                }

                RowLayout {
                    id: pressureSunRow

                    width: parent.width
                    spacing: 10

                    WeatherRevealCard {
                        id: pressureReveal

                        Layout.preferredWidth: (parent.width - parent.spacing) / 2
                        Layout.preferredHeight: Layout.preferredWidth
                        contentTop: pressureSunRow.y
                        viewportContentY: flick.contentY
                        viewportHeight: flick.height
                        activationEnabled: root.presentationActive
                        staggerIndex: 0

                        WeatherPressureCard {
                            anchors.fill: parent
                            pressureValue: root.weatherSource.currentPressureHpa
                            valueText: pressureValueText(root.weatherSource.currentPressureHpa)
                            unitText: "hPa"
                            animationEnabled: true
                            animationActive: pressureReveal.contentAnimationActive
                        }
                    }

                    WeatherRevealCard {
                        id: sunReveal

                        Layout.preferredWidth: (parent.width - parent.spacing) / 2
                        Layout.preferredHeight: Layout.preferredWidth
                        contentTop: pressureSunRow.y
                        viewportContentY: flick.contentY
                        viewportHeight: flick.height
                        activationEnabled: root.presentationActive
                        staggerIndex: 1

                        WeatherAstroCard {
                            anchors.fill: parent
                            moon: false
                            riseText: fmtTime(today().sunrise)
                            setText: fmtTime(today().sunset)
                            riseEpoch: today().sunrise || 0
                            setEpoch: today().sunset || 0
                            currentEpoch: root.currentEpoch
                            animationEnabled: true
                            animationActive: sunReveal.contentAnimationActive
                        }
                    }
                }

                RowLayout {
                    id: moonRow

                    width: parent.width
                    spacing: 10

                    WeatherRevealCard {
                        id: moonReveal

                        Layout.preferredWidth: (parent.width - parent.spacing) / 2
                        Layout.preferredHeight: Layout.preferredWidth
                        contentTop: moonRow.y
                        viewportContentY: flick.contentY
                        viewportHeight: flick.height
                        activationEnabled: root.presentationActive
                        staggerIndex: 0

                        WeatherAstroCard {
                            anchors.fill: parent
                            moon: true
                            riseText: fmtTime(today().moonrise)
                            setText: fmtTime(today().moonset)
                            riseEpoch: today().moonrise || 0
                            setEpoch: today().moonset || 0
                            currentEpoch: root.currentEpoch
                            phaseAngle: today().moonPhaseAngle || 0
                            animationEnabled: true
                            animationActive: moonReveal.contentAnimationActive
                        }
                    }
                }

                Item {

                    width: 1
                    height: 8
                }
            }
        }
    }

    // Keep the one-pixel outline outside the OpacityMask texture. Rendering it
    // into the masked layer made the already antialiased stroke pass through a
    // second alpha resampling step, which softened the stable rounded edge.
    Rectangle {
        anchors.fill: weatherPanel
        color: "transparent"
        radius: weatherPanel.radius
        border.width: 1 / root.effectiveDpr
        border.color: Qt.rgba(Appearance.colors.colOutlineVariant.r, Appearance.colors.colOutlineVariant.g, Appearance.colors.colOutlineVariant.b, 0.34)
    }

    component SectionCard: Rectangle {
        id: card

        property string title: ""
        property string icon: ""
        default property alias content: contentLayer.data

        radius: 26
        color: BlurService.opaqueBackgroundColor(Appearance.m3colors.m3surfaceContainer)
        border.width: 1
        border.color: Qt.rgba(Appearance.colors.colOutlineVariant.r, Appearance.colors.colOutlineVariant.g, Appearance.colors.colOutlineVariant.b, 0.55)

        Row {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.leftMargin: 18
            anchors.topMargin: 16
            spacing: 8

            Text {
                text: card.icon
                renderType: Fonts.renderType === Text.CurveRendering ? Text.CurveRendering : Text.NativeRendering
                font.hintingPreference: Font.PreferNoHinting
                color: Appearance.colors.colOnSurface
                font.family: Fonts.materialSymbolsOutlined
                font.pixelSize: NexusStyle.icon.small
                anchors.verticalCenter: parent.verticalCenter
            }

            Text {
                text: card.title
                renderType: Fonts.renderType
                font.hintingPreference: Fonts.hintingPreference
                color: Appearance.colors.colOnSurface
                font.family: Fonts.ui
                font.bold: true
                font.pixelSize: NexusStyle.font.bodyMedium
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        Item {
            id: contentLayer

            anchors.fill: parent
            anchors.margins: 14
        }
    }
}
