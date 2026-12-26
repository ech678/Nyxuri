pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.commons.i18n

// Unified M3 Expressive Tools workspace for Dashboard sidebar.
// Renders a single flush M3 Secondary Tabs strip directly under Primary Tabs:
//   Planner (Calendar + To-do) | Pomodoro | Stopwatch
// Persists directly to InfoDrawerState.selectedTab (0 | 1 | 2).
Item {
    id: root

    property bool active: false
    readonly property int tabIndex: InfoDrawerState.selectedTab
    readonly property var tabs: [
        { "id": 0, "label": I18n.tr("Planner") },
        { "id": 1, "label": I18n.tr("Pomodoro") },
        { "id": 2, "label": I18n.tr("Stopwatch") }
    ]
    readonly property real segmentWidth: Math.max(0, secondaryTabBar.width / Math.max(1, root.tabs.length))
    readonly property real indicatorInset: M3Tokens.dp(16)
    readonly property real targetLeft: root.tabIndex * root.segmentWidth + root.indicatorInset
    readonly property real targetRight: Math.max(root.targetLeft + M3Tokens.dp(24), (root.tabIndex + 1) * root.segmentWidth - root.indicatorInset)
    property real leftEdge: root.targetLeft
    property real rightEdge: root.targetRight
    property bool _ready: false

    function setTabIndex(index) {
        InfoDrawerState.setSelectedTab(index);
    }

    focus: active

    Component.onCompleted: Qt.callLater(() => {
        if (root)
            root._ready = true;
    })

    Behavior on leftEdge {
        enabled: root._ready && M3Motion.activeFor(root)
        M3.SpatialAnim {
            speed: M3Motion.fast
            schemeOverride: root.targetLeft < root.leftEdge ? "standard" : ""
        }
    }

    Behavior on rightEdge {
        enabled: root._ready && M3Motion.activeFor(root)
        M3.SpatialAnim {
            speed: M3Motion.fast
            schemeOverride: root.targetRight > root.rightEdge ? "standard" : ""
        }
    }

    onActiveChanged: {
        if (active) {
            if (root.tabIndex !== 0 && timerLoader.item)
                Qt.callLater(() => timerLoader.item.forceActiveFocus());
            else if (calendarCard.item)
                Qt.callLater(() => calendarCard.item.forceActiveFocus());
        }
    }

    Keys.onPressed: event => {
        if (event.modifiers !== Qt.ControlModifier)
            return;
        if (event.key === Qt.Key_PageDown) {
            root.setTabIndex((root.tabIndex + 1) % root.tabs.length);
            event.accepted = true;
        } else if (event.key === Qt.Key_PageUp) {
            root.setTabIndex((root.tabIndex + root.tabs.length - 1) % root.tabs.length);
            event.accepted = true;
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Single flush M3 Secondary Tabs row
        Item {
            id: secondaryTabBar
            Layout.fillWidth: true
            Layout.preferredHeight: M3Tokens.dp(40)

            Rectangle {
                id: secondaryDivider
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: Qt.alpha(M3Tokens.color.m3outlineVariant, 0.4)
            }

            Rectangle {
                id: secondaryIndicator
                z: 1
                x: Math.min(root.leftEdge, root.rightEdge)
                y: parent.height - secondaryDivider.height - height
                width: Math.max(M3Tokens.dp(24), Math.abs(root.rightEdge - root.leftEdge))
                height: M3Tokens.dp(2)
                topLeftRadius: M3Tokens.dp(2)
                topRightRadius: M3Tokens.dp(2)
                bottomLeftRadius: 0
                bottomRightRadius: 0
                color: M3Tokens.color.m3primary
            }

            Row {
                z: 2
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: secondaryDivider.top

                Repeater {
                    model: root.tabs

                    delegate: Item {
                        id: secTab
                        required property var modelData
                        readonly property bool selected: root.tabIndex === modelData.id

                        width: root.segmentWidth
                        height: parent.height
                        Accessible.role: Accessible.PageTab
                        Accessible.name: modelData.label

                        M3.StateLayer {
                            id: secState
                            anchors.fill: parent
                            radius: M3Tokens.shape.none
                            hovered: secMouse.containsMouse
                            pressed: secMouse.pressed
                            color: secTab.selected ? M3Tokens.color.m3onSurface : M3Tokens.color.m3onSurfaceVariant
                        }

                        M3.Label {
                            anchors.centerIn: parent
                            width: Math.min(implicitWidth, Math.max(0, secTab.width - M3Tokens.padding.small))
                            role: "labelLarge"
                            emphasized: secTab.selected
                            text: secTab.modelData.label
                            color: secTab.selected ? M3Tokens.color.m3onSurface : M3Tokens.color.m3onSurfaceVariant
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            maximumLineCount: 1

                            Behavior on color {
                                enabled: root._ready && M3Motion.activeFor(root)
                                M3.ColorAnim {
                                    speed: M3Motion.fast
                                }
                            }
                        }

                        MouseArea {
                            id: secMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onPressed: mouse => secState.startRipple(mouse.x, mouse.y)
                            onReleased: secState.finishRipple()
                            onCanceled: secState.clearRipple()
                            onClicked: root.setTabIndex(secTab.modelData.id)
                        }
                    }
                }
            }
        }

        // --- Planner mode: Calendar + To-do unified vertical stack ---
        ColumnLayout {
            visible: root.tabIndex === 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: M3Tokens.padding.medium
            Layout.leftMargin: M3Tokens.padding.large
            Layout.rightMargin: M3Tokens.padding.large
            Layout.bottomMargin: M3Tokens.padding.large
            spacing: M3Tokens.spacing.medium

            M3.Surface {
                Layout.fillWidth: true
                implicitHeight: calendarCard.item ? (calendarCard.item.implicitHeight + M3Tokens.padding.small * 2) : M3Tokens.dp(272)
                radius: M3Tokens.shape.large
                animateRadius: false
                surfaceColor: M3Tokens.color.m3surfaceContainerHigh

                Loader {
                    id: calendarCard
                    anchors.fill: parent
                    anchors.margins: M3Tokens.padding.small
                    active: root.tabIndex === 0
                    sourceComponent: calendarComponent
                }
            }

            M3.Surface {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: M3Tokens.shape.large
                animateRadius: false
                surfaceColor: M3Tokens.color.m3surfaceContainerHigh

                Loader {
                    id: todoCard
                    anchors.fill: parent
                    anchors.margins: M3Tokens.padding.medium
                    active: root.tabIndex === 0
                    sourceComponent: todoComponent
                }
            }
        }

        // --- Timer mode: Pomodoro (1) or Stopwatch (2) ---
        Loader {
            id: timerLoader
            visible: root.tabIndex === 1 || root.tabIndex === 2
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: M3Tokens.padding.large
            Layout.leftMargin: M3Tokens.padding.large
            Layout.rightMargin: M3Tokens.padding.large
            Layout.bottomMargin: M3Tokens.padding.large
            active: root.tabIndex === 1 || root.tabIndex === 2
            sourceComponent: timerComponent
            onLoaded: {
                if (root.active && item)
                    Qt.callLater(() => item.forceActiveFocus());
            }
        }
    }

    Component {
        id: calendarComponent
        CalendarWidget {
            compact: true
        }
    }

    Component {
        id: todoComponent
        TodoWidget {}
    }

    Component {
        id: timerComponent
        TimerWidget {
            currentTab: root.tabIndex === 2 ? 1 : 0
            shortcutsEnabled: root.active && root.tabIndex !== 0
            onTabChangeRequested: idx => root.setTabIndex(idx === 1 ? 2 : 1)
        }
    }
}
