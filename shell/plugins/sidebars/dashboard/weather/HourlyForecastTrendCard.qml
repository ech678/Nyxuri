import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.services
import qs.ui
import "WeatherChartMath.js" as WeatherChartMath
import qs.commons.i18n

Rectangle {
    id: root

    property var sourceModel
    property var normalsSource
    property real itemWidth: trendFlick.width > 0 ? trendFlick.width / 6 : 122
    property int maxItems: 25
    property int currentTab: 0
    property bool foreground: false
    property var displayTemperatureDomain: [0, 1]
    readonly property int normalMonth: new Date().getMonth() + 1
    readonly property real normalDaytimeC: normalTemperature(true)
    readonly property real normalNighttimeC: normalTemperature(false)

    function modelCount() {
        return WeatherChartMath.sourceCount(root.sourceModel, root.maxItems);
    }

    function itemAt(index) {
        return WeatherChartMath.itemAt(root.sourceModel, index);
    }

    function valueAt(map, key, fallback) {
        return WeatherChartMath.valueAt(map, key, fallback);
    }

    function fmtTemp(value) {
        return value !== undefined && value !== null && !isNaN(value) ? Math.round(UiPreferences.weatherTemperature(value)) + "°" : "--";
    }

    function fmtRain(value) {
        if (value === undefined || value === null || isNaN(value) || value <= 0)
            return "";

        return Number(value).toFixed(value < 10 ? 1 : 0).replace(/\.0$/, "");
    }

    function normalTemperature(daytime) {
        return WeatherChartMath.normalTemperature(root.normalsSource, root.normalMonth, daytime);
    }

    function forecastTemperatures() {
        return WeatherChartMath.forecastTemperatures(root.sourceModel, root.maxItems, false);
    }

    function updateTemperatureDomain() {
        root.displayTemperatureDomain = WeatherChartMath.temperatureDomain(root.forecastTemperatures(), root.normalDaytimeC, root.normalNighttimeC);
        trendCanvas.requestPaint();
    }

    function hourLabel(epoch) {
        return epoch ? UiPreferences.hourTime(new Date(epoch * 1000)) : "--";
    }

    radius: 26
    color: Appearance.colors.colWeatherCardSurface
    border.width: 1
    border.color: Qt.rgba(Appearance.colors.colOutlineVariant.r, Appearance.colors.colOutlineVariant.g, Appearance.colors.colOutlineVariant.b, 0.42)
    clip: true
    onSourceModelChanged: updateTemperatureDomain()
    onCurrentTabChanged: {
        if (root.currentTab === 0)
            trendCanvas.requestPaint();
    }
    onForegroundChanged: {
        if (root.foreground)
            trendCanvas.requestPaint();
    }
    onWidthChanged: trendCanvas.requestPaint()
    onHeightChanged: trendCanvas.requestPaint()
    Component.onCompleted: updateTemperatureDomain()

    Connections {
        function onWeatherTemperatureUnitChanged() {
            trendCanvas.requestPaint();
        }

        target: UiPreferences
    }

    Connections {
        function onNormalsChanged() {
            root.updateTemperatureDomain();
        }

        target: root.normalsSource
        ignoreUnknownSignals: true
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 0
        spacing: 10

        WeatherForecastTabsHeader {
            Layout.fillWidth: true
            Layout.leftMargin: 14
            Layout.rightMargin: 14
            Layout.topMargin: 16
            Layout.preferredHeight: 82
            title: I18n.tr("Hourly forecast")
            icon: "schedule"
            currentTab: root.currentTab
            moreAccessibleName: I18n.tr("More hourly forecast options")
            menuOpenAbove: true
            extraOptions: [
                {
                    "value": 3,
                    "label": I18n.tr("UV index"),
                    "icon": "sunny"
                },
                {
                    "value": 4,
                    "label": I18n.tr("Precipitation"),
                    "icon": "water_drop"
                },
                {
                    "value": 5,
                    "label": I18n.tr("Feels like"),
                    "icon": "thermostat"
                },
                {
                    "value": 6,
                    "label": I18n.tr("Relative humidity / Dew point"),
                    "icon": "humidity_percentage"
                },
                {
                    "value": 7,
                    "label": I18n.tr("Pressure"),
                    "icon": "speed"
                },
                {
                    "value": 8,
                    "label": I18n.tr("Cloud cover"),
                    "icon": "cloud"
                },
                {
                    "value": 9,
                    "label": I18n.tr("Visibility"),
                    "icon": "visibility"
                }
            ]
            onTabSelected: value => {
                return root.currentTab = value;
            }
        }

        Item {
            id: trendPane

            Layout.fillWidth: true
            Layout.fillHeight: true
            layer.enabled: true
            layer.effect: OpacityMask {
                maskSource: Rectangle {
                    width: trendPane.width
                    height: trendPane.height
                    color: "white"
                    antialiasing: true
                    topLeftRadius: 0
                    topRightRadius: 0
                    bottomLeftRadius: 26
                    bottomRightRadius: 26
                }
            }

            StyledFlickable {
                id: trendFlick

                anchors.fill: parent
                clip: true
                interactive: root.currentTab === 0
                boundsBehavior: Flickable.StopAtBounds
                flickableDirection: Flickable.HorizontalFlick
                showVerticalScrollBar: false
                contentWidth: Math.max(width, root.modelCount() * root.itemWidth)
                contentHeight: height
                visible: root.currentTab === 0

                Item {
                    id: trendContent

                    property real topTextY: 6
                    property real iconY: 28
                    property real iconSize: Math.max(46, Math.min(60, root.itemWidth * 0.46))
                    property real chartTopInset: 94
                    property real chartBottomInset: Math.max(chartTopInset + 72, height - 68)
                    property real rainTopInset: chartBottomInset + 17
                    property real rainBottomInset: height - 8

                    width: trendFlick.contentWidth
                    height: trendFlick.height

                    Canvas {
                        id: trendCanvas

                        property color primaryColor: Appearance.colors.colPrimary
                        property color pointInnerColor: Appearance.colors.colLayer4
                        property color textColor: Appearance.colors.colOnSurface
                        property color rainColor: "#64b5f6"
                        property real chartTop: trendContent.chartTopInset
                        property real chartBottom: trendContent.chartBottomInset

                        function pointX(index) {
                            return WeatherChartMath.pointX(index, root.itemWidth);
                        }

                        function yAt(value, minValue, maxValue) {
                            return WeatherChartMath.chartY(value, minValue, maxValue, chartTop, chartBottom);
                        }

                        anchors.fill: parent
                        antialiasing: true
                        onPrimaryColorChanged: requestPaint()
                        onPointInnerColorChanged: requestPaint()
                        onTextColorChanged: requestPaint()
                        onPaint: {
                            const ctx = getContext("2d");
                            ctx.clearRect(0, 0, width, height);
                            const count = root.modelCount();
                            if (count < 2)
                                return;

                            let values = [];
                            let rainValues = [];
                            for (let i = 0; i < count; ++i) {
                                const item = root.itemAt(i);
                                const temp = root.valueAt(item, "temperatureC", NaN);
                                values.push(temp);
                                rainValues.push(Math.max(0, root.valueAt(item, "rainMm", 0)));
                            }
                            if (root.forecastTemperatures().length === 0)
                                return;

                            const domain = root.displayTemperatureDomain;
                            const minTemp = domain[0];
                            const maxTemp = domain[1];
                            const maxRain = WeatherChartMath.rainMaximum(rainValues);
                            const rainBandHeight = Math.max(0, trendContent.rainBottomInset - trendContent.rainTopInset - 16);
                            if (maxRain > 0) {
                                const barWidth = Math.max(7, Math.min(12, root.itemWidth * 0.16));
                                for (let r = 0; r < count; ++r) {
                                    const rain = rainValues[r];
                                    const barHeight = WeatherChartMath.rainBarHeight(rain, maxRain, rainBandHeight);
                                    if (barHeight <= 0)
                                        continue;

                                    const rainX = pointX(r);
                                    const rainY = trendContent.rainBottomInset - barHeight;
                                    ctx.fillStyle = Qt.rgba(rainColor.r, rainColor.g, rainColor.b, 0.62);
                                    ctx.beginPath();
                                    ctx.roundedRect(rainX - barWidth / 2, rainY, barWidth, barHeight, barWidth / 2, barWidth / 2);
                                    ctx.fill();
                                    ctx.fillStyle = rainColor;
                                    ctx.font = "bold 10px " + Fonts.cssFamily(Fonts.numeric);
                                    ctx.textAlign = "center";
                                    ctx.fillText(root.fmtRain(rain), rainX, trendContent.rainTopInset + 10);
                                }
                            }
                            const areaGradient = ctx.createLinearGradient(0, chartTop, 0, chartBottom);
                            areaGradient.addColorStop(0, Qt.rgba(primaryColor.r, primaryColor.g, primaryColor.b, 0.2));
                            areaGradient.addColorStop(1, Qt.rgba(primaryColor.r, primaryColor.g, primaryColor.b, 0.02));
                            ctx.fillStyle = areaGradient;
                            ctx.beginPath();
                            ctx.moveTo(pointX(0), chartBottom);
                            for (let a = 0; a < count; ++a)
                                ctx.lineTo(pointX(a), yAt(values[a], minTemp, maxTemp));
                            ctx.lineTo(pointX(count - 1), chartBottom);
                            ctx.closePath();
                            ctx.fill();
                            ctx.strokeStyle = primaryColor;
                            ctx.lineWidth = 3;
                            ctx.lineJoin = "round";
                            ctx.lineCap = "round";
                            ctx.beginPath();
                            for (let j = 0; j < count; ++j) {
                                const x2 = pointX(j);
                                const y2 = yAt(values[j], minTemp, maxTemp);
                                if (j === 0)
                                    ctx.moveTo(x2, y2);
                                else
                                    ctx.lineTo(x2, y2);
                            }
                            ctx.stroke();
                            for (let p = 0; p < count; ++p) {
                                const px = pointX(p);
                                const py = yAt(values[p], minTemp, maxTemp);
                                ctx.fillStyle = primaryColor;
                                ctx.beginPath();
                                ctx.arc(px, py, 4.5, 0, Math.PI * 2);
                                ctx.fill();
                                ctx.fillStyle = pointInnerColor;
                                ctx.beginPath();
                                ctx.arc(px, py, 2.4, 0, Math.PI * 2);
                                ctx.fill();
                            }
                            ctx.fillStyle = textColor;
                            ctx.font = "bold 13px " + Fonts.cssFamily(Fonts.numeric);
                            ctx.textAlign = "center";
                            for (let n = 0; n < count; ++n) {
                                ctx.fillText(root.fmtTemp(values[n]), pointX(n), yAt(values[n], minTemp, maxTemp) - 10);
                            }
                        }
                    }

                    Repeater {
                        model: root.modelCount()

                        delegate: Item {
                            property var hourItem: root.itemAt(index)

                            x: root.itemWidth * index
                            width: root.itemWidth
                            height: trendContent.height

                            Text {
                                width: parent.width
                                y: trendContent.topTextY
                                text: root.hourLabel(hourItem.time)
                                renderType: Fonts.renderType
                                font.hintingPreference: Fonts.hintingPreference
                                color: Appearance.colors.colOnSurfaceVariant
                                font.family: Fonts.numeric
                                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
                                horizontalAlignment: Text.AlignHCenter
                            }

                            MeteoIcon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: trendContent.iconY
                                width: trendContent.iconSize
                                height: trendContent.iconSize
                                weatherCode: root.valueAt(hourItem, "weatherCode", -1)
                                iconName: hourItem.iconName || ""
                                night: hourItem.isDaylight === undefined ? false : !hourItem.isDaylight
                                style: "fill"
                                animated: false
                            }
                        }
                    }

                    MouseArea {
                        id: dragArea

                        property real lastMouseX: 0

                        x: trendFlick.contentX
                        y: 0
                        z: 20
                        width: trendFlick.width
                        height: trendFlick.height
                        acceptedButtons: Qt.LeftButton
                        preventStealing: true
                        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                        onPressed: function (mouse) {
                            lastMouseX = mouse.x;
                        }
                        onPositionChanged: function (mouse) {
                            if (!pressed)
                                return;

                            const dx = mouse.x - lastMouseX;
                            const maxX = Math.max(0, trendFlick.contentWidth - trendFlick.width);
                            trendFlick.contentX = Math.max(0, Math.min(maxX, trendFlick.contentX - dx));
                            lastMouseX = mouse.x;
                        }
                    }
                }
            }

            WeatherTemperatureNormalLine {
                z: 10
                visible: root.currentTab === 0 && !isNaN(root.normalDaytimeC)
                width: parent.width
                temperatureC: root.normalDaytimeC
                domainMinimumC: root.displayTemperatureDomain[0]
                domainMaximumC: root.displayTemperatureDomain[1]
                chartTop: trendContent.chartTopInset
                chartBottom: trendContent.chartBottomInset
                temperatureText: root.fmtTemp(root.normalDaytimeC)
                numericFontFamily: Fonts.numeric
                uiFontFamily: Fonts.ui
                lineColor: Qt.rgba(Appearance.colors.colOutlineVariant.r, Appearance.colors.colOutlineVariant.g, Appearance.colors.colOutlineVariant.b, 0.58)
                labelColor: Appearance.colors.colOnSurfaceVariant
            }

            WeatherTemperatureNormalLine {
                z: 10
                visible: root.currentTab === 0 && !isNaN(root.normalNighttimeC)
                width: parent.width
                temperatureC: root.normalNighttimeC
                domainMinimumC: root.displayTemperatureDomain[0]
                domainMaximumC: root.displayTemperatureDomain[1]
                chartTop: trendContent.chartTopInset
                chartBottom: trendContent.chartBottomInset
                temperatureText: root.fmtTemp(root.normalNighttimeC)
                numericFontFamily: Fonts.numeric
                uiFontFamily: Fonts.ui
                lineColor: Qt.rgba(Appearance.colors.colOutlineVariant.r, Appearance.colors.colOutlineVariant.g, Appearance.colors.colOutlineVariant.b, 0.58)
                labelColor: Appearance.colors.colOnSurfaceVariant
            }

            Item {
                anchors.fill: parent
                visible: root.currentTab === 1

                HourlyAirQualityTrendPane {
                    anchors.fill: parent
                    sourceModel: root.sourceModel
                }
            }

            Item {
                anchors.fill: parent
                visible: root.currentTab === 2

                HourlyWindTrendPane {
                    anchors.fill: parent
                    sourceModel: root.sourceModel
                }
            }

            WeatherMetricTrendPane {
                anchors.fill: parent
                visible: root.currentTab === 3
                sourceModel: root.sourceModel
                metric: "uv"
            }

            WeatherMetricTrendPane {
                anchors.fill: parent
                visible: root.currentTab === 4
                sourceModel: root.sourceModel
                metric: "precipitation"
            }

            WeatherMetricTrendPane {
                anchors.fill: parent
                visible: root.currentTab === 5
                sourceModel: root.sourceModel
                metric: "feels"
            }

            WeatherMetricTrendPane {
                anchors.fill: parent
                visible: root.currentTab === 6
                sourceModel: root.sourceModel
                metric: "humidity"
            }

            WeatherMetricTrendPane {
                anchors.fill: parent
                visible: root.currentTab === 7
                sourceModel: root.sourceModel
                metric: "pressure"
            }

            WeatherMetricTrendPane {
                anchors.fill: parent
                visible: root.currentTab === 8
                sourceModel: root.sourceModel
                metric: "cloud"
            }

            WeatherMetricTrendPane {
                anchors.fill: parent
                visible: root.currentTab === 9
                sourceModel: root.sourceModel
                metric: "visibility"
            }
        }
    }

    Connections {
        function onModelReset() {
            root.updateTemperatureDomain();
        }

        function onDataChanged() {
            root.updateTemperatureDomain();
        }

        function onRowsInserted() {
            root.updateTemperatureDomain();
        }

        function onRowsRemoved() {
            root.updateTemperatureDomain();
        }

        target: (root.sourceModel && typeof root.sourceModel === "object" && !Array.isArray(root.sourceModel)) ? root.sourceModel : null
        ignoreUnknownSignals: true
    }

    Connections {
        function onNumericChanged() {
            trendCanvas.requestPaint();
        }

        target: Fonts
    }
}
