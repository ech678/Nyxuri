pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.commons.i18n
import qs.services
import qs.services.bar
import qs.services.shell
import qs.ui
import qs.ui.m3 as M3
import qs.ui.containers
import qs.ui.preferences

// Pure M3 Expressive ColorSpec dropdown picker (matching PreferenceSelect +
// SplitMenuButton anatomy). Enforces M3 color role pairing by filtering choices
// to valid tokens for `colorRole`: "surface" | "foreground" | "border".
ConnectedRect {
    id: root

    property string icon: "palette"
    property string label: ""
    property string subtext: ""
    property string value: ""
    property string colorRole: "surface"
    property bool allowInherit: true
    property string inheritLabel: I18n.tr("Default")
    property bool modified: false
    property var inputRegionService: PopupInputRegionService
    property bool customEditorOpen: false
    property bool _menuActive: false
    property real popupX: 0
    property real popupY: 0
    property real popupHeight: menuPreferredHeight
    readonly property Item popupParentItem: root.Window.window ? root.Window.window.contentItem : null
    property var registeredPopupWindow: null
    property var registeredPopupContent: null
    readonly property bool menuVisible: menuLoader.item ? menuLoader.item.visible : false

    signal selected(string value)
    signal resetRequested

    readonly property var isPreferenceRow: true
    readonly property string normalizedValue: String(root.value || "").trim()
    readonly property bool isInherited: root.normalizedValue === "" || root.normalizedValue === "default"
    readonly property bool isCustomHex: BarDefaults.isCustomColor(root.normalizedValue)
    readonly property bool showCustomEditor: root.customEditorOpen || root.isCustomHex

    readonly property var roleSwatches: {
        if (root.colorRole === "foreground") {
            return [
                { key: "onSurface", label: I18n.tr("On surface"), hex: M3Tokens.color.m3onSurface },
                { key: "onSurfaceVariant", label: I18n.tr("Muted text"), hex: M3Tokens.color.m3onSurfaceVariant },
                { key: "primary", label: I18n.tr("Primary"), hex: M3Tokens.color.m3primary },
                { key: "secondary", label: I18n.tr("Secondary"), hex: M3Tokens.color.m3secondary },
                { key: "tertiary", label: I18n.tr("Tertiary"), hex: M3Tokens.color.m3tertiary },
                { key: "onPrimaryContainer", label: I18n.tr("On primary container"), hex: M3Tokens.color.m3onPrimaryContainer },
                { key: "onSecondaryContainer", label: I18n.tr("On secondary container"), hex: M3Tokens.color.m3onSecondaryContainer },
                { key: "onTertiaryContainer", label: I18n.tr("On tertiary container"), hex: M3Tokens.color.m3onTertiaryContainer },
                { key: "error", label: I18n.tr("Error"), hex: M3Tokens.color.m3error }
            ];
        }
        if (root.colorRole === "border") {
            return [
                { key: "outlineVariant", label: I18n.tr("Outline variant"), hex: M3Tokens.color.m3outlineVariant },
                { key: "outline", label: I18n.tr("Outline"), hex: M3Tokens.color.m3outline },
                { key: "primary", label: I18n.tr("Primary"), hex: M3Tokens.color.m3primary },
                { key: "secondary", label: I18n.tr("Secondary"), hex: M3Tokens.color.m3secondary },
                { key: "tertiary", label: I18n.tr("Tertiary"), hex: M3Tokens.color.m3tertiary }
            ];
        }
        return [
            { key: "transparent", label: I18n.tr("Transparent"), hex: "transparent" },
            { key: "surface", label: I18n.tr("Surface"), hex: M3Tokens.color.m3surface },
            { key: "surfaceContainerLow", label: I18n.tr("Surface low"), hex: M3Tokens.color.m3surfaceContainerLow },
            { key: "surfaceContainer", label: I18n.tr("Surface container"), hex: M3Tokens.color.m3surfaceContainer },
            { key: "surfaceContainerHigh", label: I18n.tr("Surface high"), hex: M3Tokens.color.m3surfaceContainerHigh },
            { key: "surfaceContainerHighest", label: I18n.tr("Surface highest"), hex: M3Tokens.color.m3surfaceContainerHighest },
            { key: "primaryContainer", label: I18n.tr("Primary container"), hex: M3Tokens.color.m3primaryContainer },
            { key: "secondaryContainer", label: I18n.tr("Secondary container"), hex: M3Tokens.color.m3secondaryContainer },
            { key: "tertiaryContainer", label: I18n.tr("Tertiary container"), hex: M3Tokens.color.m3tertiaryContainer }
        ];
    }

    readonly property var menuItems: {
        const list = [];
        if (root.allowInherit)
            list.push({ key: "__inherit__", label: root.inheritLabel, hex: "transparent", kind: "inherit" });
        const sw = root.roleSwatches;
        for (let i = 0; i < sw.length; ++i)
            list.push({ key: sw[i].key, label: sw[i].label, hex: sw[i].hex, kind: sw[i].key === "transparent" ? "transparent" : "color" });
        list.push({ key: "__custom__", label: I18n.tr("Custom color…"), hex: root.isCustomHex ? root.normalizedValue : M3Tokens.color.m3primary, kind: "custom" });
        return list;
    }

    readonly property color previewColor: {
        if (root.isInherited)
            return "transparent";
        if (root.normalizedValue === "transparent")
            return "transparent";
        if (root.isCustomHex)
            return root.normalizedValue;
        return PersonalizationConfig.resolvedColorSpec(root.normalizedValue, M3Tokens.color.m3surfaceContainerHigh);
    }

    readonly property string displayLabel: {
        if (root.isInherited)
            return root.inheritLabel;
        if (root.isCustomHex)
            return root.normalizedValue.toUpperCase();
        if (root.normalizedValue === "layer0")
            return I18n.tr("Background");
        if (root.normalizedValue === "layer1")
            return I18n.tr("Surface layer");
        const sw = root.roleSwatches;
        for (let i = 0; i < sw.length; ++i) {
            if (sw[i].key === root.normalizedValue)
                return sw[i].label;
        }
        return root.normalizedValue;
    }

    readonly property real menuMargin: M3Tokens.padding.medium
    readonly property real menuPadding: M3Tokens.padding.small
    readonly property real menuListSpacer: M3Tokens.dp(12)
    readonly property real menuListMaskRadius: M3Tokens.innerRadius(M3Tokens.shape.large, root.menuPadding)
    readonly property real menuVerticalGap: M3Tokens.dp(6)
    readonly property real rowItemHeight: M3Tokens.dp(48)
    readonly property real menuPreferredWidth: M3Tokens.dp(248)
    readonly property real menuPreferredHeight: root.menuItems.length * root.rowItemHeight + root.menuPadding * 2 + root.menuListSpacer

    function updatePopupGeometry() {
        const parentItem = root.popupParentItem;
        if (!parentItem || root.width <= 0 || root.height <= 0)
            return false;
        const btnOrigin = swatchBtn.mapToItem(parentItem, swatchBtn.width - root.menuPreferredWidth, 0);
        const minX = root.menuMargin;
        const maxX = Math.max(minX, parentItem.width - root.menuMargin - root.menuPreferredWidth);
        const below = swatchBtn.mapToItem(parentItem, 0, swatchBtn.height + root.menuVerticalGap).y;
        const minY = root.menuMargin;
        const availableBelow = parentItem.height - root.menuMargin - below;
        const aboveTop = swatchBtn.mapToItem(parentItem, 0, -root.menuVerticalGap).y;
        const availableAbove = aboveTop - root.menuMargin;
        const flipAbove = availableBelow < M3Tokens.dp(220) && availableAbove > availableBelow;
        const targetCap = flipAbove ? Math.max(availableAbove, M3Tokens.dp(96)) : Math.max(M3Tokens.dp(96), availableBelow);
        const nextHeight = Math.min(root.menuPreferredHeight, targetCap);
        const maxY = Math.max(minY, parentItem.height - root.menuMargin - nextHeight);
        root.popupX = Math.max(minX, Math.min(btnOrigin.x, maxX));
        root.popupY = flipAbove ? Math.max(minY, Math.min(aboveTop - nextHeight, maxY)) : Math.max(minY, Math.min(below, maxY));
        root.popupHeight = nextHeight;
        return true;
    }

    function openMenu() {
        root._menuActive = true;
        const popup = menuLoader.item;
        if (popup && !popup.visible && root.updatePopupGeometry()) {
            popup.open();
            Qt.callLater(root.updatePopupGeometry);
        }
    }

    function closeMenu() {
        if (menuLoader.item)
            menuLoader.item.close();
        else
            root._menuActive = false;
    }

    function toggleMenu() {
        if (root.menuVisible)
            root.closeMenu();
        else
            root.openMenu();
    }

    function updateWindowInputRegion(active) {
        if (!root.inputRegionService)
            return;
        const popupWindow = root.Window.window;
        const content = menuLoader.item ? menuLoader.item.contentItem : root.registeredPopupContent;
        if (active && popupWindow && content) {
            if (root.registeredPopupWindow && (root.registeredPopupWindow !== popupWindow || root.registeredPopupContent !== content))
                root.inputRegionService.unregisterPopup(root.registeredPopupWindow, root.registeredPopupContent);
            root.inputRegionService.registerPopup(popupWindow, content);
            root.registeredPopupWindow = popupWindow;
            root.registeredPopupContent = content;
        } else if (root.registeredPopupWindow) {
            root.inputRegionService.unregisterPopup(root.registeredPopupWindow, root.registeredPopupContent);
            root.registeredPopupWindow = null;
            root.registeredPopupContent = null;
        }
    }

    function applyHex() {
        const t = String(hexInput.text || "").trim();
        if (!BarDefaults.isCustomColor(t))
            return;
        root.customEditorOpen = false;
        root.selected(t);
    }

    Component.onDestruction: root.updateWindowInputRegion(false)

    onValueChanged: {
        if (root.isCustomHex)
            hexInput.text = root.normalizedValue;
    }

    Layout.fillWidth: true
    implicitHeight: Math.max(M3Tokens.dp(60), mainCol.implicitHeight + M3Tokens.padding.medium * 2)
    clip: false
    z: 0

    M3.StateLayer {
        id: rowStateLayer
        anchors.fill: parent
        color: M3Tokens.color.m3onSurface
        hovered: rowPress.containsMouse
        pressed: rowPress.pressed
    }

    MouseArea {
        id: rowPress
        anchors.fill: parent
        enabled: root.enabled
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: mouse => rowStateLayer.startRipple(mouse.x, mouse.y)
        onReleased: rowStateLayer.finishRipple()
        onCanceled: rowStateLayer.clearRipple()
        onClicked: root.toggleMenu()
    }

    ColumnLayout {
        id: mainCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: M3Tokens.padding.largeIncreased
        anchors.rightMargin: M3Tokens.padding.largeIncreased
        spacing: M3Tokens.spacing.small

        RowLayout {
            Layout.fillWidth: true
            spacing: M3Tokens.spacing.small

            MaterialSymbol {
                visible: root.icon.length > 0
                Layout.preferredWidth: root.icon.length > 0 ? implicitWidth : 0
                text: root.icon
                iconSize: M3Tokens.size.iconM
                fill: 1
                color: M3Tokens.color.m3onSurfaceVariant
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                StyledText {
                    Layout.fillWidth: true
                    text: root.label
                    color: M3Tokens.color.m3onSurface
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                    font.weight: M3Tokens.type.baseline.bodyMedium.weight
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.fillWidth: true
                    visible: root.subtext.length > 0
                    text: root.subtext
                    color: M3Tokens.color.m3onSurfaceVariant
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                    font.weight: M3Tokens.type.baseline.labelSmall.weight
                    elide: Text.ElideRight
                }
            }

            Loader {
                active: root.modified
                visible: active
                Layout.alignment: Qt.AlignVCenter
                sourceComponent: M3.IconButton {
                    id: resetBtn
                    size: "xs"
                    variant: "standard"
                    icon: "restart_alt"
                    accessibleName: I18n.tr("Reset to default")
                    onClicked: {
                        root.customEditorOpen = false;
                        root.resetRequested();
                    }

                    PopupToolTip {
                        extraVisibleCondition: resetBtn.hovered
                        text: resetBtn.accessibleName
                    }
                }
            }

            // Tonal M3 Expressive dropdown trigger (aligned with SplitMenuButton).
            M3.Surface {
                id: swatchBtn
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: Math.min(M3Tokens.dp(220), swatchRow.implicitWidth + M3Tokens.padding.medium * 2)
                implicitHeight: M3Tokens.dp(40)
                radius: M3Tokens.shape.full
                surfaceColor: M3Tokens.color.m3secondaryContainer
                animateRadius: false

                M3.StateLayer {
                    id: btnState
                    anchors.fill: parent
                    color: M3Tokens.color.m3onSecondaryContainer
                    hovered: btnMouse.containsMouse
                    pressed: btnMouse.pressed
                }

                RowLayout {
                    id: swatchRow
                    anchors.fill: parent
                    anchors.leftMargin: M3Tokens.padding.medium
                    anchors.rightMargin: M3Tokens.padding.small
                    spacing: M3Tokens.spacing.small

                    Item {
                        Layout.preferredWidth: M3Tokens.dp(16)
                        Layout.preferredHeight: M3Tokens.dp(16)

                        Rectangle {
                            anchors.fill: parent
                            radius: width / 2
                            visible: !root.isInherited
                            color: root.normalizedValue === "transparent" ? M3Tokens.color.m3surfaceContainerLowest : root.previewColor
                            border.width: 1
                            border.color: M3Tokens.color.m3outlineVariant
                            clip: true

                            Rectangle {
                                visible: root.normalizedValue === "transparent"
                                width: parent.width * 1.4
                                height: 1.5
                                anchors.centerIn: parent
                                rotation: -45
                                color: M3Tokens.color.m3error
                            }
                        }

                        MaterialSymbol {
                            anchors.centerIn: parent
                            visible: root.isInherited
                            text: "palette"
                            iconSize: M3Tokens.dp(16)
                            color: M3Tokens.color.m3onSecondaryContainer
                        }
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: root.displayLabel
                        color: M3Tokens.color.m3onSecondaryContainer
                        font.family: M3Tokens.font.ui
                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelLarge.size)
                        font.weight: M3Tokens.type.baseline.labelLarge.weight
                        elide: Text.ElideRight
                    }

                    MaterialSymbol {
                        text: "expand_more"
                        iconSize: M3Tokens.size.iconS
                        color: M3Tokens.color.m3onSecondaryContainer
                        rotation: root.menuVisible ? 180 : 0

                        Behavior on rotation {
                            M3.SpatialAnim {
                                schemeOverride: "standard"
                                speed: M3Motion.fast
                            }
                        }
                    }
                }

                MouseArea {
                    id: btnMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPressed: mouse => btnState.startRipple(mouse.x, mouse.y)
                    onReleased: btnState.finishRipple()
                    onCanceled: btnState.clearRipple()
                    onClicked: root.toggleMenu()
                }
            }
        }

        // Compact custom Hex editor shown only when custom color is selected.
        RowLayout {
            visible: root.showCustomEditor
            Layout.fillWidth: true
            spacing: M3Tokens.spacing.small

            Rectangle {
                Layout.preferredWidth: M3Tokens.dp(20)
                Layout.preferredHeight: M3Tokens.dp(20)
                radius: width / 2
                color: BarDefaults.isCustomColor(String(hexInput.text || "").trim()) ? String(hexInput.text).trim() : M3Tokens.color.m3surfaceContainerHigh
                border.width: 1
                border.color: M3Tokens.color.m3outlineVariant
            }

            M3.TextField {
                id: hexInput
                Layout.fillWidth: true
                variant: "outlined"
                placeholderText: "#rrggbb"
                text: root.isCustomHex ? root.normalizedValue : ""
                onAccepted: root.applyHex()
            }

            M3.Button {
                size: "xs"
                variant: "tonal"
                text: I18n.tr("Apply")
                enabled: BarDefaults.isCustomColor(String(hexInput.text || "").trim())
                onClicked: root.applyHex()
            }
        }
    }

    Loader {
        id: menuLoader
        active: root._menuActive

        sourceComponent: Component {
            Popup {
                id: colorPopup
                parent: root.popupParentItem
                x: root.popupX
                y: root.popupY
                width: root.menuPreferredWidth
                height: root.popupHeight
                padding: root.menuPadding
                modal: true
                dim: false
                focus: true
                clip: true
                closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

                onAboutToShow: root.updatePopupGeometry()
                onOpened: Qt.callLater(root.updatePopupGeometry)
                onVisibleChanged: root.updateWindowInputRegion(visible)
                onClosed: {
                    root.updateWindowInputRegion(false);
                    Qt.callLater(() => {
                        root._menuActive = false;
                    });
                }

                background: M3.Surface {
                    surfaceColor: M3Tokens.color.m3surfaceContainerHigh
                    radius: M3Tokens.shape.large
                    animateRadius: false
                }

                contentItem: StyledListView {
                    id: optionList
                    clip: true
                    spacing: M3Tokens.dp(2)
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.menuItems
                    interactive: contentHeight > height
                    animateAppearance: false
                    animateMovement: false
                    showVerticalScrollBar: root.menuPreferredHeight > colorPopup.height

                    readonly property real maskRadius: Math.min(root.menuListMaskRadius, width / 2, height / 2)
                    layer.enabled: visible && width > 0 && height > 0
                    layer.effect: OpacityMask {
                        maskSource: Rectangle {
                            width: optionList.width
                            height: optionList.height
                            color: "white"
                            antialiasing: true
                            radius: optionList.maskRadius
                        }
                    }

                    footer: Item {
                        width: optionList.width
                        height: root.menuListSpacer
                    }

                    delegate: Item {
                        id: opt
                        required property var modelData
                        readonly property bool isSelected: (opt.modelData.kind === "inherit" && root.isInherited)
                            || (opt.modelData.kind === "custom" && root.isCustomHex)
                            || (opt.modelData.key === root.normalizedValue)

                        width: ListView.view.width
                        height: root.rowItemHeight

                        M3.Surface {
                            anchors.fill: parent
                            radius: root.menuListMaskRadius
                            surfaceColor: opt.isSelected ? M3Tokens.color.m3secondaryContainer : "transparent"
                            animateRadius: false

                            M3.StateLayer {
                                id: optState
                                anchors.fill: parent
                                color: opt.isSelected ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
                                hovered: optMouse.containsMouse
                                pressed: optMouse.pressed
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: M3Tokens.padding.medium
                                anchors.rightMargin: M3Tokens.padding.medium
                                spacing: M3Tokens.spacing.medium

                                Item {
                                    Layout.preferredWidth: M3Tokens.dp(18)
                                    Layout.preferredHeight: M3Tokens.dp(18)

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: width / 2
                                        visible: opt.modelData.kind === "color" || opt.modelData.kind === "transparent"
                                        color: opt.modelData.kind === "transparent" ? M3Tokens.color.m3surfaceContainerLowest : opt.modelData.hex
                                        border.width: 1
                                        border.color: M3Tokens.color.m3outlineVariant
                                        clip: true

                                        Rectangle {
                                            visible: opt.modelData.kind === "transparent"
                                            width: parent.width * 1.4
                                            height: 1.5
                                            anchors.centerIn: parent
                                            rotation: -45
                                            color: M3Tokens.color.m3error
                                        }
                                    }

                                    MaterialSymbol {
                                        anchors.centerIn: parent
                                        visible: opt.modelData.kind === "inherit" || opt.modelData.kind === "custom"
                                        text: opt.modelData.kind === "inherit" ? "palette" : "colorize"
                                        iconSize: M3Tokens.size.iconXS
                                        color: opt.isSelected ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurfaceVariant
                                    }
                                }

                                StyledText {
                                    Layout.fillWidth: true
                                    text: opt.modelData.label
                                    color: opt.isSelected ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
                                    font.family: M3Tokens.font.ui
                                    font.pixelSize: M3Tokens.scaledSize(opt.isSelected ? M3Tokens.type.emphasized.bodyMedium.size : M3Tokens.type.baseline.bodyMedium.size)
                                    font.weight: opt.isSelected ? M3Tokens.type.emphasized.bodyMedium.weight : M3Tokens.type.baseline.bodyMedium.weight
                                    elide: Text.ElideRight
                                }

                                MaterialSymbol {
                                    Layout.preferredWidth: M3Tokens.size.iconS
                                    text: opt.isSelected ? "check" : ""
                                    iconSize: M3Tokens.size.iconS
                                    color: M3Tokens.color.m3onSecondaryContainer
                                }
                            }
                        }

                        MouseArea {
                            id: optMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onPressed: mouse => optState.startRipple(mouse.x, mouse.y)
                            onReleased: optState.finishRipple()
                            onCanceled: optState.clearRipple()
                            onClicked: {
                                if (opt.modelData.kind === "inherit") {
                                    root.customEditorOpen = false;
                                    root.selected("");
                                } else if (opt.modelData.kind === "custom") {
                                    root.customEditorOpen = true;
                                    Qt.callLater(() => hexInput.focusInput());
                                } else {
                                    root.customEditorOpen = false;
                                    root.selected(opt.modelData.key);
                                }
                                colorPopup.close();
                            }
                        }
                    }
                }
            }
        }
    }
}
