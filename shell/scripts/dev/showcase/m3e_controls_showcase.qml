import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.ui.m3 as M3

// Material 3 Expressive L3 Canonical Controls Gallery (Dark / Light).
// Pure QML showcase — zero shell services, zero QtQuick.Controls, zero Qt5Compat.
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

    M3.Surface {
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
                    M3.Label {
                        role: "headlineMedium"
                        emphasized: true
                        text: "Nyxuri Shell · Material 3 Expressive L3 Controls (D5-Pre)"
                    }
                    M3.Label {
                        role: "bodyMedium"
                        color: M3Tokens.color.m3onSurfaceVariant
                        text: "Pure QtQuick qs.ui.m3 · Zero Qt5Compat / QtQuick.Controls · Elevated Shadow · Dual-Stroke Focus · True Notch Outline · " + root.mode
                    }
                }

                Item { Layout.fillWidth: true }

                M3.Button {
                    size: "s"
                    variant: "tonal"
                    shape: "round"
                    icon: root.isLight ? "dark_mode" : "light_mode"
                    text: root.isLight ? "Light Mode" : "Dark Mode"
                    onClicked: root.mode = root.isLight ? "dark" : "light"
                }
            }

            // Row 1: M3.Button (Size ladder + 5 color variants + elevated shadow + shapes + toggle + disabled)
            M3.Surface {
                Layout.fillWidth: true
                tonalElevation: 2
                radius: M3Tokens.shape.extraLarge
                implicitHeight: btnCardCol.implicitHeight + M3Tokens.padding.large * 2

                ColumnLayout {
                    id: btnCardCol
                    anchors.fill: parent
                    anchors.margins: M3Tokens.padding.large
                    spacing: M3Tokens.spacing.medium

                    M3.Label {
                        role: "labelLarge"
                        emphasized: true
                        color: M3Tokens.color.m3onSurfaceVariant
                        text: "M3.Button · Sizes (XS–XL), 5 Variants (Elevated Shadow L1→L2), Round/Square, Toggle & Pressed Morph"
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: M3Tokens.spacing.medium

                        M3.Button { size: "xs"; variant: "filled"; text: "XS 32"; icon: "add" }
                        M3.Button { size: "s"; variant: "filled"; text: "Small 40"; icon: "add" }
                        M3.Button { size: "m"; variant: "tonal"; text: "Medium 56"; icon: "bolt" }
                        M3.Button { size: "l"; variant: "filled"; shape: "square"; text: "Large 96"; icon: "rocket_launch" }
                        M3.Button { size: "xl"; variant: "tonal"; shape: "round"; text: "XL 136"; icon: "auto_awesome" }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: M3Tokens.spacing.small

                        M3.Button { size: "s"; variant: "filled"; text: "Filled" }
                        M3.Button { size: "s"; variant: "tonal"; text: "Tonal" }
                        M3.Button { size: "s"; variant: "elevated"; text: "Elevated L1" }
                        M3.Button { size: "s"; variant: "elevated"; forceHovered: true; text: "Elevated L2" }
                        M3.Button { size: "s"; variant: "outlined"; text: "Outlined" }
                        M3.Button { size: "s"; variant: "text"; text: "Text (12dp)" }
                        M3.Button { size: "s"; variant: "filled"; shape: "square"; text: "Square" }
                        M3.Button { size: "s"; variant: "filled"; toggleable: true; checked: false; icon: "favorite"; text: "Unselected" }
                        M3.Button { size: "s"; variant: "filled"; toggleable: true; checked: true; icon: "favorite"; text: "Selected" }
                        M3.Button { size: "s"; variant: "filled"; forcePressed: true; text: "Pressed" }
                        M3.Button { size: "s"; variant: "filled"; enabled: false; text: "Disabled" }
                    }
                }
            }

            // Row 2: M3.IconButton + M3.ButtonGroup + M3.Label & FocusIndicator
            RowLayout {
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.large

                // IconButtons
                M3.Surface {
                    Layout.preferredWidth: 448
                    Layout.fillWidth: false
                    tonalElevation: 2
                    radius: M3Tokens.shape.extraLarge
                    implicitHeight: ibCol.implicitHeight + M3Tokens.padding.large * 2

                    ColumnLayout {
                        id: ibCol
                        anchors.fill: parent
                        anchors.margins: M3Tokens.padding.large
                        spacing: M3Tokens.spacing.medium

                        M3.Label {
                            role: "labelLarge"
                            emphasized: true
                            color: M3Tokens.color.m3onSurfaceVariant
                            text: "M3.IconButton · Styles, Widths & Toggle"
                        }

                        RowLayout {
                            spacing: M3Tokens.spacing.small
                            M3.IconButton { size: "xs"; variant: "filled"; icon: "edit" }
                            M3.IconButton { size: "s"; variant: "filled"; icon: "edit" }
                            M3.IconButton { size: "s"; variant: "tonal"; icon: "palette" }
                            M3.IconButton { size: "s"; variant: "outlined"; icon: "share" }
                            M3.IconButton { size: "s"; variant: "standard"; icon: "more_vert" }
                            M3.IconButton { size: "s"; variant: "filled"; toggleable: true; checked: false; icon: "star" }
                            M3.IconButton { size: "s"; variant: "filled"; toggleable: true; checked: true; icon: "star" }
                            M3.IconButton { size: "s"; variant: "outlined"; toggleable: true; checked: true; icon: "notifications" }
                        }

                        RowLayout {
                            spacing: M3Tokens.spacing.small
                            M3.IconButton { size: "m"; widthVariant: "narrow"; variant: "tonal"; icon: "skip_previous" }
                            M3.IconButton { size: "m"; widthVariant: "default"; variant: "filled"; icon: "play_arrow" }
                            M3.IconButton { size: "m"; widthVariant: "wide"; variant: "tonal"; icon: "skip_next" }
                            M3.IconButton { size: "m"; shape: "square"; variant: "outlined"; icon: "tune" }
                            M3.IconButton { size: "m"; variant: "filled"; enabled: false; icon: "lock" }
                        }
                    }
                }

                // ButtonGroups (Model + Connected fillWidth + Declarative)
                M3.Surface {
                    Layout.fillWidth: true
                    tonalElevation: 2
                    radius: M3Tokens.shape.extraLarge
                    implicitHeight: Math.max(ibCol.implicitHeight, grpCol.implicitHeight) + M3Tokens.padding.large * 2

                    ColumnLayout {
                        id: grpCol
                        anchors.fill: parent
                        anchors.margins: M3Tokens.padding.large
                        spacing: M3Tokens.spacing.medium

                        M3.Label {
                            role: "labelLarge"
                            emphasized: true
                            color: M3Tokens.color.m3onSurfaceVariant
                            text: "M3.ButtonGroup (Standard / Connected 2dp / fillWidth) & FocusIndicator / M3.Label"
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: M3Tokens.spacing.large

                            M3.ButtonGroup {
                                variant: "standard"
                                size: "s"
                                buttonVariant: "tonal"
                                model: [
                                    { icon: "format_bold" },
                                    { icon: "format_italic" },
                                    { icon: "format_underlined" }
                                ]
                            }

                            M3.ButtonGroup {
                                Layout.fillWidth: true
                                variant: "connected"
                                size: "s"
                                fillWidth: true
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
                            Layout.fillWidth: true
                            spacing: M3Tokens.spacing.large

                            // Dual-stroke FocusIndicator demo
                            M3.Surface {
                                implicitWidth: 180
                                implicitHeight: 40
                                radius: M3Tokens.shape.full
                                tonalElevation: 3
                                M3.FocusIndicator {
                                    active: true
                                    radius: parent.radius
                                }
                                M3.Label {
                                    anchors.centerIn: parent
                                    role: "labelLarge"
                                    text: "FocusRing (3+1dp)"
                                }
                            }

                            M3.Label {
                                role: "titleMedium"
                                text: "Baseline Title M"
                            }
                            M3.Label {
                                role: "titleMedium"
                                emphasized: true
                                color: M3Tokens.color.m3primary
                                text: "Emphasized Title M"
                            }
                        }
                    }
                }
            }

            // Row 3: M3.Switch + M3.Slider
            RowLayout {
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.large

                M3.Surface {
                    Layout.preferredWidth: 390
                    tonalElevation: 2
                    radius: M3Tokens.shape.extraLarge
                    implicitHeight: swCol.implicitHeight + M3Tokens.padding.large * 2

                    ColumnLayout {
                        id: swCol
                        anchors.fill: parent
                        anchors.margins: M3Tokens.padding.large
                        spacing: M3Tokens.spacing.medium

                        M3.Label {
                            role: "labelLarge"
                            emphasized: true
                            color: M3Tokens.color.m3onSurfaceVariant
                            text: "M3.Switch · 52×32 Track · 16/24/28 Handle"
                        }

                        GridLayout {
                            columns: 2
                            rowSpacing: M3Tokens.spacing.medium
                            columnSpacing: M3Tokens.spacing.extraLarge

                            RowLayout {
                                spacing: M3Tokens.spacing.small
                                M3.Switch { checked: false; checkedIcon: ""; uncheckedIcon: "" }
                                M3.Label { role: "bodySmall"; text: "Off (16dp)" }
                            }
                            RowLayout {
                                spacing: M3Tokens.spacing.small
                                M3.Switch { checked: true; checkedIcon: "check" }
                                M3.Label { role: "bodySmall"; text: "On (24dp)" }
                            }
                            RowLayout {
                                spacing: M3Tokens.spacing.small
                                M3.Switch { checked: false; checkedIcon: "check"; uncheckedIcon: "close" }
                                M3.Label { role: "bodySmall"; text: "Dual icon" }
                            }
                            RowLayout {
                                spacing: M3Tokens.spacing.small
                                M3.Switch { checked: true; forcePressed: true; checkedIcon: "check" }
                                M3.Label { role: "bodySmall"; text: "Pressed (28dp)" }
                            }
                            RowLayout {
                                spacing: M3Tokens.spacing.small
                                M3.Switch { checked: false; enabled: false }
                                M3.Label { role: "bodySmall"; color: M3Tokens.color.m3onSurfaceVariant; text: "Disabled off" }
                            }
                            RowLayout {
                                spacing: M3Tokens.spacing.small
                                M3.Switch { checked: true; enabled: false }
                                M3.Label { role: "bodySmall"; color: M3Tokens.color.m3onSurfaceVariant; text: "Disabled on" }
                            }
                        }
                    }
                }

                M3.Surface {
                    Layout.fillWidth: true
                    tonalElevation: 2
                    radius: M3Tokens.shape.extraLarge
                    implicitHeight: slCol.implicitHeight + M3Tokens.padding.large * 2

                    ColumnLayout {
                        id: slCol
                        anchors.fill: parent
                        anchors.margins: M3Tokens.padding.large
                        spacing: M3Tokens.spacing.small

                        M3.Label {
                            role: "labelLarge"
                            emphasized: true
                            color: M3Tokens.color.m3onSurfaceVariant
                            text: "M3.Slider · XS–M, Discrete Stops, Centered, Inset Icon & Pressed Handle Morph"
                        }

                        GridLayout {
                            Layout.fillWidth: true
                            columns: 2
                            rowSpacing: M3Tokens.spacing.small
                            columnSpacing: M3Tokens.spacing.large

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: M3Tokens.spacing.small
                                M3.Label { role: "labelMedium"; text: "XS"; Layout.preferredWidth: 56; color: M3Tokens.color.m3onSurfaceVariant }
                                M3.Slider { Layout.fillWidth: true; size: "xs"; value: 0.62 }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: M3Tokens.spacing.small
                                M3.Label { role: "labelMedium"; text: "Discrete"; Layout.preferredWidth: 56; color: M3Tokens.color.m3onSurfaceVariant }
                                M3.Slider { Layout.fillWidth: true; size: "s"; from: 0; to: 100; stepSize: 20; value: 40 }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: M3Tokens.spacing.small
                                M3.Label { role: "labelMedium"; text: "Centered"; Layout.preferredWidth: 56; color: M3Tokens.color.m3onSurfaceVariant }
                                M3.Slider { Layout.fillWidth: true; size: "s"; variant: "centered"; from: -50; to: 50; value: 28 }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: M3Tokens.spacing.small
                                M3.Label { role: "labelMedium"; text: "M+Icon"; Layout.preferredWidth: 56; color: M3Tokens.color.m3onSurfaceVariant }
                                M3.Slider { Layout.fillWidth: true; size: "m"; value: 0.72; insetIcon: "volume_up" }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: M3Tokens.spacing.small
                                M3.Label { role: "labelMedium"; text: "Pressed"; Layout.preferredWidth: 56; color: M3Tokens.color.m3onSurfaceVariant }
                                M3.Slider { Layout.fillWidth: true; size: "xs"; value: 0.50; forcePressed: true; showValueIndicator: false }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: M3Tokens.spacing.small
                                M3.Label { role: "labelMedium"; text: "Disabled"; Layout.preferredWidth: 56; color: M3Tokens.color.m3onSurfaceVariant }
                                M3.Slider { Layout.fillWidth: true; size: "xs"; value: 0.35; enabled: false }
                            }
                        }
                    }
                }
            }

            // Row 4: M3.TextField (true transparent notch over BOTH m3surface & m3surfaceContainerHigh!) + M3.LoadingIndicator
            RowLayout {
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.large

                // Direct on m3surface (elevation 0) to prove zero mask patch
                M3.Surface {
                    Layout.fillWidth: true
                    tonalElevation: 0
                    surfaceVariant: "outlined"
                    radius: M3Tokens.shape.extraLarge
                    implicitHeight: tfCol0.implicitHeight + M3Tokens.padding.large * 2

                    ColumnLayout {
                        id: tfCol0
                        anchors.fill: parent
                        anchors.margins: M3Tokens.padding.large
                        spacing: M3Tokens.spacing.medium

                        M3.Label {
                            role: "labelLarge"
                            emphasized: true
                            color: M3Tokens.color.m3onSurfaceVariant
                            text: "M3.TextField · True Transparent Notch over m3surface (0) & High (3)"
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: M3Tokens.spacing.medium

                            M3.TextField {
                                Layout.fillWidth: true
                                variant: "outlined"
                                label: "Username"
                                text: "Echoes678"
                                leadingIcon: "person"
                                supportingText: "On m3surface (0)"
                            }

                            M3.Surface {
                                Layout.fillWidth: true
                                Layout.preferredWidth: highTf.implicitWidth + M3Tokens.padding.medium * 2
                                tonalElevation: 3
                                radius: M3Tokens.shape.large
                                implicitWidth: highTf.implicitWidth + M3Tokens.padding.medium * 2
                                implicitHeight: highTf.implicitHeight + M3Tokens.padding.medium * 2

                                M3.TextField {
                                    id: highTf
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.margins: M3Tokens.padding.medium
                                    variant: "outlined"
                                    label: "Workspace"
                                    text: "Nyxuri"
                                    forceFocused: true
                                    maxLength: 20
                                    supportingText: "On High (3)"
                                }
                            }

                            M3.TextField {
                                Layout.fillWidth: true
                                variant: "filled"
                                label: "Display Name"
                                text: "Echoes678"
                                leadingIcon: "badge"
                                supportingText: "Filled variant"
                            }

                            M3.TextField {
                                Layout.fillWidth: true
                                variant: "outlined"
                                label: "Password"
                                text: "123"
                                error: true
                                errorText: "Too short (min 8)"
                            }
                        }
                    }
                }

                M3.Surface {
                    Layout.preferredWidth: 300
                    tonalElevation: 2
                    radius: M3Tokens.shape.extraLarge
                    implicitHeight: ldCol.implicitHeight + M3Tokens.padding.large * 2

                    ColumnLayout {
                        id: ldCol
                        anchors.fill: parent
                        anchors.margins: M3Tokens.padding.large
                        spacing: M3Tokens.spacing.medium

                        M3.Label {
                            role: "labelLarge"
                            emphasized: true
                            color: M3Tokens.color.m3onSurfaceVariant
                            text: "M3.LoadingIndicator · 7 Shapes"
                        }

                        RowLayout {
                            Layout.alignment: Qt.AlignHCenter
                            spacing: M3Tokens.spacing.large

                            ColumnLayout {
                                spacing: M3Tokens.spacing.extraSmall
                                M3.LoadingIndicator { Layout.alignment: Qt.AlignHCenter; size: 48; contained: false; shapeIndex: 0 }
                                M3.Label { Layout.alignment: Qt.AlignHCenter; role: "labelSmall"; color: M3Tokens.color.m3onSurfaceVariant; text: "Default" }
                            }
                            ColumnLayout {
                                spacing: M3Tokens.spacing.extraSmall
                                M3.LoadingIndicator { Layout.alignment: Qt.AlignHCenter; size: 48; contained: true; shapeIndex: 1 }
                                M3.Label { Layout.alignment: Qt.AlignHCenter; role: "labelSmall"; color: M3Tokens.color.m3onSurfaceVariant; text: "Contained" }
                            }
                            ColumnLayout {
                                spacing: M3Tokens.spacing.extraSmall
                                M3.LoadingIndicator { Layout.alignment: Qt.AlignHCenter; size: 72; contained: true; shapeIndex: 4 }
                                M3.Label { Layout.alignment: Qt.AlignHCenter; role: "labelSmall"; color: M3Tokens.color.m3onSurfaceVariant; text: "72dp" }
                            }
                        }
                    }
                }
            }

            Item { Layout.fillHeight: true }
        }
    }
}
