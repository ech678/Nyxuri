import QtQuick
import QtQuick.Controls
import qs.commons
import qs.commons.i18n
import "AirQualityMath.js" as AirQualityMath
import "WeatherChartMath.js" as WeatherChartMath

Item {
    id: root

    property var sourceModel
    property int maxDays: 6
    property var items: []
    property var keyLines: []
    property real chartMax: 150
    property bool hasData: false

    readonly property real sidePadding: 18
    readonly property real topPadding: 16
    readonly property real chartTop: 90
    readonly property real chartBottom: height - 56
    readonly property real chartWidth: Math.max(0, width - sidePadding * 2)
    readonly property real columnWidth: items.length > 0 ? chartWidth / items.length : chartWidth

    clip: true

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

    function dailyAqiValue(air) {
        return AirQualityMath.aqiValue(air);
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
        const count = WeatherChartMath.sourceCount(root.sourceModel, root.maxDays);
        for (let i = 0; i < count; ++i) {
            const day = WeatherChartMath.itemAt(root.sourceModel, i);
            const aqi = root.dailyAqiValue(day.airQuality || ({}));
            const level = root.aqiLevelIndex(aqi);
            if (!isNaN(aqi)) {
                highest = Math.max(highest, aqi);
                validCount += 1;
            }
            list.push({
                time: day.time || 0,
                dayText: root.dayLabel(i, day.time || 0),
                dateText: root.dateLabel(day.time || 0),
                aqi: aqi,
                aqiText: !isNaN(aqi) ? Math.round(aqi).toString() : "--",
                levelText: root.aqiLevelName(level),
                color: root.aqiPalette(level),
                emphasized: i !== 0
            });
        }
        items = list;
        chartMax = root.chartUpperBound(highest);
        hasData = validCount > 0;

        const lines = [
            {
                value: 20,
                label: root.aqiLevelName(1)
            },
            {
                value: 100,
                label: root.aqiLevelName(3)
            }
        ];
        if (chartMax >= 250) {
            lines.push({
                value: 250,
                label: root.aqiLevelName(5)
            });
        }
        keyLines = lines;
    }

    onSourceModelChanged: rebuild()
    onWidthChanged: Qt.callLater(rebuild)
    onHeightChanged: Qt.callLater(rebuild)
    Component.onCompleted: rebuild()

    Connections {
        target: (root.sourceModel && typeof root.sourceModel === "object" && !Array.isArray(root.sourceModel)) ? root.sourceModel : null
        ignoreUnknownSignals: true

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

    Repeater {
        model: root.items

        Item {
            required property var modelData
            required property int index

            x: root.sidePadding + index * root.columnWidth
            y: 0
            width: root.columnWidth
            height: root.height

            readonly property real barWidth: Math.max(14, Math.min(22, width * 0.26))
            readonly property real barHeight: !isNaN(modelData.aqi) ? Math.max(10, root.chartBottom - root.yForValue(modelData.aqi)) : 0
            readonly property color weekColor: modelData.emphasized ? Appearance.colors.colOnSurface : Qt.rgba(Appearance.colors.colOnSurfaceVariant.r, Appearance.colors.colOnSurfaceVariant.g, Appearance.colors.colOnSurfaceVariant.b, 0.78)
            readonly property color dateColor: modelData.emphasized ? Appearance.colors.colOnSurfaceVariant : Qt.rgba(Appearance.colors.colOnSurfaceVariant.r, Appearance.colors.colOnSurfaceVariant.g, Appearance.colors.colOnSurfaceVariant.b, 0.62)

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: root.topPadding
                text: modelData.dayText
                renderType: Fonts.renderType
                font.hintingPreference: Fonts.hintingPreference
                color: parent.weekColor
                font.family: Fonts.ui
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                font.bold: modelData.dayText === I18n.tr("Today")
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: root.topPadding + 22
                text: modelData.dateText
                renderType: Fonts.renderType
                font.hintingPreference: Fonts.hintingPreference
                color: parent.dateColor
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
                y: root.chartBottom + 10
                text: modelData.aqiText
                renderType: Fonts.renderType
                font.hintingPreference: Fonts.hintingPreference
                color: Appearance.colors.colOnSurface
                font.family: Fonts.numeric
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
                font.bold: modelData.dayText === I18n.tr("Today")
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
