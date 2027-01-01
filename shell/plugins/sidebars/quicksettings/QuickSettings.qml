// Android 16 Desktop compact Quick Settings panel (no title/clock/battery):
// minimal top strip (bare edit + settings left, calm tonal power right) ->
// paired headerless sliders with companion buttons -> 4-column recessed tile grid.
import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.system
import qs.services.theme
import qs.ui
import qs.commons.i18n
import "../common"
import qs.ui.m3 as M3
import qs.ui.containers

Item {
    id: root

    property string roleId: "quicksettings"
    property var screen: null
    property bool foreground: false
    property bool editMode: false
    property bool frameless: false
    property string _feedbackText: ""

    readonly property string defaultView: SidebarPolicy.defaultView(root.roleId)
    readonly property string activeView: WidgetState.sidebarView(root.roleId) || root.defaultView
    readonly property bool darkMode: Appearance.m3colors.darkmode

    function toggleView(view) {
        WidgetState.setSidebarView(root.roleId, root.activeView === view ? root.defaultView : view);
    }

    function applySubViewRequest(view, openSidebar) {
        root.editMode = false;
        root.toggleView(view);
        if (openSidebar)
            WidgetState.setSidebarOpen(root.roleId, true);
    }

    function showFeedback(message) {
        root._feedbackText = String(message || "");
        if (root._feedbackText.length > 0)
            feedbackTimer.restart();
        else
            feedbackTimer.stop();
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
    readonly property real outerPadding: root.frameless ? 0 : M3Tokens.padding.large
    readonly property real desiredHeight: Math.ceil(root.outerPadding * 2 + headerRow.implicitHeight + M3Tokens.spacing.small + contentColumn.implicitHeight)

    function capturesWheelAt(x, y) {
        const pt = quickPanel.mapFromItem(root, x, y);
        return quickPanel.capturesWheelAt(pt.x, pt.y);
    }

    Timer {
        id: feedbackTimer

        interval: 2000
        onTriggered: root._feedbackText = ""
    }

    implicitHeight: desiredHeight

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: root.outerPadding
        spacing: 0

        RowLayout {
            id: headerRow

            Layout.fillWidth: true
            spacing: M3Tokens.spacing.extraSmall

            M3.IconButton {
                id: editButton

                size: "xs"
                variant: root.editMode ? "tonal" : "standard"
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
                variant: "standard"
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

            Item {
                Layout.fillWidth: true
                implicitHeight: M3Tokens.dp(32)

                M3.Label {
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, Math.max(0, parent.width - M3Tokens.padding.small))
                    role: "bodySmall"
                    text: root._feedbackText
                    color: M3Tokens.color.m3onSurfaceVariant
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    opacity: (!root.editMode && root._feedbackText.length > 0) ? 1 : 0
                    visible: opacity > 0.001

                    Behavior on opacity {
                        enabled: M3Motion.activeFor(root)
                        M3.EffectsAnim {
                            speed: M3Motion.fast
                        }
                    }
                }
            }

            M3.Surface {
                id: powerButton

                implicitWidth: M3Tokens.dp(56)
                implicitHeight: M3Tokens.dp(36)
                radius: powerMouse.pressed ? M3Tokens.shape.medium : height / 2
                surfaceColor: root.darkMode ? Qt.alpha(M3Tokens.color.m3scrim, 0.30) : Qt.alpha(M3Tokens.color.m3onSurface, 0.06)
                tonalElevation: 0
                animateRadius: true
                animateColor: true
                radiusAnimSpeed: M3Motion.fast
                colorAnimSpeed: M3Motion.fast
                Accessible.role: Accessible.Button
                Accessible.name: I18n.tr("Power")

                M3.StateLayer {
                    anchors.fill: parent
                    hovered: powerMouse.containsMouse
                    pressed: powerMouse.pressed
                    color: M3Tokens.color.m3onSurface
                    pressX: powerMouse.mouseX
                    pressY: powerMouse.mouseY
                }

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "power_settings_new"
                    iconSize: M3Tokens.dp(20)
                    color: M3Tokens.color.m3onSurface
                }

                MouseArea {
                    id: powerMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ActionGateway.requestSessionOpen(root.screen)
                }

                PopupToolTip {
                    extraVisibleCondition: powerMouse.containsMouse
                    text: I18n.tr("Power")
                }
            }
        }

        SidebarFlickable {
            id: sidebarScroll

            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: M3Tokens.spacing.small
            maskCornerRadius: M3Tokens.shape.large
            maskTopCorners: false
            maskBottomCorners: !root.frameless || contentHeight > height + 1
            contentWidth: width
            contentHeight: contentColumn.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: contentColumn

                width: sidebarScroll.width
                spacing: M3Tokens.spacing.small

                QuickSliders {
                    id: sliders

                    Layout.fillWidth: true
                    screen: root.screen
                    frameless: root.frameless
                    onSubViewRequested: (view, openSidebar) => root.applySubViewRequest(view, openSidebar)
                }

                AndroidQuickPanel {
                    id: quickPanel

                    Layout.fillWidth: true
                    Layout.bottomMargin: root.editMode ? M3Tokens.padding.small : 0
                    editMode: root.editMode
                    frameless: root.frameless
                    onSubViewRequested: (view, openSidebar) => root.applySubViewRequest(view, openSidebar)
                    onStatusFeedback: message => root.showFeedback(message)
                }
            }
        }
    }
}
