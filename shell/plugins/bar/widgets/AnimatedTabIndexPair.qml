// Fork & Trim: iNiR modules/common/models/AnimatedTabIndexPair.qml
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import qs.commons
import qs.ui
import qs.ui.m3 as M3

// idx1 is the "leading" indicator position, idx2 is the "following" one
// The former animates faster than the latter, see the NumberAnimations below
QtObject {
    id: root
    required property int index

    property real idx1: index
    property real idx2: index
    property int idx1Duration: 100
    property int idx2Duration: 300

    Behavior on idx1 {
        M3.SpatialAnim {
            speed: M3Motion.fast
            schemeOverride: "standard"
        }
    }
    Behavior on idx2 {
        M3.SpatialAnim {
            speed: M3Motion.fast
            schemeOverride: "standard"
        }
    }
}
