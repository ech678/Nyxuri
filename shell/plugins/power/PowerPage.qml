pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.services
import qs.services.shell
import qs.services.surfaces
import qs.services.system
import qs.ui
import qs.ui.m3 as M3
import qs.ui.preferences
import qs.ui.containers

// Power & Idle settings page: merges redundant Idle dim header into Idle
// group, aligns behavior rows on the largeIncreased ruler, enables full-row
// click-to-edit with M3.StateLayer, and disables controls cleanly when off.
NexusPageBase {
    id: root

    title: SpotlightCatalog.title("power")

    readonly property Item searchLeaf: root.flickable
    property var parentModal: null
    property bool presentationActive: false

    readonly property var backend: ActionGateway.powerHost
    property var _observedBackend: null
    readonly property var _targetObservedBackend: root.presentationActive ? root.backend : null
    readonly property bool idleEnabled: root.backend ? root.backend.enabled : true
    readonly property int fadeDuration: root.backend ? root.backend.fadeDuration : 2
    readonly property var behaviors: root.backend ? root.backend.behaviors : []

    function _syncStatusObserver() {
        const next = root._targetObservedBackend;
        if (root._observedBackend === next)
            return;
        if (root._observedBackend && root._observedBackend.releaseStatusObserver)
            root._observedBackend.releaseStatusObserver();
        root._observedBackend = next;
        if (next && next.acquireStatusObserver)
            next.acquireStatusObserver();
    }

    on_TargetObservedBackendChanged: root._syncStatusObserver()
    Component.onCompleted: root._syncStatusObserver()
    Component.onDestruction: {
        if (root._observedBackend && root._observedBackend.releaseStatusObserver)
            root._observedBackend.releaseStatusObserver();
        root._observedBackend = null;
    }

    readonly property string liveStatusText: {
        if (IdleInhibitorService.isInhibited)
            return I18n.tr("Keep awake");
        if (!root.idleEnabled)
            return I18n.tr("Paused");
        if (root.backend && root.backend.idleSeconds > 0)
            return I18n.tr("%1 s").arg(root.backend.idleSeconds);
        return I18n.tr("Active (0 s)");
    }

    property int dragIndex: -1
    property int dropTargetIndex: -1

    function closeChildWindows() {
        if (behaviorDialog.visible)
            behaviorDialog.close();
    }

    function openAddDialog() {
        behaviorDialog.openForCreate();
    }

    function openEditDialog(index, entry) {
        behaviorDialog.openForEdit(index, entry);
    }

    Item {
        width: parent.width
        implicitHeight: pageColumn.implicitHeight

        ColumnLayout {
            id: pageColumn

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            width: root.cappedWidth
            spacing: M3Tokens.dp(2)

            InlineStatusBanner {
                Layout.fillWidth: true
                Layout.bottomMargin: visible ? M3Tokens.spacing.extraSmall : 0
                visible: Boolean(root.backend && root.backend.lastError.length > 0)
                tone: "error"
                message: root.backend ? root.backend.lastError : ""
            }

            InlineStatusBanner {
                Layout.fillWidth: true
                Layout.bottomMargin: visible ? M3Tokens.spacing.extraSmall : 0
                visible: Boolean(root.backend && !root.backend.nativeIdleMonitorAvailable)
                tone: "warning"
                message: I18n.tr("Compositor does not expose ext-idle-notify-v1; automatic idle timers are unavailable.")
            }

            // 1. Idle Overview (merges Idle dim cleanly)
            PreferenceHeader {
                first: true
                text: I18n.tr("Idle")
            }

            PreferenceGroup {
                PreferenceToggle {
                    icon: "bedtime"
                    text: I18n.tr("Automatic idle")
                    subtext: I18n.tr("Run configured idle behaviors after inactivity")
                    checked: root.idleEnabled
                    onToggled: checked => {
                        if (root.backend)
                            root.backend.setEnabled(checked);
                    }
                }

                PreferenceInfo {
                    icon: IdleInhibitorService.isInhibited ? "coffee" : "schedule"
                    iconColor: (IdleInhibitorService.isInhibited || (root.backend && root.backend.idleSeconds > 0)) ? M3Tokens.color.m3primary : M3Tokens.color.m3onSurfaceVariant
                    label: I18n.tr("Current idle time")
                    subtext: I18n.tr("Elapsed time since last input activity")
                    value: root.liveStatusText
                }

                PreferenceStepper {
                    id: idleDimStepper

                    enabled: root.idleEnabled
                    label: I18n.tr("Dim fade duration")
                    subtext: I18n.tr("Seconds of fullscreen dim before the idle command (0 disables)")
                    from: 0
                    to: 60
                    stepSize: 1
                    value: root.fadeDuration
                    onMoved: value => {
                        if (root.backend)
                            root.backend.setFadeDuration(value);
                    }

                    SettingsSearchAnchor {
                        id: idleDimAnchor
                        target: idleDimStepper
                        anchorId: "power.section.idle-dim"
                    }
                }
            }

            // 2. Behaviors
            PreferenceHeader {
                text: I18n.tr("Behaviors")
            }

            PreferenceGroup {
                id: behaviorsColumn

                opacity: root.idleEnabled ? 1 : M3Tokens.stateOpacity.disabledContent

                SettingsSearchAnchor {
                    id: behaviorsAnchor
                    target: behaviorsColumn
                    anchorId: "power.section.idle-behaviors"
                }

                Repeater {
                    id: behaviorsRepeater

                    model: root.behaviors

                    delegate: ConnectedRect {
                        id: behaviorRow

                        required property var modelData
                        required property int index

                        readonly property bool isActive: Boolean(root.backend && root.backend.activeBehaviors[modelData.id])
                        readonly property bool isDraggingMe: root.dragIndex === index
                        readonly property string subtitleText: {
                            const parts = [String(modelData.timeout) + "s"];
                            if (isActive)
                                parts.push(I18n.tr("Triggered"));
                            return parts.join(" · ");
                        }

                        Layout.fillWidth: true
                        implicitHeight: rowLayout.implicitHeight + M3Tokens.padding.medium * 2
                        opacity: isDraggingMe ? 0.55 : 1.0
                        surfaceColor: (root.dropTargetIndex === index && root.dragIndex !== -1 && root.dragIndex !== index)
                            ? M3Tokens.color.m3secondaryContainer
                            : M3Tokens.material.frostedCardColor(M3Tokens.color.m3surfaceContainer, "base")

                        M3.StateLayer {
                            id: rowState
                            anchors.fill: parent
                            color: M3Tokens.color.m3onSurface
                            hovered: rowClick.containsMouse
                            pressed: rowClick.pressed
                        }

                        MouseArea {
                            id: rowClick
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onPressed: mouse => rowState.startRipple(mouse.x, mouse.y)
                            onReleased: rowState.finishRipple()
                            onCanceled: rowState.clearRipple()
                            onClicked: root.openEditDialog(behaviorRow.index, behaviorRow.modelData)
                        }

                        RowLayout {
                            id: rowLayout

                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: M3Tokens.padding.largeIncreased
                            anchors.rightMargin: M3Tokens.padding.largeIncreased
                            spacing: M3Tokens.spacing.small

                            Item {
                                Layout.preferredWidth: M3Tokens.dp(24)
                                Layout.preferredHeight: M3Tokens.dp(24)
                                Layout.alignment: Qt.AlignVCenter

                                MaterialSymbol {
                                    anchors.centerIn: parent
                                    text: "drag_indicator"
                                    iconSize: M3Tokens.size.iconS
                                    color: dragArea.containsMouse ? M3Tokens.color.m3onSurface : M3Tokens.color.m3outline
                                }

                                MouseArea {
                                    id: dragArea

                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.SizeVerCursor
                                    preventStealing: true

                                    onPressed: {
                                        root.dragIndex = behaviorRow.index;
                                        root.dropTargetIndex = behaviorRow.index;
                                    }

                                    onPositionChanged: mouse => {
                                        if (root.dragIndex === -1)
                                            return;
                                        const pt = behaviorsColumn.mapFromItem(dragArea, mouse.x, mouse.y);
                                        let targetIdx = root.behaviors.length - 1;
                                        for (let i = 0; i < behaviorsRepeater.count; ++i) {
                                            const item = behaviorsRepeater.itemAt(i);
                                            if (!item)
                                                continue;
                                            if (pt.y < item.y + item.height / 2) {
                                                targetIdx = i;
                                                break;
                                            }
                                        }
                                        root.dropTargetIndex = Math.max(0, Math.min(root.behaviors.length - 1, targetIdx));
                                    }

                                    onReleased: {
                                        if (root.backend && root.dragIndex !== -1 && root.dropTargetIndex !== -1 && root.dragIndex !== root.dropTargetIndex)
                                            root.backend.reorderBehaviors(root.dragIndex, root.dropTargetIndex);
                                        root.dragIndex = -1;
                                        root.dropTargetIndex = -1;
                                    }

                                    onCanceled: {
                                        root.dragIndex = -1;
                                        root.dropTargetIndex = -1;
                                    }
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                StyledText {
                                    Layout.fillWidth: true
                                    text: behaviorRow.modelData.name
                                    color: M3Tokens.color.m3onSurface
                                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                                    font.weight: M3Tokens.type.baseline.bodyMedium.weight
                                    elide: Text.ElideRight
                                }

                                StyledText {
                                    Layout.fillWidth: true
                                    text: behaviorRow.subtitleText
                                    color: behaviorRow.isActive ? M3Tokens.color.m3primary : M3Tokens.color.m3onSurfaceVariant
                                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                                    elide: Text.ElideRight
                                }
                            }

                            M3.IconButton {
                                id: editBehaviorBtn

                                Layout.alignment: Qt.AlignVCenter
                                size: "xs"
                                variant: "standard"
                                icon: "edit"
                                accessibleName: I18n.tr("Configure %1").arg(behaviorRow.modelData.name)
                                onClicked: root.openEditDialog(behaviorRow.index, behaviorRow.modelData)

                                PopupToolTip {
                                    extraVisibleCondition: editBehaviorBtn.hovered
                                    text: I18n.tr("Edit behavior")
                                }
                            }

                            M3.Switch {
                                id: behaviorSwitch

                                Layout.alignment: Qt.AlignVCenter
                                checked: behaviorRow.modelData.enabled === true
                                accessibleName: behaviorRow.modelData.name
                                onToggled: checked => {
                                    if (root.backend)
                                        root.backend.updateBehavior(behaviorRow.index, {
                                            "enabled": checked
                                        });
                                }
                            }
                        }
                    }
                }

                PreferenceAction {
                    icon: "add"
                    text: I18n.tr("Add behavior")
                    subtext: I18n.tr("Named idle action with preset or custom command")
                    onClicked: root.openAddDialog()
                }
            }
        }

        IdleBehaviorDialog {
            id: behaviorDialog

            width: Math.min(M3Tokens.dp(480), Math.max(M3Tokens.dp(320), root.width - M3Tokens.padding.large * 2))
            onSaved: (editIndex, payload) => {
                if (!root.backend)
                    return;
                if (editIndex >= 0)
                    root.backend.updateBehavior(editIndex, payload);
                else
                    root.backend.addBehavior(payload);
            }

            onDeleted: editIndex => {
                if (root.backend && editIndex >= 0)
                    root.backend.removeBehavior(editIndex);
            }
        }
    }
}
