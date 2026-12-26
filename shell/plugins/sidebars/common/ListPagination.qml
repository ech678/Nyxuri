import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.ui.m3 as M3

RowLayout {
    id: root

    property var model: []
    readonly property int pageSize: 5
    property int page: 0
    readonly property int count: model ? model.length : 0
    readonly property int pageCount: Math.max(1, Math.ceil(count / pageSize))
    readonly property int currentPage: Math.max(0, Math.min(page, pageCount - 1))
    readonly property var items: model ? model.slice(currentPage * pageSize, (currentPage + 1) * pageSize) : []

    onPageCountChanged: page = currentPage
    Layout.fillWidth: true
    visible: count > pageSize
    spacing: M3Tokens.spacing.small

    M3.IconButton {
        size: "s"
        variant: "standard"
        icon: "chevron_left"
        accessibleName: I18n.tr("Previous page")
        enabled: root.currentPage > 0
        onClicked: root.page = root.currentPage - 1
    }
    M3.Label {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignHCenter
        role: "bodySmall"
        text: I18n.tr("%1–%2 of %3").arg(root.currentPage * root.pageSize + 1).arg(Math.min(root.count, (root.currentPage + 1) * root.pageSize)).arg(root.count)
        color: M3Tokens.color.m3onSurfaceVariant
    }
    M3.IconButton {
        size: "s"
        variant: "standard"
        icon: "chevron_right"
        accessibleName: I18n.tr("Next page")
        enabled: root.currentPage + 1 < root.pageCount
        onClicked: root.page = root.currentPage + 1
    }
}
