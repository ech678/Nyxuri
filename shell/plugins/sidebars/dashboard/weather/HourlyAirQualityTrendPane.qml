import QtQuick
import QtQuick.Controls
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import "AirQualityMath.js" as AirQualityMath
import "WeatherChartMath.js" as WeatherChartMath

Item {
    id: root

    property var sourceModel
    property int maxHours: 25
    property var items: []
    property var keyLines: []
    property real chartMax: 150
    property bool hasData: false
    property real itemWidth: width > 0 ? width / 6 : 122
    readonly property real sidePadding: 18
    readonly property real topPadding: 14
    readonly property real chartTop: 70
    readonly property real chartBottom: height - 52
    readonly property real chartWidth: Math.max(0, width - sidePadding * 2)
    readonly property real contentWidth: Math.max(width, items.length * itemWidth)

    function aqiThresholds() {
        return AirQualityMath.thresholds();
    }

    function aqiLevelIndex(aqi) {
        return AirQualityMath.levelIndex(aqi);
    }

    function aqiLevelName(level) {
        const names = [I18n.tr("Excellent"), I18n.tr("Good"), I18n.tr("Poor"), I18n.tr("Unhealthy"), I18n.tr("Very unhealthy"), I18n.tr("Hazardous")];
        return level >= 0 && level < names.length ? names[level] : "--";
    }

    function aqiPalette(level) {
        return AirQualityMath.palette(level);
    }

    function pollutantIndex(value, thresholds) {
        return AirQualityMath.pollutantIndex(value, thresholds);
    }

    function hourlyAqiValue(air) {
        return AirQualityMath.aqiValue(air);
    }

    function hourLabel(epoch) {
        return epoch ? UiPreferences.hourTime(new Date(epoch * 1000)) : "--";
    }

    function yForValue(value) {
        if (!WeatherChartMath.finiteNumber(value))
            return chartBottom;

        if (chartMax <= 0)
            return chartBottom;

        const clamped = Math.max(0, Math.min(chartMax, value));
        return WeatherChartMath.chartY(clamped, 0, chartMax, chartTop, chartBottom);
    }

    function chartUpperBound(highest) {
        return AirQualityMath.upperBound(highest);
    }

    function rebuild() {
        const list = [];
        let highest = 0;
        let validCount = 0;
        const count = WeatherChartMath.sourceCount(root.sourceModel, root.maxHours);
        for (let i = 0; i < count; ++i) {
            const hour = WeatherChartMath.itemAt(root.sourceModel, i);
            const aqi = root.hourlyAqiValue(hour.airQuality || ({}));
            const level = root.aqiLevelIndex(aqi);
            if (!isNaN(aqi)) {
                highest = Math.max(highest, aqi);
                validCount += 1;
            }
            list.push({
                "time": hour.time || 0,
                "hourText": root.hourLabel(hour.time || 0),
                "aqi": aqi,
                "aqiText": !isNaN(aqi) ? Math.round(aqi).toString() : "--",
                "color": root.aqiPalette(level),
                "emphasized": i !== 0
            });
        }
        items = list;
        chartMax = root.chartUpperBound(highest);
        hasData = validCount > 0;
        const lines = [
            {
                "value": 20,
                "label": root.aqiLevelName(1)
            },
            {
                "value": 100,
                "label": root.aqiLevelName(3)
            }
        ];
        if (chartMax >= 250)
            lines.push({
                "value": 250,
                "label": root.aqiLevelName(5)
            });

        keyLines = lines;
    }

    clip: true
    onSourceModelChanged: rebuild()
    onWidthChanged: Qt.callLater(rebuild)
    onHeightChanged: Qt.callLater(rebuild)
    Component.onCompleted: rebuild()

    Connections {
        function onModelReset() {
            root.rebuild();
        }

        function onRowsInserted() {
            root.rebuild();
        }

        function onRowsRemoved() {
            root.rebuild();
        }

        function onDataChanged() {
            root.rebuild();
        }

        target: (root.sourceModel && typeof root.sourceModel === "object" && !Array.isArray(root.sourceModel)) ? root.sourceModel : null
        ignoreUnknownSignals: true
    }

    Connections {
        function onUseTwelveHourClockChanged() {
            root.rebuild();
        }

        target: UiPreferences
    }

    Repeater {
        model: root.keyLines

        Item {
            required property var modelData

            x: root.sidePadding
            y: root.yForValue(modelData.value)
            width: root.chartWidth
            height: 20

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: 1
                color: Qt.rgba(Appearance.colors.colOutlineVariant.r, Appearance.colors.colOutlineVariant.g, Appearance.colors.colOutlineVariant.b, 0.44)
            }

            Text {
                anchors.left: parent.left
                anchors.bottom: parent.verticalCenter
                anchors.leftMargin: 2
                anchors.bottomMargin: 5
                renderType: Fonts.renderType
                font.hintingPreference: Fonts.hintingPreference
                text: modelData.value
                color: Qt.rgba(Appearance.colors.colOnSurfaceVariant.r, Appearance.colors.colOnSurfaceVariant.g, Appearance.colors.colOnSurfaceVariant.b, 0.72)
                font.family: Fonts.numeric
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
            }

            Text {
                anchors.right: parent.right
                anchors.bottom: parent.verticalCenter
                anchors.rightMargin: 2
                anchors.bottomMargin: 5
                renderType: Fonts.renderType
                font.hintingPreference: Fonts.hintingPreference
                text: modelData.label
                color: Qt.rgba(Appearance.colors.colOnSurfaceVariant.r, Appearance.colors.colOnSurfaceVariant.g, Appearance.colors.colOnSurfaceVariant.b, 0.72)
                font.family: Fonts.ui
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
            }
        }
    }

    StyledFlickable {
        id: trendFlick

        anchors.fill: parent
        clip: true
        interactive: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.HorizontalFlick
        showVerticalScrollBar: false
        contentWidth: root.contentWidth
        contentHeight: height

        Item {
            id: trendContent

            width: trendFlick.contentWidth
            height: trendFlick.height

            Repeater {
                model: root.items

                Item {
                    required property var modelData
                    required property int index
                    readonly property real barWidth: Math.max(8, Math.min(12, width * 0.36))
                    readonly property real barHeight: !isNaN(modelData.aqi) ? Math.max(8, root.chartBottom - root.yForValue(modelData.aqi)) : 0
                    readonly property color hourColor: modelData.emphasized ? Appearance.colors.colOnSurfaceVariant : Qt.rgba(Appearance.colors.colOnSurfaceVariant.r, Appearance.colors.colOnSurfaceVariant.g, Appearance.colors.colOnSurfaceVariant.b, 0.64)

                    x: index * root.itemWidth
                    width: root.itemWidth
                    height: root.height

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: root.topPadding
                        text: modelData.hourText
                        renderType: Fonts.renderType
                        font.hintingPreference: Fonts.hintingPreference
                        color: parent.hourColor
                        font.family: Fonts.numeric
                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                    }

                    Rectangle {
                        visible: !isNaN(modelData.aqi)
                        width: parent.barWidth
                        height: parent.barHeight
                        x: (parent.width - width) / 2
                        y: root.chartBottom - height
                        radius: width / 2
                        color: Qt.rgba(Qt.color(modelData.color).r, Qt.color(modelData.color).g, Qt.color(modelData.color).b, 0.58)
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: root.chartBottom + 8
                        text: modelData.aqiText
                        renderType: Fonts.renderType
                        font.hintingPreference: Fonts.hintingPreference
                        color: Appearance.colors.colOnSurface
                        font.family: Fonts.numeric
                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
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

    Text {
        anchors.centerIn: parent
        visible: !root.hasData
        text: I18n.tr("Air quality data is unavailable")
        renderType: Fonts.renderType
        font.hintingPreference: Fonts.hintingPreference
        color: Appearance.colors.colOnSurfaceVariant
        font.family: Fonts.ui
        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyLarge.size)
    }
}
