// Fork & Trim: dux-shell quickshell/Modules/Plugins/WidgetEditorOverlay.qml
// Adapted to Nyxuri Nexus/M3 tokens. Loaded on demand only while editing.
// SPDX-License-Identifier: MIT

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.commons.i18n
import ".."

FocusScope {
    id: root

    property var canvasItem: null
    property string screenName: ""

    readonly property var inspectedInstance: DesktopWidgetState.inspectedId !== ""
        ? DesktopWidgetState.instanceById(DesktopWidgetState.inspectedId)
        : null
    readonly property Item inspectedFrame: root.canvasItem && DesktopWidgetState.inspectedId !== ""
        ? root.canvasItem.widgetById(DesktopWidgetState.inspectedId)
        : null

    focus: true
    Component.onCompleted: forceActiveFocus()

    function dismiss() {
        if (DesktopWidgetState.inspectedId !== "") {
            DesktopWidgetState.inspectedId = "";
            root.forceActiveFocus();
            return;
        }
        if (DesktopWidgetState.libraryOpen) {
            DesktopWidgetState.libraryOpen = false;
            root.forceActiveFocus();
            return;
        }
        DesktopWidgetState.stopEditing();
    }

    Keys.onEscapePressed: event => {
        root.dismiss();
        event.accepted = true;
    }

    Keys.onPressed: event => {
        const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
        const shift = (event.modifiers & Qt.ShiftModifier) !== 0;
        if (ctrl && event.key === Qt.Key_Z) {
            if (shift)
                DesktopWidgetState.redo();
            else
                DesktopWidgetState.undo();
            event.accepted = true;
            return;
        }
        if (ctrl && event.key === Qt.Key_Y) {
            DesktopWidgetState.redo();
            event.accepted = true;
            return;
        }
        if (event.key === Qt.Key_Delete || event.key === Qt.Key_Backspace) {
            if (DesktopWidgetState.selectedIds.length > 0 && !DesktopWidgetState.inspectedId) {
                DesktopWidgetState.removeInstances(DesktopWidgetState.selectedIds);
                event.accepted = true;
            }
            return;
        }
        const step = shift ? (root.canvasItem ? root.canvasItem.gridSize : 24) : 4;
        if (root.canvasItem && DesktopWidgetState.selectedIds.length > 0 && DesktopWidgetState.inspectedId === "") {
            if (event.key === Qt.Key_Left) {
                root.canvasItem.nudgeSelected(-step, 0);
                event.accepted = true;
            } else if (event.key === Qt.Key_Right) {
                root.canvasItem.nudgeSelected(step, 0);
                event.accepted = true;
            } else if (event.key === Qt.Key_Up) {
                root.canvasItem.nudgeSelected(0, -step);
                event.accepted = true;
            } else if (event.key === Qt.Key_Down) {
                root.canvasItem.nudgeSelected(0, step);
                event.accepted = true;
            }
        }
    }

    // Subtle top mode pill
    Rectangle {
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.topMargin: NexusStyle.padding.large
        height: 36
        width: topHintRow.implicitWidth + NexusStyle.padding.large * 2
        radius: NexusStyle.rounding.full
        color: Appearance.m3colors.m3surfaceContainerHigh
        border.width: 1
        border.color: Appearance.applyAlpha(Appearance.m3colors.m3outlineVariant, 0.45)

        RowLayout {
            id: topHintRow

            anchors.centerIn: parent
            spacing: NexusStyle.spacing.small

            MaterialSymbol {
                text: DesktopWidgetState.locked ? "lock" : "dashboard_customize"
                iconSize: NexusStyle.icon.small
                color: Appearance.m3colors.m3primary
            }

            StyledText {
                font.pixelSize: NexusStyle.font.labelLarge
                font.weight: NexusStyle.font.labelLargeWeight
                color: Appearance.m3colors.m3onSurface
                text: DesktopWidgetState.locked
                    ? I18n.tr("Widgets locked")
                    : I18n.tr("Editing desktop widgets")
            }

            StyledText {
                visible: DesktopWidgetState.selectedIds.length > 0
                font.pixelSize: NexusStyle.font.bodySmall
                color: Appearance.m3colors.m3onSurfaceVariant
                text: "· " + DesktopWidgetState.selectedIds.length + " " + I18n.tr("selected")
            }
        }
    }

    // Empty-canvas helper CTA when no widgets have been added yet
    Rectangle {
        visible: DesktopWidgetState.instances.length === 0 && !DesktopWidgetState.libraryOpen
        anchors.centerIn: parent
        width: emptyCol.implicitWidth + NexusStyle.padding.extraLarge * 2
        height: emptyCol.implicitHeight + NexusStyle.padding.extraLarge * 2
        radius: NexusStyle.rounding.extraLarge
        color: Appearance.m3colors.m3surfaceContainerHigh
        border.width: 1
        border.color: Appearance.applyAlpha(Appearance.m3colors.m3outlineVariant, 0.4)

        ColumnLayout {
            id: emptyCol

            anchors.centerIn: parent
            spacing: NexusStyle.spacing.medium

            MaterialSymbol {
                Layout.alignment: Qt.AlignHCenter
                text: "widgets"
                iconSize: NexusStyle.icon.extraLarge
                color: Appearance.m3colors.m3primary
            }

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                font.pixelSize: NexusStyle.font.titleMedium
                font.weight: NexusStyle.font.titleWeight
                color: Appearance.m3colors.m3onSurface
                text: I18n.tr("Empty canvas")
            }

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                font.pixelSize: NexusStyle.font.bodySmall
                color: Appearance.m3colors.m3onSurfaceVariant
                text: I18n.tr("Add your first widget from the library below.")
            }

            DialogButton {
                Layout.alignment: Qt.AlignHCenter
                buttonText: I18n.tr("Add widget")
                colBackground: Appearance.m3colors.m3primary
                colBackgroundHover: Appearance.colors.colPrimaryHover
                colText: Appearance.m3colors.m3onPrimary
                onClicked: DesktopWidgetState.libraryOpen = true
            }
        }
    }

    // Bottom floating FAB pill bar (dux-shell inspired)
    Rectangle {
        id: fabBar

        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottomMargin: NexusStyle.padding.extraLarge
        visible: !DesktopWidgetState.libraryOpen
        height: 56
        width: fabRow.implicitWidth + NexusStyle.padding.medium * 2
        radius: NexusStyle.rounding.full
        color: Appearance.m3colors.m3surfaceContainerHigh
        border.width: 1
        border.color: Appearance.applyAlpha(Appearance.m3colors.m3outlineVariant, 0.5)

        RowLayout {
            id: fabRow

            anchors.centerIn: parent
            spacing: NexusStyle.spacing.extraSmall

            DialogButton {
                buttonText: I18n.tr("Add")
                colBackground: Appearance.m3colors.m3primaryContainer
                colBackgroundHover: Appearance.colors.colPrimaryContainerHover
                colText: Appearance.m3colors.m3onPrimaryContainer
                onClicked: {
                    DesktopWidgetState.inspectedId = "";
                    DesktopWidgetState.libraryOpen = true;
                }
            }

            Rectangle {
                width: 1
                height: 24
                color: Appearance.applyAlpha(Appearance.m3colors.m3outlineVariant, 0.5)
            }

            IconButton {
                iconName: "grid_4x4"
                variant: DesktopWidgetState.gridSnap ? "tonal" : "standard"
                selected: DesktopWidgetState.gridSnap
                tooltipText: I18n.tr("Snap to grid")
                onClicked: DesktopWidgetState.setGridSnap(!DesktopWidgetState.gridSnap)
            }

            IconButton {
                iconName: "undo"
                enabled: DesktopWidgetState.canUndo
                tooltipText: I18n.tr("Undo (Ctrl+Z)")
                onClicked: DesktopWidgetState.undo()
            }

            IconButton {
                iconName: "redo"
                enabled: DesktopWidgetState.canRedo
                tooltipText: I18n.tr("Redo (Ctrl+Shift+Z)")
                onClicked: DesktopWidgetState.redo()
            }

            IconButton {
                iconName: DesktopWidgetState.locked ? "lock" : "lock_open"
                variant: DesktopWidgetState.locked ? "tonal" : "standard"
                selected: DesktopWidgetState.locked
                tooltipText: DesktopWidgetState.locked ? I18n.tr("Unlock widgets") : I18n.tr("Lock widgets")
                onClicked: DesktopWidgetState.setLocked(!DesktopWidgetState.locked)
            }

            IconButton {
                iconName: "restart_alt"
                enabled: DesktopWidgetState.instances.length > 0 && !DesktopWidgetState.locked
                tooltipText: I18n.tr("Reset layout")
                onClicked: DesktopWidgetState.resetPositions(root.screenName)
            }

            Rectangle {
                width: 1
                height: 24
                color: Appearance.applyAlpha(Appearance.m3colors.m3outlineVariant, 0.5)
            }

            DialogButton {
                buttonText: I18n.tr("Done")
                colBackground: Appearance.m3colors.m3primary
                colBackgroundHover: Appearance.colors.colPrimaryHover
                colText: Appearance.m3colors.m3onPrimary
                onClicked: DesktopWidgetState.stopEditing()
            }
        }
    }

    // Dismiss backdrop for library modal
    MouseArea {
        anchors.fill: parent
        visible: DesktopWidgetState.libraryOpen
        acceptedButtons: Qt.AllButtons
        onClicked: {
            DesktopWidgetState.libraryOpen = false;
            root.forceActiveFocus();
        }
    }

    Loader {
        anchors.centerIn: parent
        width: Math.min(760, Math.max(320, root.width - NexusStyle.padding.extraLarge * 2))
        height: Math.min(560, Math.max(320, root.height - NexusStyle.padding.extraLarge * 2))
        active: DesktopWidgetState.libraryOpen
        source: Qt.resolvedUrl("WidgetLibraryModal.qml")
        onLoaded: {
            if (item)
                item.screenName = root.screenName;
        }
    }

    // Smart edge-flipping inspector popover
    Loader {
        active: root.inspectedInstance !== null && !DesktopWidgetState.libraryOpen
        source: Qt.resolvedUrl("WidgetInspectorPopover.qml")
        onLoaded: {
            if (item) {
                item.hostWidth = Qt.binding(() => root.width);
                item.hostHeight = Qt.binding(() => root.height);
                item.bottomReserved = Qt.binding(() => fabBar.height + NexusStyle.padding.extraLarge + NexusStyle.padding.medium);
                item.targetFrame = Qt.binding(() => root.inspectedFrame);
                item.instanceData = Qt.binding(() => root.inspectedInstance);
            }
        }
    }
}
