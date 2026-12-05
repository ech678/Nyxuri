import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

// System icons strip per-instance visibility toggles (D4i).
ColumnLayout {
    id: root

    property var page: null

    spacing: 0

    PreferenceHeader {
        first: true
        text: I18n.tr("System Icons")
    }

    PreferenceToggle {
        first: true
        text: I18n.tr("Show volume")
        checked: root.page.value("showVolume")
        onToggled: checked => root.page.set("showVolume", checked === true ? undefined : checked)
    }

    PreferenceToggle {
        text: I18n.tr("Show muted microphone")
        checked: root.page.value("showMic")
        onToggled: checked => root.page.set("showMic", checked === true ? undefined : checked)
    }

    PreferenceToggle {
        text: I18n.tr("Show keyboard indicators")
        checked: root.page.value("showKeyboard")
        onToggled: checked => root.page.set("showKeyboard", checked === true ? undefined : checked)
    }

    PreferenceToggle {
        text: I18n.tr("Show Wi-Fi / network")
        checked: root.page.value("showWifi")
        onToggled: checked => root.page.set("showWifi", checked === true ? undefined : checked)
    }

    PreferenceToggle {
        text: I18n.tr("Show Bluetooth")
        checked: root.page.value("showBluetooth")
        onToggled: checked => root.page.set("showBluetooth", checked === true ? undefined : checked)
    }

    PreferenceToggle {
        text: I18n.tr("Show peripheral battery alerts")
        checked: root.page.value("showPeripheralBattery")
        onToggled: checked => root.page.set("showPeripheralBattery", checked === true ? undefined : checked)
    }

    PreferenceToggle {
        last: true
        text: I18n.tr("Show notifications")
        checked: root.page.value("showNotifications")
        onToggled: checked => root.page.set("showNotifications", checked === true ? undefined : checked)
    }
}
