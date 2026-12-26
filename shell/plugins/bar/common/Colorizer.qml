// Fork & Trim: end4-pC modules/common/widgets/Colorizer.qml
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import QtQuick.Effects
import qs.commons
import qs.ui
import qs.ui.m3 as M3

MultiEffect {
    property color sourceColor: "black"

    colorization: 1
    brightness: 1 - sourceColor.hslLightness

    Behavior on colorizationColor {
        M3.ColorAnim {
            speed: M3Motion.fast
        }
    }
}
