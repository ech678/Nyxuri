pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.services.bar
import qs.ui
import qs.ui.m3 as M3
import qs.ui.containers
import qs.ui.preferences

// Unified LengthSpec editor (Noctalia v5): supports logical pixels (0..600)
// OR percentage of bar span ("0%".."49%") with a compact unit switcher.
ConnectedRect {
    id: root

    property string icon: "space_bar"
    property string label: ""
    property string subtext: ""
    property var value: 16
    property bool modified: false

    signal changed(var newValue)
    signal resetRequested

    readonly property var isPreferenceRow: true
    readonly property bool isPercent: BarDefaults.isPercentLength(root.value)
    readonly property int numericValue: {
        if (root.isPercent)
            return Math.max(0, Math.min(49, Math.round(Number(String(root.value).slice(0, -1)))));
        const n = Number(root.value);
        return isFinite(n) ? Math.max(0, Math.min(600, Math.round(n))) : 0;
    }

    Layout.fillWidth: true
    implicitHeight: col.implicitHeight + M3Tokens.padding.medium * 2

    ColumnLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: M3Tokens.padding.largeIncreased
        anchors.rightMargin: M3Tokens.padding.medium
        spacing: M3Tokens.spacing.extraSmall

        RowLayout {
            Layout.fillWidth: true
            spacing: M3Tokens.spacing.small

            MaterialSymbol {
                visible: root.icon !== ""
                text: root.icon
                iconSize: M3Tokens.size.iconS
                color: M3Tokens.color.m3onSurfaceVariant
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                M3.Label {
                    Layout.fillWidth: true
                    role: "bodyMedium"
                    color: M3Tokens.color.m3onSurface
                    text: root.label
                }

                M3.Label {
                    visible: root.subtext !== ""
                    Layout.fillWidth: true
                    role: "bodySmall"
                    color: M3Tokens.color.m3onSurfaceVariant
                    text: root.subtext
                }
            }

            M3.Label {
                role: "labelMedium"
                color: M3Tokens.color.m3primary
                text: BarDefaults.formatLengthSpec(root.value)
            }

            M3.ButtonGroup {
                variant: "connected"
                size: "xs"
                buttonVariant: "tonal"
                selectionMode: "single"
                selectionRequired: true
                model: [
                    { label: "px", value: "px" },
                    { label: "%", value: "pct" }
                ]
                selectedIndex: root.isPercent ? 1 : 0
                onItemClicked: idx => {
                    if (idx === 1 && !root.isPercent)
                        root.changed(Math.min(49, Math.max(0, Math.round(root.numericValue / 10))) + "%");
                    else if (idx === 0 && root.isPercent)
                        root.changed(Math.min(600, root.numericValue * 10));
                }
            }

            M3.IconButton {
                visible: root.modified
                size: "xs"
                widthVariant: "narrow"
                variant: "standard"
                icon: "restart_alt"
                accessibleName: I18n.tr("Reset to default")
                onClicked: root.resetRequested()
            }
        }

        M3.Slider {
            Layout.fillWidth: true
            from: 0
            to: root.isPercent ? 49 : 300
            stepSize: 1
            value: Math.min(root.isPercent ? 49 : 300, root.numericValue)
            onMoved: {
                const v = Math.round(value);
                root.changed(root.isPercent ? (v + "%") : v);
            }
        }
    }
}
