import QtQuick
import qs.commons.i18n
import qs.services.media
import ".."
AtomicBarPillWidget {
    id: root
    widgetId: "volume"
    icon: VolumeService.sinkMuted ? "volume_off" : (VolumeService.sinkVolume > 0.5 ? "volume_up" : (VolumeService.sinkVolume > 0 ? "volume_down" : "volume_mute"))
    text: VolumeService.sinkMuted ? I18n.tr("Muted") : `${Math.round((VolumeService.sinkVolume ?? 0) * 100)}%`
    tooltipText: VolumeService.sinkMuted ? I18n.tr("Muted") : `${I18n.tr("Volume")} ${Math.round((VolumeService.sinkVolume ?? 0) * 100)}%`
    activeTint: !VolumeService.sinkMuted
}
