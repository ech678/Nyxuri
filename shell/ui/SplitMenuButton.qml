pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.containers

// M3 Expressive tonal split menu button for settings rows:
// rests in secondaryContainer / onSecondaryContainer (avoiding multiple
// competing primary filled buttons on one page), morphs inner corners on
// press/open, rotates chevron with Standard scheme, and wraps the dropdown
// menu in surfaceContainerHigh with optional live filtering.
Item {
    id: root

    property var model: []
    property var currentValue: ""
    property int buttonHeight: M3Tokens.dp(40)
    property int minimumWidth: M3Tokens.dp(112)
    property int maximumWidth: M3Tokens.dp(200)
    property string fallbackText: ""
    property int menuMinimumWidth: M3Tokens.dp(200)
    property int menuMaximumWidth: M3Tokens.dp(280)
    property string leadingIcon: ""
    property var inputRegionService: null
    property bool searchable: false
    property string searchPlaceholder: ""
    property string _searchQuery: ""
    readonly property int gap: M3Tokens.dp(2)
    readonly property int menuMargin: M3Tokens.padding.medium
    readonly property int menuPadding: M3Tokens.padding.small
    readonly property real menuListSpacer: M3Tokens.dp(16)
    readonly property real menuListMaskRadius: M3Tokens.innerRadius(M3Tokens.shape.large, root.menuPadding)
    readonly property int menuVerticalGap: M3Tokens.dp(6)
    readonly property int leadingLeftPadding: M3Tokens.padding.medium
    readonly property int leadingRightPadding: M3Tokens.padding.small
    readonly property int trailingWidth: M3Tokens.dp(36)
    property color buttonColor: M3Tokens.color.m3secondaryContainer
    property color buttonTextColor: M3Tokens.color.m3onSecondaryContainer
    property color menuSurfaceColor: M3Tokens.color.m3surfaceContainerHigh
    property real popupX: 0
    property real popupY: 0
    property real popupHeight: menuPreferredHeight
    readonly property Item popupParentItem: root.Window.window ? root.Window.window.contentItem : null
    property var registeredPopupWindow: null
    property var registeredPopupContent: null
    property bool _menuActive: false
    readonly property bool menuVisible: optionsPopupLoader.item ? optionsPopupLoader.item.visible : false
    property string _cachedLongestLabel: ""
    property var _cachedLongestModel: null
    property int _cachedLongestCount: -1
    readonly property string currentLabelText: root.resolveLabel(root.currentValue) || root.fallbackText
    readonly property var filteredModel: {
        const list = Array.isArray(root.model) ? root.model : [];
        if (!root.searchable)
            return list;
        const q = String(root._searchQuery || "").trim().toLowerCase();
        if (q === "")
            return list;
        return list.filter(entry => {
            if (!entry)
                return false;
            const label = String(entry.label !== undefined ? entry.label : "").toLowerCase();
            const val = String(entry.value !== undefined ? entry.value : "").toLowerCase();
            return label.indexOf(q) !== -1 || val.indexOf(q) !== -1;
        });
    }
    readonly property real searchHeaderHeight: root.searchable ? M3Tokens.dp(48) : 0
    readonly property real rowItemHeight: M3Tokens.dp(48)
    readonly property real menuPreferredWidth: Math.min(
        root.searchable ? Math.max(root.menuMaximumWidth, M3Tokens.dp(320)) : root.menuMaximumWidth,
        Math.max(root.searchable ? M3Tokens.dp(260) : root.menuMinimumWidth, menuLabelMetrics.advanceWidth + M3Tokens.dp(68))
    )
    readonly property real menuPreferredHeight: {
        const rowsHeight = Math.max(root.searchable ? root.rowItemHeight : 0, root.filteredModel.length * root.rowItemHeight);
        const spacer = root.filteredModel.length > 0 ? root.menuListSpacer : 0;
        return Math.max(root.menuPadding * 2 + root.searchHeaderHeight, rowsHeight + root.searchHeaderHeight + root.menuPadding * 2 + spacer);
    }

    signal valueSelected(string value)

    function labelFor(value) {
        for (let i = 0; i < model.length; i += 1) {
            if (String(model[i].value) === String(value))
                return model[i].label;
        }
        return String(value);
    }

    function resolveLabel(value) {
        return root.labelFor(value);
    }

    function longestLabel() {
        let longest = "";
        for (let i = 0; i < model.length; i += 1) {
            const label = model[i].label || model[i].value || "";
            if (String(label).length > longest.length)
                longest = String(label);
        }
        return longest;
    }

    function ensureLongestLabel() {
        const len = model ? model.length : 0;
        if (root._cachedLongestModel === model && root._cachedLongestCount === len)
            return;
        root._cachedLongestModel = model;
        root._cachedLongestCount = len;
        root._cachedLongestLabel = root.longestLabel();
    }

    function clamp(value, minValue, maxValue) {
        return Math.max(minValue, Math.min(value, maxValue));
    }

    function updatePopupGeometry() {
        const parentItem = root.popupParentItem;
        if (!parentItem || root.width <= 0 || root.height <= 0)
            return false;

        const origin = root.mapToItem(parentItem, root.width - root.menuPreferredWidth, 0);
        const minX = root.menuMargin;
        const maxX = Math.max(minX, parentItem.width - root.menuMargin - root.menuPreferredWidth);
        const below = root.mapToItem(parentItem, 0, root.height + root.menuVerticalGap).y;
        const minY = root.menuMargin;
        const availableBelow = parentItem.height - root.menuMargin - below;
        const aboveTop = root.mapToItem(parentItem, 0, -root.menuVerticalGap).y;
        const availableAbove = aboveTop - root.menuMargin;
        const maxAvailable = Math.max(availableBelow, availableAbove, M3Tokens.dp(96));
        const flipAbove = availableBelow < M3Tokens.dp(220) && availableAbove > availableBelow;
        const targetCap = flipAbove ? maxAvailable : Math.max(M3Tokens.dp(96), availableBelow);
        const nextHeight = Math.min(root.menuPreferredHeight, targetCap);
        const maxY = Math.max(minY, parentItem.height - root.menuMargin - nextHeight);
        root.popupX = root.clamp(origin.x, minX, maxX);
        root.popupY = flipAbove ? root.clamp(aboveTop - nextHeight, minY, maxY) : root.clamp(below, minY, maxY);
        root.popupHeight = nextHeight;
        return true;
    }

    function openMenu() {
        root.ensureLongestLabel();
        root._menuActive = true;
        const popup = optionsPopupLoader.item;
        if (popup && !popup.visible && root.updatePopupGeometry()) {
            popup.open();
            Qt.callLater(root.updatePopupGeometry);
        }
    }

    function closeMenu() {
        if (optionsPopupLoader.item)
            optionsPopupLoader.item.close();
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
        const content = optionsPopupLoader.item ? optionsPopupLoader.item.contentItem : root.registeredPopupContent;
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

    implicitWidth: Math.min(
        root.maximumWidth,
        Math.max(root.minimumWidth, labelMetrics.advanceWidth + root.leadingLeftPadding + root.leadingRightPadding + (root.leadingIcon !== "" ? M3Tokens.dp(24) : 0) + root.gap + root.trailingWidth)
    )
    implicitHeight: root.buttonHeight
    Component.onDestruction: root.updateWindowInputRegion(false)
    onModelChanged: {
        root._cachedLongestModel = null;
        root._cachedLongestCount = -1;
        if (root._menuActive)
            root.ensureLongestLabel();
    }
    onXChanged: {
        if (root.menuVisible)
            root.updatePopupGeometry();
    }
    onYChanged: {
        if (root.menuVisible)
            root.updatePopupGeometry();
    }
    onWidthChanged: {
        if (root.menuVisible)
            root.updatePopupGeometry();
    }
    onHeightChanged: {
        if (root.menuVisible)
            root.updatePopupGeometry();
    }

    TextMetrics {
        id: labelMetrics

        font.family: M3Tokens.font.ui
        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelLarge.size)
        font.weight: M3Tokens.type.baseline.labelLarge.weight
        text: root.currentLabelText
    }

    TextMetrics {
        id: menuLabelMetrics

        font.family: M3Tokens.font.ui
        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
        font.weight: M3Tokens.type.baseline.bodyMedium.weight
        text: root._cachedLongestLabel
    }

    Connections {
        function onWidthChanged() {
            if (root.menuVisible)
                root.updatePopupGeometry();
        }

        function onHeightChanged() {
            if (root.menuVisible)
                root.updatePopupGeometry();
        }

        function onVisibleChanged() {
            if (!root.Window.window || !root.Window.window.visible)
                root.closeMenu();
            else if (root.menuVisible)
                root.updatePopupGeometry();
        }

        target: root.Window.window
    }

    RowLayout {
        anchors.fill: parent
        spacing: root.gap

        M3.Surface {
            id: leadingButton

            readonly property bool pressed: leadingMouse.pressed
            readonly property bool hovered: leadingMouse.containsMouse
            readonly property real innerCorner: (pressed || root.menuVisible) ? M3Tokens.shape.small : M3Tokens.shape.extraSmall

            Layout.fillWidth: true
            Layout.fillHeight: true
            surfaceColor: root.buttonColor
            radiusAnimSpeed: M3Motion.fast
            topLeftRadius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
            bottomLeftRadius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
            topRightRadius: innerCorner
            bottomRightRadius: innerCorner

            Behavior on topRightRadius {
                enabled: leadingButton._ready && leadingButton.animateRadius && M3Motion.enabled
                M3.SpatialAnim {
                    speed: leadingButton.radiusAnimSpeed
                }
            }
            Behavior on bottomRightRadius {
                enabled: leadingButton._ready && leadingButton.animateRadius && M3Motion.enabled
                M3.SpatialAnim {
                    speed: leadingButton.radiusAnimSpeed
                }
            }

            M3.StateLayer {
                id: leadingState
                anchors.fill: parent
                color: root.buttonTextColor
                hovered: leadingButton.hovered
                pressed: leadingButton.pressed
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: root.leadingLeftPadding
                anchors.rightMargin: root.leadingRightPadding
                spacing: M3Tokens.dp(6)

                MaterialSymbol {
                    Layout.preferredWidth: M3Tokens.size.iconXS
                    Layout.preferredHeight: M3Tokens.size.iconXS
                    text: root.leadingIcon
                    iconSize: M3Tokens.size.iconXS
                    fill: 1
                    color: root.buttonTextColor
                    visible: root.leadingIcon !== ""
                }

                StyledText {
                    Layout.fillWidth: true
                    text: root.currentLabelText
                    color: root.buttonTextColor
                    font.family: M3Tokens.font.ui
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelLarge.size)
                    font.weight: M3Tokens.type.baseline.labelLarge.weight
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }

            MouseArea {
                id: leadingMouse

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPressed: mouse => leadingState.startRipple(mouse.x, mouse.y)
                onReleased: leadingState.finishRipple()
                onCanceled: leadingState.clearRipple()
                onClicked: root.toggleMenu()
            }
        }

        M3.Surface {
            id: trailingButton

            readonly property bool pressed: trailingMouse.pressed
            readonly property bool hovered: trailingMouse.containsMouse
            readonly property real innerCorner: root.menuVisible
                ? M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
                : (pressed ? M3Tokens.shape.small : M3Tokens.shape.extraSmall)

            Layout.preferredWidth: root.trailingWidth
            Layout.fillHeight: true
            surfaceColor: root.buttonColor
            radiusAnimSpeed: M3Motion.fast
            topLeftRadius: innerCorner
            bottomLeftRadius: innerCorner
            topRightRadius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
            bottomRightRadius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)

            Behavior on topLeftRadius {
                enabled: trailingButton._ready && trailingButton.animateRadius && M3Motion.enabled
                M3.SpatialAnim {
                    speed: trailingButton.radiusAnimSpeed
                }
            }
            Behavior on bottomLeftRadius {
                enabled: trailingButton._ready && trailingButton.animateRadius && M3Motion.enabled
                M3.SpatialAnim {
                    speed: trailingButton.radiusAnimSpeed
                }
            }

            M3.StateLayer {
                id: trailingState
                anchors.fill: parent
                color: root.buttonTextColor
                hovered: trailingButton.hovered
                pressed: trailingButton.pressed
            }

            MaterialSymbol {
                id: arrowIcon

                anchors.centerIn: parent
                text: "expand_more"
                iconSize: M3Tokens.size.iconS
                color: root.buttonTextColor
                rotation: root.menuVisible ? 180 : 0

                Behavior on rotation {
                    M3.SpatialAnim {
                        schemeOverride: "standard"
                        speed: M3Motion.fast
                    }
                }
            }

            MouseArea {
                id: trailingMouse

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPressed: mouse => trailingState.startRipple(mouse.x, mouse.y)
                onReleased: trailingState.finishRipple()
                onCanceled: trailingState.clearRipple()
                onClicked: root.toggleMenu()
            }
        }
    }

    Loader {
        id: optionsPopupLoader

        active: root._menuActive
        sourceComponent: Component {
            Popup {
                id: optionsPopup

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
                onAboutToShow: {
                    root._searchQuery = "";
                    root.updatePopupGeometry();
                }
                onOpened: {
                    Qt.callLater(root.updatePopupGeometry);
                    if (root.searchable && searchInputLoader.item)
                        Qt.callLater(() => searchInputLoader.item.focusInput());
                }
                onVisibleChanged: root.updateWindowInputRegion(visible)
                onClosed: {
                    root._searchQuery = "";
                    root.updateWindowInputRegion(false);
                    Qt.callLater(() => {
                        root._menuActive = false;
                    });
                }

                background: M3.Surface {
                    surfaceColor: root.menuSurfaceColor
                    radius: M3Tokens.shape.large
                    animateRadius: false
                }

                contentItem: ColumnLayout {
                    spacing: root.searchable ? M3Tokens.spacing.extraSmall : 0

                    Loader {
                        id: searchInputLoader

                        active: root.searchable
                        visible: active
                        Layout.fillWidth: true
                        Layout.preferredHeight: active ? M3Tokens.dp(42) : 0
                        sourceComponent: M3.Surface {
                            function focusInput() {
                                searchField.forceActiveFocus();
                            }

                            surfaceColor: M3Tokens.color.m3surfaceContainerLowest
                            radius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
                            border.width: searchField.activeFocus ? M3Tokens.dp(1) : 0
                            border.color: M3Tokens.color.m3primary

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: M3Tokens.padding.medium
                                anchors.rightMargin: M3Tokens.padding.extraSmall
                                spacing: M3Tokens.spacing.small

                                MaterialSymbol {
                                    text: "search"
                                    iconSize: M3Tokens.size.iconXS
                                    color: M3Tokens.color.m3onSurfaceVariant
                                }

                                TextInput {
                                    id: searchField

                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    text: root._searchQuery
                                    color: M3Tokens.color.m3onSurface
                                    selectionColor: Qt.alpha(M3Tokens.color.m3primary, 0.3)
                                    selectedTextColor: color
                                    verticalAlignment: TextInput.AlignVCenter
                                    selectByMouse: true
                                    clip: true
                                    font.family: M3Tokens.font.ui
                                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                                    font.hintingPreference: M3Tokens.font.hintingPreference
                                    onTextChanged: {
                                        if (root._searchQuery !== text) {
                                            root._searchQuery = text;
                                            Qt.callLater(root.updatePopupGeometry);
                                        }
                                    }
                                    Keys.onEscapePressed: optionsPopup.close()

                                    M3.Label {
                                        anchors.fill: parent
                                        verticalAlignment: Text.AlignVCenter
                                        visible: searchField.text.length === 0
                                        role: "bodyMedium"
                                        text: root.searchPlaceholder || I18n.tr("Search")
                                        color: M3Tokens.color.m3onSurfaceVariant
                                        elide: Text.ElideRight
                                    }
                                }

                                M3.IconButton {
                                    visible: searchField.text.length > 0
                                    size: "xs"
                                    variant: "standard"
                                    icon: "close"
                                    accessibleName: I18n.tr("Clear")
                                    onClicked: {
                                        searchField.text = "";
                                        searchField.forceActiveFocus();
                                    }
                                }
                            }
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        StyledListView {
                            id: menuList

                            anchors.fill: parent
                            clip: true
                            readonly property real maskRadius: Math.min(root.menuListMaskRadius, width / 2, height / 2)
                            layer.enabled: visible && width > 0 && height > 0
                            layer.effect: OpacityMask {
                                maskSource: Rectangle {
                                    width: menuList.width
                                    height: menuList.height
                                    color: "white"
                                    antialiasing: true
                                    topLeftRadius: menuList.maskRadius
                                    topRightRadius: menuList.maskRadius
                                    bottomLeftRadius: menuList.maskRadius
                                    bottomRightRadius: menuList.maskRadius
                                }
                            }
                            footer: Item {
                                width: menuList.width
                                height: root.filteredModel.length > 0 ? root.menuListSpacer : 0
                            }
                            spacing: M3Tokens.dp(2)
                            boundsBehavior: Flickable.StopAtBounds
                            model: root.filteredModel
                            interactive: contentHeight > height
                            animateAppearance: false
                            animateMovement: false
                            showVerticalScrollBar: root.menuPreferredHeight > optionsPopup.height

                            delegate: Item {
                                id: option

                                required property var modelData
                                readonly property bool selected: String(root.currentValue) === String(modelData.value)

                                width: ListView.view.width
                                height: root.rowItemHeight

                                M3.Surface {
                                    anchors.fill: parent
                                    radius: root.menuListMaskRadius
                                    surfaceColor: option.selected ? M3Tokens.color.m3secondaryContainer : "transparent"
                                    animateRadius: false

                                    M3.StateLayer {
                                        id: optionState
                                        anchors.fill: parent
                                        color: option.selected ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
                                        hovered: optionMouse.containsMouse
                                        pressed: optionMouse.pressed
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: M3Tokens.padding.medium
                                        anchors.rightMargin: M3Tokens.padding.medium
                                        spacing: M3Tokens.spacing.medium

                                        MaterialSymbol {
                                            Layout.preferredWidth: M3Tokens.size.iconS
                                            Layout.preferredHeight: M3Tokens.size.iconS
                                            text: option.selected ? "check" : ""
                                            iconSize: M3Tokens.size.iconS
                                            color: M3Tokens.color.m3onSecondaryContainer
                                        }

                                        StyledText {
                                            Layout.fillWidth: true
                                            text: option.modelData.label
                                            color: option.selected ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
                                            font.family: M3Tokens.font.ui
                                            font.pixelSize: M3Tokens.scaledSize(option.selected ? M3Tokens.type.emphasized.bodyMedium.size : M3Tokens.type.baseline.bodyMedium.size)
                                            font.weight: option.selected ? M3Tokens.type.emphasized.bodyMedium.weight : M3Tokens.type.baseline.bodyMedium.weight
                                            elide: Text.ElideRight
                                            verticalAlignment: Text.AlignVCenter
                                        }
                                    }
                                }

                                MouseArea {
                                    id: optionMouse

                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onPressed: mouse => optionState.startRipple(mouse.x, mouse.y)
                                    onReleased: optionState.finishRipple()
                                    onCanceled: optionState.clearRipple()
                                    onClicked: {
                                        root.valueSelected(option.modelData.value);
                                        optionsPopup.close();
                                    }
                                }
                            }
                        }

                        StyledText {
                            anchors.centerIn: parent
                            width: parent.width - M3Tokens.padding.large * 2
                            visible: root.searchable && root.filteredModel.length === 0
                            text: I18n.tr("No matching results")
                            color: M3Tokens.color.m3onSurfaceVariant
                            font.family: M3Tokens.font.ui
                            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }
}
