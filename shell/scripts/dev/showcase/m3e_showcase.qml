import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.ui.m3 as M3

// Material 3 Expressive Phase 1 foundation gallery (Light / Dark + scheme &
// densityScale interactive controls). Pure QML showcase — no shell services.
Item {
    id: root

    property string mode: "dark"
    readonly property bool isLight: root.mode === "light"

    width: 1120
    height: 760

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

            // Header bar with live interactive scheme & density toggles
            RowLayout {
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.medium

                ColumnLayout {
                    spacing: M3Tokens.spacing.extraSmall
                    Text {
                        text: "Nyxuri Shell · Material 3 Expressive Foundation"
                        color: M3Tokens.color.m3onSurface
                        font.pixelSize: M3Tokens.type.emphasized.headlineMedium.size
                        font.weight: M3Tokens.type.emphasized.headlineMedium.weight
                        font.letterSpacing: M3Tokens.type.emphasized.headlineMedium.tracking
                    }
                    Text {
                        text: "Phase 1 · M3Tokens + M3Motion (" + M3Motion.scheme + ") + M3.Surface + M3.StateLayer · density " + M3Tokens.densityScale.toFixed(2) + "x"
                        color: M3Tokens.color.m3onSurfaceVariant
                        font.pixelSize: M3Tokens.type.baseline.bodyMedium.size
                        font.weight: M3Tokens.type.baseline.bodyMedium.weight
                    }
                }

                Item { Layout.fillWidth: true }

                // Interactive mode / motion / density chips
                RowLayout {
                    spacing: M3Tokens.spacing.small

                    Repeater {
                        model: [
                            { label: "0.85x", val: M3Tokens.densityCompact },
                            { label: "1.0x", val: M3Tokens.densityStandard },
                            { label: "1.1x", val: M3Tokens.densityComfortable }
                        ]
                        delegate: M3.Surface {
                            required property var modelData
                            readonly property bool active: Math.abs(Appearance.densityScale - modelData.val) < 0.01
                            implicitWidth: chipText.implicitWidth + M3Tokens.padding.large * 2
                            implicitHeight: M3Tokens.size.controlXS
                            radius: active ? M3Tokens.shape.small : M3Tokens.shape.full
                            surfaceColor: active ? M3Tokens.color.m3primary : M3Tokens.color.m3surfaceContainerHigh

                            M3.StateLayer {
                                id: chipState
                                anchors.fill: parent
                                hovered: chipMouse.containsMouse
                                pressed: chipMouse.pressed
                                color: parent.active ? M3Tokens.color.m3onPrimary : M3Tokens.color.m3onSurface
                            }
                            Text {
                                id: chipText
                                anchors.centerIn: parent
                                text: parent.modelData.label
                                color: parent.active ? M3Tokens.color.m3onPrimary : M3Tokens.color.m3onSurface
                                font.pixelSize: M3Tokens.type.emphasized.labelMedium.size
                                font.weight: M3Tokens.type.emphasized.labelMedium.weight
                            }
                            MouseArea {
                                id: chipMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                onPressed: e => chipState.startRipple(e.x, e.y)
                                onReleased: chipState.finishRipple()
                                onCanceled: chipState.finishRipple()
                                onClicked: Appearance.densityScale = parent.modelData.val
                            }
                        }
                    }

                    M3.Surface {
                        implicitWidth: schemeLabel.implicitWidth + M3Tokens.padding.large * 2
                        implicitHeight: M3Tokens.size.controlXS
                        radius: M3Tokens.shape.full
                        surfaceColor: M3Tokens.color.m3secondaryContainer

                        M3.StateLayer {
                            id: schemeState
                            anchors.fill: parent
                            hovered: schemeMouse.containsMouse
                            pressed: schemeMouse.pressed
                            color: M3Tokens.color.m3onSecondaryContainer
                        }
                        Text {
                            id: schemeLabel
                            anchors.centerIn: parent
                            text: M3Motion.isExpressive ? "Expressive" : "Standard"
                            color: M3Tokens.color.m3onSecondaryContainer
                            font.pixelSize: M3Tokens.type.emphasized.labelMedium.size
                            font.weight: M3Tokens.type.emphasized.labelMedium.weight
                        }
                        MouseArea {
                            id: schemeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onPressed: e => schemeState.startRipple(e.x, e.y)
                            onReleased: schemeState.finishRipple()
                            onCanceled: schemeState.finishRipple()
                            onClicked: Appearance.motionScheme = M3Motion.isExpressive ? "standard" : "expressive"
                        }
                    }
                }
            }

            // 1. Tonal Surface Hierarchy (0..4) + Accent Roles
            ColumnLayout {
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.small

                Text {
                    text: "1. Tonal Surface Elevation (0–4) & Pure Accent Roles"
                    color: M3Tokens.color.m3onSurfaceVariant
                    font.pixelSize: M3Tokens.type.emphasized.labelLarge.size
                    font.weight: M3Tokens.type.emphasized.labelLarge.weight
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: M3Tokens.spacing.small

                    Repeater {
                        model: [
                            { title: "Lowest", level: -1 },
                            { title: "Surface 0", level: 0 },
                            { title: "Low 1", level: 1 },
                            { title: "Container 2", level: 2 },
                            { title: "High 3", level: 3 },
                            { title: "Highest 4", level: 4 }
                        ]
                        delegate: M3.Surface {
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: M3Tokens.dp(66)
                            tonalElevation: modelData.level
                            radius: M3Tokens.shape.large
                            surfaceVariant: modelData.level === 0 ? "outlined" : "solid"

                            ColumnLayout {
                                anchors.centerIn: parent
                                spacing: M3Tokens.dp(2)
                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: parent.parent.modelData.title
                                    color: M3Tokens.color.m3onSurface
                                    font.pixelSize: M3Tokens.type.emphasized.labelMedium.size
                                    font.weight: M3Tokens.type.emphasized.labelMedium.weight
                                }
                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: M3Tokens.tonalSurface(parent.parent.modelData.level).toString()
                                    color: M3Tokens.color.m3onSurfaceVariant
                                    font.pixelSize: M3Tokens.type.monoSmall
                                }
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: M3Tokens.spacing.small

                    Repeater {
                        model: [
                            { name: "Primary", bg: "m3primary", fg: "m3onPrimary" },
                            { name: "Primary Container", bg: "m3primaryContainer", fg: "m3onPrimaryContainer" },
                            { name: "Secondary", bg: "m3secondary", fg: "m3onSecondary" },
                            { name: "Secondary Container", bg: "m3secondaryContainer", fg: "m3onSecondaryContainer" },
                            { name: "Tertiary", bg: "m3tertiary", fg: "m3onTertiary" },
                            { name: "Tertiary Container", bg: "m3tertiaryContainer", fg: "m3onTertiaryContainer" },
                            { name: "Error", bg: "m3error", fg: "m3onError" }
                        ]
                        delegate: M3.Surface {
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: M3Tokens.dp(46)
                            radius: M3Tokens.shape.medium
                            surfaceColor: M3Tokens.color[modelData.bg]

                            Text {
                                anchors.centerIn: parent
                                text: parent.modelData.name
                                color: M3Tokens.color[parent.modelData.fg]
                                font.pixelSize: M3Tokens.type.emphasized.labelMedium.size
                                font.weight: M3Tokens.type.emphasized.labelMedium.weight
                            }
                        }
                    }
                }
            }

            // Middle row: Type Scale & Shape Scale side-by-side
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: M3Tokens.spacing.large

                // 2. Type Scale: Baseline vs Emphasized
                M3.Surface {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredWidth: 52
                    tonalElevation: 1
                    radius: M3Tokens.shape.extraLarge

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: M3Tokens.padding.largeIncreased
                        spacing: M3Tokens.spacing.small

                        Text {
                            text: "2. Type Scale (Baseline vs Emphasized · 30 Styles)"
                            color: M3Tokens.color.m3onSurfaceVariant
                            font.pixelSize: M3Tokens.type.emphasized.labelLarge.size
                            font.weight: M3Tokens.type.emphasized.labelLarge.weight
                        }

                        Repeater {
                            model: [
                                { role: "displaySmall", label: "Display S", base: "Display 36", emph: "Emph 36" },
                                { role: "headlineSmall", label: "Headline S", base: "Headline S Base", emph: "Headline S Emph" },
                                { role: "titleLarge", label: "Title L", base: "Title L Base", emph: "Title L Emph" },
                                { role: "titleMedium", label: "Title M", base: "Title M Base", emph: "Title M Emph" },
                                { role: "bodyLarge", label: "Body L", base: "Body L Base", emph: "Body L Emph" },
                                { role: "bodyMedium", label: "Body M", base: "Body M Base", emph: "Body M Emph" },
                                { role: "labelLarge", label: "Label L", base: "Label L Base", emph: "Label L Emph" },
                                { role: "labelMedium", label: "Label M", base: "Label M Base", emph: "Label M Emph" },
                                { role: "labelSmall", label: "Label S", base: "Label S Base", emph: "Label S Emph" }
                            ]
                            delegate: RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: M3Tokens.spacing.medium

                                Text {
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 50
                                    text: parent.modelData.base
                                    color: M3Tokens.color.m3onSurface
                                    font.pixelSize: M3Tokens.type.baseline[parent.modelData.role].size
                                    font.weight: M3Tokens.type.baseline[parent.modelData.role].weight
                                    font.letterSpacing: M3Tokens.type.baseline[parent.modelData.role].tracking
                                    elide: Text.ElideRight
                                }
                                Text {
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 50
                                    text: parent.modelData.emph
                                    color: M3Tokens.color.m3primary
                                    font.pixelSize: M3Tokens.type.emphasized[parent.modelData.role].size
                                    font.weight: M3Tokens.type.emphasized[parent.modelData.role].weight
                                    font.letterSpacing: M3Tokens.type.emphasized[parent.modelData.role].tracking
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }
                }

                // 3. Shape Scale + Optical Roundness + StateLayer States
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredWidth: 48
                    spacing: M3Tokens.spacing.large

                    // 3a. 10-step Shape Scale
                    M3.Surface {
                        Layout.fillWidth: true
                        tonalElevation: 1
                        radius: M3Tokens.shape.extraLarge
                        implicitHeight: shapeCol.implicitHeight + M3Tokens.padding.largeIncreased * 2

                        ColumnLayout {
                            id: shapeCol
                            anchors.fill: parent
                            anchors.margins: M3Tokens.padding.largeIncreased
                            spacing: M3Tokens.spacing.medium

                            Text {
                                text: "3. 10-Step Shape Scale & Optical Nested Roundness"
                                color: M3Tokens.color.m3onSurfaceVariant
                                font.pixelSize: M3Tokens.type.emphasized.labelLarge.size
                                font.weight: M3Tokens.type.emphasized.labelLarge.weight
                            }

                            GridLayout {
                                Layout.fillWidth: true
                                columns: 5
                                rowSpacing: M3Tokens.spacing.small
                                columnSpacing: M3Tokens.spacing.small

                                Repeater {
                                    model: [
                                        { k: "none", lbl: "0" },
                                        { k: "extraSmall", lbl: "4" },
                                        { k: "small", lbl: "8" },
                                        { k: "medium", lbl: "12" },
                                        { k: "large", lbl: "16" },
                                        { k: "largeIncreased", lbl: "20*" },
                                        { k: "extraLarge", lbl: "28" },
                                        { k: "extraLargeIncreased", lbl: "32*" },
                                        { k: "extraExtraLarge", lbl: "48*" },
                                        { k: "full", lbl: "full" }
                                    ]
                                    delegate: M3.Surface {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        implicitHeight: M3Tokens.dp(46)
                                        tonalElevation: 3
                                        surfaceVariant: "outlined"
                                        radius: modelData.k === "full" ? height / 2 : M3Tokens.shape[modelData.k]

                                        Text {
                                            anchors.centerIn: parent
                                            text: parent.modelData.lbl
                                            color: M3Tokens.color.m3onSurface
                                            font.pixelSize: M3Tokens.type.emphasized.labelSmall.size
                                            font.weight: M3Tokens.type.emphasized.labelSmall.weight
                                        }
                                    }
                                }
                            }

                            // Optical roundness demo: outer 28 - padding 12 = inner 16
                            M3.Surface {
                                Layout.fillWidth: true
                                implicitHeight: M3Tokens.dp(62)
                                tonalElevation: 2
                                radius: M3Tokens.shape.extraLarge

                                M3.Surface {
                                    readonly property int pad: M3Tokens.padding.medium
                                    anchors.fill: parent
                                    anchors.margins: pad
                                    tonalElevation: 4
                                    radius: M3Tokens.innerRadius(parent.radius, pad)

                                    Text {
                                        anchors.centerIn: parent
                                        text: "Optical: outer " + M3Tokens.shape.extraLarge + " − pad " + parent.pad + " = inner " + parent.radius
                                        color: M3Tokens.color.m3onSurface
                                        font.pixelSize: M3Tokens.type.baseline.bodySmall.size
                                        font.weight: M3Tokens.type.baseline.bodySmall.weight
                                    }
                                }
                            }
                        }
                    }

                    // 3b. StateLayer 5-state showcase (pure 8/10/10/16% ink)
                    M3.Surface {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        tonalElevation: 1
                        radius: M3Tokens.shape.extraLarge

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: M3Tokens.padding.largeIncreased
                            spacing: M3Tokens.spacing.medium

                            Text {
                                text: "4. M3.StateLayer (onSurface ink · 8% / 10% / 10% / 16%)"
                                color: M3Tokens.color.m3onSurfaceVariant
                                font.pixelSize: M3Tokens.type.emphasized.labelLarge.size
                                font.weight: M3Tokens.type.emphasized.labelLarge.weight
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: M3Tokens.spacing.small

                                Repeater {
                                    model: [
                                        { label: "Rest\n0%", h: false, f: false, p: false, d: false, dis: false },
                                        { label: "Hover\n8%", h: true, f: false, p: false, d: false, dis: false },
                                        { label: "Focus\n10%", h: false, f: true, p: false, d: false, dis: false },
                                        { label: "Press\n10%", h: false, f: false, p: true, d: false, dis: false },
                                        { label: "Drag\n16%", h: false, f: false, p: false, d: true, dis: false }
                                    ]
                                    delegate: M3.Surface {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        implicitHeight: M3Tokens.dp(62)
                                        tonalElevation: 3
                                        radius: modelData.p ? M3Tokens.shape.small : M3Tokens.shape.large

                                        M3.StateLayer {
                                            anchors.fill: parent
                                            hovered: parent.modelData.h
                                            focused: parent.modelData.f
                                            pressed: parent.modelData.p
                                            dragged: parent.modelData.d
                                            enabled: !parent.modelData.dis
                                            color: M3Tokens.color.m3onSurface
                                            rippleEnabled: false
                                        }

                                        Text {
                                            anchors.centerIn: parent
                                            text: parent.modelData.label
                                            horizontalAlignment: Text.AlignHCenter
                                            color: M3Tokens.color.m3onSurface
                                            font.pixelSize: M3Tokens.type.emphasized.labelSmall.size
                                            font.weight: M3Tokens.type.emphasized.labelSmall.weight
                                        }
                                    }
                                }
                            }

                            // Interactive test button (live ripple + corner morph)
                            M3.Surface {
                                id: demoBtn
                                Layout.fillWidth: true
                                implicitHeight: M3Tokens.size.controlS
                                radius: demoMouse.pressed ? M3Tokens.shape.small : M3Tokens.shape.full
                                surfaceColor: M3Tokens.color.m3primary

                                M3.StateLayer {
                                    id: demoState
                                    anchors.fill: parent
                                    hovered: demoMouse.containsMouse
                                    pressed: demoMouse.pressed
                                    color: M3Tokens.color.m3onPrimary
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: "Interactive Press · Shape Morph + Radial Ripple (" + M3Motion.scheme + ")"
                                    color: M3Tokens.color.m3onPrimary
                                    font.pixelSize: M3Tokens.type.emphasized.labelLarge.size
                                    font.weight: M3Tokens.type.emphasized.labelLarge.weight
                                }

                                MouseArea {
                                    id: demoMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onPressed: e => demoState.startRipple(e.x, e.y)
                                    onReleased: demoState.finishRipple()
                                    onCanceled: demoState.finishRipple()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
