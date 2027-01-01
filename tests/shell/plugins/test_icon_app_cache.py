import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

from tests.utils import SHELL_DIR

QML_RUNNER = Path("/usr/lib/qt6/bin/qml")
APPLICATION_SERVICE = SHELL_DIR / "services" / "shell" / "ApplicationService.qml"
ICON_THEME_SERVICE = SHELL_DIR / "services" / "theme" / "IconThemeService.qml"


class ApplicationServiceCacheContracts(unittest.TestCase):
    def setUp(self):
        self.source = APPLICATION_SERVICE.read_text(encoding="utf-8")

    def test_find_by_id_and_entry_fallbacks_use_indexed_lookups(self):
        source = self.source
        for token in (
            "property var _appIndex: ({",
            "applications: null,",
            "byId: new Map(),",
            "byCommand: null",
            "function _ensureAppIndex() {",
            "if (index.applications === applications)",
            "index.applications = applications;",
            "index.byId.clear();",
            "index.byCommand = null;",
            "const withSuffix = id + \".desktop\";",
            "if (!index.byId.has(withSuffix))",
            "if (!withoutSuffix.endsWith(\".desktop\") && !index.byId.has(withoutSuffix))",
            "const application = root._ensureAppIndex().byId.get(value);",
            "return application || null;",
            "function _commandIndex() {",
            "if (index.byCommand)",
            "const byCommand = new Map();",
            "const command = String(application.execString || application.exec || \"\").trim().split(/\\s+/)[0];",
            "if (commandName !== \"\" && !byCommand.has(commandName))",
            "byCommand.set(commandName, application);",
            "index.byCommand = byCommand;",
        ):
            self.assertIn(token, source)
        find_block = source[source.index("function findById"):source.index("function iconSource")]
        self.assertNotIn("for (const application of root.applications)", find_block)
        self.assertNotIn("withoutSuffix + \".desktop\"", find_block)
        for builtin in ("root.smallSpaceApplication", "root.spaceApplication", "root.settingsApplication"):
            self.assertIn(builtin, find_block)
        refresh_block = source[source.index("function refresh()"):source.index("function getVisibleApplications")]
        self.assertIn("root._appIndex.applications = null;", refresh_block)
        self.assertLess(refresh_block.index("root._appIndex.byId.clear();"), refresh_block.index("root.applications = next;"))
        entry_block = source[source.index("function iconSourceForEntry"):source.index("Connections {")]
        for token in (
            "if (!entry)",
            "return root.iconSource(\"\");",
            "root.findById(entry.id)",
            "const candidate = root._commandIndex().get(commandName);",
            "if (candidate)",
            "return root.iconSource(candidate.icon);",
            "const command = String(entry.exec || \"\").trim().split(/\\s+/)[0];",
        ):
            self.assertIn(token, entry_block)
        self.assertNotIn("for (const candidate of root.applications)", entry_block)

    def test_icon_source_cache_is_bounded_and_revision_scoped(self):
        source = self.source
        for token in (
            "property var _iconCache: ({",
            "revision: -1,",
            "values: new Map()",
        ):
            self.assertIn(token, source)
        icon_block = source[source.index("function iconSource(iconName)"):source.index("function iconSourceForEntry")]
        for token in (
            "const revision = IconThemeService.iconThemeRevision;",
            "const key = value || \"application-x-executable\";",
            "if (cache.revision !== revision)",
            "cache.revision = revision;",
            "cache.values.clear();",
            "if (cache.values.has(key))",
            "return cache.values.get(key);",
            "const resolved = Quickshell.iconPath(key, \"application-x-executable\");",
            "const source = resolved && resolved !== \"\" ? resolved : \"image://icon/application-x-executable\";",
            "if (cache.values.size >= 512)",
            "cache.values.set(key, source);",
            "return Paths.fileUrl(value);",
        ):
            self.assertIn(token, icon_block)
        self.assertLess(icon_block.index("cache.values.has(key)"), icon_block.index("Quickshell.iconPath("))
        self.assertEqual(self.source.count("Timer {"), 1)
        self.assertEqual(self.source.count("Process {"), 1)


