import qs.services
import qs.services.system
import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.ui
import M3Shapes
import "../../common"
import "../../components"

StyledPopup {
    id: root

    function formatTime(seconds) {
        var h = Math.floor(seconds / 3600);
        var m = Math.floor((seconds % 3600) / 60);
        if (h > 0)
            return `${h}h, ${m}m`;
        return `${m}m`;
    }

    readonly property bool showTime: !(Battery.chargeState == 4 || (Battery.isCharging ? Battery.timeToFull : Battery.timeToEmpty) <= 0 || Battery.energyRate <= 0.01)

    ColumnLayout {
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 3
            spacing: 7

            MaterialShapeWrappedMaterialSymbol {
                shape: MaterialShape.Shape.ClamShell
                text: "battery_android_full"
                iconSize: M3Tokens.type.baseline.bodyLarge.size * BarScale.font
                implicitSize: 36
                color: Appearance.colors.colPrimaryContainer
                colSymbol: Appearance.colors.colPrimary
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: -3

                StyledText {
                    text: I18n.tr("Battery")
                    font {
                        weight: Font.Medium
                        pixelSize: M3Tokens.type.baseline.bodyLarge.size * BarScale.font
                    }
                    color: Appearance.colors.colOnSurfaceVariant
                }

                StyledText {
                    font.pixelSize: M3Tokens.type.baseline.bodySmall.size * BarScale.font
                    color: Appearance.colors.colOnSurfaceVariant
                    opacity: 0.6
                    text: {
                        if (Battery.chargeState == 4)
                            return I18n.tr("Fully charged");
                        if (Battery.isCharging)
                            return I18n.tr("Charging") + (root.showTime ? " · " + formatTime(Battery.timeToFull) : "");
                        return I18n.tr("Time to empty") + (root.showTime ? " · " + formatTime(Battery.timeToEmpty) : "");
                    }
                }
            }

            Item {
                Layout.fillWidth: true
            }

            StyledText {
                Layout.rightMargin: 8
                font.pixelSize: M3Tokens.type.baseline.titleLarge.size * BarScale.font
                font.weight: Font.Bold
                color: Appearance.colors.colPrimary
                text: `${Math.round(Battery.percentage * 100)}`
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            ResourceCard {
                label: I18n.tr("Health")
                iconText: "heart_check"
                iconShape: MaterialShape.Shape.Clover4Leaf
                value: Battery.health / 100
                sublabel: Battery.chargeCycles > 0 ? `${Battery.chargeCycles} ${I18n.tr("cycles")}` : I18n.tr("N/A")
                sublabelColor: Appearance.colors.colOnSurfaceVariant
                cardWidth: 160
            }

            ResourceCard {
                label: Battery.isCharging ? I18n.tr("Charging") : I18n.tr("Draw")
                iconText: "bolt"
                iconShape: MaterialShape.Shape.Pentagon
                value: Math.min(Battery.energyRate / 60, 1.0)
                sublabel: Battery.chargeState == 4 ? I18n.tr("Full") : `${Battery.energyRate.toFixed(2)}W`
                sublabelColor: Appearance.colors.colOnSurfaceVariant
                cardWidth: 160
            }
        }
    }
}
