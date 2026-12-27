import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import "../../../commons/SidebarPolicy.js" as SidebarPolicy
import "../common"
import qs.ui.m3 as M3

Item {
    id: root

    property string roleId: "quicksettings"
    property var screen: null
    property bool foreground: false
    property bool mediaActive: true
    property bool editMode: false

    readonly property string defaultView: SidebarPolicy.defaultView(root.roleId)
    readonly property string activeView: WidgetState.sidebarView(root.roleId) || root.defaultView
    readonly property alias mediaCard: mediaCardItem

    function toggleView(view) {
        WidgetState.setSidebarView(root.roleId, root.activeView === view ? root.defaultView : view);
    }

    function applySubViewRequest(view, openSidebar) {
        root.editMode = false;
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
    readonly property real outerPadding: M3Tokens.padding.large
    readonly property real desiredHeight: Math.ceil(root.outerPadding * 2 + headerRow.implicitHeight + M3Tokens.spacing.medium + sliders.implicitHeight + M3Tokens.spacing.medium + quickPanel.implicitHeight + M3Tokens.spacing.small + mediaCardItem.implicitHeight + M3Tokens.spacing.small + footerDivider.height + M3Tokens.spacing.small + footer.implicitHeight)

    function capturesWheelAt(x, y) {
        const pt = quickPanel.mapFromItem(root, x, y);
        return quickPanel.capturesWheelAt(pt.x, pt.y);
    }

    implicitHeight: desiredHeight

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: root.outerPadding
        spacing: 0

        RowLayout {
            id: headerRow

            Layout.fillWidth: true
            spacing: M3Tokens.spacing.small

            M3.Label {
                Layout.fillWidth: true
                role: "titleLarge"
                emphasized: true
                text: I18n.tr("Quick Settings")
                color: M3Tokens.color.m3onSurface
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            M3.Surface {
                id: batteryPill

                visible: Battery.available
                implicitWidth: batteryRow.implicitWidth + M3Tokens.padding.medium * 2
                implicitHeight: M3Tokens.dp(32)
                radius: height / 2
                surfaceColor: Battery.isCharging ? M3Tokens.color.m3primaryContainer : M3Tokens.color.m3surfaceContainerHigh
                animateRadius: false
                animateColor: false

                RowLayout {
                    id: batteryRow

                    anchors.centerIn: parent
                    spacing: M3Tokens.spacing.extraSmall

                    MaterialSymbol {
                        text: Battery.isCharging ? "battery_charging_full" : "battery_std"
                        iconSize: M3Tokens.dp(16)
                        color: Battery.isCharging ? M3Tokens.color.m3onPrimaryContainer : M3Tokens.color.m3onSurfaceVariant
                    }

                    M3.Label {
                        role: "labelLarge"
                        text: Math.round(Battery.percentage) + "%"
                        color: Battery.isCharging ? M3Tokens.color.m3onPrimaryContainer : M3Tokens.color.m3onSurfaceVariant
                    }
                }
            }
        }

        Item {
            Layout.preferredHeight: M3Tokens.spacing.medium
        }

        SidebarFlickable {
            id: sidebarScroll

            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: width
            contentHeight: contentColumn.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: contentColumn

                width: sidebarScroll.width
                spacing: M3Tokens.spacing.medium

                QuickSliders {
                    id: sliders

                    Layout.fillWidth: true
                    screen: root.screen
                    onSubViewRequested: (view, openSidebar) => root.applySubViewRequest(view, openSidebar)
                }

                AndroidQuickPanel {
                    id: quickPanel

                    Layout.fillWidth: true
                    editMode: root.editMode
                    onSubViewRequested: (view, openSidebar) => root.applySubViewRequest(view, openSidebar)
                }
            }
        }

        Item {
            Layout.preferredHeight: M3Tokens.spacing.small
        }

        MediaPlayerCard {
            id: mediaCardItem

            Layout.fillWidth: true
            activeTracking: root.mediaActive
            expanded: !PersonalizationConfig.sidebarMediaCardCompact
            cardRadius: M3Tokens.innerRadius(M3Tokens.shape.extraLargeIncreased, root.outerPadding)
        }

        Item {
            Layout.preferredHeight: M3Tokens.spacing.small
        }

        Rectangle {
            id: footerDivider

            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: M3Tokens.color.m3outlineVariant
            opacity: 0.45
        }

        Item {
            Layout.preferredHeight: M3Tokens.spacing.small
        }

        QuickSettingsFooter {
            id: footer

            Layout.fillWidth: true
            editMode: root.editMode
            onEditToggled: root.editMode = !root.editMode
            onSettingsRequested: {
                WidgetState.closeAllPopups();
                ActionGateway.requestSettingsOpen();
            }
            onPowerRequested: ActionGateway.requestSessionOpen(root.screen)
        }
    }
}
