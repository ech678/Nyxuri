import QtQuick
import Quickshell.Services.UPower
import qs.commons.i18n
import qs.services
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
    onActivated: {
        if (PowerProfiles.hasPerformanceProfile) {
            switch (PowerProfiles.profile) {
            case PowerProfile.PowerSaver:
                PowerProfiles.profile = PowerProfile.Balanced;
                break;
            case PowerProfile.Balanced:
                PowerProfiles.profile = PowerProfile.Performance;
                break;
            case PowerProfile.Performance:
                PowerProfiles.profile = PowerProfile.PowerSaver;
                break;
            }
        } else {
            PowerProfiles.profile = PowerProfiles.profile === PowerProfile.Balanced ? PowerProfile.PowerSaver : PowerProfile.Balanced;
        }
    }
}
