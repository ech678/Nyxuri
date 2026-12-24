import re
import unittest
from tests.utils import REPO_ROOT

SHELL = REPO_ROOT / "shell"
WINDOW = SHELL / "services" / "FilePickerWindow.qml"


def _grid_block():
    source = WINDOW.read_text(encoding="utf-8")
    start = source.index("StyledGridView {")
    end = source.index("FilePickerActionBar {", start)
    return source, source[start:end]


def _item_block(source, id_marker):
    idx = source.index(id_marker)
    line_start = source.rfind("\n", 0, idx) + 1
    indent = len(source[line_start:idx]) - len(source[line_start:idx].lstrip())
    pos = line_start
    while pos > 0:
        prev_start = source.rfind("\n", 0, pos - 1) + 1
        line = source[prev_start:pos]
        if line.strip().endswith("{") and (len(line) - len(line.lstrip())) < indent:
            start = source.index("{", prev_start)
            depth = 0
            for end in range(start, len(source)):
                if source[end] == "{":
                    depth += 1
                elif source[end] == "}":
                    depth -= 1
                    if depth == 0:
                        return source[start:end + 1]
            raise ValueError("unclosed enclosing block: " + id_marker)
        pos = prev_start
    raise ValueError("enclosing block not found: " + id_marker)


class FilePickerViewportChromeTest(unittest.TestCase):
    def test_viewport_mask_is_concentric_with_the_container(self):
        source, grid = _grid_block()
        self.assertIn("import Qt5Compat.GraphicalEffects", source)
        self.assertIn("readonly property real fileGridInset: 10", source)
        self.assertIn("readonly property real fileGridContainerRadius: Appearance.rounding.large", source)
        self.assertIn(
            "readonly property real fileGridRadius: Math.max(0, root.fileGridContainerRadius - root.fileGridInset)",
            source,
        )
        self.assertIn("radius: root.fileGridContainerRadius", source)
        self.assertIn("anchors.margins: root.fileGridInset", grid)
        self.assertIn("clip: true", grid)
        self.assertIn("layer.enabled: true", grid)
        self.assertIn("layer.effect: OpacityMask {", grid)
        self.assertIn("width: fileGrid.width", grid)
        self.assertIn("height: fileGrid.height", grid)
        for corner in ("topLeftRadius", "topRightRadius", "bottomLeftRadius", "bottomRightRadius"):
            self.assertIn(f"{corner}: root.fileGridRadius", grid,
                          f"viewport mask lost its {corner}")

    def test_viewport_footer_keeps_last_row_clear_of_the_mask(self):
        _, grid = _grid_block()
        self.assertRegex(
            grid,
            r"footer:\s*Item\s*\{[^}]*width:\s*fileGrid\.width[^}]*height:\s*M3Tokens\.dp\(24\)[^}]*\}",
            "the grid needs a bottom spacer so the last row clears the rounded viewport",
        )
        spacer = re.search(r"height:\s*M3Tokens\.dp\((\d+)\)", grid)
        self.assertIsNotNone(spacer, "bottom spacer token missing")
        self.assertTrue(20 <= int(spacer.group(1)) <= 26,
                        "bottom spacer must stay in the 20-26 range")

    def test_thumbnail_mask_and_virtualization_are_preserved(self):
        source, grid = _grid_block()
        self.assertIn("cacheBuffer: 0", grid)
        self.assertIn("model: root._folderModelAttached ? folderModel : null", grid)
        self.assertIn("anchors.margins: root.fileGridInset", grid)
        self.assertNotIn("anchors.margins: 10", grid)
        self.assertIn("id: previewMask", grid)
        self.assertIn("maskSource: previewMask", grid)
        self.assertIn("MultiEffect {", grid)
        self.assertIn("radius: Appearance.rounding.normal", grid)
        self.assertIn("function refreshLayout()", source)
        self.assertIn("forceLayout();", source)
        self.assertIn("positionViewAtBeginning()", source)

    def test_window_surface_stays_a_full_bleed_toplevel(self):
        source = WINDOW.read_text(encoding="utf-8")
        background = source[source.index("id: outerBackground"):source.index("CompositorBlurRegion {")]
        self.assertNotIn("radius:", background,
                         "toplevel corners remain compositor-owned; no extra QML radius")
        self.assertIn("backgroundItem: outerBackground", source)


class FilePickerPathPillTest(unittest.TestCase):
    def _source(self):
        return (SHELL / "services" / "FilePickerPathBar.qml").read_text(encoding="utf-8")

    def test_path_pill_has_no_rectangular_clip_and_breadcrumbs_keep_safe_padding(self):
        source = self._source()
        path_bar = _item_block(source, "id: pathBar")
        path_bar_head = path_bar[:path_bar.index("Item {")]
        self.assertIn("radius: Appearance.rounding.full", path_bar_head)
        self.assertNotIn("clip: true", path_bar_head)
        flick = path_bar[path_bar.index("Flickable {"):path_bar.index("Row {")]
        self.assertIn("anchors.leftMargin: 8", flick)
        self.assertIn("anchors.rightMargin: 8", flick)
        self.assertIn("flickableDirection: Flickable.HorizontalFlick", flick)
        self.assertIn("interactive: contentWidth > width", flick)
        self.assertIn("clip: true", flick)
        self.assertIn("buttonRadius: Appearance.rounding.small", source)

    def test_path_editor_stays_centered_inside_the_pill(self):
        source = self._source()
        self.assertIn("id: pathEditorField", source)
        self.assertIn("anchors.fill: parent", source)
        self.assertIn("radius: Appearance.rounding.full", source)
        self.assertIn("onAccepted: root.pathCommitRequested()", source)


if __name__ == "__main__":
    unittest.main()
