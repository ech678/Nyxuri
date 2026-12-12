pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.services
import "../../../../commons/DateFormat.js" as DateFormat
import qs.commons.i18n

Rectangle {
    id: root

    property bool active: false
    readonly property bool collapsed: InfoDrawerState.collapsed
    readonly property int selectedTab: InfoDrawerState.selectedTab
    property int displayedTab: selectedTab
    property bool componentComplete: false
    property bool collapseTransitionRunning: false
    property date currentDate: new Date()

    readonly property var tabs: [
        {
            "name": I18n.tr("Calendar"),
            "icon": "calendar_month"
        },
        {
            "name": I18n.tr("To-do"),
            "icon": "done_outline"
        },
        {
            "name": I18n.tr("Timer"),
            "icon": "schedule"
        }
    ]

    implicitHeight: collapsed ? collapsedRow.implicitHeight : 336
    radius: NexusStyle.rounding.largeIncreased
    color: Appearance.m3colors.m3surfaceContainer
    clip: true
    focus: active

    Behavior on implicitHeight {
        NumberAnimation {
            duration: Appearance.animation.expressiveDefaultSpatial.duration
            easing.type: Appearance.animation.expressiveDefaultSpatial.type
            easing.bezierCurve: Appearance.animation.expressiveDefaultSpatial.bezierCurve
        }
    }

    function componentForIndex(index) {
        if (index === 1)
            return todoComponent;
        if (index === 2)
            return timerComponent;
        return calendarComponent;
    }

    function formattedDate(date) {
        return DateFormat.compactDate(date, I18nService.language, Qt.locale(), "ddd, dd/MM");
    }

    function focusCurrentPage() {
        if (!root.active)
            return;

        if (!root.collapsed && pageLoader.item)
            pageLoader.item.forceActiveFocus();
        else
            root.forceActiveFocus();
    }

    function setCollapsed(state) {
        if (state === root.collapsed)
            return;

        collapseTransition.stop();
        expandTransition.stop();
        root.collapseTransitionRunning = true;
        InfoDrawerState.setCollapsed(state);

        if (state)
            collapseTransition.restart();
        else
            expandTransition.restart();
    }

    function setSelectedTab(index) {
        InfoDrawerState.setSelectedTab(index);
    }

    onActiveChanged: {
        if (active)
            Qt.callLater(root.focusCurrentPage);
    }

    onCollapsedChanged: {
        if (!collapseTransitionRunning) {
            collapsedRow.opacity = collapsed ? 1 : 0;
            expandedRow.opacity = collapsed ? 0 : 1;
        }
        if (active)
            Qt.callLater(root.focusCurrentPage);
    }

    onSelectedTabChanged: {
        if (!componentComplete || selectedTab === displayedTab)
            return;

        pageSwitchAnimation.stop();
        pageSwitchAnimation.down = selectedTab > displayedTab;
        pageSwitchAnimation.restart();
    }

    Component.onCompleted: {
        root.componentComplete = true;
        root.displayedTab = root.selectedTab;
        collapsedRow.opacity = root.collapsed ? 1 : 0;
        expandedRow.opacity = root.collapsed ? 0 : 1;
    }

    Keys.onPressed: event => {
        if (event.modifiers !== Qt.ControlModifier)
            return;

        if (event.key === Qt.Key_PageDown) {
            root.setSelectedTab(Math.min(root.selectedTab + 1, root.tabs.length - 1));
            event.accepted = true;
        } else if (event.key === Qt.Key_PageUp) {
            root.setSelectedTab(Math.max(root.selectedTab - 1, 0));
            event.accepted = true;
        }
    }

    Timer {
        interval: 60000
        running: root.active
        repeat: true
        triggeredOnStart: true
        onTriggered: root.currentDate = new Date()
    }

    RowLayout {
        id: collapsedRow

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        implicitHeight: Math.max(expandButton.implicitHeight + 20, collapsedText.implicitHeight + 20)
        spacing: 15
        visible: opacity > 0

        RippleButton {
            id: expandButton

            Layout.leftMargin: NexusStyle.padding.small
            Layout.topMargin: NexusStyle.padding.small
            Layout.bottomMargin: NexusStyle.padding.small
            implicitWidth: 34
            implicitHeight: 34
            buttonRadius: NexusStyle.rounding.full
            buttonRadiusPressed: NexusStyle.rounding.small
            containerColor: Appearance.m3colors.m3surfaceContainerHigh
            hoverStateLayerColor: Appearance.m3colors.m3onSurface
            pressedStateLayerColor: Appearance.m3colors.m3onSurface
            rippleColor: Appearance.m3colors.m3onSurface
            Accessible.name: I18n.tr("Expand tools")
            onClicked: root.setCollapsed(false)

            contentItem: MaterialSymbol {
                text: "keyboard_arrow_up"
                iconSize: NexusStyle.icon.small
                color: Appearance.m3colors.m3onSurface
            }

            PopupToolTip {
                text: I18n.tr("Expand tools")
                extraVisibleCondition: expandButton.pointerHovered || expandButton.visualFocus
            }
        }

        StyledText {
            id: collapsedText

            readonly property int remainingTasks: TodoService.list.filter(task => !task.done).length

            Layout.fillWidth: true
            Layout.rightMargin: NexusStyle.padding.medium
            Layout.alignment: Qt.AlignVCenter
            text: root.formattedDate(root.currentDate) + I18n.tr("   •   %1 tasks").arg(remainingTasks)
            color: Appearance.m3colors.m3onSurface
            font.family: Fonts.ui
            font.pixelSize: NexusStyle.font.bodyMedium
            elide: Text.ElideRight
        }
    }

    RowLayout {
        id: expandedRow

        anchors.fill: parent
        spacing: 12
        visible: opacity > 0

        Item {
            Layout.fillHeight: true
            Layout.leftMargin: 10
            Layout.topMargin: 10
            implicitWidth: 56

            RippleButton {
                id: collapseButton

                anchors.left: parent.left
                anchors.top: parent.top
                implicitWidth: 34
                implicitHeight: 34
                buttonRadius: NexusStyle.rounding.full
                buttonRadiusPressed: NexusStyle.rounding.small
                containerColor: Appearance.m3colors.m3surfaceContainerHigh
                hoverStateLayerColor: Appearance.m3colors.m3onSurface
                pressedStateLayerColor: Appearance.m3colors.m3onSurface
                rippleColor: Appearance.m3colors.m3onSurface
                Accessible.name: I18n.tr("Collapse tools")
                onClicked: root.setCollapsed(true)

                contentItem: MaterialSymbol {
                    text: "keyboard_arrow_down"
                    iconSize: NexusStyle.icon.small
                    color: Appearance.m3colors.m3onSurface
                }

                PopupToolTip {
                    text: I18n.tr("Collapse tools")
                    extraVisibleCondition: collapseButton.pointerHovered || collapseButton.visualFocus
                }
            }

            Item {
                id: tabRail

                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: 56
                height: tabColumn.height

                Rectangle {
                    x: 0
                    y: root.selectedTab * 56 + 12
                    width: 56
                    height: 32
                    radius: NexusStyle.rounding.full
                    color: Appearance.m3colors.m3secondaryContainer

                    Behavior on y {
                        NumberAnimation {
                            duration: Animations.durations.expressiveFastSpatial
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Animations.curves.expressiveFastSpatial
                        }
                    }
                }

                Column {
                    id: tabColumn

                    width: 56

                    Repeater {
                        model: root.tabs

                        delegate: RippleButton {
                            id: tabButton

                            required property int index
                            required property var modelData

                            implicitWidth: 56
                            implicitHeight: 56
                            toggled: root.selectedTab === index
                            buttonRadius: NexusStyle.rounding.full
                            containerColor: "transparent"
                            hoverStateLayerColor: Appearance.m3colors.m3onSurface
                            pressedStateLayerColor: Appearance.m3colors.m3onSurface
                            rippleColor: Appearance.m3colors.m3onSurface
                            Accessible.name: modelData.name
                            onClicked: root.setSelectedTab(index)

                            contentItem: Item {
                                MaterialSymbol {
                                    id: tabIcon

                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: tabButton.modelData.icon
                                    iconSize: NexusStyle.icon.medium
                                    fill: tabButton.toggled ? 1 : 0
                                    color: tabButton.toggled ? Appearance.m3colors.m3onSecondaryContainer : Appearance.m3colors.m3onSurfaceVariant

                                    Behavior on color {
                                        ColorAnimation {
                                            duration: Animations.durations.expressiveDefaultEffects
                                            easing.type: Easing.BezierSpline
                                            easing.bezierCurve: Animations.curves.expressiveDefaultEffects
                                        }
                                    }
                                }

                                StyledText {
                                    anchors.top: tabIcon.bottom
                                    anchors.topMargin: 1
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: tabButton.modelData.name
                                    color: tabButton.toggled ? Appearance.m3colors.m3onSecondaryContainer : Appearance.m3colors.m3onSurfaceVariant
                                    font.family: Fonts.ui
                                    font.pixelSize: NexusStyle.font.labelSmall
                                }
                            }
                        }
                    }
                }
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Loader {
                id: pageLoader

                anchors.fill: parent
                anchors.rightMargin: 10
                anchors.bottomMargin: -anchors.topMargin
                sourceComponent: root.componentForIndex(root.displayedTab)

                onLoaded: Qt.callLater(root.focusCurrentPage)
            }
        }
    }

    SequentialAnimation {
        id: collapseTransition

        NumberAnimation {
            target: expandedRow
            property: "opacity"
            to: 0
            duration: Appearance.animation.expressiveDefaultSpatial.duration / 2
            easing.type: Appearance.animation.expressiveDefaultSpatial.type
            easing.bezierCurve: Appearance.animation.expressiveDefaultSpatial.bezierCurve
        }

        NumberAnimation {
            target: collapsedRow
            property: "opacity"
            to: 1
            duration: Appearance.animation.expressiveDefaultSpatial.duration / 2
            easing.type: Appearance.animation.expressiveDefaultSpatial.type
            easing.bezierCurve: Appearance.animation.expressiveDefaultSpatial.bezierCurve
        }

        ScriptAction {
            script: {
                root.collapseTransitionRunning = false;
                Qt.callLater(root.focusCurrentPage);
            }
        }
    }

    SequentialAnimation {
        id: expandTransition

        NumberAnimation {
            target: collapsedRow
            property: "opacity"
            to: 0
            duration: Appearance.animation.expressiveDefaultSpatial.duration / 2
            easing.type: Appearance.animation.expressiveDefaultSpatial.type
            easing.bezierCurve: Appearance.animation.expressiveDefaultSpatial.bezierCurve
        }

        NumberAnimation {
            target: expandedRow
            property: "opacity"
            to: 1
            duration: Appearance.animation.expressiveDefaultSpatial.duration / 2
            easing.type: Appearance.animation.expressiveDefaultSpatial.type
            easing.bezierCurve: Appearance.animation.expressiveDefaultSpatial.bezierCurve
        }

        ScriptAction {
            script: {
                root.collapseTransitionRunning = false;
                Qt.callLater(root.focusCurrentPage);
            }
        }
    }

    SequentialAnimation {
        id: pageSwitchAnimation

        property bool down: true

        ParallelAnimation {
            NumberAnimation {
                target: pageLoader
                property: "opacity"
                to: 0
                duration: Appearance.animation.expressiveDefaultEffects.duration
                easing.type: Appearance.animation.expressiveDefaultEffects.type
                easing.bezierCurve: Appearance.animation.expressiveDefaultEffects.bezierCurve
            }

            NumberAnimation {
                target: pageLoader.anchors
                property: "topMargin"
                to: pageSwitchAnimation.down ? -10 : 10
                duration: Appearance.animation.expressiveDefaultEffects.duration
                easing.type: Appearance.animation.expressiveDefaultEffects.type
                easing.bezierCurve: Appearance.animation.expressiveDefaultEffects.bezierCurve
            }
        }

        ScriptAction {
            script: root.displayedTab = root.selectedTab
        }

        PropertyAction {
            target: pageLoader.anchors
            property: "topMargin"
            value: pageSwitchAnimation.down ? 10 : -10
        }

        ParallelAnimation {
            NumberAnimation {
                target: pageLoader.anchors
                property: "topMargin"
                to: 0
                duration: Appearance.animation.expressiveDefaultEffects.duration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
            }

            NumberAnimation {
                target: pageLoader
                property: "opacity"
                to: 1
                duration: Appearance.animation.expressiveDefaultEffects.duration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
            }
        }

        ScriptAction {
            script: Qt.callLater(root.focusCurrentPage)
        }
    }

    Component {
        id: calendarComponent
        CalendarWidget {}
    }

    Component {
        id: todoComponent
        TodoWidget {}
    }

    Component {
        id: timerComponent
        TimerWidget {
            shortcutsEnabled: root.active && !root.collapsed && root.selectedTab === 2 && root.displayedTab === 2
        }
    }
}
