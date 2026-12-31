import QtQuick
import qs.services
import qs.services.theme
import qs.ui

NotificationVisual {
    resolvedAppIcon: IconThemeService.resolveIcon(appIcon)
}