class IconThemeServiceCacheContracts(unittest.TestCase):
    def setUp(self):
        self.source = ICON_THEME_SERVICE.read_text(encoding="utf-8")

    def test_resolution_caches_clear_on_icon_theme_revision(self):
        source = self.source
        for token in (
            "property var _iconCache: ({",
            "revision: -1,",
            "entriesRevision: -1,",
            "icons: new Map(),",
            "files: new Map(),",
            "media: new Map()",
            "function _cacheFor(revision) {",
            "const cache = root._iconCache;",
            "if (cache.revision !== revision)",
            "cache.revision = revision;",
            "cache.icons.clear();",
            "cache.files.clear();",
            "cache.media.clear();",
        ):
            self.assertIn(token, source)
        icon_block = source[source.index("function resolveIcon"):source.index("function resolveFileIcons")]
        for token in (
            "const revision = root.iconThemeRevision;",
            "const cache = root._cacheFor(revision);",
            "if (!name)",
            "if (cache.icons.has(name))",
            "return cache.icons.get(name);",
            "const source = Quickshell.iconPath(name, \"image-missing\") || \"image://icon/\" + name;",
            "if (cache.icons.size >= 512)",
            "cache.icons.set(name, source);",
        ):
            self.assertIn(token, icon_block)
        self.assertLess(icon_block.index("root.iconThemeRevision"), icon_block.index("root._cacheFor(revision)"))
        files_block = source[source.index("function resolveFileIcons"):source.index("function mediaIcon")]
        for token in (
            "const revision = root.iconThemeRevision;",
            "const cache = root._cacheFor(revision);",
            "const sources = [];",
            "if (cache.files.has(name))",
            "source = cache.files.get(name);",
            "if (Quickshell.hasThemeIcon(name))",
            "source = Quickshell.iconPath(name, true) || \"\";",
            "if (cache.files.size >= 512)",
            "cache.files.set(name, source);",
            "if (source && sources.indexOf(source) === -1)",
            "return sources;",
        ):
            self.assertIn(token, files_block)
        self.assertLess(files_block.index("root.iconThemeRevision"), files_block.index("root._cacheFor(revision)"))
        self.assertEqual(source.count("root._cacheFor(revision)"), 3)
        self.assertEqual(source.count("Timer {"), 0)
        self.assertEqual(source.count("Process {"), 0)
        self.assertEqual(source.count("CommandRunner.run("), 2)

    def test_media_icon_cache_tracks_theme_and_desktop_entries(self):
        source = self.source
        media_block = source[source.index("function mediaIcon"):source.index("function setCursorTheme")]
        for token in (
            "const revision = root.iconThemeRevision;",
            "const cache = root._cacheFor(revision);",
            "if (cache.entriesRevision !== root._desktopEntriesRevision)",
            "cache.entriesRevision = root._desktopEntriesRevision;",
            "cache.media.clear();",
            "const desktopEntry = player.desktopEntry || \"\";",
            "const identity = player.identity || \"\";",
            r'const key = String(desktopEntry) + "\u0000" + String(identity);',
            "if (cache.media.has(key))",
            "return cache.media.get(key);",
            "const entry = DesktopEntries.heuristicLookup(desktopEntry) || DesktopEntries.heuristicLookup(identity);",
            "const source = entry && entry.icon ? Quickshell.iconPath(entry.icon, true) : \"\";",
            "if (cache.media.size >= 512)",
            "cache.media.set(key, source);",
        ):
            self.assertIn(token, media_block)
        self.assertIn("target: DesktopEntries", source)
        self.assertIn("root._desktopEntriesRevision += 1;", source)


def _write(path: Path, content: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content, encoding="utf-8")


