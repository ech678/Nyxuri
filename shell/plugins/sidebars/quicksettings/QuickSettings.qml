import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import "../../../commons/SidebarPolicy.js" as SidebarPolicy
import "../common"
import qs.ui.legacy

Item {
    id: root

    property string roleId: "quicksettings"
    property var screen: null
    property bool foreground: false
    property bool editMode: false
    readonly property string defaultView: SidebarPolicy.defaultView(root.roleId)
    readonly property string activeView: WidgetState.sidebarView(root.roleId) || root.defaultView

    function toggleView(view) {
        WidgetState.setSidebarView(root.roleId, root.activeView === view ? root.defaultView : view);
    }

    function applySubViewRequest(view, openSidebar) {
        root.toggleView(view);
        if (openSidebar)
            WidgetState.setSidebarOpen(root.roleId, true);
    }

    readonly property string displayColorConsumerId: root.roleId + "." + String(root.screen ? root.screen.name : "default")
    function syncDisplayColorConsumer() {
        DisplayColor.setConsumer(root.displayColorConsumerId, root.foreground);
    }
    Component.onCompleted: root.syncDisplayColorConsumer()
    onForegroundChanged: root.syncDisplayColorConsumer()
    Component.onDestruction: DisplayColor.setConsumer(root.displayColorConsumerId, false)

    readonly property bool readyForPresentation: true
    readonly property bool capturesWheel: quickPanel.capturesWheel
    readonly property real outerPadding: NexusStyle.padding.large
    readonly property real desiredHeight: Math.ceil(outerPadding * 2 + headerRow.implicitHeight + NexusStyle.spacing.medium + sliders.implicitHeight + NexusStyle.spacing.medium + quickPanel.implicitHeight)

    function capturesWheelAt(x, y) {
        const pt = quickPanel.mapFromItem(root, x, y);
        return quickPanel.capturesWheelAt(pt.x, pt.y);
    }

    implicitHeight: desiredHeight

    SidebarFlickable {
        id: sidebarScroll

        anchors.fill: parent
        anchors.margins: root.outerPadding
        maskCornerRadius: 20
        maskTopCorners: false
        maskBottomCorners: true
        contentWidth: width
        contentHeight: contentColumn.implicitHeight + sidebarScroll.contentTopInset

        ColumnLayout {
            id: contentColumn

            y: sidebarScroll.contentTopInset
            width: parent.width
            spacing: NexusStyle.spacing.medium

            // Compact control-center action strip (no personal profile card)
            RowLayout {
                id: headerRow

                Layout.fillWidth: true
                Layout.topMargin: sidebarScroll.gapFor(0, 1)
                spacing: NexusStyle.spacing.small

                MaterialSymbol {
                    text: "tune"
                    iconSize: NexusStyle.icon.medium
                    color: Appearance.m3colors.m3primary
                }

                StyledText {
                    Layout.fillWidth: true
                    text: I18n.tr("Quick Settings")
                    font.pixelSize: NexusStyle.font.titleSmall
                    font.weight: NexusStyle.font.titleWeight
                    color: Appearance.m3colors.m3onSurface
                    elide: Text.ElideRight
                }

                Rectangle {
                    visible: Battery.available
                    implicitWidth: batRow.implicitWidth + NexusStyle.padding.small * 2
                    implicitHeight: 28
                    radius: NexusStyle.rounding.full
                    color: Battery.isCharging ? Appearance.m3colors.m3primaryContainer : Appearance.m3colors.m3surfaceContainerHigh

                    RowLayout {
                        id: batRow

                        anchors.centerIn: parent
                        spacing: 4

                        MaterialSymbol {
                            text: Battery.isCharging ? "battery_charging_full" : "battery_std"
                            iconSize: 15
                            color: Battery.isCharging ? Appearance.m3colors.m3onPrimaryContainer : Appearance.m3colors.m3onSurfaceVariant
                        }

                        StyledText {
                            text: Math.round(Battery.percentage) + "%"
                            font.pixelSize: NexusStyle.font.labelMedium
                            font.weight: NexusStyle.font.labelMediumWeight
                            color: Battery.isCharging ? Appearance.m3colors.m3onPrimaryContainer : Appearance.m3colors.m3onSurfaceVariant
                        }
                    }
                }

                Repeater {
                    model: [
                        {
                            id: "edit",
                            icon: "edit",
                            tip: root.editMode ? I18n.tr("Done") : I18n.tr("Edit tiles"),
                            active: root.editMode
                        },
                        {
                            id: "settings",
                            icon: "settings",
                            tip: I18n.tr("Settings"),
                            active: false
                        },
                        {
                            id: "power",
                            icon: "power_settings_new",
                            tip: I18n.tr("Power"),
                            active: false
                        }
                    ]

                    delegate: IconButton {
                        id: actionBtn

                        required property var modelData

                        controlSize: 34
                        iconName: actionBtn.modelData.icon
                        selectedIconName: "check"
                        iconSize: NexusStyle.icon.small
                        selected: actionBtn.modelData.active
                        tooltipText: actionBtn.modelData.tip
                        onClicked: {
                            switch (actionBtn.modelData.id) {
                            case "edit":
                                root.editMode = !root.editMode;
                                break;
                            case "settings":
                                WidgetState.closeAllPopups();
                                ActionGateway.requestSettingsOpen();
                                break;
                            case "power":
                                ActionGateway.requestSessionOpen(root.screen);
                                break;
                            }
                        }
                    }
                }
            }

            QuickSliders {
                id: sliders

                Layout.fillWidth: true
                Layout.topMargin: sidebarScroll.gapFor(1, 1)
                detailed: true
                pullExpansion: sidebarScroll.detailExpansion
                screen: root.screen
                onSubViewRequested: (view, openSidebar) => root.applySubViewRequest(view, openSidebar)
            }

            AndroidQuickPanel {
                id: quickPanel

                Layout.fillWidth: true
                Layout.topMargin: sidebarScroll.gapFor(2, 1)
                editMode: root.editMode
                pullExpansion: sidebarScroll.sectionExpansion
                onSubViewRequested: (view, openSidebar) => root.applySubViewRequest(view, openSidebar)
            }
        }
    }
}
