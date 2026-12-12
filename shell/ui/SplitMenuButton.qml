import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import qs.commons
import qs.commons.i18n
import qs.ui

Item {
    id: root

    property var model: []
    // Kept untyped: pages bind both string-valued keys (edge, style) and
    // integer-valued ones (bar corner style). A `string` property coerced the
    // integer to "3", strict equality against the numeric model value failed,
    // and the button displayed the raw number instead of its label.
    property var currentValue: ""
    property int buttonHeight: 36
    property int minimumWidth: 112
    property int maximumWidth: 172
    // Caelestia SplitButton fallback: rendered when no model entry matches
    // currentValue (e.g. an unset default application).
    property string fallbackText: ""
    property int menuMinimumWidth: 190
    property int menuMaximumWidth: 260
    property string leadingIcon: ""
    property var inputRegionService: null
    property bool searchable: false
    property string searchPlaceholder: ""
    property string _searchQuery: ""
    readonly property int gap: 2
    readonly property int menuMargin: 12
    readonly property int menuPadding: 8
    readonly property int menuVerticalGap: 6
    readonly property int leadingLeftPadding: 10
    readonly property int leadingRightPadding: 8
    readonly property int trailingWidth: 34
    property color buttonColor: Appearance.colors.colPrimary
    property color buttonHoverColor: Appearance.colors.colPrimaryHover
    property color buttonPressedColor: Appearance.colors.colPrimaryActive
    property color buttonTextColor: Appearance.colors.colOnPrimary
    property color menuSurfaceColor: Appearance.m3colors.m3surfaceContainerHighest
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
    readonly property real searchHeaderHeight: root.searchable ? 46 : 0
    readonly property real menuPreferredWidth: Math.min(root.searchable ? Math.max(menuMaximumWidth, 300) : menuMaximumWidth,
                                                        Math.max(root.searchable ? 260 : menuMinimumWidth,
                                                                 menuLabelMetrics.advanceWidth + 64))
    readonly property real menuPreferredHeight: {
        const rowsHeight = Math.max(root.searchable ? 48 : 0, root.filteredModel.length * 48);
        return Math.max(menuPadding * 2 + searchHeaderHeight, rowsHeight + searchHeaderHeight + menuPadding * 2);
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
        const maxAvailable = Math.max(availableBelow, availableAbove, 96);
        const targetCap = root.searchable && availableBelow < 220 && availableAbove > availableBelow
                          ? maxAvailable : Math.max(96, availableBelow);
        const nextHeight = Math.min(root.menuPreferredHeight, targetCap);
        const maxY = Math.max(minY, parentItem.height - root.menuMargin - nextHeight);
        root.popupX = root.clamp(origin.x, minX, maxX);
        if (root.searchable && availableBelow < 220 && availableAbove > availableBelow)
            root.popupY = root.clamp(aboveTop - nextHeight, minY, maxY);
        else
            root.popupY = root.clamp(below, minY, maxY);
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

    implicitWidth: Math.min(maximumWidth, Math.max(minimumWidth, labelMetrics.advanceWidth
                                                   + leadingLeftPadding + leadingRightPadding + (leadingIcon
                                                                                                 !== "" ? 24 :
                                                                                                          0) + gap
                                                   + trailingWidth))
    implicitHeight: buttonHeight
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

        font.family: Fonts.ui
        font.pixelSize: NexusStyle.font.bodySmall
        font.weight: Font.Medium
        text: root.currentLabelText
    }

    TextMetrics {
        id: menuLabelMetrics

        font.family: Fonts.ui
        font.pixelSize: NexusStyle.font.bodyMedium
        font.weight: Font.Normal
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
            if (!root.Window.window.visible)
                root.closeMenu();
            else if (root.menuVisible)
                root.updatePopupGeometry();
        }

        target: root.Window.window
    }

    RowLayout {
        anchors.fill: parent
        spacing: root.gap

        Item {
            id: leadingButton

            property bool pressed: leadingMouse.pressed
            property bool hovered: leadingMouse.containsMouse
            property real innerRadius: (pressed || hovered || root.menuVisible)
                                       ? Appearance.rounding.small : Appearance.rounding.extraSmall
            property color fillColor: pressed ? root.buttonPressedColor : hovered ? root.buttonHoverColor :
                                                                                    root.buttonColor

            Layout.fillWidth: true
            Layout.fillHeight: true

            Rectangle {
                anchors.fill: parent
                topLeftRadius: root.buttonHeight / 2
                bottomLeftRadius: root.buttonHeight / 2
                topRightRadius: leadingButton.innerRadius
                bottomRightRadius: leadingButton.innerRadius
                color: leadingButton.fillColor

                Behavior on topRightRadius {
                    NumberAnimation {
                        duration: Appearance.animation.elementMoveFast.duration
                        easing.type: Appearance.animation.elementMoveFast.type
                        easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
                    }
                }

                Behavior on bottomRightRadius {
                    NumberAnimation {
                        duration: Appearance.animation.elementMoveFast.duration
                        easing.type: Appearance.animation.elementMoveFast.type
                        easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
                    }
                }

                Behavior on color {
                    ColorAnimation {
                        duration: Appearance.animation.expressiveEffects.duration
                        easing.type: Appearance.animation.expressiveEffects.type
                        easing.bezierCurve: Appearance.animation.expressiveEffects.bezierCurve
                    }
                }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: root.leadingLeftPadding
                anchors.rightMargin: root.leadingRightPadding
                spacing: 6

                MaterialSymbol {
                    Layout.preferredWidth: 18
                    Layout.preferredHeight: 18
                    text: root.leadingIcon
                    iconSize: 18
                    fill: 1
                    color: root.buttonTextColor
                    visible: root.leadingIcon !== ""
                }

                StyledText {
                    Layout.fillWidth: true
                    text: root.currentLabelText
                    color: root.buttonTextColor
                    font.family: Fonts.ui
                    font.pixelSize: NexusStyle.font.bodySmall
                    font.weight: Font.Medium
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
                onClicked: root.toggleMenu()
            }
        }

        Item {
            id: trailingButton

            property bool pressed: trailingMouse.pressed
            property bool hovered: trailingMouse.containsMouse
            property real innerRadius: root.menuVisible ? (root.buttonHeight / 2) : (pressed || hovered
                                                                                         ? Appearance.rounding.small :
                                                                                           Appearance.rounding.extraSmall)
            property color fillColor: pressed ? root.buttonPressedColor : hovered ? root.buttonHoverColor :
                                                                                    root.buttonColor

            Layout.preferredWidth: root.trailingWidth
            Layout.fillHeight: true

            Rectangle {
                anchors.fill: parent
                topLeftRadius: trailingButton.innerRadius
                bottomLeftRadius: trailingButton.innerRadius
                topRightRadius: root.buttonHeight / 2
                bottomRightRadius: root.buttonHeight / 2
                color: trailingButton.fillColor

                Behavior on topLeftRadius {
                    NumberAnimation {
                        duration: Appearance.animation.elementMoveFast.duration
                        easing.type: Appearance.animation.elementMoveFast.type
                        easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
                    }
                }

                Behavior on bottomLeftRadius {
                    NumberAnimation {
                        duration: Appearance.animation.elementMoveFast.duration
                        easing.type: Appearance.animation.elementMoveFast.type
                        easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
                    }
                }

                Behavior on color {
                    ColorAnimation {
                        duration: Appearance.animation.expressiveEffects.duration
                        easing.type: Appearance.animation.expressiveEffects.type
                        easing.bezierCurve: Appearance.animation.expressiveEffects.bezierCurve
                    }
                }
            }

            MaterialSymbol {
                id: arrowIcon

                anchors.centerIn: parent
                text: "expand_more"
                iconSize: 20
                color: root.buttonTextColor
                rotation: root.menuVisible ? 180 : 0

                Behavior on rotation {
                    NumberAnimation {
                        duration: Appearance.animation.expressiveEffects.duration
                        easing.type: Appearance.animation.expressiveEffects.type
                        easing.bezierCurve: Appearance.animation.expressiveEffects.bezierCurve
                    }
                }
            }

            MouseArea {
                id: trailingMouse

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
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
                    Qt.callLater(() => { root._menuActive = false; });
                }

                background: Rectangle {
                    radius: Appearance.rounding.small
                    color: root.menuSurfaceColor
                    border.width: 1
                    border.color: Appearance.m3colors.m3outlineVariant
                }

                contentItem: ColumnLayout {
                    spacing: root.searchable ? 6 : 0

                    Loader {
                        id: searchInputLoader

                        active: root.searchable
                        visible: active
                        Layout.fillWidth: true
                        Layout.preferredHeight: active ? 40 : 0
                        sourceComponent: Rectangle {
                            function focusInput() {
                                searchField.forceActiveFocus();
                            }

                            radius: NexusStyle.rounding.full
                            color: Appearance.m3colors.m3surfaceContainerLow
                            border.width: searchField.activeFocus ? 1 : 0
                            border.color: Appearance.m3colors.m3primary

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 6
                                spacing: 6

                                MaterialSymbol {
                                    text: "search"
                                    iconSize: 18
                                    color: Appearance.m3colors.m3onSurfaceVariant
                                }

                                TextField {
                                    id: searchField

                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    text: root._searchQuery
                                    placeholderText: root.searchPlaceholder || I18n.tr("Search")
                                    placeholderTextColor: Appearance.m3colors.m3onSurfaceVariant
                                    color: Appearance.m3colors.m3onSurface
                                    selectionColor: Appearance.applyAlpha(Appearance.m3colors.m3primary, 0.4)
                                    selectedTextColor: color
                                    verticalAlignment: TextInput.AlignVCenter
                                    selectByMouse: true
                                    renderType: Fonts.renderType
                                    font.family: Fonts.ui
                                    font.pixelSize: NexusStyle.font.bodyMedium
                                    font.hintingPreference: Fonts.hintingPreference
                                    background: null
                                    onTextChanged: {
                                        if (root._searchQuery !== text) {
                                            root._searchQuery = text;
                                            Qt.callLater(root.updatePopupGeometry);
                                        }
                                    }
                                    Keys.onEscapePressed: optionsPopup.close()
                                }

                                IconButton {
                                    visible: searchField.text.length > 0
                                    controlSize: 28
                                    iconSize: 16
                                    iconName: "clear"
                                    accessibleName: I18n.tr("Clear")
                                    showTooltip: false
                                    onClicked: {
                                        searchField.clear();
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
                            spacing: 0
                            boundsBehavior: Flickable.StopAtBounds
                            model: root.filteredModel
                            interactive: contentHeight > height
                            animateAppearance: false
                            animateMovement: false
                            showVerticalScrollBar: root.menuPreferredHeight > optionsPopup.height

                            delegate: Item {
                                id: option

                                required property var modelData
                                property bool selected: String(root.currentValue) === String(modelData.value)
                                property bool pressed: optionMouse.pressed
                                property bool hovered: optionMouse.containsMouse
                                property color itemColor: selected ? Appearance.m3colors.m3secondaryContainer : pressed
                                                                     ? Appearance.mix(root.menuSurfaceColor,
                                                                                      Appearance.m3colors.m3onSurface, 0.82) :
                                                                       hovered ? Appearance.mix(root.menuSurfaceColor,
                                                                                                Appearance.m3colors.m3onSurface,
                                                                                                0.92) : root.menuSurfaceColor

                                width: ListView.view.width
                                height: 48

                                Rectangle {
                                    anchors.fill: parent
                                    radius: Appearance.rounding.extraSmall
                                    color: option.itemColor

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 12
                                        spacing: 12

                                        MaterialSymbol {
                                            Layout.preferredWidth: 24
                                            Layout.preferredHeight: 24
                                            text: option.selected ? "check" : ""
                                            iconSize: 20
                                            color: Appearance.m3colors.m3onSecondaryContainer
                                        }

                                        StyledText {
                                            Layout.fillWidth: true
                                            text: option.modelData.label
                                            color: option.selected ? Appearance.m3colors.m3onSecondaryContainer :
                                                                     Appearance.m3colors.m3onSurface
                                            font.family: Fonts.ui
                                            font.pixelSize: NexusStyle.font.bodyMedium
                                            font.weight: option.selected ? Font.Medium : Font.Normal
                                            elide: Text.ElideRight
                                            verticalAlignment: Text.AlignVCenter
                                        }
                                    }

                                    Behavior on color {
                                        ColorAnimation {
                                            duration: Appearance.animation.expressiveEffects.duration
                                            easing.type: Appearance.animation.expressiveEffects.type
                                            easing.bezierCurve: Appearance.animation.expressiveEffects.bezierCurve
                                        }
                                    }
                                }

                                MouseArea {
                                    id: optionMouse

                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.valueSelected(option.modelData.value);
                                        optionsPopup.close();
                                    }
                                }
                            }
                        }

                        StyledText {
                            anchors.centerIn: parent
                            width: parent.width - 24
                            visible: root.searchable && root.filteredModel.length === 0
                            text: I18n.tr("No matching results")
                            color: Appearance.m3colors.m3onSurfaceVariant
                            font.family: Fonts.ui
                            font.pixelSize: NexusStyle.font.bodySmall
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }
}
