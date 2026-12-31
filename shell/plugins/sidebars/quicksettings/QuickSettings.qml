import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.system
import qs.services.theme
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
    readonly property real desiredHeight: Math.ceil(root.outerPadding * 2 + headerRow.implicitHeight + M3Tokens.spacing.medium + contentColumn.implicitHeight + M3Tokens.spacing.medium + mediaCardItem.implicitHeight)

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
                implicitWidth: batteryRow.implicitWidth + M3Tokens.padding.small * 2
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
                        role: "labelMedium"
                        text: Math.round(Battery.percentage) + "%"
                        color: Battery.isCharging ? M3Tokens.color.m3onPrimaryContainer : M3Tokens.color.m3onSurfaceVariant
                    }
                }
            }

            M3.IconButton {
                id: editButton

                size: "xs"
                variant: "tonal"
                toggleable: true
                autoToggle: false
                checked: root.editMode
                icon: root.editMode ? "check" : "edit"
                accessibleName: root.editMode ? I18n.tr("Done") : I18n.tr("Edit tiles")
                onClicked: root.editMode = !root.editMode

                PopupToolTip {
                    extraVisibleCondition: editButton.hovered
                    text: editButton.accessibleName
                }
            }

            M3.IconButton {
                id: settingsButton

                size: "xs"
                variant: "tonal"
                icon: "settings"
                accessibleName: I18n.tr("Settings")
                onClicked: {
                    WidgetState.closeAllPopups();
                    ActionGateway.requestSettingsOpen();
                }

                PopupToolTip {
                    extraVisibleCondition: settingsButton.hovered
                    text: settingsButton.accessibleName
                }
            }

            M3.IconButton {
                id: powerButton

                size: "xs"
                variant: "tonal"
                tone: "error"
                icon: "power_settings_new"
                accessibleName: I18n.tr("Power")
                onClicked: ActionGateway.requestSessionOpen(root.screen)

                PopupToolTip {
                    extraVisibleCondition: powerButton.hovered
                    text: powerButton.accessibleName
                }
            }
        }

        SidebarFlickable {
            id: sidebarScroll

            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: M3Tokens.spacing.medium
            maskCornerRadius: M3Tokens.shape.large
            maskTopCorners: false
            maskBottomCorners: true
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
                    Layout.bottomMargin: root.editMode ? M3Tokens.padding.small : 0
                    editMode: root.editMode
                    onSubViewRequested: (view, openSidebar) => root.applySubViewRequest(view, openSidebar)
                }
            }
        }

        MediaPlayerCard {
            id: mediaCardItem

            Layout.fillWidth: true
            Layout.topMargin: M3Tokens.spacing.medium
            activeTracking: root.mediaActive
            expanded: !PersonalizationConfig.sidebarMediaCardCompact
            cardRadius: M3Tokens.innerRadius(M3Tokens.shape.extraLargeIncreased, root.outerPadding)
        }
    }
}
