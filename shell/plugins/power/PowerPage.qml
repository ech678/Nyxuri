import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.services
import qs.ui
import qs.ui.preferences
import qs.ui.legacy

// Power & Idle settings page owned by shell.power (S0-3a).
// Renders Idle status, fullscreen Idle Dim stepper, and the drag-reorderable
// Behaviors list using Nyxuri's Nexus M3 atom suite.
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

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: M3Tokens.dp(2)

        // Popups ride inside the content column — NexusPageBase takes exactly
        // one root-level Item contentChild.
        IdleBehaviorDialog {
            id: behaviorDialog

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

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: Boolean(root.backend && root.backend.lastError.length > 0)
            tone: "error"
            message: root.backend ? root.backend.lastError : ""
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: Boolean(root.backend && !root.backend.nativeIdleMonitorAvailable)
            tone: "warning"
            message: I18n.tr("Compositor does not expose ext-idle-notify-v1; automatic idle timers are unavailable.")
        }

        // ── Idle Overview ─────────────────────────────────────────────────────
        PreferenceHeader {
            first: true
            text: I18n.tr("Idle")
        }

        PreferenceToggle {
            first: true
            text: I18n.tr("Automatic idle")
            subtext: I18n.tr("Run configured idle behaviors after inactivity")
            checked: root.idleEnabled
            onToggled: checked => {
                if (root.backend)
                    root.backend.setEnabled(checked);
            }
        }

        ConnectedRect {
            last: true
            Layout.fillWidth: true
            implicitHeight: statusRow.implicitHeight + NexusStyle.padding.medium * 2

            RowLayout {
                id: statusRow

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: NexusStyle.padding.largeIncreased
                anchors.rightMargin: NexusStyle.padding.largeIncreased
                spacing: NexusStyle.padding.small

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    StyledText {
                        Layout.fillWidth: true
                        text: I18n.tr("Current idle time")
                        color: Appearance.m3colors.m3onSurface
                        font.pixelSize: NexusStyle.font.bodyMedium
                        elide: Text.ElideRight
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: I18n.tr("Elapsed time since last input activity")
                        color: Appearance.m3colors.m3outline
                        font.pixelSize: NexusStyle.font.labelSmall
                        elide: Text.ElideRight
                    }
                }

                StyledText {
                    text: root.liveStatusText
                    font.family: Fonts.mono
                    font.pixelSize: NexusStyle.font.bodyMedium
                    color: (IdleInhibitorService.isInhibited || (root.backend && root.backend.idleSeconds > 0)) ? Appearance.m3colors.m3primary : Appearance.m3colors.m3onSurfaceVariant
                }
            }
        }

        // ── Idle Dim ──────────────────────────────────────────────────────────
        PreferenceHeader {
            text: I18n.tr("Idle dim")
        }

        PreferenceStepper {
            id: idleDimStepper

            first: true
            last: true
            label: I18n.tr("Idle dim")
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

        // ── Behaviors ─────────────────────────────────────────────────────────
        PreferenceHeader {
            text: I18n.tr("Behaviors")
        }

        ColumnLayout {
            id: behaviorsColumn

            Layout.fillWidth: true
            spacing: M3Tokens.dp(2)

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

                    first: index === 0
                    last: false
                    Layout.fillWidth: true
                    implicitHeight: rowLayout.implicitHeight + NexusStyle.padding.medium * 2
                    opacity: isDraggingMe ? 0.55 : 1.0
                    color: (root.dropTargetIndex === index && root.dragIndex !== -1 && root.dragIndex !== index) ? Appearance.m3colors.m3secondaryContainer : Appearance.m3colors.m3surfaceContainer

                    RowLayout {
                        id: rowLayout

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: NexusStyle.padding.medium
                        anchors.rightMargin: NexusStyle.padding.largeIncreased
                        spacing: NexusStyle.padding.small

                        Item {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            Layout.alignment: Qt.AlignVCenter

                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: "drag_indicator"
                                iconSize: NexusStyle.icon.small
                                color: dragArea.containsMouse ? Appearance.m3colors.m3onSurface : Appearance.m3colors.m3outline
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
                                color: Appearance.m3colors.m3onSurface
                                font.pixelSize: NexusStyle.font.bodyMedium
                                elide: Text.ElideRight
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: behaviorRow.subtitleText
                                color: behaviorRow.isActive ? Appearance.m3colors.m3primary : Appearance.m3colors.m3outline
                                font.pixelSize: NexusStyle.font.labelSmall
                                elide: Text.ElideRight
                            }
                        }

                        IconButton {
                            Layout.alignment: Qt.AlignVCenter
                            width: NexusStyle.icon.small + NexusStyle.padding.small
                            height: NexusStyle.icon.small + NexusStyle.padding.small
                            controlSize: NexusStyle.icon.small + NexusStyle.padding.small
                            iconSize: NexusStyle.icon.small
                            iconName: "settings"
                            accessibleName: I18n.tr("Configure %1").arg(behaviorRow.modelData.name)
                            tooltipText: I18n.tr("Edit behavior")
                            onClicked: root.openEditDialog(behaviorRow.index, behaviorRow.modelData)
                        }

                        StyledSwitch {
                            id: behaviorSwitch

                            Layout.alignment: Qt.AlignVCenter
                            checked: behaviorRow.modelData.enabled === true
                            Accessible.name: behaviorRow.modelData.name
                            onToggled: {
                                if (root.backend)
                                    root.backend.updateBehavior(behaviorRow.index, {
                                        "enabled": behaviorSwitch.checked
                                    });
                            }
                        }
                    }
                }
            }

            PreferenceAction {
                first: root.behaviors.length === 0
                last: true
                icon: "add"
                text: I18n.tr("Add behavior")
                subtext: I18n.tr("Named idle action with preset or custom command")
                onClicked: root.openAddDialog()
            }
        }
    }
}