def _build_import_tree(root: Path) -> Path:
    imports = root / "imports"
    files = {
        "Quickshell/qmldir": "module Quickshell\nSingleton 1.0 Singleton.qml\nsingleton Quickshell 1.0 Quickshell.qml\nsingleton DesktopEntries 1.0 DesktopEntries.qml\n",
        "Quickshell/Singleton.qml": "import QtQuick\nItem {}\n",
        "Quickshell/Quickshell.qml": """pragma Singleton
import QtQuick

QtObject {
    id: root
    property var pathCalls: ({})
    property var themeNames: (["file-a", "file-b", "file-missing", "bind-file-a", "bind-file-b"])
    property var themeCalls: ({})

    function iconPath(name, fallback) {
        const key = String(name || "");
        const calls = root.pathCalls;
        const count = (calls[key] || 0) + 1;
        calls[key] = count;
        if (key.indexOf("missing") === 0 || key.endsWith("-missing"))
            return "";
        if (fallback === true)
            return "fileicon:" + key + "#" + count;
        return "resolved:" + key + "#" + count;
    }

    function hasThemeIcon(name) {
        const key = String(name || "");
        const calls = root.themeCalls;
        calls[key] = (calls[key] || 0) + 1;
        return root.themeNames.indexOf(key) >= 0;
    }

    function env(name) {
        return "";
    }
}
""",
        "Quickshell/DesktopEntries.qml": """pragma Singleton
import QtQuick

QtObject {
    id: root
    property var applications: ({ values: [
        { id: "alpha.desktop", name: "Alpha", icon: "alpha-icon", execString: "alpha --flag", exec: "alpha" },
        { id: "beta.desktop", name: "Beta", icon: "beta-icon", execString: "/usr/bin/common --x", exec: "/usr/bin/common" },
        { id: "gamma.desktop.desktop", name: "Gamma", icon: "gamma-icon", execString: "common --y", exec: "common" },
        { id: "noicon.desktop", name: "NoIcon", icon: "", execString: "noicon" },
        { id: "hidden.desktop", name: "Hidden", icon: "hidden-icon", execString: "hidden", noDisplay: true },
        { id: "dup.desktop", name: "Dup A", icon: "dup-a", execString: "dup --a" },
        { id: "dup", name: "Dup B", icon: "dup-b", execString: "dup --b" },
        { id: "afirst.desktop", name: "AFirst", icon: "", execString: "dupcmd --a" },
        { id: "bsecond.desktop", name: "BSecond", icon: "second-icon", execString: "dupcmd --b" },
        { id: "alpha.desktop", name: "Alpha Duplicate", icon: "alpha-dupe", execString: "alpha --dupe" }
    ] })
    property var lookupTable: ({
        "alpha.desktop": { id: "alpha.desktop", icon: "media-icon" },
        "alpha": { id: "alpha", icon: "identity-icon" },
        "noicon.desktop": { id: "noicon.desktop", icon: "" }
    })
    property var lookupCalls: ({})

    function heuristicLookup(name) {
        const key = String(name || "");
        const calls = root.lookupCalls;
        calls[key] = (calls[key] || 0) + 1;
        return root.lookupTable[key] || null;
    }
}
""",
        "Quickshell/Io/qmldir": "module Quickshell.Io\nProcess 1.0 Process.qml\nStdioCollector 1.0 StdioCollector.qml\n",
        "Quickshell/Io/Process.qml": """import QtQuick

QtObject {
    property bool running: false
    property var command: []
    property var stdout: null
    signal exited(int exitCode)
}
""",
        "Quickshell/Io/StdioCollector.qml": """import QtQuick

QtObject {
    property string text: ""
    signal streamFinished()
}
""",
        "qs/qmldir": "module qs\n",
        "qs/commons/qmldir": "module qs.commons\nEmpty 1.0 Empty.qml\n",
        "qs/commons/Empty.qml": "import QtQuick\nQtObject {}\n",
        "qs/commons/i18n/qmldir": "module qs.commons.i18n\nsingleton I18n 1.0 I18n.qml\n",
        "qs/commons/i18n/I18n.qml": """pragma Singleton
import QtQuick

QtObject {
    id: root
    function tr(source) {
        return source;
    }
}
""",
        "qs/services/qmldir": "module qs.services\nsingleton ApplicationService 1.0 ApplicationService.qml\nsingleton IconThemeService 1.0 IconThemeService.qml\nsingleton Paths 1.0 Paths.qml\nsingleton ActionGateway 1.0 ActionGateway.qml\nsingleton PersonalizationConfig 1.0 PersonalizationConfig.qml\nsingleton CompositorDriver 1.0 CompositorDriver.qml\n",
        "qs/services/Paths.qml": """pragma Singleton
import QtQuick

QtObject {
    id: root
    property string xdgDataHome: "/tmp/test-data"
    property string homeDir: "/tmp/test-home"
    function fileUrl(path) {
        return "file://" + String(path || "");
    }
    function scriptPath(group, name) {
        return "/tmp/" + group + "/" + name;
    }
}
""",
        "qs/services/ActionGateway.qml": """pragma Singleton
import QtQuick

QtObject {
    id: root
    function execute(command, context) {
        return true;
    }
    function requestSettingsOpen() {
        return true;
    }
}
""",
        "qs/services/PersonalizationConfig.qml": """pragma Singleton
import QtQuick

QtObject {
    id: root
    property bool ready: true
    property string iconTheme: "TestTheme"
    property string cursorTheme: ""
    property int cursorSize: 24
    property bool cursorHideWhenTyping: true
    property int cursorHideAfterInactiveMs: 1000
    signal settingsLoaded()
    function setCursorTheme(value) {}
    function setCursorSize(value, commit) {}
    function setCursorHideWhenTyping(value) {}
    function setCursorHideAfterInactiveMs(value, commit) {}
    function setIconTheme(value) {}
}
""",
        "qs/services/CompositorDriver.qml": """pragma Singleton
import QtQuick

QtObject {
    id: root
    readonly property bool cursorIntegrationReady: false
    readonly property string cursorLastError: ""
    readonly property bool cursorSyncBusy: false
    readonly property bool supportsCursorConfig: false
    function syncCursorConfig() {}
    function refreshConfig() {}
}
""",
    }
    for relative, content in files.items():
        _write(imports / relative, content)
    services = imports / "qs" / "services"
    theme_dir = services / "theme"
    theme_dir.mkdir(parents=True, exist_ok=True)
    _write(
        imports / "qs" / "services" / "theme" / "qmldir",
        "module qs.services.theme\nsingleton IconThemeService 1.0 IconThemeService.qml\n",
    )
    os.symlink(APPLICATION_SERVICE, services / "ApplicationService.qml")
    os.symlink(ICON_THEME_SERVICE, theme_dir / "IconThemeService.qml")
    os.symlink(ICON_THEME_SERVICE, services / "IconThemeService.qml")
    return imports


