import QtQuick
import QtQuick.Layouts
import ".."
import qs.commons
import qs.services

import qs.services.system
Rectangle {
    id: root

    property int detailLevel: 3
    readonly property string systemUser: SystemIdentityService.accountName
    readonly property string hostName: SystemIdentityService.hostName
    readonly property string distroId: SystemIdentityService.distroId
    readonly property int sidePadding: detailLevel <= 1 ? LockMetrics.outerPadding : LockMetrics.outerPadding * 2
    readonly property int topPadding: LockMetrics.outerPadding
    readonly property int bottomPadding: detailLevel <= 1 ? LockMetrics.outerPadding : LockMetrics.outerPadding * 2
    readonly property int promptSize: 45
    readonly property int fetchFontSize: width >= 533 ? 20 : 17
    readonly property int headerFontSize: width >= 533 ? 20 : 17
    readonly property int lineHeight: width >= 533 ? 31 : 27
    readonly property int lineLabelWidth: width >= 533 ? 61 : 53
    readonly property int bodySpacing: Math.max(18, Math.min(32, Math.floor(bodyRow.height * 0.15)))
    readonly property int contentWidth: Math.max(0, width - sidePadding * 2)
    readonly property int logoColumnWidth: Math.max(118, Math.floor(contentWidth * 0.42))
    readonly property int infoColumnWidth: Math.max(0, contentWidth - (root.width >= 300 ? logoColumnWidth + bodySpacing : 0))

    function distroLogo() {
        const id = String(root.distroId || "").toLowerCase();
        const logos = {
            "arch": "󰣇",
            "archlinux": "󰣇",
            "endeavouros": "",
            "manjaro": "",
            "fedora": "",
            "ubuntu": "",
            "debian": "",
            "opensuse": "",
            "nixos": "",
            "gentoo": "",
            "void": ""
        };
        return logos[id] || "";
    }

    function paletteModel() {
        const colors = [M3Tokens.color.m3primary, M3Tokens.color.m3secondary, M3Tokens.color.m3tertiary, M3Tokens.color.m3primaryContainer, M3Tokens.color.m3secondaryContainer, M3Tokens.color.m3tertiaryContainer, M3Tokens.color.m3primary, M3Tokens.color.m3secondary];
        const count = Math.max(0, Math.min(8, Math.floor(root.infoColumnWidth / 34)));
        return colors.slice(0, count);
    }

    implicitHeight: contentLayout.implicitHeight + topPadding + bottomPadding
    color: M3Tokens.color.m3surfaceContainer
    radius: LockMetrics.cardRadius
    clip: true

    ColumnLayout {
        id: contentLayout

        anchors.fill: parent
        anchors.leftMargin: root.sidePadding
        anchors.rightMargin: root.sidePadding
        anchors.topMargin: root.topPadding
        anchors.bottomMargin: root.bottomPadding
        spacing: M3Tokens.spacing.small

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: false
            visible: root.detailLevel > 0
            spacing: M3Tokens.spacing.medium

            Rectangle {
                Layout.preferredWidth: root.promptSize
                Layout.preferredHeight: root.promptSize
                color: M3Tokens.color.m3primary
                radius: LockMetrics.cardRadiusSmall

                Text {
                    anchors.centerIn: parent
                    text: ">"
                    renderType: M3Tokens.font.renderType
                    font.hintingPreference: M3Tokens.font.hintingPreference
                    color: M3Tokens.color.m3onPrimary
                    font.family: M3Tokens.font.numeric
                    font.pixelSize: root.headerFontSize
                    font.bold: true
                }
            }

            Text {
                Layout.fillWidth: true
                text: "fastfetch"
                renderType: M3Tokens.font.renderType
                font.hintingPreference: M3Tokens.font.hintingPreference
                color: M3Tokens.color.m3onSurface
                font.family: M3Tokens.font.numeric
                font.pixelSize: root.headerFontSize
                font.bold: true
                elide: Text.ElideRight
                verticalAlignment: Text.AlignVCenter
            }
        }

        RowLayout {
            id: bodyRow

            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: root.bodySpacing

            Item {
                Layout.preferredWidth: root.logoColumnWidth
                Layout.fillHeight: true
                Layout.alignment: Qt.AlignVCenter
                visible: root.detailLevel >= 2 && root.width >= 300

                Text {
                    anchors.centerIn: parent
                    text: root.distroLogo()
                    renderType: M3Tokens.font.renderType
                    font.hintingPreference: M3Tokens.font.hintingPreference
                    color: M3Tokens.color.m3primary
                    font.family: M3Tokens.font.numeric
                    font.pixelSize: Math.floor(Math.min(parent.width, parent.height) * 0.94)
                    font.bold: true
                }
            }

            ColumnLayout {
                id: fetchColumn

                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                Layout.leftMargin: root.width >= 300 ? 0 : Math.floor(root.width * 0.1)
                spacing: M3Tokens.spacing.extraSmall

                Text {
                    Layout.fillWidth: true
                    text: root.systemUser + "@" + root.hostName
                    renderType: M3Tokens.font.renderType
                    font.hintingPreference: M3Tokens.font.hintingPreference
                    color: M3Tokens.color.m3primary
                    font.family: M3Tokens.font.numeric
                    font.pixelSize: root.fetchFontSize
                    font.bold: true
                    elide: Text.ElideRight
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 2
                    Layout.topMargin: 1
                    Layout.bottomMargin: 2
                    radius: M3Tokens.dp(1)
                    color: M3Tokens.color.m3onSurfaceVariant
                    opacity: 0.45
                }

                FetchLine {
                    icon: "desktop_windows"
                    label: "OS"
                    value: SystemIdentityService.distroName
                    accent: M3Tokens.color.m3primary
                    visible: root.detailLevel >= 1
                }

                FetchLine {
                    icon: "window"
                    label: "WM"
                    value: SystemIdentityService.wmName
                    accent: M3Tokens.color.m3secondary
                    visible: root.detailLevel >= 1
                }

                FetchLine {
                    icon: "person"
                    label: "USER"
                    value: root.systemUser
                    accent: M3Tokens.color.m3tertiary
                }

                FetchLine {
                    icon: "schedule"
                    label: "UP"
                    value: SystemIdentityService.uptimeText
                    accent: M3Tokens.color.m3secondary
                }

                FetchLine {
                    icon: "memory"
                    label: "KERN"
                    value: SystemIdentityService.kernelRelease
                    accent: M3Tokens.color.m3primary
                    visible: root.detailLevel >= 2
                }

                FetchLine {
                    icon: "terminal"
                    label: "SH"
                    value: SystemIdentityService.shellName
                    accent: M3Tokens.color.m3tertiary
                    visible: root.detailLevel >= 2
                }

                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 6
                    visible: root.detailLevel >= 3
                    spacing: M3Tokens.spacing.small

                    Repeater {
                        model: root.paletteModel()

                        Rectangle {
                            required property var modelData

                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 18
                            radius: M3Tokens.shape.small
                            color: modelData
                        }
                    }
                }
            }
        }
    }

    component FetchLine: RowLayout {
        id: line

        property string icon: ""
        property string label: ""
        property string value: ""
        property color accent: M3Tokens.color.m3primary

        implicitHeight: root.lineHeight
        spacing: M3Tokens.spacing.small

        Text {
            Layout.preferredWidth: 22
            text: line.icon
            renderType: M3Tokens.font.renderType === Text.CurveRendering ? Text.CurveRendering : Text.NativeRendering
            font.hintingPreference: Font.PreferNoHinting
            color: line.accent
            font.family: M3Tokens.font.iconOutlined
            font.pixelSize: M3Tokens.size.iconM
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }

        Text {
            Layout.preferredWidth: root.lineLabelWidth
            text: line.label + ":"
            renderType: M3Tokens.font.renderType
            font.hintingPreference: M3Tokens.font.hintingPreference
            color: line.accent
            font.family: M3Tokens.font.numeric
            font.pixelSize: root.fetchFontSize
            font.bold: true
            elide: Text.ElideRight
        }

        Text {
            Layout.fillWidth: true
            text: line.value || "--"
            renderType: M3Tokens.font.renderType
            font.hintingPreference: M3Tokens.font.hintingPreference
            color: M3Tokens.color.m3onSurface
            font.family: M3Tokens.font.numeric
            font.pixelSize: root.fetchFontSize
            elide: Text.ElideRight
        }
    }
}
