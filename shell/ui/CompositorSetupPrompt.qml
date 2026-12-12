import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n

ColumnLayout {
    id: root
    required property string title
    required property string description
    required property string integrationState
    property string compositorLabel: ""
    property bool busy: false
    property bool blocked: false
    property string error: ""
    signal setupRequested
    visible: integrationState !== "ready" && (integrationState !== "loading" || error.length > 0)
    spacing: Metrics.spacingS

    SettingsRow {
        Layout.fillWidth: true
        title: I18n.tr("First-time setup")
        iconName: "warning"
        color: Appearance.applyAlpha(Appearance.colors.colPrimary, 0.1)
        supportingText: root.integrationState === "unsupported"
            ? (root.compositorLabel !== "" ? I18n.tr("Available in a %1 session").arg(root.compositorLabel) : I18n.tr("Unavailable in this session"))
            : (root.description || root.title)
        trailing: ActionButton {
            text: I18n.tr("Set up")
            enabled: !root.busy && !root.blocked && root.integrationState !== "unsupported" && root.integrationState !== "loading"

            onClicked: root.setupRequested()
        }
    }
    InlineStatusBanner {
        Layout.fillWidth: true
        visible: root.error !== ""
        tone: "error"
        message: root.error
    }
}
