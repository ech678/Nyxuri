import QtQuick
import Quickshell.Services.UPower
import qs.commons.i18n
import ".."

AtomicBarPillWidget {
    id: root
    widgetId: "powerProfile"
    icon: switch (PowerProfiles.profile) {
    case PowerProfile.PowerSaver:
        return "energy_savings_leaf";
    case PowerProfile.Performance:
        return "local_fire_department";
    default:
        return "airwave";
    }
    text: switch (PowerProfiles.profile) {
    case PowerProfile.PowerSaver:
        return I18n.tr("Saver");
    case PowerProfile.Performance:
        return I18n.tr("Perf");
    default:
        return I18n.tr("Bal");
    }
    tooltipText: I18n.tr("Change performance profile")
    activeTint: PowerProfiles.profile !== PowerProfile.Balanced
}
