import qs.services
import qs.services.system
import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.ui
import M3Shapes
import "../../common"

StyledPopup {
    id: root
    property var today: new Date()

    onActiveChanged: SystemIdentityService.setUptimeConsumer("bar.clock-popup", root.active)
    Component.onCompleted: SystemIdentityService.setUptimeConsumer("bar.clock-popup", root.active)
    Component.onDestruction: SystemIdentityService.setUptimeConsumer("bar.clock-popup", false)

    function usageColor(value) {
        if (value > 0.9)
            return Appearance.colors.colError;
        if (value > 0.6)
            return Appearance.m3colors.m3tertiary;
        return Appearance.colors.colPrimary;
    }

    ColumnLayout {
        id: popupColumn
        spacing: Appearance.sizes.spacingSmall
        implicitWidth: Math.max(390, Math.round(410 * Appearance.fontSizeScale))

        RowLayout {
            Layout.fillWidth: true
            Layout.maximumWidth: popupColumn.implicitWidth
            spacing: 4

            Repeater {
                model: 7
                delegate: Rectangle {
                    required property int index

                    readonly property var date: {
                        const today = root.today;
                        const dow = today.getDay();
                        const d = new Date(today);
                        d.setDate(today.getDate() - dow + index);
                        return d;
                    }
                    readonly property bool isToday: {
                        const t = root.today;
                        return date.getDate() === t.getDate() && date.getMonth() === t.getMonth() && date.getFullYear() === t.getFullYear();
                    }

                    Layout.fillWidth: true
                    height: Math.max(58, Math.round(60 * Appearance.fontSizeScale))
                    radius: M3Tokens.shape.medium
                    color: isToday ? Appearance.colors.colPrimaryContainer : Appearance.colors.colSurfaceContainerHigh

                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 2

                        StyledText {
                            Layout.alignment: Qt.AlignHCenter
                            text: Qt.locale().toString(date, "ddd").slice(0, 2)
                            font.pixelSize: M3Tokens.type.baseline.bodySmall.size * BarScale.font
                            color: isToday ? Appearance.colors.colPrimary : Appearance.colors.colOnSurfaceVariant
                            font.weight: isToday ? Font.Bold : Font.Normal
                        }

                        StyledText {
                            Layout.alignment: Qt.AlignHCenter
                            text: date.getDate()
                            font.pixelSize: isToday ? M3Tokens.type.baseline.bodyLarge.size * BarScale.font : M3Tokens.type.baseline.bodyMedium.size * BarScale.font
                            font.weight: isToday ? Font.Bold : Font.Normal
                            color: isToday ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.max(20, M3Tokens.type.baseline.bodyMedium.size * BarScale.font + 6)
            spacing: 6

            MaterialSymbol {
                text: "timelapse"
                iconSize: M3Tokens.type.baseline.bodyMedium.size * BarScale.font
                color: Appearance.colors.colOnSurfaceVariant
            }

            StyledText {
                Layout.fillWidth: true
                text: I18n.tr("System Uptime") + "  •  " + SystemIdentityService.uptimeCompactText
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                font.pixelSize: M3Tokens.type.baseline.bodySmall.size * BarScale.font
                color: Appearance.colors.colOnSurfaceVariant
            }
        }
    }
}
