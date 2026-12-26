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
    property int maxItems: 16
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

    function normalTemperature(daytime) {
        return WeatherChartMath.normalTemperature(root.normalsSource, root.normalMonth, daytime);
    }

    function forecastTemperatures() {
        return WeatherChartMath.forecastTemperatures(root.sourceModel, root.maxItems, true);
    }

    function updateTemperatureDomain() {
        root.displayTemperatureDomain = WeatherChartMath.temperatureDomain(root.forecastTemperatures(), root.normalDaytimeC, root.normalNighttimeC);
        trendCanvas.requestPaint();
    }

    function applyInitialPosition() {
        if (trendFlick.initialPositionApplied)
            return;

        const count = root.modelCount();
        if (count < 2) {
            trendFlick.contentX = 0;
            trendFlick.initialPositionApplied = true;
            return;
        }
        const maxX = Math.max(0, trendFlick.contentWidth - trendFlick.width);
        if (maxX <= 0) {
            trendFlick.contentX = 0;
            trendFlick.initialPositionApplied = true;
            return;
        }
        trendFlick.contentX = Math.min(root.itemWidth, maxX);
        trendFlick.initialPositionApplied = true;
    }

    function dayLabel(index, epoch) {
        if (index === 0)
            return I18n.tr("Yesterday");

        if (index === 1)
            return I18n.tr("Today");

        if (index === 2)
            return I18n.tr("Tomorrow");

        if (!epoch)
            return "--";

        const week = [I18n.tr("Sun"), I18n.tr("Mon"), I18n.tr("Tue"), I18n.tr("Wed"), I18n.tr("Thu"), I18n.tr("Fri"), I18n.tr("Sat")];
        return week[new Date(epoch * 1000).getDay()];
    }

    function dateLabel(epoch) {
        return epoch ? Qt.formatDateTime(new Date(epoch * 1000), "M/d") : "--";
    }

    radius: 26
    color: Appearance.colors.colWeatherCardSurface
    border.width: 1
    border.color: Qt.rgba(Appearance.colors.colOutlineVariant.r, Appearance.colors.colOutlineVariant.g, Appearance.colors.colOutlineVariant.b, 0.42)
    clip: true
    onSourceModelChanged: {
        trendFlick.initialPositionApplied = false;
        Qt.callLater(root.applyInitialPosition);
        updateTemperatureDomain();
    }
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
            title: I18n.tr("Daily forecast")
            icon: "calendar_month"
            currentTab: root.currentTab
            moreAccessibleName: I18n.tr("More daily forecast options")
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
                    "label": I18n.tr("Sunshine"),
                    "icon": "wb_sunny"
                },
                {
                    "value": 6,
                    "label": I18n.tr("Feels like"),
                    "icon": "thermostat"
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

                property bool initialPositionApplied: false

                anchors.fill: parent
                clip: true
                interactive: root.currentTab === 0
                boundsBehavior: Flickable.StopAtBounds
                flickableDirection: Flickable.HorizontalFlick
                showVerticalScrollBar: false
                contentWidth: Math.max(width, root.modelCount() * root.itemWidth)
                contentHeight: height
                visible: root.currentTab === 0
                Component.onCompleted: Qt.callLater(root.applyInitialPosition)
                onContentWidthChanged: Qt.callLater(root.applyInitialPosition)
                onWidthChanged: Qt.callLater(root.applyInitialPosition)
                onVisibleChanged: {
                    if (visible)
                        Qt.callLater(root.applyInitialPosition);
                }

                Item {
                    id: trendContent

                    property real columnWidth: root.itemWidth
                    property real topTextY: 8
                    property real topLabelSpacing: 3
                    property real dayIconSize: Math.max(46, Math.min(60, columnWidth * 0.46))
                    property real dayIconY: 56
                    property real chartTopInset: 166
                    property real chartBottomInset: Math.max(chartTopInset + 72, height - 126)
                    property real rainLabelY: chartBottomInset + 18
                    property real nightIconSize: dayIconSize
                    property real nightIconY: height - nightIconSize - 12
                    property real highTempTextY: 102
                    property real lowTempTextY: nightIconY - 30

                    width: trendFlick.contentWidth
                    height: trendFlick.height

                    DailyForecastTrendChart {
                        id: trendCanvas

                        anchors.fill: parent
                        sourceModel: root.sourceModel
                        maxItems: root.maxItems
                        itemWidth: root.itemWidth
                        domain: root.displayTemperatureDomain
                        primaryColor: Appearance.colors.colPrimary
                        secondaryColor: Appearance.colors.colSecondary
                        chartTop: trendContent.chartTopInset
                        chartBottom: trendContent.chartBottomInset
                        rainLabelY: trendContent.rainLabelY
                        hasTemperatures: root.forecastTemperatures().length > 0
                    }

                    Repeater {
                        model: root.modelCount()

                        delegate: Item {
                            property var dayItem: root.itemAt(index)
                            property var dayPart: dayItem.day || ({})
                            property var nightPart: dayItem.night || ({})

                            x: root.itemWidth * index
                            width: root.itemWidth
                            height: trendContent.height
                            opacity: index === 0 ? 0.45 : 1

                            Rectangle {
                                anchors.fill: parent
                                radius: 26
                                color: "transparent"
                                border.width: 0
                            }

                            Column {
                                y: trendContent.topTextY
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: parent.width
                                spacing: trendContent.topLabelSpacing

                                Text {
                                    width: parent.width
                                    text: root.dayLabel(index, dayItem.time)
                                    renderType: Fonts.renderType
                                    font.hintingPreference: Fonts.hintingPreference
                                    color: Appearance.colors.colOnSurface
                                    font.family: Fonts.ui
                                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyLarge.size)
                                    font.bold: index === 1
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                }

                                Text {
                                    width: parent.width
                                    text: root.dateLabel(dayItem.time)
                                    renderType: Fonts.renderType
                                    font.hintingPreference: Fonts.hintingPreference
                                    color: Appearance.colors.colOnSurfaceVariant
                                    font.family: Fonts.numeric
                                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
                                    horizontalAlignment: Text.AlignHCenter
                                }
                            }

                            MeteoIcon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: trendContent.dayIconY
                                width: trendContent.dayIconSize
                                height: trendContent.dayIconSize
                                weatherCode: root.valueAt(dayPart, "weatherCode", -1)
                                iconName: dayPart.iconName || ""
                                night: false
                                style: "fill"
                                animated: false
                            }

                            Text {
                                width: parent.width
                                y: trendContent.highTempTextY
                                renderType: Fonts.renderType
                                font.hintingPreference: Fonts.hintingPreference
                                text: root.fmtTemp(root.valueAt(dayPart, "temperatureC", root.valueAt(dayItem, "temperatureMaxC", NaN)))
                                color: Appearance.colors.colOnSurface
                                font.family: Fonts.numeric
                                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyLarge.size)
                                font.bold: true
                                horizontalAlignment: Text.AlignHCenter
                            }

                            Text {
                                width: parent.width
                                y: trendContent.lowTempTextY
                                renderType: Fonts.renderType
                                font.hintingPreference: Fonts.hintingPreference
                                text: root.fmtTemp(root.valueAt(nightPart, "temperatureC", root.valueAt(dayItem, "temperatureMinC", NaN)))
                                color: Appearance.colors.colOnSurfaceVariant
                                font.family: Fonts.numeric
                                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyLarge.size)
                                font.bold: true
                                horizontalAlignment: Text.AlignHCenter
                            }

                            MeteoIcon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: trendContent.nightIconY
                                width: trendContent.nightIconSize
                                height: trendContent.nightIconSize
                                weatherCode: root.valueAt(nightPart, "weatherCode", -1)
                                iconName: nightPart.iconName || ""
                                night: true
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

                DailyAirQualityTrendPane {
                    anchors.fill: parent
                    sourceModel: root.sourceModel
                }
            }

            Item {
                anchors.fill: parent
                visible: root.currentTab === 2

                DailyWindTrendPane {
                    anchors.fill: parent
                    sourceModel: root.sourceModel
                }
            }

            WeatherMetricTrendPane {
                anchors.fill: parent
                visible: root.currentTab === 3
                sourceModel: root.sourceModel
                daily: true
                metric: "uv"
            }

            WeatherMetricTrendPane {
                anchors.fill: parent
                visible: root.currentTab === 4
                sourceModel: root.sourceModel
                daily: true
                metric: "precipitation"
            }

            WeatherMetricTrendPane {
                anchors.fill: parent
                visible: root.currentTab === 5
                sourceModel: root.sourceModel
                daily: true
                metric: "sunshine"
            }

            WeatherMetricTrendPane {
                anchors.fill: parent
                visible: root.currentTab === 6
                sourceModel: root.sourceModel
                daily: true
                metric: "feels"
            }
        }
    }

    Connections {
        function onModelReset() {
            trendFlick.initialPositionApplied = false;
            Qt.callLater(root.applyInitialPosition);
            root.updateTemperatureDomain();
        }

        function onDataChanged() {
            root.updateTemperatureDomain();
        }

        function onRowsInserted() {
            trendFlick.initialPositionApplied = false;
            Qt.callLater(root.applyInitialPosition);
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
