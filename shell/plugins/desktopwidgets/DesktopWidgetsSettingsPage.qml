import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.services
import qs.commons.i18n
import "WidgetCatalog.js" as Catalog

NexusPageBase {
    id: root

    title: I18n.tr("Desktop widgets")

    // Window contract surface — consumed by ControlCenterWindow.
    readonly property Item searchLeaf: root.flickable
    property var parentModal: null
    property bool presentationActive: false

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: NexusStyle.spacing.large

        PreferenceGroup {
            PreferenceAction {
                icon: "dashboard_customize"
                text: I18n.tr("Open widget editor")
                subtext: I18n.tr("Add, drag, resize, and configure desktop widgets directly on the canvas")
                onClicked: {
                    ActionGateway.requestSettingsClose();
                    DesktopWidgetState.startEditing("", false);
                }
            }

            PreferenceAction {
                icon: "add_box"
                text: I18n.tr("Add widget")
                subtext: I18n.tr("Open the widget library")
                onClicked: {
                    ActionGateway.requestSettingsClose();
                    DesktopWidgetState.startEditing("", true);
                }
            }
        }

        PreferenceGroup {
            PreferenceToggle {
                icon: "lock"
                text: I18n.tr("Lock widgets")
                subtext: I18n.tr("Prevent moving or resizing widgets while editing")
                checked: DesktopWidgetState.locked
                onToggled: checked => DesktopWidgetState.setLocked(checked)
            }

            PreferenceToggle {
                icon: "grid_4x4"
                text: I18n.tr("Snap to grid")
                subtext: I18n.tr("Align widgets to a screen-centered grid while dragging")
                checked: DesktopWidgetState.gridSnap
                onToggled: checked => DesktopWidgetState.setGridSnap(checked)
            }

            PreferenceToggle {
                icon: "straighten"
                text: I18n.tr("Show snap guides")
                subtext: I18n.tr("Flash alignment lines when a widget snaps into place")
                checked: DesktopWidgetState.showSnapLines
                onToggled: checked => DesktopWidgetState.setShowSnapLines(checked)
            }

            PreferenceToggle {
                icon: "contrast"
                text: I18n.tr("Card shadow")
                subtext: I18n.tr("Apply a subtle shadow behind widget cards")
                checked: DesktopWidgetState.shadow
                onToggled: checked => DesktopWidgetState.setShadow(checked)
            }
        }

        PreferenceHeader {
            text: I18n.tr("Active widgets") + " (" + DesktopWidgetState.instances.length + ")"
        }

        StyledText {
            visible: DesktopWidgetState.instances.length === 0
            text: I18n.tr("No desktop widgets added yet. Open the widget editor to place one.")
            font.pixelSize: NexusStyle.font.bodySmall
            color: Appearance.m3colors.m3onSurfaceVariant
            wrapMode: Text.WordWrap
        }

        PreferenceGroup {
            visible: DesktopWidgetState.instances.length > 0

            Repeater {
                model: DesktopWidgetState.instances

                delegate: ConnectedRect {
                    id: row

                    required property var modelData
                    required property int index
                    readonly property var entry: Catalog.byKey(modelData.key)

                    first: index === 0
                    last: index === DesktopWidgetState.instances.length - 1
                    Layout.fillWidth: true
                    implicitHeight: 60

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: NexusStyle.padding.largeIncreased
                        anchors.rightMargin: NexusStyle.padding.medium
                        spacing: NexusStyle.spacing.medium

                        MaterialSymbol {
                            text: row.entry ? row.entry.icon : "widgets"
                            iconSize: NexusStyle.icon.medium
                            color: Appearance.m3colors.m3primary
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            StyledText {
                                text: row.entry ? I18n.tr(row.entry.name) : row.modelData.key
                                font.pixelSize: NexusStyle.font.bodyMedium
                                color: Appearance.m3colors.m3onSurface
                            }

                            StyledText {
                                text: Math.round(row.modelData.x) + ", " + Math.round(row.modelData.y) + " · " + Math.round((row.modelData.scale || 1) * 100) + "%"
                                font.pixelSize: NexusStyle.font.bodySmall
                                color: Appearance.m3colors.m3onSurfaceVariant
                            }
                        }

                        IconButton {
                            iconName: "tune"
                            tooltipText: I18n.tr("Configure")
                            onClicked: {
                                ActionGateway.requestSettingsClose();
                                DesktopWidgetState.startEditing("", false);
                                DesktopWidgetState.selectOnly(row.modelData.id);
                                DesktopWidgetState.inspectedId = row.modelData.id;
                            }
                        }

                        IconButton {
                            iconName: "delete"
                            tooltipText: I18n.tr("Remove")
                            onClicked: DesktopWidgetState.removeInstances([row.modelData.id])
                        }
                    }
                }
            }
        }
    }
}
