// Fork & Trim: end4-pC modules/ii/bar/DiOsd.qml
// SPDX-License-Identifier: GPL-3.0-or-later
//
// B8.4 trim: the OSD producer now lives in DynamicIsland, which defines
// osdKind/osdValueText; this face only renders. The root is an Item so the
// click overlay is not a layout child (anchors inside RowLayout are undefined
// behavior and Qt warns at runtime).

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.services.media
import qs.commons
import qs.ui
import "../common"
import "../components"
import qs.ui.effects

Item {
    id: diOsdRoot

    required property Item di
    anchors.fill: parent

    MouseArea {
        anchors.fill: parent
        cursorShape: di.osdKind === "volume" ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: {
            if (di.osdKind === "volume" && VolumeService.sink?.audio) {
                VolumeService.sink.audio.muted = !VolumeService.sink.audio.muted;
            }
        }
    }

    // D4g batch three: the rail face stacks icon over value along the track
    // (dux SystemLevelCompact `verticalFace` lineage — dux adds a stacked
    // DSlider track; ours has no slider, so the readout is icon + value).
    ColumnLayout {
        visible: di.vertical
        anchors.centerIn: parent
        spacing: 4

        MaterialShapeWrappedMaterialSymbol {
            Layout.alignment: Qt.AlignHCenter
            wrappedShape: MaterialShapeCanvas.Shape.Cookie12Sided
            color: Appearance.colors.colPrimary
            colSymbol: Appearance.colors.colOnPrimary
            text: di.iconForProviderId("osd")
            iconSize: (di.isMaterial ? 20 : 16) * BarScale.iconFor(di.widgetBar)
            fill: 1
            padding: 4
        }

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: di.osdValueText()
            font.pixelSize: (di.isMaterial ? M3Tokens.type.baseline.bodyLarge.size : M3Tokens.type.baseline.bodyMedium.size) * BarScale.fontFor(di.widgetBar)
            font.features: {
                "tnum": 1
            }
            color: Appearance.colors.colOnLayer0
        }
    }

    RowLayout {
        visible: !di.vertical
        anchors {
            fill: parent
            leftMargin: di.isMaterial ? 0 : 4
            rightMargin: 10
        }
        spacing: 6

        MaterialShapeWrappedMaterialSymbol {
            Layout.alignment: Qt.AlignVCenter
            wrappedShape: MaterialShapeCanvas.Shape.Cookie12Sided
            color: Appearance.colors.colPrimary
            colSymbol: Appearance.colors.colOnPrimary
            text: di.iconForProviderId("osd")
            iconSize: (di.isMaterial ? 20 : 16) * BarScale.iconFor(di.widgetBar)
            fill: 1
            padding: 4
        }

        Item {
            Layout.fillWidth: true
        }

        StyledText {
            Layout.alignment: Qt.AlignVCenter
            text: di.osdValueText()
            font.pixelSize: (di.isMaterial ? M3Tokens.type.baseline.bodyLarge.size : M3Tokens.type.baseline.bodyMedium.size) * BarScale.fontFor(di.widgetBar)
            font.features: {
                "tnum": 1
            }
            color: Appearance.colors.colOnLayer0
        }
    }
}
