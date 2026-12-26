import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3

RowLayout {
    id: root

    property string title: ""
    property string subtitle: ""
    property bool showBack: false
    property bool closeEnabled: true

    signal backRequested
    signal closeRequested

    spacing: M3Tokens.spacing.small

    M3.IconButton {
        visible: root.showBack
        enabled: root.closeEnabled
        size: "s"
        variant: "tonal"
        icon: "arrow_back"
        accessibleName: I18n.tr("Back")
        onClicked: root.backRequested()
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: M3Tokens.dp(2)

        StyledText {
            Layout.fillWidth: true
            text: root.title
            color: M3Tokens.color.m3onSurface
            font.family: Fonts.ui
            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.emphasized.headlineSmall.size)
            font.weight: M3Tokens.type.emphasized.headlineSmall.weight
            elide: Text.ElideRight
        }

        StyledText {
            Layout.fillWidth: true
            visible: root.subtitle.length > 0
            text: root.subtitle
            color: M3Tokens.color.m3onSurfaceVariant
            font.family: Fonts.ui
            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
            font.weight: M3Tokens.type.baseline.bodyMedium.weight
            elide: Text.ElideRight
        }
    }

    M3.IconButton {
        enabled: root.closeEnabled
        size: "s"
        variant: "standard"
        icon: "close"
        accessibleName: I18n.tr("Close")
        onClicked: root.closeRequested()
    }
}
