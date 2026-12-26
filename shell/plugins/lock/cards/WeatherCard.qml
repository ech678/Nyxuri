import QtQuick
import QtQuick.Layouts
import ".."
import qs.services
import qs.commons
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3

Rectangle {
    id: root

    property real availableHeight: height
    readonly property string temp: fmtTemp(WeatherService.currentTemperatureC, "--")
    readonly property string cond: WeatherService.loading ? I18n.tr("Loading…") : (WeatherService.currentWeatherText || I18n.tr("Unknown"))
    readonly property string loc: WeatherService.locationName || I18n.tr("Location")
    readonly property string iconName: WeatherService.currentIconName || "cloud"
    readonly property string feelsLike: I18n.tr("Feels like: %1").arg(fmtTemp(WeatherService.currentFeelsLikeC, "--"))
    readonly property string humidity: I18n.tr("Humidity: %1").arg(fmtPercent(WeatherService.currentRelativeHumidity))
    readonly property bool loadingState: WeatherService.loading || !WeatherService.hasValidData
    readonly property bool veryCompact: root.availableHeight < LockMetrics.veryCompactBreakpoint
    readonly property bool showTitle: root.availableHeight >= LockMetrics.compactBreakpoint
    readonly property bool allowForecast: root.availableHeight >= LockMetrics.forecastBreakpoint
    readonly property bool showSkeletonForecast: root.loadingState && root.allowForecast
    readonly property bool showForecast: WeatherService.hasValidData && root.allowForecast && WeatherService.hourlyForecast.count() > 0
    readonly property int forecastCount: root.availableHeight < LockMetrics.fetchExpandedBreakpoint ? 3 : root.width < 360 ? 4 : 5
    readonly property int forecastSpacing: root.width < 400 ? M3Tokens.spacing.medium : M3Tokens.spacing.extraLarge
    readonly property int forecastFontSize: root.width < 400 ? 18 : 20
    readonly property int forecastIconSize: root.width < 400 ? 50 : 56
    readonly property int contentMargin: root.veryCompact ? LockMetrics.outerPadding : LockMetrics.outerPadding * 2
    property real skeletonPulse: 0

    function validNumber(value) {
        return typeof value === "number" && isFinite(value);
    }

    function fmtTemp(value, fallback) {
        if (!WeatherService.hasValidData || !validNumber(value))
            return fallback;

        return Math.round(UiPreferences.weatherTemperature(value)) + "°";
    }

    function fmtPercent(value) {
        if (!WeatherService.hasValidData || !validNumber(value))
            return "--";

        return Math.round(value) + "%";
    }

    function hourLabel(value) {
        const epoch = Number(value || 0);
        const date = new Date(epoch > 1e+11 ? epoch : epoch * 1000);
        if (isNaN(date.getTime()))
            return "--";

        const hour = date.getHours();
        if (!UiPreferences.useTwelveHourClock)
            return String(hour).padStart(2, "0") + ":00";

        if (hour === 0)
            return "12 AM";

        if (hour === 12)
            return "12 PM";

        return (hour > 12 ? hour - 12 : hour).toString().padStart(2, "0") + (hour > 12 ? " PM" : " AM");
    }

    function forecastModel() {
        const model = WeatherService.hourlyForecast;
        if (!model)
            return [];
        const count = Math.min(root.forecastCount, typeof model.count === "function" ? model.count() : Number(model.length || 0));
        const items = [];
        for (let i = 0; i < count; i += 1)
            items.push(typeof model.get === "function" ? model.get(i) : model[i]);
        return items;
    }

    Layout.fillWidth: true
    implicitHeight: Math.max(contentLayout.implicitHeight + contentLayout.anchors.topMargin + contentLayout.anchors.bottomMargin, skeletonLayout.implicitHeight + skeletonLayout.anchors.topMargin + skeletonLayout.anchors.bottomMargin)
    color: M3Tokens.color.m3surfaceContainer
    radius: LockMetrics.cardRadius
    clip: true
    property string weatherLeaseId: ""
    Component.onCompleted: {
        weatherLeaseId = WeatherService.allocateLeaseId("lock-weather-card");
        WeatherService.acquire(weatherLeaseId);
        if (!WeatherService.hasValidData)
            WeatherService.refresh();
    }

    ColumnLayout {
        id: contentLayout

        anchors.fill: parent
        anchors.leftMargin: root.contentMargin
        anchors.rightMargin: root.contentMargin
        anchors.topMargin: root.showTitle ? LockMetrics.outerPadding * 2 : LockMetrics.outerPadding
        anchors.bottomMargin: root.showForecast ? LockMetrics.outerPadding * 2 : LockMetrics.outerPadding
        opacity: root.loadingState ? 0 : 1
        scale: root.loadingState ? 0.98 : 1
        spacing: M3Tokens.spacing.small

        M3.Label {
            visible: root.showTitle
            role: "displaySmall"
            emphasized: true
            text: I18n.tr("Weather")
            color: M3Tokens.color.m3primary
            Layout.alignment: Qt.AlignHCenter
            Layout.bottomMargin: -LockMetrics.outerPadding
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: M3Tokens.spacing.largeIncreased

            Text {
                text: root.iconName
                renderType: M3Tokens.font.renderType === Text.CurveRendering ? Text.CurveRendering : Text.NativeRendering
                font.hintingPreference: Font.PreferNoHinting
                color: M3Tokens.color.m3secondary
                font.family: M3Tokens.font.iconOutlined
                font.pixelSize: root.width < 320 ? 72 : 92
                Layout.alignment: Qt.AlignVCenter
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: M3Tokens.spacing.small

                M3.Label {
                    Layout.fillWidth: true
                    role: "headlineSmall"
                    emphasized: true
                    text: root.width <= 320 ? root.temp + "  " + root.cond : root.cond
                    color: M3Tokens.color.m3secondary
                    elide: Text.ElideRight
                }

                M3.Label {
                    Layout.fillWidth: true
                    role: "bodyLarge"
                    text: root.humidity
                    color: M3Tokens.color.m3onSurfaceVariant
                    elide: Text.ElideRight
                }
            }

            ColumnLayout {
                visible: root.width > 360
                Layout.alignment: Qt.AlignVCenter
                Layout.rightMargin: 7
                spacing: M3Tokens.spacing.small

                M3.Label {
                    Layout.fillWidth: true
                    role: "displaySmall"
                    emphasized: true
                    text: root.temp
                    color: M3Tokens.color.m3primary
                    horizontalAlignment: Text.AlignRight
                    elide: Text.ElideLeft
                }

                M3.Label {
                    Layout.fillWidth: true
                    role: "bodyLarge"
                    text: root.feelsLike
                    visible: !root.veryCompact
                    color: M3Tokens.color.m3onSurfaceVariant
                    horizontalAlignment: Text.AlignRight
                    elide: Text.ElideLeft
                }
            }
        }

        RowLayout {
            visible: root.showForecast
            Layout.fillWidth: true
            Layout.topMargin: 10
            spacing: root.forecastSpacing

            Repeater {
                model: root.forecastModel()

                ColumnLayout {
                    required property var modelData

                    Layout.fillWidth: true
                    spacing: M3Tokens.spacing.small

                    Text {
                        Layout.fillWidth: true
                        text: root.hourLabel(parent.modelData.time)
                        renderType: M3Tokens.font.renderType
                        font.hintingPreference: M3Tokens.font.hintingPreference
                        color: M3Tokens.color.m3onSurfaceVariant
                        font.family: M3Tokens.font.ui
                        font.pixelSize: root.forecastFontSize
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredHeight: root.forecastIconSize + 8
                        text: parent.modelData.iconName || "cloud_alert"
                        renderType: M3Tokens.font.renderType === Text.CurveRendering ? Text.CurveRendering : Text.NativeRendering
                        font.hintingPreference: Font.PreferNoHinting
                        color: M3Tokens.color.m3onSurface
                        font.family: M3Tokens.font.iconOutlined
                        font.pixelSize: root.forecastIconSize
                        font.weight: 500
                        verticalAlignment: Text.AlignVCenter
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.fmtTemp(parent.modelData.temperatureC, "--")
                        renderType: M3Tokens.font.renderType
                        font.hintingPreference: M3Tokens.font.hintingPreference
                        color: M3Tokens.color.m3secondary
                        font.family: M3Tokens.font.ui
                        font.pixelSize: root.forecastFontSize
                    }
                }
            }
        }

        Behavior on opacity {
            M3.EffectsAnim {
                speed: M3Motion.fast
            }
        }

        Behavior on scale {
            M3.SpatialAnim {
                speed: M3Motion.normal
            }
        }
    }

    Item {
        id: skeleton

        anchors.fill: parent
        z: 2
        opacity: root.loadingState ? 1 : 0
        scale: root.loadingState ? 1 : 0.98
        visible: opacity > 0

        ColumnLayout {
            id: skeletonLayout

            anchors.fill: parent
            anchors.leftMargin: root.contentMargin
            anchors.rightMargin: root.contentMargin
            anchors.topMargin: root.showTitle ? LockMetrics.outerPadding * 2 : LockMetrics.outerPadding
            anchors.bottomMargin: root.showSkeletonForecast ? LockMetrics.outerPadding * 2 : LockMetrics.outerPadding
            spacing: M3Tokens.spacing.small

            SkeletonBlock {
                Layout.preferredWidth: 128
                Layout.preferredHeight: 28
                Layout.alignment: Qt.AlignHCenter
                Layout.bottomMargin: -LockMetrics.outerPadding
                visible: root.showTitle
                pulse: root.skeletonPulse
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.largeIncreased

                SkeletonBlock {
                    Layout.preferredWidth: root.width < 320 ? 72 : 92
                    Layout.preferredHeight: root.width < 320 ? 72 : 92
                    Layout.alignment: Qt.AlignVCenter
                    radius: LockMetrics.cardRadiusSmall
                    pulse: root.skeletonPulse
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: M3Tokens.spacing.small

                    SkeletonBlock {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 26
                        pulse: root.skeletonPulse
                    }

                    SkeletonBlock {
                        Layout.preferredWidth: Math.max(90, parent.width * 0.7)
                        Layout.preferredHeight: 18
                        pulse: root.skeletonPulse
                    }
                }

                ColumnLayout {
                    visible: root.width > 360
                    Layout.alignment: Qt.AlignVCenter
                    Layout.rightMargin: 7
                    spacing: M3Tokens.spacing.small

                    SkeletonBlock {
                        Layout.preferredWidth: 72
                        Layout.preferredHeight: 38
                        pulse: root.skeletonPulse
                    }

                    SkeletonBlock {
                        Layout.preferredWidth: 96
                        Layout.preferredHeight: 18
                        pulse: root.skeletonPulse
                    }
                }
            }

            RowLayout {
                visible: root.showSkeletonForecast
                Layout.fillWidth: true
                Layout.topMargin: 10
                spacing: root.forecastSpacing

                Repeater {
                    model: root.forecastCount

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: M3Tokens.spacing.small

                        SkeletonBlock {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 20
                            pulse: root.skeletonPulse
                        }

                        SkeletonBlock {
                            Layout.preferredWidth: root.forecastIconSize
                            Layout.preferredHeight: root.forecastIconSize
                            Layout.alignment: Qt.AlignHCenter
                            radius: LockMetrics.cardRadiusSmall
                            pulse: root.skeletonPulse
                        }

                        SkeletonBlock {
                            Layout.preferredWidth: 38
                            Layout.preferredHeight: 20
                            Layout.alignment: Qt.AlignHCenter
                            pulse: root.skeletonPulse
                        }
                    }
                }
            }
        }

        Behavior on opacity {
            M3.EffectsAnim {
                speed: M3Motion.fast
            }
        }

        Behavior on scale {
            M3.SpatialAnim {
                speed: M3Motion.normal
            }
        }
    }

    // WeatherBackend owns the single 15-minute refresh schedule. The lock
    // card is only a consumer and must not create a second poller.

    SequentialAnimation on skeletonPulse {
        running: root.loadingState
        loops: Animation.Infinite

        M3.EffectsAnim {
            speed: M3Motion.fast
            to: 1
        }

        M3.EffectsAnim {
            speed: M3Motion.fast
            to: 0
        }
    }

    component SkeletonBlock: Rectangle {
        property real pulse: 0

        color: M3Tokens.color.m3onSurfaceVariant
        opacity: 0.14 + pulse * 0.12
        radius: M3Tokens.shape.small
    }

    Component.onDestruction: {
        if (weatherLeaseId !== "")
            WeatherService.release(weatherLeaseId);
    }
}
