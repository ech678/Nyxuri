import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.commons.i18n

Rectangle {
    id: root

    property string title: ""
    property string icon: ""
    property alias headerTools: headerToolsLayout.data
    default property alias content: contentLayout.data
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
            if (child.flickableDirection !== undefined && typeof child.contentHeight === "number" && child.contentHeight > 0) {
                return child.contentHeight;
            }
            const nested = findFlickableContentHeight(child);
            if (nested > 0)
                return nested;
        }
        return 0;
    }

    readonly property real desiredContentHeight: {
        const flickHeight = findFlickableContentHeight(contentLayout);
        const bodyHeight = flickHeight > 0 ? flickHeight : contentLayout.implicitHeight;
        return root.outerPadding * 2 + 40 + NexusStyle.spacing.medium + bodyHeight;
    }

    color: "transparent"
    border.color: "transparent"

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: root.outerPadding
        spacing: NexusStyle.spacing.medium

        RowLayout {
            Layout.fillWidth: true
            spacing: NexusStyle.spacing.small

            IconButton {
                visible: root.showBackButton
                iconName: "arrow_back"
                iconSize: NexusStyle.icon.medium
                iconColor: Appearance.m3colors.m3onSurface
                accessibleName: I18n.tr("Back to Quick Settings")
                hoverStateLayerColor: Appearance.m3colors.m3onSurface
                pressedStateLayerColor: Appearance.m3colors.m3onSurface
                onClicked: root.backAction()
            }

            MaterialSymbol {
                visible: !root.showBackButton && root.icon.length > 0
                text: root.icon
                iconSize: NexusStyle.icon.medium
                color: Appearance.m3colors.m3primary
                Layout.preferredWidth: NexusStyle.icon.medium
                Layout.preferredHeight: 40
            }

            Text {
                text: root.title
                font.family: Fonts.ui
                font.weight: NexusStyle.font.titleWeight
                font.pixelSize: NexusStyle.font.titleMedium
                color: Appearance.m3colors.m3onSurface
                Layout.fillWidth: true
                Layout.leftMargin: root.showBackButton ? 0 : NexusStyle.spacing.small
                elide: Text.ElideRight
            }

            RowLayout {
                id: headerToolsLayout
                spacing: NexusStyle.spacing.small
            }
        }

        ColumnLayout {
            id: contentLayout
            Layout.fillWidth: true
            Layout.fillHeight: true
        }
    }
}
