import QtQuick
import QtQuick.Controls
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import "WeatherChartMath.js" as WeatherChartMath

Item {
    id: root

    property var sourceModel
    property int maxHours: 25
    property var items: []
    property bool hasData: false
    property real itemWidth: width > 0 ? width / 6 : 122
    property real chartMax: 15
    readonly property real topPadding: 12
    readonly property real arrowY: 34
    readonly property real chartTop: 118
    readonly property real chartBottom: height - 18
    readonly property real contentWidth: Math.max(width, items.length * itemWidth)

    function hourLabel(epoch) {
        return epoch ? UiPreferences.hourTime(new Date(epoch * 1000)) : "--";
    }

    function yForValue(value) {
        if (!WeatherChartMath.finiteNumber(value) || chartMax <= 0)
            return chartBottom;

        const clamped = Math.max(0, Math.min(chartMax, value));
        return WeatherChartMath.chartY(clamped, 0, chartMax, chartTop, chartBottom);
    }

    function rebuild() {
        const list = [];
        let highest = 0;
        let validCount = 0;
        const count = WeatherChartMath.sourceCount(root.sourceModel, root.maxHours);
        for (let i = 0; i < count; ++i) {
            const item = WeatherChartMath.itemAt(root.sourceModel, i);
            const speed = Number(item.windSpeedMs);
            const direction = Number(item.windDirection);
            if (WeatherChartMath.finiteNumber(speed)) {
                highest = Math.max(highest, speed);
                validCount += 1;
            }
            list.push({
                "time": item.time || 0,
                "hourText": root.hourLabel(item.time || 0),
                "speed": speed,
                "speedText": WeatherChartMath.formatSpeedValue(speed),
                "direction": direction,
                "color": WeatherChartMath.windColor(speed),
                "emphasized": i !== 0
            });
        }
        items = list;
        chartMax = WeatherChartMath.windUpperBound(highest);
        hasData = validCount > 0;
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
                    readonly property color hourColor: modelData.emphasized ? Appearance.colors.colOnSurfaceVariant : Qt.rgba(Appearance.colors.colOnSurfaceVariant.r, Appearance.colors.colOnSurfaceVariant.g, Appearance.colors.colOnSurfaceVariant.b, 0.64)
                    readonly property real barTop: root.yForValue(modelData.speed)
                    readonly property real barWidth: Math.max(8, Math.min(12, width * 0.36))

                    x: index * root.itemWidth
                    width: root.itemWidth
                    height: root.height

                    Text {
                        width: parent.width
                        y: root.topPadding
                        text: modelData.hourText
                        renderType: Fonts.renderType
                        font.hintingPreference: Fonts.hintingPreference
                        color: parent.hourColor
                        font.family: Fonts.numeric
                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                        horizontalAlignment: Text.AlignHCenter
                    }

                    WindDirectionGlyph {
                        visible: WeatherChartMath.finiteNumber(modelData.direction)
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: root.arrowY
                        width: 40
                        height: 40
                        glyphColor: modelData.color
                        directionDegrees: modelData.direction
                    }

                    Rectangle {
                        visible: WeatherChartMath.finiteNumber(modelData.speed) && modelData.speed > 0
                        width: parent.barWidth
                        height: Math.max(10, root.chartBottom - parent.barTop)
                        x: (parent.width - width) / 2
                        y: parent.barTop
                        radius: width / 2
                        color: Qt.rgba(Qt.color(modelData.color).r, Qt.color(modelData.color).g, Qt.color(modelData.color).b, 0.96)
                    }

                    Text {
                        visible: WeatherChartMath.finiteNumber(modelData.speed) && modelData.speed > 0
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: parent.barTop - 22
                        text: modelData.speedText
                        renderType: Fonts.renderType
                        font.hintingPreference: Fonts.hintingPreference
                        color: Appearance.colors.colOnSurfaceVariant
                        font.family: Fonts.numeric
                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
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
        text: I18n.tr("Wind data is unavailable")
        renderType: Fonts.renderType
        font.hintingPreference: Fonts.hintingPreference
        color: Appearance.colors.colOnSurfaceVariant
        font.family: Fonts.ui
        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyLarge.size)
    }
}
