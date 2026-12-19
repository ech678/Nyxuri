import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui

// Material 3 Expressive Phase 2 L3 Canonical Controls Gallery (Dark / Light).
// Pure QML showcase — zero shell services, zero QtQuick.Controls.
Item {
    id: root

    property string mode: "dark"
    readonly property bool isLight: root.mode === "light"

    width: 1440
    height: 960

    function applyPalette() {
        Appearance.matugenMode = root.isLight ? "light" : "dark";
        const c = Appearance.m3colors;
        if (root.isLight) {
            c.m3surface = "#f6fafc";
            c.m3surfaceDim = "#d7dbdd";
            c.m3surfaceBright = "#f6fafc";
            c.m3surfaceContainerLowest = "#ffffff";
            c.m3surfaceContainerLow = "#f0f4f6";
            c.m3surfaceContainer = "#eaeef1";
            c.m3surfaceContainerHigh = "#e5e9eb";
            c.m3surfaceContainerHighest = "#dfe3e5";
            c.m3onSurface = "#171c1f";
            c.m3onSurfaceVariant = "#40484c";
            c.m3outline = "#70787c";
            c.m3outlineVariant = "#bfc8cc";
            c.m3primary = "#09677f";
            c.m3onPrimary = "#ffffff";
            c.m3primaryContainer = "#b8eaff";
            c.m3onPrimaryContainer = "#001f28";
            c.m3secondary = "#4c626b";
            c.m3onSecondary = "#ffffff";
            c.m3secondaryContainer = "#cfe6f1";
            c.m3onSecondaryContainer = "#071e26";
            c.m3tertiary = "#5b5c7e";
            c.m3onTertiary = "#ffffff";
            c.m3tertiaryContainer = "#e1e0ff";
            c.m3onTertiaryContainer = "#171837";
            c.m3error = "#ba1a1a";
            c.m3onError = "#ffffff";
            c.m3errorContainer = "#ffdad6";
            c.m3onErrorContainer = "#410002";
            c.m3inverseSurface = "#2c3134";
            c.m3inverseOnSurface = "#edf1f4";
            c.m3inversePrimary = "#88d0ec";
        } else {
            c.m3surface = "#0f1416";
            c.m3surfaceDim = "#0f1416";
            c.m3surfaceBright = "#353a3d";
            c.m3surfaceContainerLowest = "#0a0f11";
            c.m3surfaceContainerLow = "#171c1f";
            c.m3surfaceContainer = "#1b2023";
            c.m3surfaceContainerHigh = "#252b2d";
            c.m3surfaceContainerHighest = "#303638";
            c.m3onSurface = "#dee3e6";
            c.m3onSurfaceVariant = "#bfc8cc";
            c.m3outline = "#8a9296";
            c.m3outlineVariant = "#40484c";
            c.m3primary = "#88d0ec";
            c.m3onPrimary = "#003544";
            c.m3primaryContainer = "#004d61";
            c.m3onPrimaryContainer = "#b8eaff";
            c.m3secondary = "#b3cad5";
            c.m3onSecondary = "#1e333c";
            c.m3secondaryContainer = "#354a53";
            c.m3onSecondaryContainer = "#cfe6f1";
            c.m3tertiary = "#c3c3eb";
            c.m3onTertiary = "#2c2d4d";
            c.m3tertiaryContainer = "#434465";
            c.m3onTertiaryContainer = "#e1e0ff";
            c.m3error = "#ffb4ab";
            c.m3onError = "#690005";
            c.m3errorContainer = "#93000a";
            c.m3onErrorContainer = "#ffdad6";
            c.m3inverseSurface = "#dee3e6";
            c.m3inverseOnSurface = "#2c3134";
            c.m3inversePrimary = "#09677f";
        }
    }

    onModeChanged: root.applyPalette()
    Component.onCompleted: root.applyPalette()

    M3Surface {
        anchors.fill: parent
        tonalElevation: 0
        animateColor: false
        animateRadius: false

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: M3Tokens.padding.extraLarge
            spacing: M3Tokens.spacing.large

            // Header
            RowLayout {
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.medium

                ColumnLayout {
                    spacing: M3Tokens.spacing.extraSmall
                    Text {
                        text: "Nyxuri Shell · Material 3 Expressive L3 Controls"
                        color: M3Tokens.color.m3onSurface
                        font.pixelSize: M3Tokens.type.emphasized.headlineMedium.size
                        font.weight: M3Tokens.type.emphasized.headlineMedium.weight
                        font.letterSpacing: M3Tokens.type.emphasized.headlineMedium.tracking
                    }
                    Text {
                        text: "Phase 2 · 8 Canonical Pure-QML Controls · Zero QtQuick.Controls · Scheme: " + M3Motion.scheme + " · Mode: " + root.mode
                        color: M3Tokens.color.m3onSurfaceVariant
                        font.pixelSize: M3Tokens.type.baseline.bodyMedium.size
                        font.weight: M3Tokens.type.baseline.bodyMedium.weight
                    }
                }

                Item { Layout.fillWidth: true }

                M3Button {
                    size: "s"
                    variant: "tonal"
                    shape: "round"
                    icon: root.isLight ? "dark_mode" : "light_mode"
                    text: root.isLight ? "Light Mode" : "Dark Mode"
                    onClicked: root.mode = root.isLight ? "dark" : "light"
                }
            }

            // Row 1: M3Button (Size ladder + 5 color variants + shapes + toggle + disabled)
            M3Surface {
                Layout.fillWidth: true
                tonalElevation: 2
                radius: M3Tokens.shape.extraLarge
                implicitHeight: btnCardCol.implicitHeight + M3Tokens.padding.large * 2

                ColumnLayout {
                    id: btnCardCol
                    anchors.fill: parent
                    anchors.margins: M3Tokens.padding.large
                    spacing: M3Tokens.spacing.medium

                    Text {
                        text: "M3Button · Sizes (XS–XL), 5 Color Variants, Round/Square, Toggle & Pressed Morph"
                        color: M3Tokens.color.m3onSurfaceVariant
                        font.pixelSize: M3Tokens.type.emphasized.labelLarge.size
                        font.weight: M3Tokens.type.emphasized.labelLarge.weight
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: M3Tokens.spacing.medium

                        M3Button { size: "xs"; variant: "filled"; text: "XS 32"; icon: "add" }
                        M3Button { size: "s"; variant: "filled"; text: "Small 40"; icon: "add" }
                        M3Button { size: "m"; variant: "tonal"; text: "Medium 56"; icon: "bolt" }
                        M3Button { size: "l"; variant: "filled"; shape: "square"; text: "Large 96"; icon: "rocket_launch" }
                        M3Button { size: "xl"; variant: "tonal"; shape: "round"; text: "XL 136"; icon: "auto_awesome" }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: M3Tokens.spacing.small

                        M3Button { size: "s"; variant: "filled"; text: "Filled" }
                        M3Button { size: "s"; variant: "tonal"; text: "Tonal" }
                        M3Button { size: "s"; variant: "elevated"; text: "Elevated" }
                        M3Button { size: "s"; variant: "outlined"; text: "Outlined" }
                        M3Button { size: "s"; variant: "text"; text: "Text" }
                        M3Button { size: "s"; variant: "filled"; shape: "square"; text: "Square" }
                        M3Button { size: "s"; variant: "filled"; toggleable: true; checked: false; icon: "favorite"; text: "Unselected" }
                        M3Button { size: "s"; variant: "filled"; toggleable: true; checked: true; icon: "favorite"; text: "Selected" }
                        M3Button { size: "s"; variant: "outlined"; toggleable: true; checked: true; icon: "bookmark"; text: "Saved" }
                        M3Button { size: "s"; variant: "filled"; forcePressed: true; text: "Pressed" }
                        M3Button { size: "s"; variant: "filled"; enabled: false; text: "Disabled" }
                    }
                }
            }

            // Row 2: M3IconButton + M3ButtonGroup + M3SplitButton
            RowLayout {
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.large

                // IconButtons
                M3Surface {
                    Layout.preferredWidth: 468
                    Layout.fillWidth: false
                    tonalElevation: 2
                    radius: M3Tokens.shape.extraLarge
                    implicitHeight: ibCol.implicitHeight + M3Tokens.padding.large * 2

                    ColumnLayout {
                        id: ibCol
                        anchors.fill: parent
                        anchors.margins: M3Tokens.padding.large
                        spacing: M3Tokens.spacing.medium

                        Text {
                            text: "M3IconButton · Styles, Widths & Toggle"
                            color: M3Tokens.color.m3onSurfaceVariant
                            font.pixelSize: M3Tokens.type.emphasized.labelLarge.size
                            font.weight: M3Tokens.type.emphasized.labelLarge.weight
                        }

                        RowLayout {
                            spacing: M3Tokens.spacing.small
                            M3IconButton { size: "xs"; variant: "filled"; icon: "edit" }
                            M3IconButton { size: "s"; variant: "filled"; icon: "edit" }
                            M3IconButton { size: "s"; variant: "tonal"; icon: "palette" }
                            M3IconButton { size: "s"; variant: "outlined"; icon: "share" }
                            M3IconButton { size: "s"; variant: "standard"; icon: "more_vert" }
                            M3IconButton { size: "s"; variant: "filled"; toggleable: true; checked: false; icon: "star" }
                            M3IconButton { size: "s"; variant: "filled"; toggleable: true; checked: true; icon: "star" }
                            M3IconButton { size: "s"; variant: "outlined"; toggleable: true; checked: true; icon: "notifications" }
                        }

                        RowLayout {
                            spacing: M3Tokens.spacing.small
                            M3IconButton { size: "m"; widthVariant: "narrow"; variant: "tonal"; icon: "skip_previous" }
                            M3IconButton { size: "m"; widthVariant: "default"; variant: "filled"; icon: "play_arrow" }
                            M3IconButton { size: "m"; widthVariant: "wide"; variant: "tonal"; icon: "skip_next" }
                            M3IconButton { size: "m"; shape: "square"; variant: "outlined"; icon: "tune" }
                            M3IconButton { size: "m"; variant: "filled"; enabled: false; icon: "lock" }
                        }
                    }
                }

                // ButtonGroups + SplitButtons
                M3Surface {
                    Layout.fillWidth: true
                    tonalElevation: 2
                    radius: M3Tokens.shape.extraLarge
                    implicitHeight: Math.max(ibCol.implicitHeight, grpCol.implicitHeight) + M3Tokens.padding.large * 2

                    ColumnLayout {
                        id: grpCol
                        anchors.fill: parent
                        anchors.margins: M3Tokens.padding.large
                        spacing: M3Tokens.spacing.medium

                        Text {
                            text: "M3ButtonGroup (Standard / Connected 2dp) & M3SplitButton (180° Standard Rotate)"
                            color: M3Tokens.color.m3onSurfaceVariant
                            font.pixelSize: M3Tokens.type.emphasized.labelLarge.size
                            font.weight: M3Tokens.type.emphasized.labelLarge.weight
                        }

                        RowLayout {
                            spacing: M3Tokens.spacing.large
                            M3ButtonGroup {
                                variant: "standard"
                                size: "s"
                                buttonVariant: "tonal"
                                model: [
                                    { icon: "format_bold" },
                                    { icon: "format_italic" },
                                    { icon: "format_underlined" }
                                ]
                            }

                            M3ButtonGroup {
                                variant: "connected"
                                size: "s"
                                buttonVariant: "tonal"
                                selectionMode: "single"
                                selectionRequired: true
                                selectedIndex: 1
                                model: [
                                    { text: "Day" },
                                    { text: "Week", icon: "check" },
                                    { text: "Month" }
                                ]
                            }
                        }

                        RowLayout {
                            spacing: M3Tokens.spacing.medium
                            M3SplitButton { size: "s"; variant: "filled"; text: "Save"; icon: "save"; expanded: false }
                            M3SplitButton { size: "s"; variant: "filled"; text: "Save"; icon: "save"; expanded: true }
                            M3SplitButton { size: "s"; variant: "tonal"; text: "Share"; icon: "share"; expanded: false }
                            M3SplitButton { size: "s"; variant: "outlined"; text: "Export"; expanded: true }
                        }
                    }
                }
            }

            // Row 3: M3Switch + M3Slider
            RowLayout {
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.large

                M3Surface {
                    Layout.preferredWidth: 390
                    tonalElevation: 2
                    radius: M3Tokens.shape.extraLarge
                    implicitHeight: swCol.implicitHeight + M3Tokens.padding.large * 2

                    ColumnLayout {
                        id: swCol
                        anchors.fill: parent
                        anchors.margins: M3Tokens.padding.large
                        spacing: M3Tokens.spacing.medium

                        Text {
                            text: "M3Switch · 52×32 Track · 16/24/28 Handle"
                            color: M3Tokens.color.m3onSurfaceVariant
                            font.pixelSize: M3Tokens.type.emphasized.labelLarge.size
                            font.weight: M3Tokens.type.emphasized.labelLarge.weight
                        }

                        GridLayout {
                            columns: 2
                            rowSpacing: M3Tokens.spacing.medium
                            columnSpacing: M3Tokens.spacing.extraLarge

                            RowLayout {
                                spacing: M3Tokens.spacing.small
                                M3Switch { checked: false; checkedIcon: ""; uncheckedIcon: "" }
                                Text { text: "Off (16dp)"; color: M3Tokens.color.m3onSurface; font.pixelSize: M3Tokens.type.baseline.bodySmall.size }
                            }
                            RowLayout {
                                spacing: M3Tokens.spacing.small
                                M3Switch { checked: true; checkedIcon: "check" }
                                Text { text: "On (24dp)"; color: M3Tokens.color.m3onSurface; font.pixelSize: M3Tokens.type.baseline.bodySmall.size }
                            }
                            RowLayout {
                                spacing: M3Tokens.spacing.small
                                M3Switch { checked: false; checkedIcon: "check"; uncheckedIcon: "close" }
                                Text { text: "Dual icon"; color: M3Tokens.color.m3onSurface; font.pixelSize: M3Tokens.type.baseline.bodySmall.size }
                            }
                            RowLayout {
                                spacing: M3Tokens.spacing.small
                                M3Switch { checked: true; forcePressed: true; checkedIcon: "check" }
                                Text { text: "Pressed (28dp)"; color: M3Tokens.color.m3onSurface; font.pixelSize: M3Tokens.type.baseline.bodySmall.size }
                            }
                            RowLayout {
                                spacing: M3Tokens.spacing.small
                                M3Switch { checked: false; enabled: false }
                                Text { text: "Disabled off"; color: M3Tokens.color.m3onSurfaceVariant; font.pixelSize: M3Tokens.type.baseline.bodySmall.size }
                            }
                            RowLayout {
                                spacing: M3Tokens.spacing.small
                                M3Switch { checked: true; enabled: false }
                                Text { text: "Disabled on"; color: M3Tokens.color.m3onSurfaceVariant; font.pixelSize: M3Tokens.type.baseline.bodySmall.size }
                            }
                        }
                    }
                }

                M3Surface {
                    Layout.fillWidth: true
                    tonalElevation: 2
                    radius: M3Tokens.shape.extraLarge
                    implicitHeight: slCol.implicitHeight + M3Tokens.padding.large * 2

                    ColumnLayout {
                        id: slCol
                        anchors.fill: parent
                        anchors.margins: M3Tokens.padding.large
                        spacing: M3Tokens.spacing.small

                        Text {
                            text: "M3Slider · XS–M, Discrete Stops, Centered, Inset Icon & Pressed Handle Morph"
                            color: M3Tokens.color.m3onSurfaceVariant
                            font.pixelSize: M3Tokens.type.emphasized.labelLarge.size
                            font.weight: M3Tokens.type.emphasized.labelLarge.weight
                        }

                        GridLayout {
                            Layout.fillWidth: true
                            columns: 2
                            rowSpacing: M3Tokens.spacing.small
                            columnSpacing: M3Tokens.spacing.large

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: M3Tokens.spacing.small
                                Text { text: "XS"; Layout.preferredWidth: 56; color: M3Tokens.color.m3onSurfaceVariant; font.pixelSize: M3Tokens.type.baseline.labelMedium.size }
                                M3Slider { Layout.fillWidth: true; size: "xs"; value: 0.62 }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: M3Tokens.spacing.small
                                Text { text: "Discrete"; Layout.preferredWidth: 56; color: M3Tokens.color.m3onSurfaceVariant; font.pixelSize: M3Tokens.type.baseline.labelMedium.size }
                                M3Slider { Layout.fillWidth: true; size: "s"; from: 0; to: 100; stepSize: 20; value: 40 }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: M3Tokens.spacing.small
                                Text { text: "Centered"; Layout.preferredWidth: 56; color: M3Tokens.color.m3onSurfaceVariant; font.pixelSize: M3Tokens.type.baseline.labelMedium.size }
                                M3Slider { Layout.fillWidth: true; size: "s"; variant: "centered"; from: -50; to: 50; value: 28 }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: M3Tokens.spacing.small
                                Text { text: "M+Icon"; Layout.preferredWidth: 56; color: M3Tokens.color.m3onSurfaceVariant; font.pixelSize: M3Tokens.type.baseline.labelMedium.size }
                                M3Slider { Layout.fillWidth: true; size: "m"; value: 0.72; insetIcon: "volume_up" }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: M3Tokens.spacing.small
                                Text { text: "Pressed"; Layout.preferredWidth: 56; color: M3Tokens.color.m3onSurfaceVariant; font.pixelSize: M3Tokens.type.baseline.labelMedium.size }
                                M3Slider { Layout.fillWidth: true; size: "xs"; value: 0.50; forcePressed: true; showValueIndicator: false }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: M3Tokens.spacing.small
                                Text { text: "Disabled"; Layout.preferredWidth: 56; color: M3Tokens.color.m3onSurfaceVariant; font.pixelSize: M3Tokens.type.baseline.labelMedium.size }
                                M3Slider { Layout.fillWidth: true; size: "xs"; value: 0.35; enabled: false }
                            }
                        }
                    }
                }
            }

            // Row 4: M3TextField + M3LoadingIndicator
            RowLayout {
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.large

                M3Surface {
                    Layout.fillWidth: true
                    tonalElevation: 2
                    radius: M3Tokens.shape.extraLarge
                    implicitHeight: tfCol.implicitHeight + M3Tokens.padding.large * 2

                    ColumnLayout {
                        id: tfCol
                        anchors.fill: parent
                        anchors.margins: M3Tokens.padding.large
                        spacing: M3Tokens.spacing.medium

                        Text {
                            text: "M3TextField · Filled & Outlined (Pure QtQuick.TextInput, Floating Label, Error & Counter)"
                            color: M3Tokens.color.m3onSurfaceVariant
                            font.pixelSize: M3Tokens.type.emphasized.labelLarge.size
                            font.weight: M3Tokens.type.emphasized.labelLarge.weight
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: M3Tokens.spacing.large

                            M3TextField {
                                Layout.fillWidth: true
                                variant: "outlined"
                                label: "Username"
                                placeholderText: "Type name"
                                leadingIcon: "person"
                                supportingText: "Visible on profile"
                                labelBackgroundColor: M3Tokens.tonalSurface(2)
                            }
                            M3TextField {
                                Layout.fillWidth: true
                                variant: "outlined"
                                label: "Workspace"
                                text: "Nyxuri"
                                forceFocused: true
                                maxLength: 20
                                supportingText: "Focused state"
                                labelBackgroundColor: M3Tokens.tonalSurface(2)
                            }
                            M3TextField {
                                Layout.fillWidth: true
                                variant: "filled"
                                label: "Display Name"
                                text: "Echoes678"
                                leadingIcon: "badge"
                                supportingText: "Filled variant"
                            }
                            M3TextField {
                                Layout.fillWidth: true
                                variant: "outlined"
                                label: "Password"
                                text: "123"
                                error: true
                                supportingText: "At least 8 chars"
                                errorText: "Too short (min 8)"
                                labelBackgroundColor: M3Tokens.tonalSurface(2)
                            }
                        }
                    }
                }

                M3Surface {
                    Layout.preferredWidth: 320
                    tonalElevation: 2
                    radius: M3Tokens.shape.extraLarge
                    implicitHeight: ldCol.implicitHeight + M3Tokens.padding.large * 2

                    ColumnLayout {
                        id: ldCol
                        anchors.fill: parent
                        anchors.margins: M3Tokens.padding.large
                        spacing: M3Tokens.spacing.medium

                        Text {
                            text: "M3LoadingIndicator · 7 Shapes"
                            color: M3Tokens.color.m3onSurfaceVariant
                            font.pixelSize: M3Tokens.type.emphasized.labelLarge.size
                            font.weight: M3Tokens.type.emphasized.labelLarge.weight
                        }

                        RowLayout {
                            Layout.alignment: Qt.AlignHCenter
                            spacing: M3Tokens.spacing.large

                            ColumnLayout {
                                spacing: M3Tokens.spacing.extraSmall
                                M3LoadingIndicator { Layout.alignment: Qt.AlignHCenter; size: 48; contained: false; shapeIndex: 0 }
                                Text { Layout.alignment: Qt.AlignHCenter; text: "Default"; color: M3Tokens.color.m3onSurfaceVariant; font.pixelSize: M3Tokens.type.baseline.labelSmall.size }
                            }
                            ColumnLayout {
                                spacing: M3Tokens.spacing.extraSmall
                                M3LoadingIndicator { Layout.alignment: Qt.AlignHCenter; size: 48; contained: true; shapeIndex: 1 }
                                Text { Layout.alignment: Qt.AlignHCenter; text: "Contained"; color: M3Tokens.color.m3onSurfaceVariant; font.pixelSize: M3Tokens.type.baseline.labelSmall.size }
                            }
                            ColumnLayout {
                                spacing: M3Tokens.spacing.extraSmall
                                M3LoadingIndicator { Layout.alignment: Qt.AlignHCenter; size: 72; contained: true; shapeIndex: 4 }
                                Text { Layout.alignment: Qt.AlignHCenter; text: "72dp"; color: M3Tokens.color.m3onSurfaceVariant; font.pixelSize: M3Tokens.type.baseline.labelSmall.size }
                            }
                        }
                    }
                }
            }

            Item { Layout.fillHeight: true }
        }
    }
}
