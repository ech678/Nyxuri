// Fork & Trim: noctalia-legacy-v4 Widgets/NSectionEditor.qml + WidgetsSubTab.qml
// SPDX-License-Identifier: MIT
//
// Faithful stacked-section 3-column grid editor (Left / Center / Right stacked
// cards, each rendering a 3-column grid of rectangular widget chips with inline
// settings gear button, visibility toggle, remove control, cross-section drag
// reordering, modal BarWidgetPage dialog, and a 1-click bundle-split helper).

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

Item {
    id: root

    required property var widgetCatalog
    property var dragCoordinator: null

    signal addRequested(string zone)
    signal configureRequested(string entryUid)

    readonly property bool horizontalBar: PersonalizationConfig.barPosition === "top" || PersonalizationConfig.barPosition === "bottom"
    readonly property bool hasBundledWidgets: PersonalizationConfig.hasBundledBarEntries()

    function openWidgetModal(entryUid): void {
        if (!entryUid)
            return;
        widgetDialog.editingUid = entryUid;
        widgetDialog.open();
    }

    function dropTargetAt(overlay, overlayX, overlayY): var {
        for (let i = 0; i < zoneBoxesRepeater.count; i += 1) {
            const box = zoneBoxesRepeater.itemAt(i);
            if (!box)
                continue;
            const pt = box.mapFromItem(overlay, overlayX, overlayY);
            if (pt.x >= 0 && pt.x <= box.width && pt.y >= 0 && pt.y <= box.height)
                return {
                    zone: box.zoneName,
                    index: box.zoneEntries.length
                };
        }
        return null;
    }

    implicitHeight: gridColumn.implicitHeight

    ColumnLayout {
        id: gridColumn
        width: parent.width
        spacing: NexusStyle.padding.small

        PreferenceControlledBy {
            visible: root.hasBundledWidgets
            Layout.fillWidth: true
            icon: "splitscreen"
            title: I18n.tr("Split bundled widgets into independent blocks")
            reason: I18n.tr("Expand System Icons, Utility Buttons, and System Monitor into individual widgets so every icon can be styled and arranged separately")
            actionLabel: I18n.tr("Split all")
            onActionClicked: PersonalizationConfig.explodeBundledBarEntries()
        }

        Repeater {
            id: zoneBoxesRepeater
            model: [
                {
                    zone: "left",
                    icon: root.horizontalBar ? "align_horizontal_left" : "align_vertical_top",
                    title: root.horizontalBar ? I18n.tr("Left section") : I18n.tr("Top section"),
                    entries: PersonalizationConfig.barLayoutEntriesLeft
                },
                {
                    zone: "middle",
                    icon: "align_horizontal_center",
                    title: I18n.tr("Center section"),
                    entries: PersonalizationConfig.barLayoutEntriesMiddle
                },
                {
                    zone: "right",
                    icon: root.horizontalBar ? "align_horizontal_right" : "align_vertical_bottom",
                    title: root.horizontalBar ? I18n.tr("Right section") : I18n.tr("Bottom section"),
                    entries: PersonalizationConfig.barLayoutEntriesRight
                }
            ]

            delegate: ConnectedRect {
                id: zoneBox
                required property var modelData
                readonly property string zoneName: modelData.zone
                readonly property var zoneEntries: modelData.entries || []
                readonly property bool dragHover: !!(root.dragCoordinator && root.dragCoordinator.active && root.dragCoordinator.targetZone === zoneBox.zoneName)

                first: true
                last: true
                Layout.fillWidth: true
                implicitHeight: zoneInnerCol.implicitHeight + NexusStyle.padding.medium * 2
                height: implicitHeight
                color: dragHover ? Qt.alpha(Appearance.colors.colPrimary, 0.08) : Appearance.m3colors.m3surfaceContainerLow
                border.width: dragHover ? 1.5 : 1
                border.color: dragHover ? Appearance.colors.colPrimary : Qt.alpha(Appearance.m3colors.m3outlineVariant, 0.45)

                ColumnLayout {
                    id: zoneInnerCol
                    anchors.fill: parent
                    anchors.margins: NexusStyle.padding.medium
                    spacing: NexusStyle.padding.small

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: NexusStyle.padding.small

                        MaterialSymbol {
                            text: zoneBox.modelData.icon
                            iconSize: NexusStyle.icon.small
                            color: Appearance.colors.colPrimary
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: zoneBox.modelData.title
                            color: Appearance.m3colors.m3onSurface
                            font.pixelSize: NexusStyle.font.titleSmall
                            font.weight: Font.Medium
                        }

                        IconButton {
                            width: 28
                            height: 28
                            controlSize: 28
                            iconSize: NexusStyle.icon.small
                            iconName: "add"
                            accessibleName: I18n.tr("Add widget")
                            tooltipText: accessibleName
                            onClicked: root.addRequested(zoneBox.zoneName)
                        }
                    }

                    GridLayout {
                        id: chipGrid
                        Layout.fillWidth: true
                        columns: 3
                        columnSpacing: NexusStyle.padding.small
                        rowSpacing: NexusStyle.padding.small

                        Repeater {
                            model: zoneBox.zoneEntries
                            delegate: Rectangle {
                                id: chip
                                required property var modelData
                                required property int index
                                readonly property var meta: root.widgetCatalog.byId(modelData.widgetId)
                                readonly property bool enabledEntry: modelData.enabled !== false

                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                implicitHeight: 40
                                radius: Appearance.rounding.normal
                                color: chip.enabledEntry ? Appearance.m3colors.m3surfaceContainerHigh : Appearance.m3colors.m3surfaceContainer
                                opacity: chip.enabledEntry ? 1.0 : 0.6
                                border.width: chipMouse.containsMouse ? 1.5 : 1
                                border.color: chipMouse.containsMouse ? Appearance.colors.colPrimary : Qt.alpha(Appearance.m3colors.m3outlineVariant, 0.45)

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 6
                                    spacing: 6

                                    MaterialSymbol {
                                        text: "drag_indicator"
                                        iconSize: 15
                                        color: Appearance.m3colors.m3onSurfaceVariant
                                        opacity: 0.7

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.OpenHandCursor
                                            preventStealing: true
                                            onPressed: mouse => {
                                                if (!root.dragCoordinator)
                                                    return;
                                                const pt = mapToItem(null, mouse.x, mouse.y);
                                                root.dragCoordinator.beginDrag(chip.modelData.uid, chip.modelData.widgetId, root.widgetCatalog.displayName(chip.meta), chip.meta.icon || "widgets", zoneBox.zoneName, chip.index, pt);
                                            }
                                            onPositionChanged: mouse => {
                                                if (root.dragCoordinator && root.dragCoordinator.active)
                                                    root.dragCoordinator.updateDrag(mapToItem(null, mouse.x, mouse.y));
                                            }
                                            onReleased: {
                                                if (root.dragCoordinator && root.dragCoordinator.active)
                                                    root.dragCoordinator.finishDrag();
                                            }
                                            onCanceled: {
                                                if (root.dragCoordinator && root.dragCoordinator.active)
                                                    root.dragCoordinator.cancelDrag();
                                            }
                                        }
                                    }

                                    MaterialSymbol {
                                        text: chip.meta.icon || "widgets"
                                        iconSize: 16
                                        color: chip.enabledEntry ? Appearance.colors.colPrimary : Appearance.m3colors.m3onSurfaceVariant
                                    }

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: root.widgetCatalog.displayName(chip.meta)
                                        color: Appearance.m3colors.m3onSurface
                                        font.pixelSize: NexusStyle.font.bodySmall
                                        elide: Text.ElideRight
                                    }

                                    MaterialSymbol {
                                        text: chip.enabledEntry ? "visibility" : "visibility_off"
                                        iconSize: 15
                                        color: Appearance.m3colors.m3onSurfaceVariant
                                        opacity: 0.75

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: PersonalizationConfig.toggleBarEntryEnabled(chip.modelData.uid)
                                        }
                                    }

                                    MaterialSymbol {
                                        text: "tune"
                                        iconSize: 15
                                        color: Appearance.colors.colPrimary

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.openWidgetModal(chip.modelData.uid)
                                        }
                                    }

                                    MaterialSymbol {
                                        visible: chip.modelData.widgetId !== "island"
                                        text: "close"
                                        iconSize: 15
                                        color: Appearance.m3colors.m3error
                                        opacity: 0.8

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: PersonalizationConfig.removeBarEntry(chip.modelData.uid)
                                        }
                                    }
                                }

                                MouseArea {
                                    id: chipMouse
                                    anchors.fill: parent
                                    z: -1
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.openWidgetModal(chip.modelData.uid)
                                }
                            }
                        }
                    }

                    StyledText {
                        visible: zoneBox.zoneEntries.length === 0
                        Layout.fillWidth: true
                        text: I18n.tr("No widgets in this section — click + to add")
                        color: Appearance.m3colors.m3onSurfaceVariant
                        font.pixelSize: NexusStyle.font.bodySmall
                        horizontalAlignment: Text.AlignHCenter
                    }
                }
            }
        }
    }

    Dialog {
        id: widgetDialog
        property string editingUid: ""

        modal: true
        anchors.centerIn: Overlay.overlay
        width: Math.min(560, (Overlay.overlay ? Overlay.overlay.width : 640) - 48)
        height: Math.min(680, (Overlay.overlay ? Overlay.overlay.height : 720) - 64)
        padding: 0
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        onClosed: editingUid = ""

        background: Rectangle {
            radius: Appearance.rounding.extraLarge
            color: Appearance.m3colors.m3surfaceContainerHigh
            border.width: 1
            border.color: Qt.alpha(Appearance.m3colors.m3outlineVariant, 0.5)
        }

        contentItem: Loader {
            active: widgetDialog.visible && widgetDialog.editingUid !== ""
            sourceComponent: BarWidgetPage {
                widgetUid: widgetDialog.editingUid
                onBackRequested: widgetDialog.close()
                onRouteRequested: widgetDialog.close()
            }
        }
    }
}
