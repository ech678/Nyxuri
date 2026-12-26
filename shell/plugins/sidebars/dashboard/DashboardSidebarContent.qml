import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.services
import qs.commons.i18n
import "../../../commons/SidebarPolicy.js" as SidebarPolicy
import "./weather"
import qs.ui.m3 as M3
import qs.ui.legacy

Item {
    id: root

    signal imageSelectionRequested(bool forAvatar)
    signal bannerColorRequested

    property string roleId: "dashboard"
    property string screenName: ""
    property bool foreground: false
    property bool presentationActive: false
    property var weatherSourceOverride: null
    readonly property string activeView: WidgetState.sidebarView(root.roleId) || SidebarPolicy.defaultView(root.roleId)
    readonly property bool isInfoView: !SidebarPolicy.viewPrimaryOnly(root.roleId, root.activeView)
    readonly property bool readyForPresentation: isInfoView ? (profileLoader.active && profileLoader.status === Loader.Ready && profileLoader.item !== null) : (weatherLoader.active && weatherLoader.status === Loader.Ready && weatherLoader.item !== null)
    readonly property int instantiatedViewCount: (profileLoader.item ? 1 : 0) + (weatherLoader.item ? 1 : 0)
    readonly property var weatherView: weatherLoader.item
    readonly property real desiredPrimaryHeight: Math.ceil(52 + NexusStyle.spacing.medium + (isInfoView ? (profileLoader.item ? profileLoader.item.implicitHeight : 200) : 620))

    onForegroundChanged: {
        const activeInfo = root.foreground && root.isInfoView;
        SystemIdentityService.setUptimeConsumer("left-sidebar-info:" + root.screenName, activeInfo);
        if (activeInfo) {
            NotificationService.hideAllPopups();
            NotificationService.markAllRead();
            TimeService.refreshNow();
        }
    }
    onIsInfoViewChanged: {
        const activeInfo = root.foreground && root.isInfoView;
        SystemIdentityService.setUptimeConsumer("left-sidebar-info:" + root.screenName, activeInfo);
        if (activeInfo) {
            NotificationService.hideAllPopups();
            NotificationService.markAllRead();
            TimeService.refreshNow();
        }
    }
    Component.onCompleted: SystemIdentityService.setUptimeConsumer("left-sidebar-info:" + root.screenName, root.foreground && root.isInfoView)
    Component.onDestruction: SystemIdentityService.setUptimeConsumer("left-sidebar-info:" + root.screenName, false)

    ColumnLayout {
        anchors.fill: parent
        spacing: NexusStyle.spacing.medium

        Item {
            id: tabToolbar

            readonly property var tabs: SidebarPolicy.views(root.roleId).map(view => ({
                id: view.id,
                icon: view.icon,
                label: I18n.tr(view.label)
            }))
            readonly property int currentIndex: Math.max(0, tabs.findIndex(tab => tab.id === root.activeView))
            readonly property real buttonWidth: 116
            readonly property real trackPadding: NexusStyle.padding.extraSmall
            readonly property real targetLeft: trackPadding + currentIndex * buttonWidth
            readonly property real targetRight: targetLeft + buttonWidth
            property real leftFast: targetLeft
            property real leftSlow: targetLeft
            property real rightFast: targetRight
            property real rightSlow: targetRight

            Layout.alignment: Qt.AlignHCenter | Qt.AlignTop
            Layout.preferredWidth: buttonWidth * tabs.length + trackPadding * 2
            Layout.preferredHeight: 48

            Behavior on leftFast {
                NumberAnimation {
                    duration: 50
                    easing.type: Easing.OutSine
                }
            }
            Behavior on rightFast {
                NumberAnimation {
                    duration: 50
                    easing.type: Easing.OutSine
                }
            }
            Behavior on leftSlow {
                M3.SpatialAnim {
                    speed: M3Motion.fast
                }
            }
            Behavior on rightSlow {
                M3.SpatialAnim {
                    speed: M3Motion.fast
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: NexusStyle.rounding.full
                color: Appearance.m3colors.m3surfaceContainer
            }

            Rectangle {
                id: activeIndicator

                z: 1
                x: Math.min(tabToolbar.leftFast, tabToolbar.leftSlow)
                y: tabToolbar.trackPadding
                width: Math.max(tabToolbar.rightFast, tabToolbar.rightSlow) - x
                height: parent.height - tabToolbar.trackPadding * 2
                radius: NexusStyle.rounding.full
                color: Appearance.m3colors.m3secondaryContainer
            }

            Row {
                z: 2
                x: tabToolbar.trackPadding
                y: tabToolbar.trackPadding
                height: parent.height - tabToolbar.trackPadding * 2

                Repeater {
                    model: tabToolbar.tabs

                    delegate: Item {
                        id: tabButton

                        required property var modelData
                        readonly property bool active: root.activeView === modelData.id

                        width: tabToolbar.buttonWidth
                        height: parent.height
                        Accessible.role: Accessible.PageTab
                        Accessible.name: modelData.label

                        StateLayer {
                            anchors.fill: parent
                            layerRadius: NexusStyle.rounding.full
                            hovered: tabHover.containsMouse && !tabButton.active
                            pressed: tabHover.pressed && !tabButton.active
                            color: Appearance.m3colors.m3onSurface
                        }

                        Row {
                            anchors.centerIn: parent
                            spacing: NexusStyle.spacing.small

                            MaterialSymbol {
                                anchors.verticalCenter: parent.verticalCenter
                                text: tabButton.modelData.icon
                                iconSize: NexusStyle.icon.small
                                fill: tabButton.active ? 1 : 0
                                color: tabButton.active ? Appearance.m3colors.m3onSecondaryContainer : Appearance.m3colors.m3onSurfaceVariant
                            }

                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: tabButton.modelData.label
                                color: tabButton.active ? Appearance.m3colors.m3onSecondaryContainer : Appearance.m3colors.m3onSurfaceVariant
                                font.family: Fonts.ui
                                font.pixelSize: NexusStyle.font.labelLarge
                                font.weight: tabButton.active ? NexusStyle.font.labelLargeWeight : Font.Normal
                            }
                        }

                        MouseArea {
                            id: tabHover

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: WidgetState.setSidebarView(root.roleId, tabButton.modelData.id)
                        }
                    }
                }
            }

            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => {
                    const delta = event.angleDelta.y < 0 ? 1 : -1;
                    const next = (tabToolbar.currentIndex + delta + tabToolbar.tabs.length) % tabToolbar.tabs.length;
                    WidgetState.setSidebarView(root.roleId, tabToolbar.tabs[next].id);
                }
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Loader {
                id: profileLoader

                property bool loadedOnce: false

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                active: root.isInfoView || loadedOnce
                visible: active && root.isInfoView
                asynchronous: true
                sourceComponent: profileComponent
                onLoaded: loadedOnce = true
            }

            Loader {
                id: weatherLoader

                anchors.fill: parent
                active: !root.isInfoView
                visible: active
                asynchronous: true
                sourceComponent: weatherComponent
            }

            Component {
                id: profileComponent

                ProfileHeaderCard {
                    width: parent ? parent.width : 0
                    screenName: root.screenName
                    onBannerColorRequested: root.bannerColorRequested()
                    onImageSelectionRequested: forAvatar => root.imageSelectionRequested(forAvatar)
                }
            }

            Component {
                id: weatherComponent

                WeatherView {
                    weatherSourceOverride: root.weatherSourceOverride
                    foreground: root.foreground && !root.isInfoView
                    presentationActive: root.presentationActive && !root.isInfoView
                }
            }
        }
    }
}
