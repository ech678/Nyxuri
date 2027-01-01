// Forked from pctrade/end4-pC modules/common/widgets/ResourceCard.qml
// at b881970bfc25ff92b0f72b751c810a178c5fc677 (GPL-3.0-or-later).
// Nyxuri adaptation: shell commons/ui import paths.
import qs.commons
import qs.ui
import QtQuick
import QtQuick.Layouts
import "../components"

Rectangle {
    id: root

    required property string label
    required property string iconText
    required property var iconShape
    required property real value
    property bool available: true
    required property string sublabel
    property color sublabelColor: Appearance.colors.colOnSurfaceVariant
    property int cardWidth: 150

    width: cardWidth
    height: 96
    radius: 16

    color: Appearance.colors.colSurfaceContainerLow

    function usageColor(v) {
        if (v > 0.9)
            return Appearance.colors.colError;
        if (v > 0.6)
            return Appearance.colors.colTertiary || Appearance.m3colors.m3tertiary;
        return Appearance.colors.colPrimary;
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: -4
            spacing: 0

            MaterialShapeWrappedMaterialSymbol {
                shape: root.iconShape
                text: root.iconText
                iconSize: M3Tokens.type.baseline.titleLarge.size
                implicitSize: 28
                color: "transparent" // I know that you are going to give me color one day =P
                colSymbol: root.usageColor(root.value)
                Layout.alignment: Qt.AlignVCenter
            }

            Item {
                Layout.fillWidth: true
            }

            StyledText {
                text: root.available ? `${Math.round(root.value * 100)}%` : "—"
                font.pixelSize: M3Tokens.type.baseline.bodyLarge.size || 18
                font.weight: Font.Bold
                font.features: {
                    "tnum": 1
                }
                color: Appearance.colors.colOnSurface
                Layout.alignment: Qt.AlignVCenter
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1

            StyledText {
                text: root.label
                font.pixelSize: M3Tokens.type.baseline.bodyMedium.size
                font.weight: Font.Medium
                color: Appearance.colors.colOnSurface
                Layout.fillWidth: true
                elide: Text.ElideRight
            }

            StyledText {
                text: root.available ? root.sublabel : qsTr("Unavailable")
                font.pixelSize: M3Tokens.type.baseline.labelSmall.size || 10
                color: root.sublabelColor
                font.features: {
                    "tnum": 1
                }
                Layout.fillWidth: true
                elide: Text.ElideRight
            }
        }

        StyledProgressBar {
            Layout.fillWidth: true
            value: root.available ? root.value : 0
            highlightColor: root.usageColor(root.value)
            valueBarHeight: 6
        }
    }

    border.width: root.value > 0.9 ? 1.5 : 0
    border.color: root.value > 0.9 ? Appearance.colors.colError : "transparent"
}
