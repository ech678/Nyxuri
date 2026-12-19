import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui

// M3 Expressive stepper row: bodyLarge label + bodySmall supporting text on
// the left, pill stepper on the right.
ConnectedRect {
    id: root

    property alias label: titleLabel.text
    property string subtext: ""
    property alias value: stepper.value
    property alias from: stepper.from
    property alias to: stepper.to
    property alias stepSize: stepper.stepSize
    property alias busy: stepper.busy
    property alias stepperWidth: stepper.implicitWidth

    signal moved(int value)

    Layout.fillWidth: true
    implicitHeight: column.implicitHeight + M3Tokens.padding.medium * 2

    RowLayout {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: M3Tokens.padding.largeIncreased
        anchors.rightMargin: M3Tokens.padding.largeIncreased
        spacing: M3Tokens.spacing.small

        ColumnLayout {
            id: column

            Layout.fillWidth: true
            spacing: 0

            StyledText {
                id: titleLabel

                Layout.fillWidth: true
                color: M3Tokens.color.m3onSurface
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                font.weight: M3Tokens.type.baseline.bodyMedium.weight
                elide: Text.ElideRight
            }

            StyledText {
                Layout.fillWidth: true
                visible: root.subtext.length > 0
                text: root.subtext
                color: M3Tokens.color.m3onSurfaceVariant
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                font.weight: M3Tokens.type.baseline.labelSmall.weight
                elide: Text.ElideRight
            }
        }

        MaterialStepper {
            id: stepper

            onValueModified: value => root.moved(value)
        }
    }
}
