import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.ui
import qs.ui.m3 as M3

// Pure-QML pill SearchBar (Caelestia Nexus SearchBar on M3Tokens):
// borderless full-pill capsule on surfaceContainerLowest, leading search glyph,
// TextInput with keyboard navigation forwarding, and lazy clear button shown
// only while text is non-empty.
M3.Surface {
    id: root

    property alias text: textInput.text
    property string placeholderText: ""
    readonly property alias inputFocused: textInput.activeFocus

    signal moveHighlight(int delta)
    signal acceptResult
    signal escapePressed

    function clear(): void {
        textInput.text = "";
    }

    function focusInput(): void {
        textInput.forceActiveFocus(Qt.MouseFocusReason);
    }

    implicitHeight: M3Tokens.dp(52)
    surfaceColor: M3Tokens.material.globalTranslucent
        ? Qt.alpha(M3Tokens.color.m3surfaceContainerLowest, 0.78)
        : M3Tokens.color.m3surfaceContainerLowest
    radius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
    animateRadius: false

    M3.StateLayer {
        id: stateLayer
        anchors.fill: parent
        color: M3Tokens.color.m3onSurface
        pressed: !textInput.activeFocus && tapHandler.pressed
        hovered: !textInput.activeFocus && hoverHandler.hovered
    }

    TapHandler {
        id: tapHandler
        onTapped: root.focusInput()
    }

    HoverHandler {
        id: hoverHandler
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: M3Tokens.padding.largeIncreased
        anchors.rightMargin: M3Tokens.padding.medium
        spacing: M3Tokens.spacing.medium

        MaterialSymbol {
            id: searchIcon

            iconSize: Math.round(M3Tokens.size.iconM * 0.9)
            text: "search"
            color: M3Tokens.color.m3onSurfaceVariant
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            TextInput {
                id: textInput

                anchors.fill: parent
                verticalAlignment: TextInput.AlignVCenter
                color: M3Tokens.color.m3onSurface
                selectionColor: Qt.alpha(M3Tokens.color.m3primary, 0.4)
                selectedTextColor: M3Tokens.color.m3onSurface
                selectByMouse: true
                clip: true
                renderType: Fonts.renderType
                font.family: Fonts.ui
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyLarge.size)
                font.weight: M3Tokens.type.baseline.bodyLarge.weight
                font.hintingPreference: Fonts.hintingPreference

                Accessible.role: Accessible.EditableText
                Accessible.name: root.placeholderText

                Keys.onDownPressed: event => {
                    root.moveHighlight(1);
                    event.accepted = true;
                }
                Keys.onUpPressed: event => {
                    root.moveHighlight(-1);
                    event.accepted = true;
                }
                Keys.onReturnPressed: event => {
                    root.acceptResult();
                    event.accepted = true;
                }
                Keys.onEnterPressed: event => {
                    root.acceptResult();
                    event.accepted = true;
                }
                Keys.onEscapePressed: event => {
                    root.escapePressed();
                    event.accepted = true;
                }
            }

            StyledText {
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                visible: textInput.text.length === 0 && root.placeholderText.length > 0
                text: root.placeholderText
                color: M3Tokens.color.m3onSurfaceVariant
                font.family: Fonts.ui
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyLarge.size)
                font.weight: M3Tokens.type.baseline.bodyLarge.weight
                elide: Text.ElideRight
            }
        }

        Loader {
            id: clearButtonLoader

            active: textInput.text.length > 0
            visible: active
            Layout.alignment: Qt.AlignVCenter
            sourceComponent: M3.IconButton {
                size: "xs"
                variant: "standard"
                icon: "close"
                accessibleName: I18n.tr("Clear")
                onClicked: {
                    root.clear();
                    root.focusInput();
                }
            }
        }
    }
}
