import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

// Power button entry options (D4b): "default" keeps the session toggle
// (Mod+X parity).
ColumnLayout {
    id: root

    property var page: null

    spacing: 0

    PreferenceHeader {
        first: true
        text: I18n.tr("Power")
    }

    PreferenceInput {
        first: true
        last: true
        label: I18n.tr("Icon name")
        placeholderText: "power_settings_new"
        value: root.page.value("iconName") ?? ""
        emptyIsValid: true
        onEditingFinished: value => root.page.set("iconName", String(value || "").trim() || undefined)
    }

    PreferenceHeader {
        text: I18n.tr("Actions")
    }

    WidgetClickRows {
        Layout.fillWidth: true
        page: root.page
        includeDefault: true
    }
}
