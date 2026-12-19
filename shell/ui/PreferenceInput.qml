import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.ui

// M3 Expressive text input row: bodyLarge label + bodySmall supporting text
// on the left, canonical pure-QML M3TextField on the right. Unflushed valid
// edits flush on Enter, focus loss, and destruction.
ConnectedRect {
    id: root

    property alias label: titleLabel.text
    property string subtext: ""
    property string value: ""
    property string placeholderText: ""
    property string errorText: ""
    property int maximumLength: 0
    property var validate
    property bool emptyIsValid: true
    property bool smallField: false
    property real fieldWidth: M3Tokens.dp(240)
    property real smallFieldWidth: M3Tokens.dp(104)
    readonly property alias field: input.inputItem
    readonly property bool valid: !validate || (!input.text && emptyIsValid) || (validate instanceof RegExp ? validate.test(input.text) : !!validate(input.text))

    property bool isError: false
    property bool modified: false
    property string resetTooltip: ""
    property bool _wasFocused: false

    signal valueEdited(string value)
    signal editingFinished(string value)
    signal resetRequested

    function clear(): void {
        input.clear();
    }

    function _commitInput(): void {
        if (!root.valid) {
            root.isError = true;
            return;
        }
        root.isError = false;
        root.editingFinished(input.text);
    }

    Layout.fillWidth: true
    implicitHeight: Math.max(column.implicitHeight, input.implicitHeight) + M3Tokens.padding.medium * 2

    Component.onDestruction: {
        if (root.value !== input.text && root.valid)
            root.editingFinished(input.text);
    }

    Connections {
        target: input.inputItem
        function onActiveFocusChanged() {
            const nowFocused = input.inputItem.activeFocus;
            if (root._wasFocused && !nowFocused)
                root._commitInput();
            root._wasFocused = nowFocused;
        }
    }

    RowLayout {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: M3Tokens.padding.largeIncreased
        anchors.rightMargin: M3Tokens.padding.largeIncreased
        spacing: M3Tokens.spacing.small

        ColumnLayout {
            id: column

            Layout.fillWidth: true
            spacing: 0

            StyledText {
                id: titleLabel

                Layout.fillWidth: true
                color: M3Tokens.color.m3onSurface
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                font.weight: M3Tokens.type.baseline.bodyMedium.weight
                elide: Text.ElideRight
            }

            StyledText {
                Layout.fillWidth: true
                visible: root.subtext.length > 0 || (root.isError && root.errorText.length > 0)
                text: root.isError && root.errorText.length > 0 ? root.errorText : root.subtext
                color: root.isError && root.errorText.length > 0 ? M3Tokens.color.m3error : M3Tokens.color.m3onSurfaceVariant
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                font.weight: M3Tokens.type.baseline.labelSmall.weight
                elide: Text.ElideRight
            }
        }

        Loader {
            active: root.modified
            visible: active
            Layout.alignment: Qt.AlignVCenter
            sourceComponent: M3IconButton {
                id: resetBtn

                size: "xs"
                variant: "standard"
                icon: "restart_alt"
                accessibleName: root.resetTooltip.length > 0 ? root.resetTooltip : I18n.tr("Reset to default")
                onClicked: root.resetRequested()

                PopupToolTip {
                    extraVisibleCondition: resetBtn.hovered
                    text: resetBtn.accessibleName
                }
            }
        }

        M3TextField {
            id: input

            Layout.preferredWidth: root.smallField ? root.smallFieldWidth : root.fieldWidth
            Layout.maximumWidth: Math.max(M3Tokens.dp(120), root.width * 0.5)
            Layout.alignment: Qt.AlignVCenter
            variant: "outlined"
            text: root.value
            placeholderText: root.placeholderText
            maxLength: root.maximumLength
            error: root.isError
            labelBackgroundColor: root.surfaceColor
            trailingIcon: input.text.length > 0 && root.enabled ? "close" : ""
            trailingClickable: true
            enabled: root.enabled
            onTrailingClicked: {
                input.clear();
                input.focusInput();
            }
            onTextEdited: edited => {
                if (root.isError)
                    root.isError = false;
                root.valueEdited(edited);
            }
            onAccepted: root._commitInput()
        }
    }
}
