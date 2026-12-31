pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.theme
import qs.ui
import qs.commons.i18n

ColumnLayout {
    id: root

    property var parentModal: null

    signal deleteRequested(var templateEntry)

    Layout.fillWidth: true
    spacing: M3Tokens.spacing.medium

    function dismissAddForm() {
        templateGridSection.dismissAddForm();
    }

    function closeChildWindows() {
        templateGridSection.closeChildWindows();
    }

    InlineStatusBanner {
        Layout.fillWidth: true
        visible: TemplateService.error !== ""
        tone: "error"
        message: TemplateService.error
    }

    InlineStatusBanner {
        Layout.fillWidth: true
        visible: TemplateService.paletteError !== ""
        tone: "error"
        message: I18n.tr("Unable to read the generated palette") + ": " + TemplateService.paletteError
    }

    InlineStatusBanner {
        Layout.fillWidth: true
        visible: TemplateService.mirrorError !== ""
        tone: "error"
        message: I18n.tr("Failed to write the Noctalia palette mirror") + ": " + TemplateService.mirrorError
    }

    InlineStatusBanner {
        Layout.fillWidth: true
        visible: ColorExtractionService.generationError !== ""
        tone: "error"
        message: I18n.tr("Color extraction failed") + ": " + ColorExtractionService.generationError
    }

    InlineStatusBanner {
        Layout.fillWidth: true
        visible: !templateGridSection.addExpanded && TemplateService.operationError !== ""
        tone: "error"
        message: TemplateService.operationError
    }

    TemplateGridSection {
        id: templateGridSection

        parentModal: root.parentModal
        onDeleteRequested: template => root.deleteRequested(template)
    }
}