PROBE_QML = """import QtQuick
import Quickshell
import qs.services

Item {
    id: root

    property var failures: []
    property string boundFind: ApplicationService.findById("alpha") ? ApplicationService.findById("alpha").name : "none"
    property string boundIcon: ApplicationService.iconSource("alpha-icon")
    property string boundEntry: ApplicationService.iconSourceForEntry({ id: "unknown", icon: "", exec: "dupcmd --x" })
    property string boundResolve: IconThemeService.resolveIcon("bind-single")
    property string boundFiles: IconThemeService.resolveFileIcons(["bind-file-a", "bind-file-b"]).join(",")
    property string boundMedia: IconThemeService.mediaIcon({ desktopEntry: "alpha.desktop", identity: "alpha" })

    function check(name, condition, detail) {
        if (!condition)
            root.failures.push(name + ":" + String(detail));
    }

    Component.onCompleted: {
        try {
            ApplicationService.refresh();

            check("initialFind", root.boundFind === "Alpha", root.boundFind);
            check("refreshCount", ApplicationService.applications.length === 8, ApplicationService.applications.length);
            check("refreshFiltered", ApplicationService.applications.every(app => app.id !== "hidden.desktop"), "hidden entry kept");
            check("refreshDeduped", ApplicationService.applications.filter(app => app.id === "alpha.desktop").length === 1, "duplicate alpha kept");
            check("refreshSorted", ApplicationService.applications[0].name === "AFirst", ApplicationService.applications[0].name);
            check("indexBuilt", ApplicationService._appIndex.applications === ApplicationService.applications, "index token mismatch");
            check("indexById", ApplicationService._appIndex.byId.size === 20, ApplicationService._appIndex.byId.size);

            check("findExact", ApplicationService.findById("alpha.desktop") === ApplicationService.applications.find(app => app.id === "alpha.desktop"), "exact");
            check("findSuffix", ApplicationService.findById("alpha") === ApplicationService.findById("alpha.desktop"), "suffix");
            check("findDoubleSuffix", ApplicationService.findById("alpha.desktop.desktop") === ApplicationService.findById("alpha.desktop"), "double suffix");
            check("findDupOrder", ApplicationService.findById("dup") === ApplicationService.applications.find(app => app.name === "Dup A"), "dup order");
            check("findDupSuffix", ApplicationService.findById("dup.desktop") === ApplicationService.findById("dup"), "dup suffix");
            check("findGammaAlias", ApplicationService.findById("gamma.desktop") === null, "gamma alias should miss");
            check("findGamma", ApplicationService.findById("gamma.desktop.desktop") !== null, "gamma");
            check("findGammaExtra", ApplicationService.findById("gamma.desktop.desktop.desktop") === ApplicationService.findById("gamma.desktop.desktop"), "gamma extra");
            check("findUnknown", ApplicationService.findById("unknown") === null, "unknown");
            check("findEmpty", ApplicationService.findById("") === null, "empty");
            check("findNull", ApplicationService.findById(null) === null, "null");
            check("findSettings", ApplicationService.findById("org.nyxuri.Settings") === ApplicationService.settingsApplication, "settings");
            check("findSpace", ApplicationService.findById("org.nyxuri.Space") === ApplicationService.spaceApplication, "space");
            check("findSmallSpace", ApplicationService.findById("org.nyxuri.SmallSpace") === ApplicationService.smallSpaceApplication, "small space");

            check("iconCacheFirst", ApplicationService.iconSource("app-shared") === "resolved:app-shared#1", ApplicationService.iconSource("app-shared"));
            check("iconCacheHit", ApplicationService.iconSource("app-shared") === "resolved:app-shared#1", ApplicationService.iconSource("app-shared"));
            check("iconPathCalls", Quickshell.pathCalls["app-shared"] === 1, Quickshell.pathCalls["app-shared"]);
            check("iconMissing", ApplicationService.iconSource("missing-app") === "image://icon/application-x-executable", ApplicationService.iconSource("missing-app"));
            ApplicationService.iconSource("missing-app");
            check("iconMissingCalls", Quickshell.pathCalls["missing-app"] === 1, Quickshell.pathCalls["missing-app"]);
            check("iconFileUrl", ApplicationService.iconSource("file:///tmp/a.png") === "file:///tmp/a.png", "file://");
            check("iconImageUrl", ApplicationService.iconSource("image://icon/x") === "image://icon/x", "image://");
            check("iconPath", ApplicationService.iconSource("/tmp/a.png") === "file:///tmp/a.png", "absolute path");
            check("iconEmpty", ApplicationService.iconSource("") === "resolved:application-x-executable#1", ApplicationService.iconSource(""));
            check("boundEntry", root.boundEntry === "resolved:application-x-executable#1", root.boundEntry);

            check("entryById", ApplicationService.iconSourceForEntry({ id: "alpha.desktop", icon: "ignored" }) === "resolved:alpha-icon#1", ApplicationService.iconSourceForEntry({ id: "alpha.desktop", icon: "ignored" }));
            check("entryIcon", ApplicationService.iconSourceForEntry({ id: "absent.desktop", icon: "entry-icon" }) === "resolved:entry-icon#1", ApplicationService.iconSourceForEntry({ id: "absent.desktop", icon: "entry-icon" }));
            check("entryExecFirst", ApplicationService.iconSourceForEntry({ id: "absent.desktop", icon: "", exec: "common --z" }) === "resolved:beta-icon#1", ApplicationService.iconSourceForEntry({ id: "absent.desktop", icon: "", exec: "common --z" }));
            check("entryExecEmptyFirst", ApplicationService.iconSourceForEntry({ id: "absent.desktop", exec: "/usr/bin/dupcmd --q" }) === "resolved:application-x-executable#1", ApplicationService.iconSourceForEntry({ id: "absent.desktop", exec: "/usr/bin/dupcmd --q" }));
            check("entryNull", ApplicationService.iconSourceForEntry(null) === "resolved:application-x-executable#1", ApplicationService.iconSourceForEntry(null));

            check("resolveFirst", IconThemeService.resolveIcon("single-a") === "resolved:single-a#1", IconThemeService.resolveIcon("single-a"));
            check("resolveHit", IconThemeService.resolveIcon("single-a") === "resolved:single-a#1", IconThemeService.resolveIcon("single-a"));
            check("resolveCalls", Quickshell.pathCalls["single-a"] === 1, Quickshell.pathCalls["single-a"]);
            check("resolveMissing", IconThemeService.resolveIcon("single-missing") === "image://icon/single-missing", IconThemeService.resolveIcon("single-missing"));
            IconThemeService.resolveIcon("single-missing");
            check("resolveMissingCalls", Quickshell.pathCalls["single-missing"] === 1, Quickshell.pathCalls["single-missing"]);
            check("resolveEmpty", IconThemeService.resolveIcon("") === "", "resolve empty");
            check("boundResolve", root.boundResolve === "resolved:bind-single#1", root.boundResolve);

            check("filesFirst", IconThemeService.resolveFileIcons(["file-a", "file-b", "file-a", "unknown-file"]).join(",") === "fileicon:file-a#1,fileicon:file-b#1", IconThemeService.resolveFileIcons(["file-a", "file-b", "file-a", "unknown-file"]).join(","));
            IconThemeService.resolveFileIcons(["file-a", "file-b", "unknown-file"]);
            check("filesCalls", Quickshell.pathCalls["file-a"] === 1 && Quickshell.pathCalls["file-b"] === 1, JSON.stringify(Quickshell.pathCalls));
            check("filesThemeCalls", Quickshell.themeCalls["file-a"] === 1 && Quickshell.themeCalls["unknown-file"] === 1, JSON.stringify(Quickshell.themeCalls));
            const firstFiles = IconThemeService.resolveFileIcons(["file-a"]);
            const secondFiles = IconThemeService.resolveFileIcons(["file-a"]);
            check("filesFreshArray", firstFiles !== secondFiles && firstFiles.join(",") === "fileicon:file-a#1", "shared files array");
            check("filesMissing", IconThemeService.resolveFileIcons(["file-missing"]).length === 0, IconThemeService.resolveFileIcons(["file-missing"]).length);
            check("boundFiles", root.boundFiles === "fileicon:bind-file-a#1,fileicon:bind-file-b#1", root.boundFiles);

            check("mediaNull", IconThemeService.mediaIcon(null) === "", "null player");
            check("mediaFirst", IconThemeService.mediaIcon({ desktopEntry: "alpha.desktop", identity: "alpha" }) === "fileicon:media-icon#1", IconThemeService.mediaIcon({ desktopEntry: "alpha.desktop", identity: "alpha" }));
            check("boundMedia", root.boundMedia === "fileicon:media-icon#1", root.boundMedia);
            check("mediaLookupOnce", DesktopEntries.lookupCalls["alpha.desktop"] === 1, DesktopEntries.lookupCalls["alpha.desktop"]);
            check("mediaNoIdentityLookup", DesktopEntries.lookupCalls["alpha"] === undefined, DesktopEntries.lookupCalls["alpha"]);
            IconThemeService.mediaIcon({ desktopEntry: "alpha.desktop", identity: "alpha" });
            check("mediaCacheHit", DesktopEntries.lookupCalls["alpha.desktop"] === 1, DesktopEntries.lookupCalls["alpha.desktop"]);
            check("mediaIdentityFallback", IconThemeService.mediaIcon({ desktopEntry: "unknown.desktop", identity: "alpha" }) === "fileicon:identity-icon#1", IconThemeService.mediaIcon({ desktopEntry: "unknown.desktop", identity: "alpha" }));
            check("mediaNoIcon", IconThemeService.mediaIcon({ desktopEntry: "noicon.desktop", identity: "alpha" }) === "", "noicon");
            check("mediaNoIconNoIdentity", DesktopEntries.lookupCalls["alpha"] === 1, DesktopEntries.lookupCalls["alpha"]);
            check("mediaMiss", IconThemeService.mediaIcon({ desktopEntry: "absent.desktop", identity: "absent" }) === "", "media miss");
            IconThemeService.mediaIcon({ desktopEntry: "absent.desktop", identity: "absent" });
            check("mediaMissCached", DesktopEntries.lookupCalls["absent.desktop"] === 1 && DesktopEntries.lookupCalls["absent"] === 1, JSON.stringify(DesktopEntries.lookupCalls));

            DesktopEntries.lookupTable = {
                "alpha.desktop": { id: "alpha.desktop", icon: "media-icon-2" },
                "alpha": { id: "alpha", icon: "identity-icon" },
                "noicon.desktop": { id: "noicon.desktop", icon: "" }
            };
            DesktopEntries.applications = { values: [
                { id: "alpha.desktop", name: "Alpha New", icon: "alpha-icon", execString: "alpha --new", exec: "alpha" },
                { id: "beta.desktop", name: "Beta", icon: "beta-icon", execString: "/usr/bin/common --x", exec: "/usr/bin/common" }
            ] };
            check("entriesRefresh", ApplicationService.applications.length === 2, ApplicationService.applications.length);
            check("entriesIndexToken", ApplicationService._appIndex.applications === ApplicationService.applications, "token after apps change");
            check("entriesFind", ApplicationService.findById("alpha") === ApplicationService.applications[0] && ApplicationService.findById("gamma.desktop.desktop") === null, "entries find");
            check("boundFindChanged", root.boundFind === "Alpha New", root.boundFind);
            check("entryExecAfterApps", ApplicationService.iconSourceForEntry({ id: "absent.desktop", icon: "", exec: "common --z" }) === "resolved:beta-icon#1", ApplicationService.iconSourceForEntry({ id: "absent.desktop", icon: "", exec: "common --z" }));
            check("entryExecGone", ApplicationService.iconSourceForEntry({ id: "absent.desktop", icon: "", exec: "dupcmd --q" }) === "resolved:application-x-executable#1", ApplicationService.iconSourceForEntry({ id: "absent.desktop", icon: "", exec: "dupcmd --q" }));
            check("boundMediaAfterEntries", root.boundMedia === "fileicon:media-icon-2#1", root.boundMedia);
            check("mediaAfterEntries", IconThemeService.mediaIcon({ desktopEntry: "alpha.desktop", identity: "alpha" }) === "fileicon:media-icon-2#1", IconThemeService.mediaIcon({ desktopEntry: "alpha.desktop", identity: "alpha" }));
            check("mediaLookupAfterEntries", DesktopEntries.lookupCalls["alpha.desktop"] === 2, DesktopEntries.lookupCalls["alpha.desktop"]);
            check("mediaCacheAfterEntries", IconThemeService.mediaIcon({ desktopEntry: "alpha.desktop", identity: "alpha" }) === "fileicon:media-icon-2#1" && DesktopEntries.lookupCalls["alpha.desktop"] === 2, DesktopEntries.lookupCalls["alpha.desktop"]);

            const revisionBefore = IconThemeService.iconThemeRevision;
            PersonalizationConfig.iconTheme = "OtherTheme";
            check("revisionBump", IconThemeService.iconThemeRevision === revisionBefore + 1, IconThemeService.iconThemeRevision);
            check("iconAfterRevision", ApplicationService.iconSource("app-shared") === "resolved:app-shared#2", ApplicationService.iconSource("app-shared"));
            check("iconAfterRevisionCalls", Quickshell.pathCalls["app-shared"] === 2, Quickshell.pathCalls["app-shared"]);
            check("iconMissingAfterRevision", ApplicationService.iconSource("missing-app") === "image://icon/application-x-executable" && Quickshell.pathCalls["missing-app"] === 2, Quickshell.pathCalls["missing-app"]);
            check("boundIconAfterRevision", root.boundIcon === "resolved:alpha-icon#2", root.boundIcon);
            check("boundIconCalls", Quickshell.pathCalls["alpha-icon"] === 2, Quickshell.pathCalls["alpha-icon"]);
            check("resolveAfterRevision", IconThemeService.resolveIcon("single-a") === "resolved:single-a#2", IconThemeService.resolveIcon("single-a"));
            check("resolveMissingAfterRevision", IconThemeService.resolveIcon("single-missing") === "image://icon/single-missing" && Quickshell.pathCalls["single-missing"] === 2, Quickshell.pathCalls["single-missing"]);
            check("boundResolveAfterRevision", root.boundResolve === "resolved:bind-single#2", root.boundResolve);
            check("filesAfterRevision", IconThemeService.resolveFileIcons(["file-a", "file-b"]).join(",") === "fileicon:file-a#2,fileicon:file-b#2", IconThemeService.resolveFileIcons(["file-a", "file-b"]).join(","));
            check("boundFilesAfterRevision", root.boundFiles === "fileicon:bind-file-a#2,fileicon:bind-file-b#2", root.boundFiles);
            check("boundMediaAfterRevision", root.boundMedia === "fileicon:media-icon-2#2", root.boundMedia);
            check("mediaAfterRevision", IconThemeService.mediaIcon({ desktopEntry: "alpha.desktop", identity: "alpha" }) === "fileicon:media-icon-2#2" && DesktopEntries.lookupCalls["alpha.desktop"] === 3, DesktopEntries.lookupCalls["alpha.desktop"]);
            check("entryExecAfterRevision", ApplicationService.iconSourceForEntry({ id: "absent.desktop", icon: "", exec: "common --z" }) === "resolved:beta-icon#2", ApplicationService.iconSourceForEntry({ id: "absent.desktop", icon: "", exec: "common --z" }));

            for (let i = 0; i < 520; i += 1)
                ApplicationService.iconSource("bulk-" + i);
            check("iconCacheBound", ApplicationService._iconCache.values.size <= 512 && ApplicationService._iconCache.values.size > 0, ApplicationService._iconCache.values.size);
            for (let i = 0; i < 520; i += 1)
                IconThemeService.resolveIcon("bulk-theme-" + i);
            check("iconThemeCacheBound", IconThemeService._iconCache.icons.size <= 512 && IconThemeService._iconCache.icons.size > 0, IconThemeService._iconCache.icons.size);
            for (let i = 0; i < 520; i += 1)
                IconThemeService.resolveFileIcons(["bulk-file-" + i]);
            check("fileCacheBound", IconThemeService._iconCache.files.size <= 512 && IconThemeService._iconCache.files.size > 0, IconThemeService._iconCache.files.size);
            for (let i = 0; i < 520; i += 1)
                IconThemeService.mediaIcon({ desktopEntry: "bulk-media-" + i, identity: "" });
            check("mediaCacheBound", IconThemeService._iconCache.media.size <= 512 && IconThemeService._iconCache.media.size > 0, IconThemeService._iconCache.media.size);
        } catch (error) {
            root.failures.push("exception:" + String(error) + ":" + (error && error.stack ? error.stack : ""));
        }
        console.log("PROBE_JSON:" + JSON.stringify({
            failures: root.failures,
            revision: IconThemeService.iconThemeRevision,
            appCount: ApplicationService.applications.length,
            appCacheSize: ApplicationService._appIndex.byId.size,
            iconCacheSize: ApplicationService._iconCache.values.size,
            themeIconCacheSize: IconThemeService._iconCache.icons.size,
            mediaCacheSize: IconThemeService._iconCache.media.size,
            fileCacheSize: IconThemeService._iconCache.files.size
        }));
        Qt.exit(0);
    }
}
"""


