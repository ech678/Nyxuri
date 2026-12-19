// Fork & Trim: end4-pC modules/ii/background/widgets/clock/ClockWidget.qml
// Reuses shell/commons/cards/cookieclock for the cookie face (zero duplication).
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import "../../../../commons/cards/cookieclock"
import "../.."

Item {
    id: root

    property var instanceData: null
    property var widgetConfig: ({})
    property bool showSurface: true
    property Item frameItem: null

    readonly property string style: String(widgetConfig.style || "cookie")
    readonly property bool useTwelveHour: widgetConfig.useTwelveHour === true
    readonly property bool showDate: widgetConfig.showDate !== false
    readonly property bool quoteEnabled: widgetConfig.quoteEnabled === true
    readonly property string quoteText: String(widgetConfig.quoteText || "")

    property date currentTime: new Date()
    readonly property int hour24: currentTime.getHours()
    readonly property int hour12: ((hour24 + 11) % 12) + 1
    readonly property int minute: currentTime.getMinutes()
    readonly property int second: currentTime.getSeconds()

    implicitWidth: style === "pixel"
        ? (widgetConfig.pixelOrientation === "horizontal" ? 380 : 240)
        : (style === "digital" ? Math.max(240, digitalLoader.implicitWidth) : 252)
    implicitHeight: (style === "pixel"
        ? (widgetConfig.pixelOrientation === "horizontal" ? 132 : 228)
        : (style === "digital" ? Math.max(128, digitalLoader.implicitHeight) : 252))
        + (quoteEnabled && quoteText.trim().length > 0 ? 40 : 0)

    Timer {
        id: ticker

        interval: root.style === "cookie" && (root.widgetConfig.secondHandStyle || "dot") !== "hide" ? 1000 : 15000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.currentTime = new Date()
    }

    Component.onDestruction: ticker.stop()

    WidgetCard {
        anchors.fill: parent
        showSurface: root.showSurface && root.style !== "cookie"
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: NexusStyle.spacing.extraSmall

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            // Cookie style — reuses commons/cards/cookieclock directly
            Loader {
                anchors.centerIn: parent
                width: 230
                height: 230
                active: root.style === "cookie"

                sourceComponent: Item {
                    readonly property color faceColor: Appearance.m3colors.m3primaryContainer
                    readonly property color dialColor: Appearance.mix(Appearance.colors.colSecondary, Appearance.m3colors.m3primaryContainer, 0.15)
                    readonly property color infoColor: Appearance.mix(Appearance.colors.colPrimary, Appearance.m3colors.m3primaryContainer, 0.55)

                    CookieBody {
                        anchors.fill: parent
                        active: true
                        constantlyRotate: root.widgetConfig.constantlyRotate === true
                        sides: Math.max(6, Math.min(24, Number(root.widgetConfig.cookieSides) || 14))
                        faceColor: parent.faceColor
                    }

                    MinuteMarks {
                        anchors.fill: parent
                        style: String(root.widgetConfig.dialNumberStyle || "full")
                        color: parent.dialColor
                        z: 1
                    }

                    Loader {
                        active: root.widgetConfig.hourMarks === true
                        anchors.centerIn: parent
                        z: 1
                        sourceComponent: HourMarks {
                            color: parent.parent.dialColor
                            markColor: Appearance.mix(parent.parent.infoColor, parent.parent.dialColor, 0.5)
                        }
                    }

                    Loader {
                        active: root.widgetConfig.timeIndicators !== false
                        anchors.centerIn: parent
                        z: 1
                        sourceComponent: TimeColumn {
                            hour24: root.hour24
                            minute: root.minute
                            useTwelveHourClock: root.useTwelveHour
                            hourMarksEnabled: root.widgetConfig.hourMarks === true
                            color: parent.parent.infoColor
                        }
                    }

                    Loader {
                        active: String(root.widgetConfig.minuteHandStyle || "medium") !== "hide"
                        anchors.fill: parent
                        z: 2
                        sourceComponent: MinuteHand {
                            minute: root.minute
                            style: String(root.widgetConfig.minuteHandStyle || "medium")
                        }
                    }

                    Loader {
                        active: String(root.widgetConfig.hourHandStyle || "fill") !== "hide"
                        anchors.fill: parent
                        z: String(root.widgetConfig.hourHandStyle || "fill") === "hollow" ? 0 : 3
                        sourceComponent: HourHand {
                            hour: root.hour12
                            minute: root.minute
                            style: String(root.widgetConfig.hourHandStyle || "fill")
                        }
                    }

                    Loader {
                        active: String(root.widgetConfig.secondHandStyle || "dot") !== "hide"
                        anchors.fill: parent
                        z: 4
                        sourceComponent: SecondHand {
                            second: root.second
                            style: String(root.widgetConfig.secondHandStyle || "dot")
                        }
                    }

                    Loader {
                        active: root.showDate && String(root.widgetConfig.dateStyle || "bubble") !== "hide"
                        anchors.fill: parent
                        z: 1
                        sourceComponent: DateIndicator {
                            currentTime: root.currentTime
                            second: root.second
                            style: String(root.widgetConfig.dateStyle || "bubble")
                            infoColor: parent.parent.infoColor
                        }
                    }
                }
            }

            // Digital style
            Loader {
                id: digitalLoader

                anchors.centerIn: parent
                active: root.style === "digital"

                sourceComponent: DigitalClock {
                    currentTime: root.currentTime
                    useTwelveHour: root.useTwelveHour
                    showDate: root.showDate
                    vertical: root.widgetConfig.digitalVertical === true
                }
            }

            // Pixel / layered style
            Loader {
                anchors.centerIn: parent
                active: root.style === "pixel"

                sourceComponent: PixelClock {
                    currentTime: root.currentTime
                    useTwelveHour: root.useTwelveHour
                    vertical: String(root.widgetConfig.pixelOrientation || "vertical") !== "horizontal"
                }
            }
        }

        CookieQuote {
            Layout.alignment: Qt.AlignHCenter
            visible: root.quoteEnabled && root.quoteText.trim().length > 0
            text: root.quoteText
        }
    }
}
