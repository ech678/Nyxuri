import QtQuick
import qs.commons.i18n
import qs.services

import qs.services.media
import ".."
AtomicBarPillWidget {
    id: root
    widgetId: "microphone"
    icon: VolumeService.sourceMuted ? "mic_off" : "mic"
    text: VolumeService.sourceMuted ? I18n.tr("Muted") : `${Math.round((VolumeService.sourceVolume ?? 0) * 100)}%`
    tooltipText: VolumeService.sourceMuted ? I18n.tr("Microphone is muted") : `${I18n.tr("Microphone")} ${Math.round((VolumeService.sourceVolume ?? 0) * 100)}%`
    activeTint: !VolumeService.sourceMuted
}
