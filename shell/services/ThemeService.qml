pragma Singleton

import QtQuick
import Quickshell
import qs.commons
import qs.services

import qs.services.theme
// Slim theme-mode & Appearance-bridge singleton.
// Palette extraction lives in ColorExtractionService; icon/cursor themes live
// in IconThemeService; template rendering lives in TemplateService.
Singleton {
    id: root

    Binding {
        target: Appearance
        property: "backgroundOpacity"
        value: PersonalizationConfig.shellBackgroundOpacity
    }
    Binding {
        target: Appearance
        property: "contentTransparency"
        value: PersonalizationConfig.shellContentTransparency
    }
    Binding {
        target: Appearance
        property: "cornerRadiusScale"
        value: PersonalizationConfig.shellCornerRadiusScale
    }
    Binding {
        target: Appearance
        property: "densityScale"
        value: PersonalizationConfig.shellDensityScale
    }
    Binding {
        target: Appearance
        property: "motionScheme"
        value: PersonalizationConfig.shellMotionScheme
    }
    Binding {
        target: Appearance
        property: "reducedMotion"
        value: PersonalizationConfig.shellReducedMotion
    }
    Binding {
        target: Appearance
        property: "globalBorderEnabled"
        value: PersonalizationConfig.shellGlobalBorderEnabled
    }
    Binding {
        target: Appearance
        property: "globalBorderOpacity"
        value: PersonalizationConfig.shellGlobalBorderOpacity
    }
    Binding {
        target: Resources
        property: "iconsRoot"
        value: Paths.fileUrl(Paths.iconsDir + "/")
    }
    Binding {
        target: Resources
        property: "iconThemeRevision"
        value: IconThemeService.iconThemeRevision
    }

    readonly property string shellMode: PersonalizationConfig.shellMode
    readonly property string effectiveShellMode: shellMode === "follow" ? PersonalizationConfig.themeMode : shellMode
    readonly property bool pureBlackDark: PersonalizationConfig.pureBlackDark

    function applyConfigToAppearance() {
        Appearance.matugenScheme = PersonalizationConfig.matugenScheme;
        Appearance.matugenMode = PersonalizationConfig.themeMode;
    }

    function setMatugenScheme(value) {
        PersonalizationConfig.setMatugenScheme(value);
        root.applyConfigToAppearance();
        Qt.callLater(ColorExtractionService.regenerateFromCurrentWallpaper);
    }

    function setThemeMode(value, syncExternal) {
        if (syncExternal === undefined)
            syncExternal = true;
        // Same-value no-op: the CLI delegates back over IPC after we spawn
        // it, and without this guard that round trip would loop forever.
        if (PersonalizationConfig.themeMode === value)
            return;
        PersonalizationConfig.setThemeMode(value);
        root.applyConfigToAppearance();
        if (syncExternal) {
            UiPreferences.setDarkMode(PersonalizationConfig.themeMode === "dark");
        } else {
            UiPreferences.darkMode = PersonalizationConfig.themeMode === "dark";
        }
        Qt.callLater(ColorExtractionService.regenerateFromCurrentWallpaper);
    }

    function toggleThemeMode() {
        root.setThemeMode(PersonalizationConfig.themeMode === "dark" ? "light" : "dark");
    }

    Component.onCompleted: {
        root.applyConfigToAppearance();
    }

    Connections {
        target: PersonalizationConfig

        function onMatugenSchemeChanged() {
            root.applyConfigToAppearance();
        }

        function onThemeModeChanged() {
            root.applyConfigToAppearance();
        }
    }

    // System → shell closure: an out-of-band scheme change (nyxuri theme CLI
    // without shell IPC) lands here and regenerates the palette. Same-value
    // emissions no-op, so our own systemThemeWriter writes never loop.
    Connections {
        target: UiPreferences

        function onSystemThemeModeObserved(mode) {
            if (PersonalizationConfig.themeMode !== mode)
                root.setThemeMode(mode, false);
        }
    }
}
