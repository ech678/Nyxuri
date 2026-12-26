import QtQuick
import qs.commons
import qs.ui

// Material 3 Expressive canonical TextField (Filled / Outlined, floating label,
// leading/trailing icons, prefix/suffix, character counter, in-place error text).
// Pure QtQuick.TextInput — zero QtQuick.Controls or legacy dialects.
Item {
    id: root

    property string variant: "outlined"    // "filled" | "outlined"
    property string text: ""
    property string label: ""
    property string placeholderText: ""
    property string supportingText: ""
    property string errorText: ""
    property bool error: false
    property string prefixText: ""
    property string suffixText: ""
    property string leadingIcon: ""
    property string trailingIcon: ""
    property bool trailingClickable: false
    property int maxLength: 0
    property bool readOnly: false
    property int echoMode: TextInput.Normal
    property color labelBackgroundColor: M3Tokens.color.m3surfaceContainer
    property bool forceFocused: false
    property bool forceHovered: false

    readonly property bool isFilled: root.variant === "filled"
    readonly property bool focused: textInput.activeFocus || root.forceFocused
    readonly property bool hovered: hoverHandler.hovered || root.forceHovered
    readonly property bool labelFloated: root.label.length > 0 && (root.focused || root.text.length > 0 || root.prefixText.length > 0)
    readonly property bool hasLeadingIcon: root.leadingIcon.length > 0
    readonly property string effectiveTrailingIcon: root.trailingIcon.length > 0 ? root.trailingIcon : (root.error ? "error" : "")
    readonly property bool hasTrailingIcon: root.effectiveTrailingIcon.length > 0
    readonly property string footerMessage: (root.error && root.errorText.length > 0) ? root.errorText : root.supportingText
    readonly property bool hasFooter: root.footerMessage.length > 0 || root.maxLength > 0

    readonly property int containerHeight: M3Tokens.dp(56)
    readonly property int iconSize: M3Tokens.dp(24)
    readonly property int iconTextGap: M3Tokens.dp(16)
    readonly property int leftPad: M3Tokens.dp(root.hasLeadingIcon ? 12 : 16)
    readonly property int rightPad: M3Tokens.dp(root.hasTrailingIcon ? 12 : 16)
    readonly property real textStartX: root.leftPad + (root.hasLeadingIcon ? root.iconSize + root.iconTextGap : 0)
    readonly property real textEndMargin: root.rightPad + (root.hasTrailingIcon ? root.iconSize + root.iconTextGap : 0)

    readonly property color _containerColor: {
        if (!root.isFilled)
            return "transparent";
        return root.enabled
            ? M3Tokens.color.m3surfaceContainerHighest
            : Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledFieldContainer);
    }

    readonly property color _strokeColor: {
        if (!root.enabled)
            return Qt.alpha(M3Tokens.color.m3onSurface, root.isFilled ? M3Tokens.stateOpacity.disabledContent : M3Tokens.stateOpacity.disabledContainer);
        if (root.error)
            return M3Tokens.color.m3error;
        if (root.focused)
            return M3Tokens.color.m3primary;
        if (root.hovered)
            return M3Tokens.color.m3onSurface;
        return root.isFilled ? M3Tokens.color.m3onSurfaceVariant : M3Tokens.color.m3outline;
    }

    readonly property color _labelColor: {
        if (!root.enabled)
            return Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledContent);
        if (root.error)
            return M3Tokens.color.m3error;
        if (root.focused)
            return M3Tokens.color.m3primary;
        return M3Tokens.color.m3onSurfaceVariant;
    }

    readonly property color _inputColor: root.enabled
        ? M3Tokens.color.m3onSurface
        : Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledContent)

    readonly property color _iconColor: root.enabled
        ? M3Tokens.color.m3onSurfaceVariant
        : Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledContent)

    readonly property color _trailingColor: root.error && root.trailingIcon.length === 0
        ? (root.enabled ? M3Tokens.color.m3error : Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledContent))
        : root._iconColor

    readonly property color _footerColor: {
        if (!root.enabled)
            return Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledContent);
        return root.error ? M3Tokens.color.m3error : M3Tokens.color.m3onSurfaceVariant;
    }

    property bool _ready: false

    signal accepted()
    signal trailingClicked()
    signal textEdited(string editedText)

    readonly property alias inputItem: textInput

    function clear() {
        textInput.clear();
        root.text = "";
        root.textEdited("");
    }

    function focusInput() {
        textInput.forceActiveFocus();
    }

    onTextChanged: {
        if (textInput.text !== root.text)
            textInput.text = root.text;
    }

    implicitWidth: M3Tokens.dp(280)
    implicitHeight: root.containerHeight + (root.hasFooter ? M3Tokens.dp(4) + footerText.implicitHeight : 0)
    width: implicitWidth
    height: implicitHeight

    Component.onCompleted: {
        textInput.text = root.text;
        Qt.callLater(() => {
            if (root) root._ready = true;
        });
    }

    // Main field container
    M3Surface {
        id: fieldContainer

        anchors.left: parent.left
        anchors.right: parent.right
        y: 0
        height: root.containerHeight
        surfaceColor: root._containerColor
        animateRadius: false
        topLeftRadius: M3Tokens.shape.extraSmall
        topRightRadius: M3Tokens.shape.extraSmall
        bottomLeftRadius: root.isFilled ? 0 : M3Tokens.shape.extraSmall
        bottomRightRadius: root.isFilled ? 0 : M3Tokens.shape.extraSmall
        border.width: root.isFilled ? 0 : M3Tokens.dp(root.focused ? 2 : 1)
        border.color: root.isFilled ? "transparent" : root._strokeColor

        HoverHandler {
            id: hoverHandler
            enabled: root.enabled
        }

        // Filled hover state layer (no ripple)
        M3StateLayer {
            anchors.fill: parent
            visible: root.isFilled
            enabled: root.enabled
            rippleEnabled: false
            color: M3Tokens.color.m3onSurface
            hovered: root.hovered && !root.focused
            topLeftRadius: fieldContainer.topLeftRadius
            topRightRadius: fieldContainer.topRightRadius
            bottomLeftRadius: 0
            bottomRightRadius: 0
        }

        // Click anywhere in container to focus input
        MouseArea {
            anchors.fill: parent
            enabled: root.enabled
            cursorShape: Qt.IBeamCursor
            onClicked: textInput.forceActiveFocus()
        }

        // Filled bottom active indicator
        Rectangle {
            visible: root.isFilled
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: M3Tokens.dp(root.focused ? 2 : 1)
            color: root._strokeColor

            Behavior on color {
                enabled: root._ready && M3Motion.enabled
                M3ColorAnim {
                    speed: M3Motion.fast
                }
            }
        }

        // Leading icon
        MaterialSymbol {
            visible: root.hasLeadingIcon
            anchors.left: parent.left
            anchors.leftMargin: root.leftPad
            anchors.verticalCenter: parent.verticalCenter
            text: root.leadingIcon
            iconSize: root.iconSize
            color: root._iconColor
        }

        // Trailing icon (or automatic error icon)
        Item {
            id: trailingHost

            visible: root.hasTrailingIcon
            anchors.right: parent.right
            anchors.rightMargin: root.rightPad
            anchors.verticalCenter: parent.verticalCenter
            width: root.iconSize
            height: root.iconSize

            MaterialSymbol {
                anchors.centerIn: parent
                text: root.effectiveTrailingIcon
                iconSize: root.iconSize
                color: root._trailingColor
                fill: root.error && root.trailingIcon.length === 0 ? 1 : 0
            }

            MouseArea {
                anchors.fill: parent
                anchors.margins: -M3Tokens.dp(8)
                enabled: root.enabled && root.trailingClickable && root.trailingIcon.length > 0
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root.trailingClicked()
            }
        }

        // Input row (prefix + TextInput + suffix)
        Item {
            id: inputHost

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: root.textStartX
            anchors.rightMargin: root.textEndMargin
            y: root.isFilled && root.label.length > 0 ? M3Tokens.dp(26) : (parent.height - height) / 2
            height: M3Tokens.dp(24)

            Text {
                id: prefixItem

                visible: root.prefixText.length > 0 && (root.focused || root.text.length > 0)
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: root.prefixText
                color: M3Tokens.color.m3onSurfaceVariant
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyLarge.size)
                font.weight: M3Tokens.type.baseline.bodyLarge.weight
            }

            TextInput {
                id: textInput

                anchors.left: prefixItem.visible ? prefixItem.right : parent.left
                anchors.leftMargin: prefixItem.visible ? M3Tokens.dp(4) : 0
                anchors.right: suffixItem.visible ? suffixItem.left : parent.right
                anchors.rightMargin: suffixItem.visible ? M3Tokens.dp(4) : 0
                anchors.verticalCenter: parent.verticalCenter
                enabled: root.enabled
                readOnly: root.readOnly
                echoMode: root.echoMode
                maximumLength: root.maxLength > 0 ? root.maxLength : 32767
                color: root._inputColor
                selectionColor: Qt.alpha(M3Tokens.color.m3primary, 0.30)
                selectedTextColor: M3Tokens.color.m3onSurface
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyLarge.size)
                font.weight: M3Tokens.type.baseline.bodyLarge.weight
                font.letterSpacing: M3Tokens.type.baseline.bodyLarge.tracking
                clip: true
                selectByMouse: true

                Accessible.role: Accessible.EditableText
                Accessible.name: root.label

                onTextEdited: {
                    root.text = textInput.text;
                    root.textEdited(textInput.text);
                }
                onAccepted: root.accepted()
                Keys.onEscapePressed: event => {
                    textInput.focus = false;
                    event.accepted = true;
                }
            }

            Text {
                id: placeholderItem

                visible: textInput.text.length === 0 && root.placeholderText.length > 0 && (root.label.length === 0 || root.labelFloated)
                anchors.left: textInput.left
                anchors.right: textInput.right
                anchors.verticalCenter: parent.verticalCenter
                text: root.placeholderText
                color: root.enabled
                    ? M3Tokens.color.m3onSurfaceVariant
                    : Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledContent)
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyLarge.size)
                font.weight: M3Tokens.type.baseline.bodyLarge.weight
                elide: Text.ElideRight
            }

            Text {
                id: suffixItem

                visible: root.suffixText.length > 0 && (root.focused || root.text.length > 0)
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: root.suffixText
                color: M3Tokens.color.m3onSurfaceVariant
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyLarge.size)
                font.weight: M3Tokens.type.baseline.bodyLarge.weight
            }
        }

        // Floating label (with top-border notch pill for Outlined)
        Rectangle {
            id: labelMask

            visible: root.label.length > 0
            x: (!root.isFilled && root.labelFloated)
                ? (M3Tokens.dp(12))
                : (root.textStartX - M3Tokens.dp(4))
            y: root.labelFloated
                ? (root.isFilled ? M3Tokens.dp(6) : -height / 2)
                : (fieldContainer.height - height) / 2
            width: labelText.implicitWidth + M3Tokens.dp(8)
            height: labelText.implicitHeight
            color: (!root.isFilled && root.labelFloated) ? root.labelBackgroundColor : "transparent"

            Behavior on x {
                enabled: root._ready && M3Motion.enabled
                M3SpatialAnim {
                    speed: M3Motion.fast
                }
            }
            Behavior on y {
                enabled: root._ready && M3Motion.enabled
                M3SpatialAnim {
                    speed: M3Motion.fast
                }
            }

            Text {
                id: labelText

                anchors.centerIn: parent
                text: root.label
                color: root._labelColor
                font.pixelSize: M3Tokens.scaledSize(
                    root.labelFloated
                        ? M3Tokens.type.baseline.bodySmall.size
                        : M3Tokens.type.baseline.bodyLarge.size
                )
                font.weight: root.labelFloated
                    ? M3Tokens.type.baseline.bodySmall.weight
                    : M3Tokens.type.baseline.bodyLarge.weight
                font.letterSpacing: root.labelFloated
                    ? M3Tokens.type.baseline.bodySmall.tracking
                    : M3Tokens.type.baseline.bodyLarge.tracking
                maximumLineCount: 1

                Behavior on color {
                    enabled: root._ready && M3Motion.enabled
                    M3ColorAnim {
                        speed: M3Motion.fast
                    }
                }
            }
        }
    }

    // Supporting / error text + character counter (in-place replacement, zero layout jump)
    Item {
        id: footer

        visible: root.hasFooter
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: M3Tokens.dp(16)
        anchors.rightMargin: M3Tokens.dp(16)
        y: root.containerHeight + M3Tokens.dp(4)
        height: Math.max(footerText.implicitHeight, counterText.implicitHeight)

        Text {
            id: footerText

            anchors.left: parent.left
            anchors.right: counterText.visible ? counterText.left : parent.right
            anchors.rightMargin: counterText.visible ? M3Tokens.dp(16) : 0
            text: root.footerMessage
            color: root._footerColor
            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
            font.weight: M3Tokens.type.baseline.bodySmall.weight
            font.letterSpacing: M3Tokens.type.baseline.bodySmall.tracking
            elide: Text.ElideRight
        }

        Text {
            id: counterText

            visible: root.maxLength > 0
            anchors.right: parent.right
            text: root.text.length + "/" + root.maxLength
            color: root._footerColor
            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
            font.weight: M3Tokens.type.baseline.bodySmall.weight
            font.letterSpacing: M3Tokens.type.baseline.bodySmall.tracking
        }
    }
}
