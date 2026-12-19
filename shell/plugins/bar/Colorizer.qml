// Fork & Trim: end4-pC modules/common/widgets/Colorizer.qml
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import QtQuick.Effects
import qs.commons
import qs.ui

MultiEffect {
    property color sourceColor: "black"

    colorization: 1
    brightness: 1 - sourceColor.hslLightness

    Behavior on colorizationColor {
        M3ColorAnim {
            speed: M3Motion.fast
        }
    }
}
