import QtQuick
import qs.commons.i18n
import qs.services

import qs.services.system
import ".."
AtomicBarPillWidget {
    id: root
    widgetId: "brightness"
    icon: BrightnessService.brightnessValue > 0.7 ? "brightness_high" : (BrightnessService.brightnessValue > 0.35 ? "brightness_medium" : "brightness_low")
    text: `${Math.round((BrightnessService.brightnessValue ?? 0) * 100)}%`
    tooltipText: `${I18n.tr("Brightness")} ${Math.round((BrightnessService.brightnessValue ?? 0) * 100)}%`
    activeTint: true
}
