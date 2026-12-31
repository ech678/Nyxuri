import QtQuick
import Quickshell
import qs.commons.i18n
import qs.services

import qs.services.media
import ".."
AtomicBarPillWidget {
    id: root
    widgetId: "volume"
    icon: VolumeService.sinkMuted ? "volume_off" : (VolumeService.sinkVolume > 0.5 ? "volume_up" : (VolumeService.sinkVolume > 0 ? "volume_down" : "volume_mute"))
    text: VolumeService.sinkMuted ? I18n.tr("Muted") : `${Math.round((VolumeService.sinkVolume ?? 0) * 100)}%`
    tooltipText: VolumeService.sinkMuted ? I18n.tr("Muted") : `${I18n.tr("Volume")} ${Math.round((VolumeService.sinkVolume ?? 0) * 100)}%`
    activeTint: !VolumeService.sinkMuted
    onActivated: {
        const screenName = root.QsWindow.window?.screen?.name ?? "";
        if (!ActionGateway.requestSidebarOpenOnScreen("quicksettings", "audio", screenName))
            ActionGateway.requestSidebarToggle("quicksettings");
    }
    onMiddleActivated: VolumeService.toggleSinkMute()
    onWheeled: delta => VolumeService.setSinkVolume((VolumeService.sinkVolume ?? 0) + (delta > 0 ? 0.05 : -0.05))
}
