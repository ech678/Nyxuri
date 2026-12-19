// Fork & Trim: dux-shell quickshell/Modules/Settings/DesktopWidgetSettings/
// Schema-driven inspector popover reusing Nyxuri Preference* atoms.
// SPDX-License-Identifier: MIT

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.services
import qs.commons.i18n
import ".."
import "../WidgetCatalog.js" as Catalog

Rectangle {
    id: root

    property real hostWidth: 1280
    property real hostHeight: 720
    property real bottomReserved: 96
    property Item targetFrame: null
    property var instanceData: null

    readonly property var catalogEntry: instanceData ? Catalog.byKey(instanceData.key) : null
    readonly property var widgetConfig: instanceData?.config || ({})
    readonly property real margin: NexusStyle.padding.large
    readonly property real popWidth: 340
    readonly property real afterEdge: targetFrame ? (targetFrame.x + targetFrame.width + margin) : margin
    readonly property real beforeEdge: targetFrame ? (targetFrame.x - margin - popWidth) : margin
    readonly property bool placeRight: (hostWidth - margin - afterEdge) >= popWidth || beforeEdge < margin

    function optionVisible(opt) {
        if (!opt || !opt.when)
            return true;
        return root.widgetConfig[opt.when.key] === opt.when.eq;
    }

    x: Math.max(margin, Math.min(hostWidth - margin - width, placeRight ? afterEdge : beforeEdge))
    y: Math.max(margin, Math.min(hostHeight - bottomReserved - height, targetFrame ? targetFrame.y : margin))
    width: root.popWidth
    height: Math.min(hostHeight - bottomReserved - margin * 2, contentCol.implicitHeight + NexusStyle.padding.large * 2)
    radius: NexusStyle.rounding.extraLarge
    color: Appearance.m3colors.m3surfaceContainerHigh
    border.width: 1
    border.color: Appearance.applyAlpha(Appearance.m3colors.m3outlineVariant, 0.5)

    // Absorb pointer events so clicks don't deselect the widget underneath
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
    }

    ColumnLayout {
        id: contentCol

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: NexusStyle.padding.large
        spacing: NexusStyle.spacing.small

        RowLayout {
            Layout.fillWidth: true
            spacing: NexusStyle.spacing.extraSmall

            MaterialSymbol {
                text: root.catalogEntry ? root.catalogEntry.icon : "widgets"
                iconSize: NexusStyle.icon.small
                color: Appearance.m3colors.m3primary
            }

            StyledText {
                Layout.fillWidth: true
                text: root.catalogEntry ? I18n.tr(root.catalogEntry.name) : I18n.tr("Widget")
                font.pixelSize: NexusStyle.font.titleMedium
                font.weight: NexusStyle.font.titleWeight
                color: Appearance.m3colors.m3onSurface
                elide: Text.ElideRight
            }

            IconButton {
                visible: root.catalogEntry && root.catalogEntry.allowMultiple
                iconName: "content_copy"
                controlSize: 32
                iconSize: 18
                tooltipText: I18n.tr("Duplicate")
                onClicked: DesktopWidgetState.duplicateInstance(root.instanceData.id)
            }

            IconButton {
                iconName: "restart_alt"
                controlSize: 32
                iconSize: 18
                tooltipText: I18n.tr("Reset widget")
                onClicked: DesktopWidgetState.resetInstanceConfig(root.instanceData.id)
            }

            IconButton {
                iconName: "delete"
                controlSize: 32
                iconSize: 18
                tooltipText: I18n.tr("Remove widget")
                onClicked: DesktopWidgetState.removeInstances([root.instanceData.id])
            }

            IconButton {
                iconName: "close"
                controlSize: 32
                iconSize: 18
                tooltipText: I18n.tr("Close")
                onClicked: DesktopWidgetState.inspectedId = ""
            }
        }

        StyledFlickable {
            id: inspFlick

            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(440, fieldsCol.implicitHeight)
            clip: true
            contentWidth: width
            contentHeight: fieldsCol.implicitHeight

            ColumnLayout {
                id: fieldsCol

                width: inspFlick.width
                spacing: 2

                // Common appearance controls
                PreferenceToggle {
                    first: true
                    text: I18n.tr("Card background")
                    checked: root.instanceData ? root.instanceData.showBackground !== false : true
                    onToggled: checked => DesktopWidgetState.updateInstance(root.instanceData.id, { showBackground: checked }, true)
                }

                PreferenceSlider {
                    label: I18n.tr("Scale")
                    valueLabel: Math.round(value * 100) + "%"
                    from: 0.5
                    to: 2.5
                    stepSize: 0.05
                    value: root.instanceData ? Number(root.instanceData.scale) : 1.0
                    onCommitted: val => DesktopWidgetState.updateInstance(root.instanceData.id, { scale: val }, true)
                }

                PreferenceSlider {
                    last: !(root.catalogEntry && root.catalogEntry.options && root.catalogEntry.options.length > 0)
                    label: I18n.tr("Opacity")
                    valueLabel: Math.round(value * 100) + "%"
                    from: 0.2
                    to: 1.0
                    stepSize: 0.05
                    value: root.instanceData ? Number(root.instanceData.opacity) : 1.0
                    onCommitted: val => DesktopWidgetState.updateInstance(root.instanceData.id, { opacity: val }, true)
                }

                // Widget-specific schema options
                Repeater {
                    model: root.catalogEntry ? (root.catalogEntry.options || []) : []

                    delegate: Loader {
                        id: optLoader

                        required property var modelData
                        required property int index
                        readonly property bool shown: root.optionVisible(modelData)

                        Layout.fillWidth: true
                        visible: shown
                        active: shown

                        sourceComponent: {
                            switch (modelData.type) {
                            case "switch": return switchComp;
                            case "select": return selectComp;
                            case "slider": return sliderComp;
                            case "spin": return spinComp;
                            case "text": return textComp;
                            case "file": return fileComp;
                            default: return null;
                            }
                        }

                        Component {
                            id: switchComp
                            PreferenceToggle {
                                text: I18n.tr(optLoader.modelData.title)
                                checked: !!root.widgetConfig[optLoader.modelData.key]
                                onToggled: checked => DesktopWidgetState.updateInstanceConfig(root.instanceData.id, optLoader.modelData.key, checked, true)
                            }
                        }

                        Component {
                            id: selectComp
                            PreferenceSelect {
                                label: I18n.tr(optLoader.modelData.title)
                                model: (optLoader.modelData.options || []).map(o => ({ value: o.value, label: I18n.tr(o.label) }))
                                currentValue: String(root.widgetConfig[optLoader.modelData.key] || "")
                                onSelected: val => DesktopWidgetState.updateInstanceConfig(root.instanceData.id, optLoader.modelData.key, val, true)
                            }
                        }

                        Component {
                            id: sliderComp
                            PreferenceSlider {
                                label: I18n.tr(optLoader.modelData.title)
                                from: Number(optLoader.modelData.min)
                                to: Number(optLoader.modelData.max)
                                stepSize: Number(optLoader.modelData.step || 0)
                                value: Number(root.widgetConfig[optLoader.modelData.key] ?? from)
                                valueLabel: stepSize >= 1 ? String(Math.round(value)) : value.toFixed(1)
                                onCommitted: val => DesktopWidgetState.updateInstanceConfig(root.instanceData.id, optLoader.modelData.key, val, true)
                            }
                        }

                        Component {
                            id: spinComp
                            PreferenceStepper {
                                label: I18n.tr(optLoader.modelData.title)
                                stepperWidth: 128
                                from: Number(optLoader.modelData.min)
                                to: Number(optLoader.modelData.max)
                                stepSize: Number(optLoader.modelData.step || 1)
                                value: Math.round(Number(root.widgetConfig[optLoader.modelData.key] ?? from))
                                onMoved: val => DesktopWidgetState.updateInstanceConfig(root.instanceData.id, optLoader.modelData.key, val, true)
                            }
                        }

                        Component {
                            id: textComp
                            PreferenceInput {
                                label: I18n.tr(optLoader.modelData.title)
                                fieldWidth: 160
                                placeholderText: optLoader.modelData.placeholder || ""
                                value: String(root.widgetConfig[optLoader.modelData.key] || "")
                                onEditingFinished: val => DesktopWidgetState.updateInstanceConfig(root.instanceData.id, optLoader.modelData.key, val, true)
                            }
                        }

                        Component {
                            id: fileComp
                            PreferenceInput {
                                label: I18n.tr(optLoader.modelData.title)
                                fieldWidth: 170
                                placeholderText: "/path/to/image.png"
                                value: String(root.widgetConfig[optLoader.modelData.key] || "")
                                onEditingFinished: val => DesktopWidgetState.updateInstanceConfig(root.instanceData.id, optLoader.modelData.key, val, true)
                            }
                        }
                    }
                }
            }
        }
    }
}
