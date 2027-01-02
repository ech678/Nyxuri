import re
import unittest

from tests.utils import SHELL_DIR

ISLAND = SHELL_DIR / "plugins" / "bar" / "island"
FACES = (
    "DiIdle.qml",
    "DiLyrics.qml",
    "DiLyricsArt.qml",
    "DiLyricsLine.qml",
    "DiLyricsSpectrum.qml",
    "DiLyricsVertical.qml",
    "DiNotifs.qml",
    "DiOsd.qml",
    "DiRecording.qml",
    "DiTimers.qml",
)


def read(path):
    return path.read_text(encoding="utf-8")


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


def rectangles(source):
    pattern = re.compile(r"\bRectangle\s*\{")
    for match in pattern.finditer(source):
        start = source.index("{", match.start())
        depth = 0
        for end in range(start, len(source)):
            if source[end] == "{":
                depth += 1
            elif source[end] == "}":
                depth -= 1
                if depth == 0:
                    yield source[start:end + 1]
                    break


def full_bleed(block):
    return bool(re.search(r"anchors\.fill:\s*parent", block) or re.search(r"fill:\s*parent", block))


def opaque(block):
    match = re.search(r"(?m)^\s*color:\s*(.+)$", block)
    if not match:
        return False
    value = match.group(1).strip()
    return value not in ('"transparent"', "transparent")


def direct_body(block):
    body = []
    depth = 0
    for char in block[1:-1]:
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
        elif depth == 0:
            body.append(char)
    return "".join(body)


class IslandCapsuleSafeAreaTest(unittest.TestCase):
    def test_resident_pill_keeps_rectangular_clip_without_offscreen_mask(self):
        source = read(ISLAND / "DynamicIsland.qml")
        pill = item_block(source, "id: pill")
        self.assertIn("clip: true", pill)
        self.assertIn("radius: Math.min(root.width, root.height) / 2", pill)
        self.assertNotIn("layer.enabled", pill)
        self.assertNotIn("layer.effect", pill)
        self.assertNotIn("OpacityMask", pill)
        self.assertNotIn("MultiEffect", pill)
        self.assertIn("Loader {", pill)
        self.assertIn("anchors.fill: parent", pill)
        self.assertNotIn("Qt5Compat.GraphicalEffects", source)

    def test_faces_never_paint_square_opaque_full_bleed_backgrounds(self):
        for name in FACES:
            source = read(ISLAND / name)
            for rectangle in rectangles(source):
                body = direct_body(rectangle)
                if full_bleed(body) and opaque(body):
                    self.assertRegex(
                        body,
                        r"radius:\s*(?:width\s*/\s*2|height\s*/\s*2|Math\.min\(width,\s*height\)\s*/\s*2|root\.radius|artFrame\.radius)",
                        f"{name} has a full-bleed square background",
                    )

    def test_faces_keep_safe_insets_or_concentric_rounding(self):
        idle = read(ISLAND / "DiIdle.qml")
        self.assertIn("width: di.isMaterial ? di.pillHeight : di.pillHeight - 8", idle)
        self.assertIn("x: diIdleRoot.railFace ? (parent.width - width) / 2 : (di.isMaterial ? 0 : 4)", idle)
        self.assertIn("y: diIdleRoot.railFace ? 6 : (parent.height - height) / 2", idle)
        self.assertIn("radius: width / 2", idle)
        self.assertIn("rightMargin: 10", idle)

        lyrics = read(ISLAND / "DiLyrics.qml")
        self.assertIn("radius: Math.min(width, height) / 2", lyrics)
        self.assertIn("M3.StateLayer {", lyrics)
        self.assertIn("radius: lyricsShell.radius", lyrics)
        self.assertIn("readonly property int artLeadMargin: Math.round((di.pillHeight - diLyricsRoot.artSize) / 2)", lyrics)
        self.assertIn("readonly property int artSize: Math.max(18, Math.round(di.pillHeight - 4))", lyrics)
        self.assertIn("readonly property int trailExtent:", lyrics)

        notifs = read(ISLAND / "DiNotifs.qml")
        self.assertIn("rightMargin: 10", notifs)
        self.assertIn("topMargin: 8", notifs)
        self.assertIn("leftMargin: notifIcon.visible ? (di.isMaterial ? 4 : 12) : (di.isMaterial ? 0 : 4)", notifs)

        osd = read(ISLAND / "DiOsd.qml")
        self.assertIn("leftMargin: di.isMaterial ? 0 : 4", osd)
        self.assertIn("rightMargin: 10", osd)

        for name in ("DiTimers.qml", "DiRecording.qml"):
            face = read(ISLAND / name)
            self.assertIn("leftMargin: di.isMaterial ? 4 : 8", face)
            self.assertIn("rightMargin: 10", face)
            self.assertIn("topMargin: 2", face)
            self.assertIn("bottomMargin: 2", face)

        vertical = read(ISLAND / "DiLyricsVertical.qml")
        self.assertIn("readonly property real artSize: Math.max(20, Math.round((di ? di.railCrossSize : 36) - 10))", vertical)
        self.assertIn("anchors.centerIn: parent", vertical)

    def test_art_disc_is_circular_and_masked_to_its_own_radius(self):
        source = read(ISLAND / "DiLyricsArt.qml")
        self.assertIn("radius: width / 2", source)
        self.assertIn("radius: artFrame.radius", source)
        self.assertIn("layer.effect: RoundedMaskEffect", source)
        self.assertNotIn("Qt5Compat", source)
        self.assertNotIn("clip: true", source)

    def test_lyric_line_keeps_its_own_viewport_clip_only(self):
        source = read(ISLAND / "DiLyricsLine.qml")
        self.assertIn("clip: true", source)
        self.assertNotIn("layer.enabled", source)
        self.assertNotIn("OpacityMask", source)


if __name__ == "__main__":
    unittest.main()