class IconAppCacheOffscreen(unittest.TestCase):
    def test_cache_hits_misses_invalidation_and_binding_reactivity(self):
        if not QML_RUNNER.is_file():
            self.skipTest(f"Qt6 qml runner missing at {QML_RUNNER}")

        with tempfile.TemporaryDirectory(prefix="nyxuri-icon-cache-") as tmp:
            root = Path(tmp)
            imports = _build_import_tree(root)
            probe_path = root / "probe.qml"
            probe_path.write_text(PROBE_QML, encoding="utf-8")
            home = root / "home"
            for relative in ("", ".config", ".cache", ".local/share", ".local/state"):
                (home / relative).mkdir(parents=True, exist_ok=True)

            env = os.environ.copy()
            env.update({
                "HOME": str(home),
                "XDG_CONFIG_HOME": str(home / ".config"),
                "XDG_CACHE_HOME": str(home / ".cache"),
                "XDG_DATA_HOME": str(home / ".local/share"),
                "XDG_STATE_HOME": str(home / ".local/state"),
                "QML_IMPORT_PATH": str(imports),
                "QML2_IMPORT_PATH": str(imports),
                "QT_QPA_PLATFORM": "offscreen",
                "QT_ASSUME_STDERR_HAS_CONSOLE": "1",
                "LC_ALL": "C.UTF-8",
            })
            proc = subprocess.run(
                [str(QML_RUNNER), "-I", str(imports), str(probe_path)],
                env=env,
                capture_output=True,
                text=True,
                timeout=25,
                check=False,
            )
            combined = proc.stdout + "\n" + proc.stderr
            self.assertEqual(proc.returncode, 0, f"qml probe failed:\n{combined}")

            ignored = (
                "PROBE_JSON:",
                "Gtk-WARNING",
                "Theme parsing error",
                "Detected locale",
                "Qt depends on a UTF-8 locale",
                "If this causes problems",
            )
            warnings = [
                line for line in combined.splitlines()
                if line.strip()
                and not any(fragment in line for fragment in ignored)
                and any(fragment in line for fragment in ("QML ", "ReferenceError", "TypeError", "Error", "warning", "Binding loop"))
            ]
            self.assertEqual(warnings, [], "unexpected QML warnings/errors:\n" + "\n".join(warnings))

            json_lines = [line for line in combined.splitlines() if "PROBE_JSON:" in line]
            self.assertEqual(len(json_lines), 1, f"missing PROBE_JSON in output:\n{combined}")
            data = json.loads(json_lines[0].split("PROBE_JSON:", 1)[1])
            self.assertEqual(data["failures"], [], data["failures"])
            self.assertEqual(data["revision"], 2)
            self.assertEqual(data["appCount"], 2)
            self.assertGreater(data["appCacheSize"], 0)
            self.assertGreater(data["iconCacheSize"], 0)
            self.assertGreater(data["themeIconCacheSize"], 0)
            self.assertGreater(data["fileCacheSize"], 0)
            self.assertGreater(data["mediaCacheSize"], 0)
            self.assertLessEqual(data["iconCacheSize"], 512)
            self.assertLessEqual(data["themeIconCacheSize"], 512)
            self.assertLessEqual(data["fileCacheSize"], 512)
            self.assertLessEqual(data["mediaCacheSize"], 512)


if __name__ == "__main__":
    unittest.main()
