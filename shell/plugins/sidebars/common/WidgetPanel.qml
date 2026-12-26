import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.commons.i18n

// Clean M3 Expressive submenu shell for Control Center detail views.
// Features a 44dp header with tonal 40dp back button, a real animated
// indeterminate linear progress bar (driven by `busy`), main body slot,
// and an optional pinned `footer` row.
Item {
    id: root

    property string title: ""
    property string icon: ""
    property bool busy: false
    property alias headerTools: headerToolsLayout.data
    default property alias content: contentLayout.data
    property alias footer: footerSlot.data
    property var closeAction: () => {}
    property bool showBackButton: false
    property var backAction: closeAction
    property real outerPadding: 0

    function findFlickableContentHeight(item) {
        if (!item || !item.children)
            return 0;
        for (let i = 0; i < item.children.length; i += 1) {
            const child = item.children[i];
            if (!child || !child.visible)
                continue;
            if (child.flickableDirection !== undefined && typeof child.contentHeight === "number" && child.contentHeight > 0)
                return child.contentHeight;
            const nested = findFlickableContentHeight(child);
            if (nested > 0)
                return nested;
        }
        return 0;
    }

    readonly property real desiredContentHeight: {
        const flickHeight = findFlickableContentHeight(contentLayout);
        const bodyHeight = flickHeight > 0 ? flickHeight : contentLayout.implicitHeight;
        const footerHeight = footerSlot.visible ? (footerSlot.implicitHeight + M3Tokens.spacing.small) : 0;
        return root.outerPadding * 2 + M3Tokens.dp(44) + M3Tokens.spacing.small + bodyHeight + footerHeight;
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: root.outerPadding
        spacing: M3Tokens.spacing.small

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: M3Tokens.dp(44)
            spacing: M3Tokens.spacing.small

            M3.IconButton {
                visible: root.showBackButton
                size: "s"
                variant: "tonal"
                icon: "arrow_back"
                accessibleName: I18n.tr("Back to Quick Settings")
                onClicked: root.backAction()
            }

            MaterialSymbol {
                visible: !root.showBackButton && root.icon.length > 0
                text: root.icon
                iconSize: M3Tokens.size.iconM
                color: M3Tokens.color.m3primary
                Layout.preferredWidth: M3Tokens.size.iconM
                Layout.preferredHeight: M3Tokens.dp(40)
            }

            M3.Label {
                Layout.fillWidth: true
                Layout.leftMargin: root.showBackButton ? M3Tokens.padding.extraSmall : M3Tokens.spacing.small
                role: "titleMedium"
                emphasized: true
                text: root.title
                color: M3Tokens.color.m3onSurface
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            RowLayout {
                id: headerToolsLayout
                spacing: M3Tokens.spacing.extraSmall
            }
        }

        // Real animated indeterminate M3 linear progress indicator (zero idle cost).
        Item {
            id: progressTrackWrap
            Layout.fillWidth: true
            Layout.preferredHeight: root.busy ? M3Tokens.dp(4) : 0
            opacity: root.busy ? 1 : 0
            clip: true

            Behavior on Layout.preferredHeight {
                enabled: M3Motion.activeFor(root)
                M3.SpatialAnim {
                    speed: M3Motion.fast
                    schemeOverride: "standard"
                }
            }
            Behavior on opacity {
                enabled: M3Motion.activeFor(root)
                M3.EffectsAnim {
                    speed: M3Motion.fast
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: M3Tokens.color.m3primaryContainer

                Rectangle {
                    id: progressBar
                    property real phase: 0.0
                    readonly property real barWidth: Math.max(M3Tokens.dp(32), parent.width * 0.36)

                    width: barWidth
                    height: parent.height
                    radius: height / 2
                    x: -barWidth + phase * (parent.width + barWidth)
                    color: M3Tokens.color.m3primary

                    SequentialAnimation {
                        running: root.busy && root.visible && M3Motion.activeFor(root)
                        loops: Animation.Infinite

                        M3.SpatialAnim {
                            target: progressBar
                            property: "phase"
                            from: 0.0
                            to: 1.0
                            speed: M3Motion.slow
                            schemeOverride: "standard"
                        }
                        PauseAnimation {
                            duration: M3Motion.scaledDuration(120)
                        }
                    }
                }
            }
        }

        ColumnLayout {
            id: contentLayout
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: M3Tokens.spacing.small
        }

        RowLayout {
            id: footerSlot
            Layout.fillWidth: true
            Layout.topMargin: M3Tokens.spacing.extraSmall
            visible: children.length > 0
            spacing: M3Tokens.spacing.small
        }
    }
}
