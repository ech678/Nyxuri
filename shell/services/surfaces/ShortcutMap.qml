pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.commons
import qs.services
import qs.services.theme
import qs.ui
import qs.commons.i18n
import "../input/ShortcutMapLayout.js" as ShortcutMapLayout
import qs.ui.m3 as M3
import qs.ui.containers
import qs.ui.effects

PanelWindow {
    id: root

    signal dismissed
    property var targetScreen: null
    screen: targetScreen
    anchors {
        left: true
        right: true
        top: true
        bottom: true
    }
    color: "transparent"
    WlrLayershell.namespace: "nyxuri-shell-shortcut-map"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    readonly property var entries: CompositorDriver.shortcutEntries

    readonly property var sections: {
        const result = [];
        const byCategory = {};
        for (const entry of entries) {
            if (!byCategory[entry.category]) {
                byCategory[entry.category] = {
                    title: entry.category,
                    entries: []
                };
                result.push(byCategory[entry.category]);
            }
            byCategory[entry.category].entries.push(entry);
        }
        const custom = byCategory[I18n.tr("Applications and custom actions")];
        return custom ? result.filter(section => section !== custom).concat([custom]) : result;
    }

    function keys(value) {
        const aliases = {
            space: "Space",
            return: "Enter",
            escape: "Esc",
            left: "←",
            right: "→",
            up: "↑",
            down: "↓",
            comma: ",",
            period: ".",
            minus: "−",
            equal: "=",
            page_up: "PgUp",
            page_down: "PgDn"
        };
        return value.split("+").map(key => {
            if (key.toLowerCase() === "mod")
                return CompositorDriver.shortcutModKey || "Super";
            return aliases[key.toLowerCase()] || key;
        });
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.dismissed()
    }

    Rectangle {
        id: mapCard
        anchors.centerIn: parent
        width: Math.max(0, Math.min(1600, root.width * 0.94, root.width - 32))
        height: Math.max(0, Math.min(900, root.height * 0.88, root.height - 32))
        radius: M3Tokens.shape.extraLarge
        color: BlurService.backgroundColor(M3Tokens.color.m3surfaceContainerLow)
        border.width: M3Tokens.size.divider
        border.color: M3Tokens.color.m3outlineVariant
        MouseArea {
            anchors.fill: parent
        }

        CompositorBlurRegion {
            targetWindow: root
            backgroundItem: mapCard
            radius: mapCard.radius
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 32
            anchors.rightMargin: 32
            anchors.topMargin: 24
            anchors.bottomMargin: 24
            spacing: 20
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 56
                StyledText {
                    anchors.centerIn: parent
                    width: Math.max(0, parent.width - 96)
                    horizontalAlignment: Text.AlignHCenter
                    text: I18n.tr("Shortcut map")
                    color: Appearance.colors.colOnSurface
                    font.family: Fonts.ui
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.emphasized.headlineMedium.size)
                    font.weight: M3Tokens.type.emphasized.headlineMedium.weight
                    elide: Text.ElideRight
                }
                M3.IconButton {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    size: "s"
                    variant: "tonal"
                    icon: "close"
                    accessibleName: I18n.tr("Close")
                    onClicked: root.dismissed()
                }
            }
            InlineStatusBanner {
                Layout.fillWidth: true
                visible: CompositorDriver.shortcutError.length > 0
                message: CompositorDriver.shortcutError
                tone: "error"
            }
            StyledText {
                visible: root.entries.length === 0
                text: I18n.tr("No shortcuts assigned")
                color: Appearance.colors.colOnSurfaceVariant
                font.family: Fonts.ui
            }
            ListView {
                id: pages
                Layout.fillWidth: true
                Layout.fillHeight: true
                orientation: ListView.Horizontal
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                readonly property var columnMetrics: ShortcutMapLayout.layoutForViewportWidth(pages.width)
                readonly property int columnWidth: Math.max(1, columnMetrics.columnWidth)
                readonly property real columnSpacing: columnMetrics.columnSpacing
                readonly property real pageStep: columnMetrics.pageStep
                readonly property var sectionColumns: ShortcutMapLayout.packColumns(root.sections, Math.max(120, pages.height - 20))
                model: sectionColumns
                spacing: columnSpacing
                ScrollBar.horizontal: StyledScrollBar {
                    policy: ScrollBar.AsNeeded
                }
                focus: true
                Keys.onEscapePressed: root.dismissed()
                Keys.onRightPressed: contentX = ShortcutMapLayout.pageContentX(contentX, 1, contentWidth, width, pageStep)
                Keys.onLeftPressed: contentX = ShortcutMapLayout.pageContentX(contentX, -1, contentWidth, width, pageStep)
                WheelScrollController {
                    flickable: pages
                    orientation: Qt.Horizontal
                    enabled: pages.interactive
                }
                delegate: Item {
                    id: page
                    required property var modelData
                    width: pages.columnWidth
                    height: pages.height
                    Repeater {
                        model: page.modelData
                        delegate: Item {
                            id: sectionBlock
                            required property var modelData
                            width: pages.columnWidth
                            height: modelData.height
                            y: modelData.y
                            StyledText {
                                width: parent.width
                                visible: sectionBlock.modelData.headerHeight > 0
                                text: sectionBlock.modelData.title
                                font.family: Fonts.ui
                                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.emphasized.headlineSmall.size)
                                font.weight: M3Tokens.type.emphasized.headlineSmall.weight
                                color: M3Tokens.color.m3onSurface
                                elide: Text.ElideRight
                            }
                            Grid {
                                y: sectionBlock.modelData.headerHeight
                                columns: 1
                                columnSpacing: 24
                                rowSpacing: 10
                                Repeater {
                                    model: sectionBlock.modelData.entries
                                    delegate: RowLayout {
                                        id: entryCell
                                        required property var modelData
                                        readonly property var keyPlan: ShortcutMapLayout.keyColumnPlan(entryCell.width, keyRow.implicitWidth)
                                        width: pages.columnWidth
                                        height: 48
                                        spacing: 16
                                        Item {
                                            Layout.preferredWidth: entryCell.keyPlan.keyWidth
                                            Layout.preferredHeight: 34
                                            Row {
                                                id: keyRow
                                                anchors.left: parent.left
                                                anchors.verticalCenter: parent.verticalCenter
                                                transformOrigin: Item.Left
                                                scale: entryCell.keyPlan.scale
                                                spacing: 4
                                                Repeater {
                                                    model: root.keys(entryCell.modelData.key)
                                                    delegate: Row {
                                                        required property string modelData
                                                        required property int index
                                                        spacing: 4
                                                        StyledText {
                                                            visible: parent.index > 0
                                                            text: "+"
                                                            height: 32
                                                            verticalAlignment: Text.AlignVCenter
                                                            color: M3Tokens.color.m3onSurfaceVariant
                                                            font.family: Fonts.mono
                                                            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.monoLarge)
                                                        }
                                                        ShortcutKeycap {
                                                            keyText: parent.modelData
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                        StyledText {
                                            Layout.fillWidth: true
                                            text: entryCell.modelData.name
                                            color: M3Tokens.color.m3onSurface
                                            font.family: Fonts.ui
                                            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyLarge.size)
                                            maximumLineCount: 2
                                            wrapMode: Text.Wrap
                                            elide: Text.ElideRight
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
