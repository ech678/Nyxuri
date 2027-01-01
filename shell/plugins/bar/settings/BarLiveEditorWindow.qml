pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Wayland
import qs.commons
import qs.commons.i18n
import qs.services
import qs.services.bar
import qs.ui
import qs.ui.m3 as M3
import qs.ui.containers

// Unified live right-click editor window for any Bar widget or capsuleGroup.
// Embeds the exact same BarWidgetPage / BarCapsuleGroupEditor used in Settings.
PopupWindow {
    id: root

    property Item anchorItem: null
    property var barAxes: PersonalizationConfig.barAxes
    property string targetUid: ""
    property bool editGroup: false
    readonly property string searchAnchorOwner: "shell.bar"

    signal dismissed

    readonly property var entry: PersonalizationConfig.barEntryByUid(root.targetUid)
    readonly property string barPos: root.barAxes ? String(root.barAxes.position || "top") : "top"
    onEntryChanged: {
        if (root.targetUid !== "" && root.entry === null)
            root.dismissed();
    }

    visible: root.anchorItem !== null && root.entry !== null
    anchor.item: root.anchorItem
    anchor.edges: root.barPos === "bottom" ? Edges.Top : (root.barPos === "left" ? Edges.Right : (root.barPos === "right" ? Edges.Left : Edges.Bottom))
    anchor.gravity: root.anchor.edges
    anchor.adjustment: PopupAdjustment.SlideX | PopupAdjustment.SlideY
    color: "transparent"

    implicitWidth: Math.min(M3Tokens.dp(480), Math.round(Screen.width * 0.85))
    implicitHeight: Math.min(M3Tokens.dp(620), Math.max(M3Tokens.dp(240), card.implicitHeight))
    readonly property real viewportRadius: 20

    BarWidgetPickerPopup {
        id: memberPicker
        targetZone: "left"
        onWidgetSelected: (widgetId, _zone) => {
            if (widgetId !== "capsuleGroup" && widgetId !== "island")
                PersonalizationConfig.addBarEntryToGroup(root.targetUid, widgetId, -1);
            memberPicker.close();
        }
    }

    M3.Surface {
        id: card

        width: root.implicitWidth
        implicitHeight: Math.min(M3Tokens.dp(620), headerRow.implicitHeight + flick.contentHeight + M3Tokens.padding.large * 3)
        radius: M3Tokens.shape.extraLarge
        surfaceColor: M3Tokens.color.m3surfaceContainer
        elevation: 3
        border.width: M3Tokens.size.divider
        border.color: M3Tokens.color.m3outlineVariant
        animateRadius: false
        focus: true
        Keys.onEscapePressed: root.dismissed()

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: M3Tokens.padding.large
            spacing: M3Tokens.spacing.medium

            RowLayout {
                id: headerRow

                Layout.fillWidth: true
                spacing: M3Tokens.spacing.small

                M3.Label {
                    Layout.fillWidth: true
                    role: "titleMedium"
                    emphasized: true
                    color: M3Tokens.color.m3onSurface
                    text: root.editGroup
                        ? (String(root.entry?.overrides?.name || "") || I18n.tr("Capsule group"))
                        : (BarWidgetRegistry.byId(root.entry?.widgetId) ? BarWidgetRegistry.displayName(BarWidgetRegistry.byId(root.entry.widgetId)) : String(root.entry?.widgetId || ""))
                    elide: Text.ElideRight
                }

                M3.IconButton {
                    id: groupJumpBtn
                    visible: !root.editGroup && PersonalizationConfig.barEntryParentGroupUid(root.targetUid) !== ""
                    size: "xs"
                    variant: "standard"
                    icon: "workspaces"
                    accessibleName: I18n.tr("Edit parent capsule group")
                    onClicked: {
                        const parentUid = PersonalizationConfig.barEntryParentGroupUid(root.targetUid);
                        if (parentUid) {
                            root.targetUid = parentUid;
                            root.editGroup = true;
                        }
                    }

                    PopupToolTip {
                        extraVisibleCondition: groupJumpBtn.hovered
                        text: groupJumpBtn.accessibleName
                    }
                }

                M3.IconButton {
                    id: closeBtn
                    size: "xs"
                    variant: "standard"
                    icon: "close"
                    accessibleName: I18n.tr("Close")
                    onClicked: root.dismissed()
                }
            }

            Flickable {
                id: flick
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: width
                contentHeight: editorHost.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                layer.enabled: visible && width > 0 && height > 0
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: flick.width
                        height: flick.height
                        color: "white"
                        antialiasing: true
                        topLeftRadius: flick.contentY > 0.5 ? root.viewportRadius : 0
                        topRightRadius: flick.contentY > 0.5 ? root.viewportRadius : 0
                        bottomLeftRadius: root.viewportRadius
                        bottomRightRadius: root.viewportRadius
                    }
                }

                Item {
                    id: editorHost
                    width: flick.width
                    readonly property real contentNaturalHeight: groupEditorLoader.active && groupEditorLoader.item ? groupEditorLoader.item.implicitHeight : (widgetPageLoader.active && widgetPageLoader.item ? widgetPageLoader.item.implicitHeight : 0)
                    implicitHeight: contentNaturalHeight + bottomSpacer.height

                    Loader {
                        id: groupEditorLoader
                        width: parent.width
                        active: root.editGroup && root.entry !== null
                        sourceComponent: BarCapsuleGroupEditor {
                            groupUid: root.targetUid
                            widgetCatalog: BarWidgetRegistry
                            barAxes: root.barAxes
                            onMemberEditRequested: uid => {
                                root.targetUid = uid;
                                root.editGroup = false;
                            }
                            onUngrouped: root.dismissed()
                            onAddMemberRequested: memberPicker.open()
                        }
                    }

                    Loader {
                        id: widgetPageLoader
                        width: parent.width
                        active: !root.editGroup && root.entry !== null
                        sourceComponent: BarWidgetPage {
                            widgetUid: root.targetUid
                            embeddedHeader: false
                            barAxes: root.barAxes
                            onBackRequested: root.dismissed()
                            onGroupEditRequested: gid => {
                                root.targetUid = gid;
                                root.editGroup = true;
                            }
                        }
                    }

                    Item {
                        id: bottomSpacer
                        y: editorHost.contentNaturalHeight
                        width: parent.width
                        height: root.viewportRadius
                    }
                }
            }
        }
    }
}
