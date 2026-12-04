import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.services
import qs.commons.i18n

Item {
    id: root

    signal imageSelectionRequested(bool forAvatar)
    signal bannerColorRequested

    property string screenName: ""
    property bool foreground: false
    property bool presentationActive: false
    property var weatherSourceOverride: null
    readonly property string activeView: WidgetState.dashboardSidebarView
    readonly property bool isInfoView: activeView !== "weather"
    readonly property bool readyForPresentation: isInfoView
                                                 ? (profileLoader.active && profileLoader.status === Loader.Ready
                                                    && profileLoader.item !== null)
                                                 : (weatherLoader.active && weatherLoader.status === Loader.Ready
                                                    && weatherLoader.item !== null)
    readonly property int instantiatedViewCount: (profileLoader.item ? 1 : 0) + (weatherLoader.item ? 1 : 0)
    readonly property var weatherView: weatherLoader.item
    readonly property real desiredPrimaryHeight: Math.round(
                                                     Appearance.spacing.panelPadding * 2
                                                     + 56
                                                     + Appearance.spacing.panelPadding
                                                     + (isInfoView
                                                        ? (profileLoader.item ? profileLoader.item.implicitHeight : 200)
                                                        : 620))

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
    Component.onCompleted: SystemIdentityService.setUptimeConsumer("left-sidebar-info:" + root.screenName,
                                                                   root.foreground && root.isInfoView)
    Component.onDestruction: SystemIdentityService.setUptimeConsumer("left-sidebar-info:" + root.screenName, false)

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Appearance.spacing.panelPadding
        spacing: Appearance.spacing.panelPadding

        Item {
            id: tabToolbar

            readonly property var tabs: [
                {
                    id: "info",
                    icon: "info",
                    label: I18n.tr("Information")
                },
                {
                    id: "weather",
                    icon: "cloud",
                    label: I18n.tr("Weather")
                }
            ]
            readonly property int currentIndex: Math.max(0, tabs.findIndex(tab => tab.id
                                                                                  === WidgetState.dashboardSidebarView))
            readonly property real buttonWidth: 112
            readonly property real targetLeft: Appearance.spacing.small + currentIndex * buttonWidth
            readonly property real targetRight: targetLeft + buttonWidth
            property real leftFast: targetLeft
            property real leftSlow: targetLeft
            property real rightFast: targetRight
            property real rightSlow: targetRight

            Layout.alignment: Qt.AlignHCenter | Qt.AlignTop
            Layout.preferredWidth: buttonWidth * tabs.length + Appearance.spacing.small * 2
            Layout.preferredHeight: 56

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
                NumberAnimation {
                    duration: 220
                    easing.type: Easing.OutSine
                }
            }
            Behavior on rightSlow {
                NumberAnimation {
                    duration: 220
                    easing.type: Easing.OutSine
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: BlurService.opaqueBackgroundColor(Appearance.m3colors.m3surfaceContainer)
            }

            Rectangle {
                id: activeIndicator

                z: 1
                x: Math.min(tabToolbar.leftFast, tabToolbar.leftSlow)
                y: Appearance.spacing.small
                width: Math.max(tabToolbar.rightFast, tabToolbar.rightSlow) - x
                height: parent.height - Appearance.spacing.small * 2
                radius: height / 2
                color: Appearance.colors.colSecondaryContainer
            }

            Row {
                z: 2
                x: Appearance.spacing.small
                y: Appearance.spacing.small
                height: parent.height - Appearance.spacing.small * 2

                Repeater {
                    model: tabToolbar.tabs

                    delegate: Item {
                        id: tabButton

                        required property var modelData
                        readonly property bool active: WidgetState.dashboardSidebarView === modelData.id

                        width: tabToolbar.buttonWidth
                        height: parent.height
                        Accessible.role: Accessible.PageTab
                        Accessible.name: modelData.label

                        Rectangle {
                            anchors.fill: parent
                            radius: height / 2
                            color: tabHover.containsMouse && !tabButton.active ? Appearance.applyAlpha(
                                                                                     Appearance.colors.colOnSurface,
                                                                                     0.05) : "transparent"
                        }

                        Row {
                            anchors.centerIn: parent
                            spacing: Appearance.spacing.small

                            MaterialSymbol {
                                anchors.verticalCenter: parent.verticalCenter
                                text: tabButton.modelData.icon
                                iconSize: 22
                                fill: tabButton.active ? 1 : 0
                                color: tabButton.active ? Appearance.colors.colOnSecondaryContainer :
                                                          Appearance.colors.colOnSurfaceVariant
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: tabButton.modelData.label
                                color: tabButton.active ? Appearance.colors.colOnSecondaryContainer :
                                                          Appearance.colors.colOnSurfaceVariant
                                font.family: Fonts.ui
                                font.pixelSize: Typography.bodyMedium.pixelSize
                                font.weight: tabButton.active ? Font.DemiBold : Font.Medium
                            }
                        }

                        MouseArea {
                            id: tabHover

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: WidgetState.dashboardSidebarView = tabButton.modelData.id
                        }
                    }
                }
            }

            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => {
                    const delta = event.angleDelta.y < 0 ? 1 : -1;
                    const next = (tabToolbar.currentIndex + delta + tabToolbar.tabs.length)
                          % tabToolbar.tabs.length;
                    WidgetState.dashboardSidebarView = tabToolbar.tabs[next].id;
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

                property bool loadedOnce: false

                anchors.fill: parent
                active: root.activeView === "weather" || loadedOnce
                visible: active && root.activeView === "weather"
                asynchronous: true
                sourceComponent: weatherComponent
                onLoaded: loadedOnce = true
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
                    foreground: root.foreground && root.activeView === "weather"
                    presentationActive: root.presentationActive && root.activeView === "weather"
                }
            }
        }
    }
}
