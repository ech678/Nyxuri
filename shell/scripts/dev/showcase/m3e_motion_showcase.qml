import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.ui.m3 as M3

// Material 3 Expressive Phase 3 Motion Physics & Birth-Law Showcase (Dark / Light).
// Pure QML showcase — zero shell services, zero QtQuick.Controls.
Item {
    id: root

    property string mode: "dark"
    readonly property bool isLight: root.mode === "light"

    width: 1440
    height: 900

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

    component BezierCurveCard: M3.Surface {
        id: card
        property string titleText: ""
        property string metaText: ""
        property string badgeText: ""
        property color curveColor: M3Tokens.color.m3primary
        property var curve: [0.38, 1.21, 0.22, 1.0, 1, 1]
        property bool allowOvershoot: true

        tonalElevation: 3
        radius: M3Tokens.shape.large
        animateColor: false
        animateRadius: false
        implicitHeight: 156

        onCurveColorChanged: plotCanvas.requestPaint()
        onCurveChanged: plotCanvas.requestPaint()

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: M3Tokens.padding.medium
            spacing: M3Tokens.spacing.small

            RowLayout {
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.small

                Text {
                    Layout.fillWidth: true
                    text: card.titleText
                    color: M3Tokens.color.m3onSurface
                    font.family: Fonts.ui
                    font.pixelSize: M3Tokens.type.baseline.titleSmall.size
                    font.weight: M3Tokens.type.baseline.titleSmall.weight
                    elide: Text.ElideRight
                }

                M3.Surface {
                    tonalElevation: 2
                    surfaceColor: card.allowOvershoot ? M3Tokens.color.m3primaryContainer : M3Tokens.color.m3secondaryContainer
                    radius: M3Tokens.shape.full
                    animateColor: false
                    animateRadius: false
                    implicitWidth: badgeLbl.implicitWidth + M3Tokens.padding.small * 2
                    implicitHeight: 22

                    Text {
                        id: badgeLbl
                        anchors.centerIn: parent
                        text: card.badgeText
                        color: card.allowOvershoot ? M3Tokens.color.m3onPrimaryContainer : M3Tokens.color.m3onSecondaryContainer
                        font.family: Fonts.ui
                        font.pixelSize: M3Tokens.type.baseline.labelSmall.size
                        font.weight: M3Tokens.type.baseline.labelSmall.weight
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                text: card.metaText
                color: M3Tokens.color.m3onSurfaceVariant
                font.family: Fonts.mono
                font.pixelSize: M3Tokens.type.baseline.labelSmall.size
                elide: Text.ElideRight
            }

            Canvas {
                id: plotCanvas
                Layout.fillWidth: true
                Layout.fillHeight: true
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.clearRect(0, 0, width, height);
                    const padX = 8;
                    const padTop = 22;
                    const padBot = 10;
                    const w = width - padX * 2;
                    const h = height - padTop - padBot;

                    // Target y = 1.0 dashed line
                    ctx.save();
                    ctx.strokeStyle = Qt.rgba(M3Tokens.color.m3outlineVariant.r, M3Tokens.color.m3outlineVariant.g, M3Tokens.color.m3outlineVariant.b, 0.85);
                    ctx.lineWidth = 1;
                    ctx.setLineDash([4, 4]);
                    ctx.beginPath();
                    ctx.moveTo(padX, padTop);
                    ctx.lineTo(padX + w, padTop);
                    ctx.stroke();
                    ctx.setLineDash([]);

                    // Baseline y = 0.0
                    ctx.beginPath();
                    ctx.moveTo(padX, padTop + h);
                    ctx.lineTo(padX + w, padTop + h);
                    ctx.stroke();

                    // Cubic Bezier curve P0(0,0), P1(x1,y1), P2(x2,y2), P3(1,1)
                    const c = card.curve;
                    const mapX = tx => padX + tx * w;
                    const mapY = ty => padTop + (1 - ty) * h;

                    ctx.strokeStyle = card.curveColor;
                    ctx.lineWidth = 2.6;
                    ctx.lineCap = "round";
                    ctx.beginPath();
                    ctx.moveTo(mapX(0), mapY(0));
                    ctx.bezierCurveTo(mapX(c[0]), mapY(c[1]), mapX(c[2]), mapY(c[3]), mapX(1), mapY(1));
                    ctx.stroke();

                    // Endpoints
                    ctx.fillStyle = card.curveColor;
                    ctx.beginPath();
                    ctx.arc(mapX(0), mapY(0), 3.2, 0, Math.PI * 2);
                    ctx.arc(mapX(1), mapY(1), 3.2, 0, Math.PI * 2);
                    ctx.fill();
                    ctx.restore();
                }
            }
        }
    }

    component RevealDemoTile: M3.Surface {
        id: tile
        property string demoTitle: ""
        property string demoSubtitle: ""
        property string edge: "top"
        property string modeName: "grow"
        property string badge: ""

        tonalElevation: 3
        radius: M3Tokens.shape.large
        animateColor: false
        animateRadius: false
        implicitHeight: 162

        // Origin anchor indicator bar/dot
        Rectangle {
            visible: tile.edge === "top"
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.topMargin: M3Tokens.spacing.small
            width: 48
            height: 4
            radius: M3Tokens.shape.full
            color: M3Tokens.color.m3primary
        }
        Rectangle {
            visible: tile.edge === "bottom"
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottomMargin: M3Tokens.spacing.small
            width: 56
            height: 4
            radius: M3Tokens.shape.full
            color: M3Tokens.color.m3primary
        }
        Rectangle {
            visible: tile.edge === "left"
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: M3Tokens.spacing.small
            width: 4
            height: 48
            radius: M3Tokens.shape.full
            color: M3Tokens.color.m3primary
        }
        Rectangle {
            visible: tile.edge === "center"
            anchors.centerIn: parent
            width: 10
            height: 10
            radius: M3Tokens.shape.full
            color: M3Tokens.color.m3primary
            opacity: 0.35
        }

        M3.RevealContainer {
            id: demoReveal
            anchors.fill: parent
            anchors.margins: M3Tokens.padding.large
            open: true
            originEdge: tile.edge
            revealMode: tile.modeName
            speed: M3Motion.fast

            M3.Surface {
                anchors.fill: parent
                tonalElevation: 1
                radius: M3Tokens.innerRadius(M3Tokens.shape.large, M3Tokens.padding.large)
                surfaceVariant: "outlined"
                animateColor: false
                animateRadius: false

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: M3Tokens.padding.medium
                    spacing: M3Tokens.spacing.extraSmall

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: tile.demoTitle
                            color: M3Tokens.color.m3onSurface
                            font.family: Fonts.ui
                            font.pixelSize: M3Tokens.type.baseline.titleSmall.size
                            font.weight: M3Tokens.type.baseline.titleSmall.weight
                        }
                        Text {
                            text: demoReveal.phase.toUpperCase()
                            color: M3Tokens.color.m3primary
                            font.family: Fonts.mono
                            font.pixelSize: M3Tokens.type.baseline.labelSmall.size
                            font.weight: Font.Bold
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: tile.demoSubtitle
                        color: M3Tokens.color.m3onSurfaceVariant
                        font.family: Fonts.ui
                        font.pixelSize: M3Tokens.type.baseline.bodySmall.size
                    }

                    Item { Layout.fillHeight: true }

                    Text {
                        text: tile.badge
                        color: M3Tokens.color.m3secondary
                        font.family: Fonts.mono
                        font.pixelSize: M3Tokens.type.baseline.labelSmall.size
                    }
                }
            }
        }
    }

    component MetricChip: M3.Surface {
        id: chip
        property string label: ""
        property string valueText: ""
        property string deltaText: ""
        tonalElevation: 2
        radius: M3Tokens.shape.large
        animateColor: false
        animateRadius: false
        implicitHeight: 82

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: M3Tokens.padding.medium
            spacing: 2

            Text {
                text: chip.label
                color: M3Tokens.color.m3onSurfaceVariant
                font.family: Fonts.ui
                font.pixelSize: M3Tokens.type.baseline.labelMedium.size
                font.weight: M3Tokens.type.baseline.labelMedium.weight
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.small

                Text {
                    text: chip.valueText
                    color: M3Tokens.color.m3onSurface
                    font.family: Fonts.mono
                    font.pixelSize: M3Tokens.type.baseline.headlineSmall.size
                    font.weight: Font.Bold
                }

                Text {
                    text: chip.deltaText
                    color: M3Tokens.color.m3primary
                    font.family: Fonts.mono
                    font.pixelSize: M3Tokens.type.baseline.labelMedium.size
                    font.weight: Font.Medium
                }
            }
        }
    }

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
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: "M3 Expressive · Phase 3 Motion & Birth-Law Showcase"
                        color: M3Tokens.color.m3onSurface
                        font.family: Fonts.ui
                        font.pixelSize: M3Tokens.type.baseline.headlineMedium.size
                        font.weight: M3Tokens.type.emphasized.headlineMedium.weight
                    }

                    Text {
                        text: "Single physics truth (M3Motion) · Spatial / Effects decoupling · Unified M3.RevealContainer"
                        color: M3Tokens.color.m3onSurfaceVariant
                        font.family: Fonts.ui
                        font.pixelSize: M3Tokens.type.baseline.bodyMedium.size
                    }
                }

                M3.Surface {
                    tonalElevation: 2
                    surfaceColor: M3Tokens.color.m3tertiaryContainer
                    radius: M3Tokens.shape.full
                    animateColor: false
                    animateRadius: false
                    implicitWidth: modePill.implicitWidth + M3Tokens.padding.large * 2
                    implicitHeight: 36

                    Text {
                        id: modePill
                        anchors.centerIn: parent
                        text: (root.isLight ? "LIGHT" : "DARK") + " · " + M3Motion.scheme.toUpperCase()
                        color: M3Tokens.color.m3onTertiaryContainer
                        font.family: Fonts.mono
                        font.pixelSize: M3Tokens.type.baseline.labelLarge.size
                        font.weight: Font.Bold
                    }
                }
            }

            // Panel A: Motion Physics Schemes
            M3.Surface {
                Layout.fillWidth: true
                tonalElevation: 1
                radius: M3Tokens.shape.extraLarge
                animateColor: false
                animateRadius: false
                implicitHeight: panelACol.implicitHeight + M3Tokens.padding.large * 2

                ColumnLayout {
                    id: panelACol
                    anchors.fill: parent
                    anchors.margins: M3Tokens.padding.large
                    spacing: M3Tokens.spacing.medium

                    Text {
                        text: "A. Motion Physics Schemes — Spatial (Overshoot) vs Effects & Exit (Critically Damped)"
                        color: M3Tokens.color.m3onSurface
                        font.family: Fonts.ui
                        font.pixelSize: M3Tokens.type.baseline.titleMedium.size
                        font.weight: M3Tokens.type.baseline.titleMedium.weight
                    }

                    GridLayout {
                        Layout.fillWidth: true
                        columns: 4
                        columnSpacing: M3Tokens.spacing.medium
                        rowSpacing: M3Tokens.spacing.medium

                        BezierCurveCard {
                            Layout.fillWidth: true
                            titleText: "Expressive Fast Spatial"
                            metaText: "k=800 · ζ=0.6 · 350ms"
                            badgeText: "SPATIAL"
                            curveColor: M3Tokens.color.m3primary
                            curve: M3Motion.expressive.fastSpatial.bezierCurve
                            allowOvershoot: true
                        }
                        BezierCurveCard {
                            Layout.fillWidth: true
                            titleText: "Expressive Default Spatial"
                            metaText: "k=380 · ζ=0.8 · 500ms"
                            badgeText: "SPATIAL"
                            curveColor: M3Tokens.color.m3primary
                            curve: M3Motion.expressive.defaultSpatial.bezierCurve
                            allowOvershoot: true
                        }
                        BezierCurveCard {
                            Layout.fillWidth: true
                            titleText: "Standard Default Spatial"
                            metaText: "k=700 · ζ=0.9 · 500ms"
                            badgeText: "STD"
                            curveColor: M3Tokens.color.m3tertiary
                            curve: M3Motion.standard.defaultSpatial.bezierCurve
                            allowOvershoot: true
                        }
                        BezierCurveCard {
                            Layout.fillWidth: true
                            titleText: "Effects & Exit Spatial"
                            metaText: "ζ=1.0 · 150ms / exit 200ms"
                            badgeText: "NO BOUNCE"
                            curveColor: M3Tokens.color.m3secondary
                            curve: M3Motion.exitSpatial.bezierCurve
                            allowOvershoot: false
                        }
                    }
                }
            }

            // Panel B: Birth-Law M3.RevealContainer Matrix
            M3.Surface {
                Layout.fillWidth: true
                tonalElevation: 1
                radius: M3Tokens.shape.extraLarge
                animateColor: false
                animateRadius: false
                implicitHeight: panelBCol.implicitHeight + M3Tokens.padding.large * 2

                ColumnLayout {
                    id: panelBCol
                    anchors.fill: parent
                    anchors.margins: M3Tokens.padding.large
                    spacing: M3Tokens.spacing.medium

                    Text {
                        text: "B. Unified Birth-Law Container (M3.RevealContainer) — 4 Live Origin Archetypes"
                        color: M3Tokens.color.m3onSurface
                        font.family: Fonts.ui
                        font.pixelSize: M3Tokens.type.baseline.titleMedium.size
                        font.weight: M3Tokens.type.baseline.titleMedium.weight
                    }

                    GridLayout {
                        Layout.fillWidth: true
                        columns: 4
                        columnSpacing: M3Tokens.spacing.medium

                        RevealDemoTile {
                            Layout.fillWidth: true
                            demoTitle: "Bar / Tray Popup"
                            demoSubtitle: "Grows downward from capsule"
                            edge: "top"
                            modeName: "grow"
                            badge: "origin: top · mode: grow"
                        }
                        RevealDemoTile {
                            Layout.fillWidth: true
                            demoTitle: "Edge Drawer"
                            demoSubtitle: "Slides cleanly without fading"
                            edge: "bottom"
                            modeName: "slide"
                            badge: "origin: bottom · mode: slide"
                        }
                        RevealDemoTile {
                            Layout.fillWidth: true
                            demoTitle: "Floating Sidebar"
                            demoSubtitle: "Controller drives 3 card stack"
                            edge: "left"
                            modeName: "grow"
                            badge: "origin: left · mode: grow"
                        }
                        RevealDemoTile {
                            Layout.fillWidth: true
                            demoTitle: "Session / Dialog"
                            demoSubtitle: "Centered scale + effects fade"
                            edge: "center"
                            modeName: "grow"
                            badge: "origin: center · mode: grow"
                        }
                    }
                }
            }

            // Panel C: Phase 3 Ratchet Ledger
            M3.Surface {
                Layout.fillWidth: true
                Layout.fillHeight: true
                tonalElevation: 1
                radius: M3Tokens.shape.extraLarge
                animateColor: false
                animateRadius: false

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: M3Tokens.padding.large
                    spacing: M3Tokens.spacing.medium

                    Text {
                        text: "C. Phase 3 Ratchet Gate Ledger (tests/shell/ui/test_m3e_design_gates.py)"
                        color: M3Tokens.color.m3onSurface
                        font.family: Fonts.ui
                        font.pixelSize: M3Tokens.type.baseline.titleMedium.size
                        font.weight: M3Tokens.type.baseline.titleMedium.weight
                    }

                    GridLayout {
                        Layout.fillWidth: true
                        columns: 5
                        columnSpacing: M3Tokens.spacing.medium

                        MetricChip {
                            Layout.fillWidth: true
                            label: "NumberAnimation"
                            valueText: "27"
                            deltaText: "← 419 (-93.6%)"
                        }
                        MetricChip {
                            Layout.fillWidth: true
                            label: "ColorAnimation"
                            valueText: "0"
                            deltaText: "← 72 (-100%)"
                        }
                        MetricChip {
                            Layout.fillWidth: true
                            label: "Hardcoded Duration"
                            valueText: "25"
                            deltaText: "← 108 (-76.9%)"
                        }
                        MetricChip {
                            Layout.fillWidth: true
                            label: ".createObject() Factories"
                            valueText: "0"
                            deltaText: "← 23 (-100%)"
                        }
                        MetricChip {
                            Layout.fillWidth: true
                            label: "ElementMoveAnimation"
                            valueText: "0"
                            deltaText: "← 17 (deleted)"
                        }
                    }

                    Item { Layout.fillHeight: true }
                }
            }
        }
    }
}
