import QtQuick
import qs.commons.i18n
import qs.services

AtomicBarPillWidget {
    id: root
    widgetId: "keyboardLayout"
    defaultDisplayMode: "always"
    icon: "language"
    text: KeyboardLayoutService.currentLayoutCode || KeyboardLayoutService.currentLayoutName || "EN"
    tooltipText: KeyboardLayoutService.currentLayoutName || I18n.tr("Keyboard layout")
    onActivated: CompositorDriver.switchKeyboardLayout()
}
