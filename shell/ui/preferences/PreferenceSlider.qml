import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.ui
import qs.ui.m3 as M3
import qs.ui.containers

// Compact slider row (Caelestia Nexus proportions on M3Tokens): leading icon,
// bodyMedium label + calm onSurfaceVariant value label on top, pure-QML
// M3Slider (XS, no overlapping pill) below.
ConnectedRect {
    id: root

    property string icon: ""
    property alias label: titleLabel.text
    property string subtext: ""
    property alias valueLabel: valueLabel.text
    property real value: 0
    property real from: 0
    property real to: 1
    property real stepSize: 0
    property real wheelStep: stepSize > 0 ? stepSize : (to - from) / 20
    property bool modified: false
    property string resetTooltip: ""

    signal moved(real value)
    signal committed(real value)
    signal resetRequested

    function snapValue(raw) {
        if (root.stepSize <= 0)
            return Math.max(root.from, Math.min(root.to, raw));
        const steps = Math.round((raw - root.from) / root.stepSize);
        return Math.max(root.from, Math.min(root.to, root.from + steps * root.stepSize));
    }

    Layout.fillWidth: true
    implicitHeight: column.implicitHeight + M3Tokens.padding.medium * 2
    opacity: enabled ? 1 : M3Tokens.stateOpacity.disabledContent

    RowLayout {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: M3Tokens.padding.largeIncreased
        anchors.rightMargin: M3Tokens.padding.largeIncreased
        spacing: M3Tokens.spacing.small

        MaterialSymbol {
            visible: root.icon.length > 0
            Layout.preferredWidth: root.icon.length > 0 ? implicitWidth : 0
            text: root.icon
            iconSize: M3Tokens.size.iconM
            fill: 1
            color: M3Tokens.color.m3onSurfaceVariant
        }

        ColumnLayout {
            id: column

            Layout.fillWidth: true
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.small

                StyledText {
                    id: titleLabel

                    Layout.fillWidth: true
                    color: M3Tokens.color.m3onSurface
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                    font.weight: M3Tokens.type.baseline.bodyMedium.weight
                    elide: Text.ElideRight
                }

                StyledText {
                    id: valueLabel

                    color: M3Tokens.color.m3onSurfaceVariant
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelMedium.size)
                    font.weight: M3Tokens.type.baseline.labelMedium.weight
                }

                Loader {
                    active: root.modified
                    visible: active
                    Layout.alignment: Qt.AlignVCenter
                    sourceComponent: M3.IconButton {
                        id: resetBtn

                        size: "xs"
                        variant: "standard"
                        icon: "restart_alt"
                        accessibleName: root.resetTooltip.length > 0 ? root.resetTooltip : I18n.tr("Reset to default")
                        onClicked: root.resetRequested()

                        PopupToolTip {
                            extraVisibleCondition: resetBtn.hovered
                            text: resetBtn.accessibleName
                        }
                    }
                }
            }

            StyledText {
                visible: root.subtext.length > 0
                Layout.fillWidth: true
                text: root.subtext
                color: M3Tokens.color.m3onSurfaceVariant
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                font.weight: M3Tokens.type.baseline.labelSmall.weight
                wrapMode: Text.WordWrap
            }

            M3.Slider {
                id: slider

                Layout.fillWidth: true
                Layout.preferredHeight: M3Tokens.dp(34)
                size: "xs"
                from: root.from
                to: root.to
                stepSize: root.stepSize
                value: root.value
                autoUpdateValue: false
                enabled: root.enabled
                wheelEnabled: true
                showStops: root.stepSize > 0
                showValueIndicator: false
                accessibleName: root.label
                onMoved: next => root.moved(root.snapValue(next))
                onCommitted: next => root.committed(root.snapValue(next))
            }
        }
    }
}
