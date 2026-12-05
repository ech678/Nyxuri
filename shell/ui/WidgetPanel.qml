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

    function findFlickableContentHeight(item) {
        if (!item || !item.children)
            return 0;
        for (let i = 0; i < item.children.length; i += 1) {
            const child = item.children[i];
            if (!child || !child.visible)
                continue;
            if (child.flickableDirection !== undefined && typeof child.contentHeight === "number"
                    && child.contentHeight > 0) {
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
        return Appearance.spacing.panelPadding * 2 + 40 + 16 + bodyHeight;
    }

    // 剥离背景色与边框，让底部固定的液态遮罩透出来！
    color: "transparent"
    border.color: "transparent"

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Appearance.spacing.panelPadding
        spacing: 16

        RowLayout {
            Layout.fillWidth: true

            IconButton {
                visible: root.showBackButton
                iconName: "arrow_back"
                iconSize: 22
                iconColor: Appearance.colors.colOnLayer2
                accessibleName: I18n.tr("Back to Quick Settings")
                hoverStateLayerColor: Appearance.colors.colLayer2Hover
                pressedStateLayerColor: Appearance.colors.colLayer2Active
                onClicked: root.backAction()
            }

            MaterialSymbol {
                visible: !root.showBackButton
                text: root.icon
                iconSize: 22
                color: Appearance.colors.colPrimary
                Layout.preferredWidth: 22
                Layout.preferredHeight: 40
            }

            Text {
                text: root.title
                font.family: Fonts.ui
                font.bold: true
                font.pixelSize: NexusStyle.font.bodyLarge
                color: Appearance.colors.colOnLayer2
                Layout.fillWidth: true
                Layout.leftMargin: root.showBackButton ? 0 : 10
                elide: Text.ElideRight
            }

            RowLayout {
                id: headerToolsLayout
                spacing: 12
            }
        }

        ColumnLayout {
            id: contentLayout
            Layout.fillWidth: true
            Layout.fillHeight: true
        }
    }
}
