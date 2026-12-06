import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import "../common"

Item {
    id: root

    property var screen: null
    property bool foreground: false
    property bool editMode: false

    Component.onCompleted: DisplayColor.setConsumer("quicksettings." + String(root.screen ? root.screen.name : "default"), true)
    Component.onDestruction: DisplayColor.setConsumer("quicksettings." + String(root.screen ? root.screen.name : "default"), false)

    readonly property bool readyForPresentation: true
    readonly property bool capturesWheel: quickPanel.capturesWheel
    readonly property real desiredHeight: Math.round(header.implicitHeight + NexusStyle.spacing.medium + sliders.implicitHeight + NexusStyle.spacing.medium + quickPanel.implicitHeight)

    function closeMenus() {
        header.closeMenus();
    }

    function capturesWheelAt(x, y) {
        const pt = quickPanel.mapFromItem(root, x, y);
        return quickPanel.capturesWheelAt(pt.x, pt.y);
    }

    implicitHeight: desiredHeight

    SidebarFlickable {
        id: sidebarScroll

        anchors.fill: parent
        contentWidth: width
        contentHeight: contentColumn.implicitHeight + sidebarScroll.contentTopInset

        ColumnLayout {
            id: contentColumn

            y: sidebarScroll.contentTopInset
            width: parent.width
            spacing: NexusStyle.spacing.medium

            QuickSettingsHeader {
                id: header

                Layout.fillWidth: true
                Layout.topMargin: sidebarScroll.gapFor(0, 1)
                panelScreen: root.screen
                editMode: root.editMode
                onEditModeRequested: root.editMode = !root.editMode
                onSettingsRequested: {
                    WidgetState.closeAllPopups();
                    ActionGateway.requestSettingsOpen();
                }
                onPowerRequested: ActionGateway.requestSessionOpen(root.screen)
            }

            QuickSliders {
                id: sliders

                Layout.fillWidth: true
                Layout.topMargin: sidebarScroll.gapFor(1, 1)
                detailed: true
                pullExpansion: sidebarScroll.detailExpansion
                screen: root.screen
            }

            AndroidQuickPanel {
                id: quickPanel

                Layout.fillWidth: true
                Layout.topMargin: sidebarScroll.gapFor(2, 1)
                editMode: root.editMode
                pullExpansion: sidebarScroll.sectionExpansion
            }
        }
    }
}
