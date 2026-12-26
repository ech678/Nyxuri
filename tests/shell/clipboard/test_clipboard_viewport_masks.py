import re
import unittest

from tests.utils import SHELL_DIR

CLIPBOARD = SHELL_DIR / "plugins" / "clipboard"


def read(name):
    return (CLIPBOARD / name).read_text(encoding="utf-8")


def block(source, marker):
    start = source.index("{", source.index(marker))
    depth = 0
    for end in range(start, len(source)):
        if source[end] == "{":
            depth += 1
        elif source[end] == "}":
            depth -= 1
            if depth == 0:
                return source[start:end + 1]
    raise ValueError("unclosed block: " + marker)


def item_block(source, id_marker):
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


class ClipboardViewportMaskTest(unittest.TestCase):
    def test_masonry_flickable_rounds_both_ends_and_scrolls_clear(self):
        source = read("ClipboardMasonryView.qml")
        self.assertIn("import Qt5Compat.GraphicalEffects", source)
        self.assertRegex(source, r"viewportMaskRadius:\s*NexusStyle\.rounding\.largeIncreased")
        self.assertRegex(source, r"bottomSpacer:\s*NexusStyle\.rounding\.largeIncreased\s*\+\s*NexusStyle\.spacing\.small")
        flick = block(source, "Flickable {")
        self.assertRegex(flick, r"clip:\s*true")
        self.assertRegex(flick, r"layer\.effect:\s*OpacityMask\s*\{")
        self.assertRegex(flick, r"width:\s*flickable\.width")
        self.assertRegex(flick, r"height:\s*flickable\.height")
        for corner in ("topLeftRadius", "topRightRadius", "bottomLeftRadius", "bottomRightRadius"):
            self.assertRegex(flick, corner + r":\s*flickable\.maskRadius")
        self.assertRegex(flick, r"contentHeight:[\s\S]*?root\.bottomSpacer")

    def test_entry_list_viewport_rounds_rows_and_adds_footer_space(self):
        source = read("ClipboardEntryList.qml")
        self.assertIn("import Qt5Compat.GraphicalEffects", source)
        self.assertRegex(source, r"viewportMaskRadius:\s*NexusStyle\.rounding\.large\b")
        self.assertRegex(source, r"bottomSpacer:\s*NexusStyle\.rounding\.large\s*\+\s*NexusStyle\.spacing\.small")
        view = block(source, "ListView {")
        self.assertRegex(view, r"clip:\s*true")
        self.assertRegex(view, r"layer\.effect:\s*OpacityMask\s*\{")
        self.assertRegex(view, r"width:\s*listView\.width")
        self.assertRegex(view, r"height:\s*listView\.height")
        self.assertRegex(view, r"bottomLeftRadius:\s*listView\.maskRadius")
        self.assertRegex(view, r"footer:\s*Item\s*\{[\s\S]*?width:\s*listView\.width[\s\S]*?height:\s*root\.bottomSpacer")

    def test_preview_pane_masks_text_and_concentric_image_radius(self):
        source = read("ClipboardPreviewPane.qml")
        self.assertRegex(
            source,
            r"radius:\s*M3Tokens\.innerRadius\(NexusStyle\.rounding\.large,\s*NexusStyle\.padding\.small\)",
        )
        text_scroll = item_block(source, "id: textScroll")
        self.assertRegex(text_scroll, r"clip:\s*true")
        self.assertRegex(text_scroll, r"layer\.effect:\s*OpacityMask\s*\{")
        self.assertRegex(text_scroll, r"topLeftRadius:\s*0")
        self.assertRegex(text_scroll, r"topRightRadius:\s*0")
        self.assertRegex(text_scroll, r"bottomLeftRadius:\s*textScroll\.maskRadius")
        self.assertRegex(text_scroll, r"bottomRightRadius:\s*textScroll\.maskRadius")
        self.assertRegex(text_scroll, r"contentHeight:\s*bodyText\.implicitHeight\s*\+\s*textScroll\.bottomSpacer")

    def test_quick_preview_scrim_does_not_cut_rounded_corners(self):
        source = read("ClipboardQuickPreview.qml")
        self.assertRegex(
            source,
            r"color:\s*Appearance\.applyAlpha\(Appearance\.m3colors\.m3scrim,\s*0\.42\)\s*\n\s*radius:\s*0\b",
        )
        self.assertNotIn("radius: NexusStyle.rounding.large", source)


if __name__ == "__main__":
    unittest.main()
