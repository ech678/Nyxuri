import QtQuick
import QtQuick.Layouts

Column {
    id: root

    property var weatherSource
    property var today: ({})
    property real currentEpoch: 0
    property bool presentationActive: false
    property real viewportContentY: 0
    property real viewportHeight: 0
    property real sectionExpansion: 0
    property string precipitationValue: "--"
    property string precipitationDescription: ""
    property string windValue: "--"
    property string windDetail: ""
    property color windAccent: "#4d8d7b"
    property var aqiSummary: ({
            "value": NaN,
            "level": "--",
            "color": "#00e59b"
        })
    property string humidityText: "--"
    property string dewPointText: "--"
    property color humidityAccent: "#625985"
    property string uvLevelText: "--"
    property int uvBucket: -1
    property string pressureText: "--"
    property string sunRiseText: "--"
    property string sunSetText: "--"
    property string moonRiseText: "--"
    property string moonSetText: "--"

    spacing: 14 + root.sectionExpansion

    RowLayout {
        id: precipitationWindRow

        width: parent.width
        spacing: 10

        WeatherRevealCard {
            id: precipitationReveal

            Layout.preferredWidth: (parent.width - parent.spacing) / 2
            Layout.preferredHeight: Layout.preferredWidth
            contentTop: root.y + precipitationWindRow.y
            viewportContentY: root.viewportContentY
            viewportHeight: root.viewportHeight
            activationEnabled: root.presentationActive
            staggerIndex: 0

            WeatherPrecipitationCard {
                anchors.fill: parent
                valueText: root.precipitationValue
                descriptionText: root.precipitationDescription
                animationEnabled: true
                animationActive: precipitationReveal.contentAnimationActive
            }
        }

        WeatherRevealCard {
            id: windReveal

            Layout.preferredWidth: (parent.width - parent.spacing) / 2
            Layout.preferredHeight: Layout.preferredWidth
            contentTop: root.y + precipitationWindRow.y
            viewportContentY: root.viewportContentY
            viewportHeight: root.viewportHeight
            activationEnabled: root.presentationActive
            staggerIndex: 1

            WeatherWindCard {
                anchors.fill: parent
                directionDegrees: root.weatherSource.currentWindDirection
                valueText: root.windValue
                detailText: root.windDetail
                accent: root.windAccent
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
            contentTop: root.y + aqiHumidityRow.y
            viewportContentY: root.viewportContentY
            viewportHeight: root.viewportHeight
            activationEnabled: root.presentationActive
            staggerIndex: 0

            WeatherAqiCard {
                anchors.fill: parent
                aqiValue: root.aqiSummary.value
                levelText: root.aqiSummary.level
                accent: root.aqiSummary.color
                animationEnabled: true
                animationActive: aqiReveal.contentAnimationActive
            }
        }

        WeatherRevealCard {
            id: humidityReveal

            Layout.preferredWidth: (parent.width - parent.spacing) / 2
            Layout.preferredHeight: Layout.preferredWidth
            contentTop: root.y + aqiHumidityRow.y
            viewportContentY: root.viewportContentY
            viewportHeight: root.viewportHeight
            activationEnabled: root.presentationActive
            staggerIndex: 1

            WeatherHumidityCard {
                anchors.fill: parent
                humidityValue: root.weatherSource.currentRelativeHumidity
                humidityText: root.humidityText
                dewPointText: root.dewPointText
                accent: root.humidityAccent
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
            contentTop: root.y + uvVisibilityRow.y
            viewportContentY: root.viewportContentY
            viewportHeight: root.viewportHeight
            activationEnabled: root.presentationActive
            staggerIndex: 0

            WeatherUvCard {
                anchors.fill: parent
                value: root.weatherSource.currentUvIndex
                level: root.uvLevelText
                activeIndex: root.uvBucket
                animationEnabled: true
                animationActive: uvReveal.contentAnimationActive
            }
        }

        WeatherRevealCard {
            id: visibilityReveal

            Layout.preferredWidth: (parent.width - parent.spacing) / 2
            Layout.preferredHeight: Layout.preferredWidth
            contentTop: root.y + uvVisibilityRow.y
            viewportContentY: root.viewportContentY
            viewportHeight: root.viewportHeight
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
            contentTop: root.y + pressureSunRow.y
            viewportContentY: root.viewportContentY
            viewportHeight: root.viewportHeight
            activationEnabled: root.presentationActive
            staggerIndex: 0

            WeatherPressureCard {
                anchors.fill: parent
                pressureValue: root.weatherSource.currentPressureHpa
                valueText: root.pressureText
                unitText: "hPa"
                animationEnabled: true
                animationActive: pressureReveal.contentAnimationActive
            }
        }

        WeatherRevealCard {
            id: sunReveal

            Layout.preferredWidth: (parent.width - parent.spacing) / 2
            Layout.preferredHeight: Layout.preferredWidth
            contentTop: root.y + pressureSunRow.y
            viewportContentY: root.viewportContentY
            viewportHeight: root.viewportHeight
            activationEnabled: root.presentationActive
            staggerIndex: 1

            WeatherAstroCard {
                anchors.fill: parent
                moon: false
                riseText: root.sunRiseText
                setText: root.sunSetText
                riseEpoch: root.today.sunrise || 0
                setEpoch: root.today.sunset || 0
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
            contentTop: root.y + moonRow.y
            viewportContentY: root.viewportContentY
            viewportHeight: root.viewportHeight
            activationEnabled: root.presentationActive
            staggerIndex: 0

            WeatherAstroCard {
                anchors.fill: parent
                moon: true
                riseText: root.moonRiseText
                setText: root.moonSetText
                riseEpoch: root.today.moonrise || 0
                setEpoch: root.today.moonset || 0
                currentEpoch: root.currentEpoch
                phaseAngle: root.today.moonPhaseAngle || 0
                animationEnabled: true
                animationActive: moonReveal.contentAnimationActive
            }
        }
    }
}
