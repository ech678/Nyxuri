"""Contract tests for the shell.desktopwidgets plugin and editor."""

import os
import re
import unittest
from pathlib import Path

from nyxuri.deploy import manifest as engine_manifest

REPO_ROOT = Path(__file__).resolve().parents[2]
PLUGIN_DIR = REPO_ROOT / "shell" / "plugins" / "desktopwidgets"


def _read(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def _view_qml_files():
    stores = {"DesktopWidgetState.qml", "NotesState.qml"}
    out = []
    for root, _, files in os.walk(PLUGIN_DIR):
        for name in sorted(files):
            if name.endswith(".qml") and name not in stores:
                out.append(Path(root) / name)
    return out


class TestDesktopWidgetsPlugin(unittest.TestCase):
    def test_manifest_is_valid_surface_desktop_plugin(self):
        m = engine_manifest.load_manifest(PLUGIN_DIR, namespace="shell.")
        self.assertEqual(m.id, "shell.desktopwidgets")
        self.assertEqual(list(m.kinds), ["surface:desktop"])
        self.assertEqual(m.order, 25)
        self.assertTrue((PLUGIN_DIR / m.entry_points["surface:desktop"]).is_file())
        self.assertTrue(m.settings)
        self.assertEqual(m.settings[0]["id"], "desktop-widgets")
        self.assertTrue((PLUGIN_DIR / m.settings[0]["source"]).is_file())

    def test_catalog_entries_map_to_real_qml_files(self):
        src = _read(PLUGIN_DIR / "WidgetCatalog.js")
        sources = re.findall(r'source:\s*"([^"]+\.qml)"', src)
        self.assertEqual(len(sources), 14)
        for rel in sources:
            with self.subTest(source=rel):
                self.assertTrue((PLUGIN_DIR / rel).is_file(), f"missing widget file: {rel}")

    def test_views_have_no_direct_io_primitives(self):
        for path in _view_qml_files():
            code = _read(path)
            with self.subTest(file=path.relative_to(PLUGIN_DIR)):
                self.assertNotIn("Process {", code)
                self.assertNotIn("FileView {", code)

    def test_no_cross_plugin_imports(self):
        for path in _view_qml_files() + [PLUGIN_DIR / "DesktopWidgetState.qml", PLUGIN_DIR / "NotesState.qml"]:
            code = _read(path)
            with self.subTest(file=path.relative_to(PLUGIN_DIR)):
                self.assertIsNone(re.search(r"import\s+qs\.plugins\.", code))

    def test_no_literal_font_pixel_sizes(self):
        for path in _view_qml_files():
            code = _read(path)
            with self.subTest(file=path.relative_to(PLUGIN_DIR)):
                self.assertIsNone(
                    re.search(r"pixelSize:\s*[0-9]+", code),
                    f"literal font.pixelSize found in {path.relative_to(PLUGIN_DIR)}",
                )

    def test_empty_canvas_cold_start_isolation(self):
        host = _read(PLUGIN_DIR / "DesktopWidgetsHost.qml")
        self.assertIn("DesktopWidgetState.hasInstancesOnScreen", host)
        self.assertIn("active: window.isEditing", host)
        store = _read(PLUGIN_DIR / "DesktopWidgetState.qml")
        self.assertIn("instances: []", store)

    def test_service_leases_are_paired(self):
        vis = _read(PLUGIN_DIR / "widgets" / "visualizer" / "VisualizerWidget.qml")
        self.assertIn("IslandVisualizerService.acquire()", vis)
        self.assertIn("IslandVisualizerService.release()", vis)

        wx = _read(PLUGIN_DIR / "widgets" / "weather" / "WeatherWidget.qml")
        self.assertIn("WeatherService.acquire(", wx)
        self.assertIn("WeatherService.release(", wx)

        uc = _read(PLUGIN_DIR / "widgets" / "usercard" / "UserCardWidget.qml")
        self.assertIn('SystemIdentityService.setUptimeConsumer("desktop-widgets:usercard", true)', uc)
        self.assertIn('SystemIdentityService.setUptimeConsumer("desktop-widgets:usercard", false)', uc)
        self.assertIn("WeatherService.release(", uc)

        store = _read(PLUGIN_DIR / "DesktopWidgetState.qml")
        self.assertIn('SystemMonitorService.setConsumerModules("desktop-widgets"', store)
        self.assertIn('SystemMonitorService.clearConsumer("desktop-widgets")', store)

    def test_todoservice_promoted_to_shared_services(self):
        self.assertTrue((REPO_ROOT / "shell" / "services" / "TodoService.qml").is_file())
        self.assertFalse(
            (REPO_ROOT / "shell" / "plugins" / "sidebars" / "dashboard" / "infotools" / "TodoService.qml").exists()
        )
        self.assertIn("TodoService", _read(PLUGIN_DIR / "widgets" / "todo" / "TodoWidget.qml"))

    def test_drag_and_resize_avoid_feedback_and_stale_release(self):
        frame = _read(PLUGIN_DIR / "WidgetFrame.qml")
        canvas = _read(PLUGIN_DIR / "WidgetCanvas.qml")
        host = _read(PLUGIN_DIR / "DesktopWidgetsHost.qml")

        # Drag and resize must use immutable scenePosition, never root-relative centroid.position
        self.assertNotIn("centroid.position", frame)
        self.assertIn("centroid.scenePosition", frame)

        # Commit must happen before clearing dragging / resizing flags
        self.assertLess(
            frame.index("root.canvasItem.endGroupDrag(root);"),
            frame.index("root.dragging = false;"),
        )
        self.assertLess(
            frame.index("DesktopWidgetState.updateInstance(root.instanceId, {"),
            frame.index("root.resizing = false;"),
        )

        # endGroupDrag must commit liveX/liveY before clearing groupDragActive
        end_fn = canvas[canvas.index("function endGroupDrag"):canvas.index("function nudgeSelected")]
        self.assertIn("initiator.liveX", end_fn)
        self.assertIn("initiator.liveY", end_fn)
        self.assertLess(
            end_fn.index("DesktopWidgetState.updateInstancesBatch(patches, true);"),
            end_fn.index("groupDragActive = false;"),
        )

        # Host Repeater must reuse delegates by id so bringToFront/commit never rebuilds mid-drag
        self.assertIn("ScriptModel {", host)
        self.assertIn('objectProp: "id"', host)

    def test_cookie_clock_and_custom_image_use_pure_qml_shapes(self):
        cookie_face = _read(REPO_ROOT / "shell" / "commons" / "cards" / "cookieclock" / "CookieFace.qml")
        bubble_date = _read(REPO_ROOT / "shell" / "commons" / "cards" / "cookieclock" / "BubbleDate.qml")
        cookie_body = _read(REPO_ROOT / "shell" / "commons" / "cards" / "cookieclock" / "CookieBody.qml")
        custom_image = _read(PLUGIN_DIR / "widgets" / "images" / "CustomImage.qml")

        for name, src in (
            ("CookieFace.qml", cookie_face),
            ("BubbleDate.qml", bubble_date),
            ("CustomImage.qml", custom_image),
        ):
            with self.subTest(file=name):
                self.assertNotIn("import M3Shapes", src)

        self.assertIn("ShapeCanvas {", cookie_face)
        self.assertIn("RoundedPolygon.RoundedPolygon.star(", cookie_face)
        self.assertIn("MaterialShapeCanvas {", bubble_date)
        self.assertIn("MaterialShapeCanvas {", custom_image)
        self.assertIn("MaterialShapeCanvas.Shape.Clover4Leaf", custom_image)
        self.assertIn("root.rotation = 0;", cookie_body)

        inspector = _read(PLUGIN_DIR / "editor" / "WidgetInspectorPopover.qml")
        self.assertIn("stepperWidth:", inspector)


if __name__ == "__main__":
    unittest.main()
