// Fork & Trim: end4-pC modules/common/widgets/WidgetCard.qml
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import QtQuick.Effects
import qs.commons

Rectangle {
    id: root

    property bool showSurface: true
    property bool shadowed: DesktopWidgetState.shadow
    property color surfaceColor: Appearance.m3colors.m3surfaceContainerHigh

    radius: NexusStyle.rounding.extraLarge
    color: root.showSurface ? root.surfaceColor : "transparent"
    border.width: root.showSurface ? 1 : 0
    border.color: Appearance.applyAlpha(Appearance.m3colors.m3outlineVariant, 0.35)

    layer.enabled: root.showSurface && root.shadowed
    layer.effect: MultiEffect {
        shadowEnabled: true
        shadowColor: Appearance.applyAlpha(Appearance.colors.colShadow, 0.32)
        shadowBlur: 0.75
        shadowVerticalOffset: 4
        shadowHorizontalOffset: 0
        autoPaddingEnabled: true
    }
}
