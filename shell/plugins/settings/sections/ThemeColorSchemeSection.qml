pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.shell
import qs.services.surfaces
import qs.services.theme
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.preferences
import "../components"

// Color scheme section (Noctalia ColorsSubTab density on M3Tokens):
// - Live 4-dot generated palette preview + Extract action in top card
// - Responsive 2-column grid displaying ALL 10 matugen scheme variants
//   with concise descriptions and clear active state (fixes dropped scheme-rainbow).
ColumnLayout {
    id: root

    readonly property var schemeDescriptions: ({
            "scheme-tonal-spot": I18n.tr("Balanced default pastel palette"),
            "scheme-vibrant": I18n.tr("High-chroma vivid accents"),
            "scheme-content": I18n.tr("Faithful to source wallpaper colors"),
            "scheme-expressive": I18n.tr("Playful rotated secondary hues"),
            "scheme-fidelity": I18n.tr("Matches wallpaper saturation closely"),
            "scheme-fruit-salad": I18n.tr("Two contrasting playful hues"),
            "scheme-monochrome": I18n.tr("Calm grayscale palette"),
            "scheme-neutral": I18n.tr("Subtle low-chroma surfaces"),
            "scheme-rainbow": I18n.tr("Distinct colorful accent pairing")
        })

    readonly property var paletteDots: [
        {
            "label": "Primary",
            "color": M3Tokens.color.m3primary
        },
        {
            "label": "Secondary",
            "color": M3Tokens.color.m3secondary
        },
        {
            "label": "Tertiary",
            "color": M3Tokens.color.m3tertiary
        },
        {
            "label": "Error",
            "color": M3Tokens.color.m3error
        }
    ]

    Layout.fillWidth: true
    spacing: M3Tokens.dp(2)

    InlineStatusBanner {
        Layout.fillWidth: true
        visible: ColorExtractionService.generationError !== ""
        tone: "error"
        message: I18n.tr("Color extraction failed") + ": " + ColorExtractionService.generationError
    }

    PreferenceHeader {
        text: I18n.tr("Color scheme")
        showReset: PersonalizationConfig.matugenScheme !== "scheme-content"
        resetText: I18n.tr("Reset to default")
        onResetRequested: ThemeService.setMatugenScheme("scheme-content")
    }

    PreferenceGroup {
        ConnectedRect {
            id: wallpaperExtractCard

            Layout.fillWidth: true
            implicitHeight: Math.max(M3Tokens.dp(72), extractRow.implicitHeight + M3Tokens.padding.medium * 2)

            SettingsSearchAnchor {
                target: wallpaperExtractCard
                anchorId: "theme.section.matugen-extract"
            }

            RowLayout {
                id: extractRow

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: M3Tokens.padding.largeIncreased
                anchors.rightMargin: M3Tokens.padding.largeIncreased
                spacing: M3Tokens.spacing.medium

                MaterialSymbol {
                    Layout.alignment: Qt.AlignVCenter
                    text: "palette"
                    iconSize: M3Tokens.size.iconM
                    fill: 1
                    color: M3Tokens.color.m3primary
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: M3Tokens.dp(2)

                    StyledText {
                        Layout.fillWidth: true
                        text: I18n.tr("Extract M3 colors from wallpaper")
                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                        font.weight: M3Tokens.type.baseline.bodyMedium.weight
                        color: M3Tokens.color.m3onSurface
                        elide: Text.ElideRight
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: I18n.tr("Re-generate dynamic Material 3 palette from the active wallpaper")
                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                        color: M3Tokens.color.m3onSurfaceVariant
                        elide: Text.ElideRight
                    }
                }

                // Live 4-dot generated palette readout (Noctalia pattern).
                Row {
                    Layout.alignment: Qt.AlignVCenter
                    spacing: M3Tokens.spacing.extraSmall

                    Repeater {
                        model: root.paletteDots

                        delegate: Rectangle {
                            required property var modelData
                            width: M3Tokens.dp(14)
                            height: M3Tokens.dp(14)
                            radius: M3Tokens.shape.full
                            color: modelData.color
                            border.width: M3Tokens.size.divider
                            border.color: Qt.alpha(M3Tokens.color.m3outlineVariant, 0.7)
                            antialiasing: true
                        }
                    }
                }

                M3.Button {
                    Layout.alignment: Qt.AlignVCenter
                    size: "s"
                    variant: "filled"
                    icon: ColorExtractionService.generating ? "sync" : "colorize"
                    text: ColorExtractionService.generating ? I18n.tr("Extracting...") : I18n.tr("Extract now")
                    enabled: !ColorExtractionService.generating
                    onClicked: ColorExtractionService.regenerateFromCurrentWallpaper()
                }
            }
        }

        ConnectedRect {
            id: schemeCard

            Layout.fillWidth: true
            implicitHeight: schemeGridDeferred.implicitHeight + M3Tokens.padding.medium * 2

            SettingsSearchAnchor {
                target: schemeCard
                anchorId: "theme.section.matugen-color-scheme"
            }

            Connections {
                target: SettingsSearch
                function onSearchTargetChanged() {
                    if (SettingsSearch.searchTarget && String(SettingsSearch.searchTarget.id || "") === "theme.section.matugen-color-scheme")
                        schemeGridDeferred.forceBuild();
                }
            }

            // Defer the 9-scheme card grid off frame 1 while preserving height.
            SettingsDeferred {
                id: schemeGridDeferred

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: M3Tokens.padding.largeIncreased
                anchors.rightMargin: M3Tokens.padding.largeIncreased
                estimatedHeight: M3Tokens.dp(56) * 5 + M3Tokens.spacing.small * 4
                Component.onCompleted: Qt.callLater(() => schemeGridDeferred.build())

                sourceComponent: Component {
                    // Responsive 2-column scheme picker grid (fits all schemes cleanly).
                    GridLayout {
                        id: schemeGrid

                        width: schemeGridDeferred.width
                        columns: width < M3Tokens.dp(460) ? 1 : 2
                        columnSpacing: M3Tokens.spacing.small
                        rowSpacing: M3Tokens.spacing.small

                        Repeater {
                            model: PersonalizationConfig.matugenSchemes

                            delegate: M3.Surface {
                                id: schemeTile

                                required property var modelData
                                readonly property bool active: PersonalizationConfig.matugenScheme === modelData.value
                                readonly property string desc: root.schemeDescriptions[modelData.value] || ""

                                Layout.fillWidth: true
                                Layout.preferredHeight: M3Tokens.dp(56)
                                surfaceColor: active
                                    ? M3Tokens.color.m3secondaryContainer
                                    : M3Tokens.material.frostedCardColor(M3Tokens.color.m3surfaceContainerHigh, "high")
                                radius: M3Tokens.shape.large
                                border.width: active ? M3Tokens.dp(1.5) : 0
                                border.color: active ? M3Tokens.color.m3primary : "transparent"

                                M3.StateLayer {
                                    id: tileState
                                    anchors.fill: parent
                                    color: schemeTile.active ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
                                    hovered: tileMouse.containsMouse
                                    pressed: tileMouse.pressed
                                }

                                MouseArea {
                                    id: tileMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onPressed: mouse => tileState.startRipple(mouse.x, mouse.y)
                                    onReleased: tileState.finishRipple()
                                    onCanceled: tileState.clearRipple()
                                    onClicked: ThemeService.setMatugenScheme(schemeTile.modelData.value)
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: M3Tokens.padding.large
                                    anchors.rightMargin: M3Tokens.padding.medium
                                    spacing: M3Tokens.spacing.small

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 0

                                        StyledText {
                                            Layout.fillWidth: true
                                            text: schemeTile.modelData.label
                                            color: schemeTile.active ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
                                            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                                            font.weight: schemeTile.active ? M3Tokens.type.emphasized.bodyMedium.weight : M3Tokens.type.baseline.bodyMedium.weight
                                            elide: Text.ElideRight
                                        }

                                        StyledText {
                                            Layout.fillWidth: true
                                            visible: schemeTile.desc.length > 0
                                            text: schemeTile.desc
                                            color: schemeTile.active ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurfaceVariant
                                            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                                            opacity: schemeTile.active ? 0.85 : 1
                                            elide: Text.ElideRight
                                        }
                                    }

                                    MaterialSymbol {
                                        visible: schemeTile.active
                                        text: "check_circle"
                                        iconSize: M3Tokens.size.iconS
                                        fill: 1
                                        color: M3Tokens.color.m3primary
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
