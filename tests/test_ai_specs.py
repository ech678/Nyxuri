
import re
import unittest
from pathlib import Path


class TestAISpecs(unittest.TestCase):
    """Ensure AI directives, architecture wiki, and index links stay unbroken."""

    def setUp(self):
        self.root_dir = Path(__file__).resolve().parent.parent
        self.wiki_dir = self.root_dir / "llms-wiki"
        self.llms_txt = self.wiki_dir / "llms.txt"
        self.agents_md = self.root_dir / "AGENTS.md"

    # ------------------------------------------------------------------
    # Helpers
    # ------------------------------------------------------------------

    def _live_md_files(self):
        files = [
            self.root_dir / "AGENTS.md",
            self.root_dir / "ROADMAP.md",
            self.root_dir / "shell" / "AGENTS.md",
        ]
        for page in self.wiki_dir.rglob("*.md"):
            files.append(page)
        return files

    @staticmethod
    def _relative_links(text):
        for match in re.findall(r"\]\(([^)]+)\)", text):
            link = match.split("#", 1)[0].strip()
            if link and not link.startswith(("http://", "https://", "mailto:")):
                yield link

    # ------------------------------------------------------------------
    # AGENTS.md contract
    # ------------------------------------------------------------------

    def test_agents_md_exists_and_compact(self):
        """AGENTS.md must exist at root, be concise (~100 lines), and reference routing."""
        self.assertTrue(self.agents_md.is_file(), "AGENTS.md must exist at root")
        content = self.agents_md.read_text(encoding="utf-8")
        lines = content.strip().splitlines()
        self.assertLess(len(lines), 150, f"AGENTS.md should stay concise, got {len(lines)} lines")
        self.assertIn("llms-wiki/llms.txt", content)
        self.assertIn("必读 Wiki 契约", content)

    def test_agents_md_links_resolve(self):
        """Every relative link in both AGENTS.md files must resolve."""
        for agents in (self.agents_md, self.root_dir / "shell" / "AGENTS.md"):
            for link in self._relative_links(agents.read_text(encoding="utf-8")):
                target = (agents.parent / link).resolve()
                self.assertTrue(target.exists(), f"Broken link in {agents.name}: {link} -> {target}")

    # ------------------------------------------------------------------
    # llms.txt index
    # ------------------------------------------------------------------

    def test_llms_txt_links_resolve(self):
        """Every link referenced in llms-wiki/llms.txt must resolve to an existing non-empty file."""
        self.assertTrue(self.llms_txt.is_file(), "llms-wiki/llms.txt must exist")
        content = self.llms_txt.read_text(encoding="utf-8")
        links = re.findall(r"\[.*?\]\((.*?)\)", content)
        self.assertGreater(len(links), 15, "llms.txt should index core architecture topics")

        for link in links:
            target = (self.wiki_dir / link).resolve()
            self.assertTrue(target.exists(), f"Broken link in llms.txt: {link} -> {target}")
            self.assertGreater(target.stat().st_size, 0, f"Referenced file is empty: {target}")

    def test_llms_txt_covers_all_live_pages(self):
        """Bidirectional index closure: every live wiki page is indexed in llms.txt."""
        content = self.llms_txt.read_text(encoding="utf-8")
        for page in self._live_md_files():
            if page == self.llms_txt or not page.is_relative_to(self.wiki_dir):
                continue
            name = page.relative_to(self.wiki_dir).as_posix()
            self.assertIn(f"({name})", content, f"Live page not indexed: {name}")

    # ------------------------------------------------------------------
    # Live-area link hygiene (docs-charter: L2 pages must not dangle)
    # ------------------------------------------------------------------

    def test_live_docs_links_resolve(self):
        checked = 0
        for page in self._live_md_files():
            for link in self._relative_links(page.read_text(encoding="utf-8")):
                target = (page.parent / link).resolve()
                self.assertTrue(
                    target.exists(),
                    f"Broken live-area link in {page.relative_to(self.root_dir)}: {link} -> {target}",
                )
                checked += 1
        self.assertGreater(checked, 30, "Live-area link scan should cover the real doc graph")

    def test_live_docs_do_not_reference_dissolved_paths(self):
        """Retired locations must not creep back into live docs."""
        banned = ("shell/wiki/", "wiki/tree-inventory", "wiki/upstream-docs", "noctalia-llm-docs")
        for page in self._live_md_files():
            text = page.read_text(encoding="utf-8")
            for fragment in banned:
                self.assertNotIn(
                    fragment,
                    text,
                    f"{page.relative_to(self.root_dir)} still references retired path: {fragment}",
                )

        km35_banned = ("configs/", "template_registry")
        for page in self._live_md_files():
            if page.name == "ROADMAP.md":
                continue
            text = page.read_text(encoding="utf-8")
            for fragment in km35_banned:
                self.assertNotIn(
                    fragment,
                    text,
                    f"{page.relative_to(self.root_dir)} still references retired path: {fragment}",
                )

        p4_banned = ("nyxuri/kernel", "nyxuri/desktop", "nyxuri/pkg", "nyxuri/installer", "nyxuri/core.py")
        for page in self._live_md_files():
            if page.name in ("ROADMAP.md",):
                continue
            text = page.read_text(encoding="utf-8")
            for fragment in p4_banned:
                self.assertNotIn(
                    fragment,
                    text,
                    f"{page.relative_to(self.root_dir)} still references dissolved P4 path: {fragment}",
                )

    # ------------------------------------------------------------------
    # ROADMAP zoom structure (docs-charter: <=120 lines, WIP <=3)
    # ------------------------------------------------------------------

    def test_roadmap_zoom_structure(self):
        """ROADMAP.md follows the zoom-lens layout: section == status, bounded WIP."""
        root_roadmap = (self.root_dir / "ROADMAP.md").read_text(encoding="utf-8")
        lines = root_roadmap.splitlines()
        self.assertLessEqual(
            len(lines), 120, f"ROADMAP.md must stay <= 120 lines, got {len(lines)}"
        )

        expected_sections = (
            "## 进行中",
            "## 待验收（实机过目，勾完归档）",
            "## 待办队列",
            "## 归档与挂起",
        )
        for sec in expected_sections:
            self.assertIn(sec, lines, f"ROADMAP.md missing canonical section: {sec}")

        # Parse ## 进行中 into ### blocks.
        wip_blocks = []
        current_block = None
        in_wip = False
        in_accept = False
        accept_lines = []
        for line in lines:
            if line.startswith("## "):
                if current_block is not None:
                    wip_blocks.append(current_block)
                    current_block = None
                in_wip = line == "## 进行中"
                in_accept = line == "## 待验收（实机过目，勾完归档）"
                continue
            if in_wip:
                if line.startswith("### "):
                    if current_block is not None:
                        wip_blocks.append(current_block)
                    current_block = [line]
                elif current_block is not None:
                    current_block.append(line)
            elif in_accept:
                accept_lines.append(line)
        if current_block is not None:
            wip_blocks.append(current_block)

        self.assertLessEqual(
            len(wip_blocks), 3, f"ROADMAP ## 进行中 must have <= 3 items, got {len(wip_blocks)}"
        )
        for block in wip_blocks:
            trimmed = list(block)
            while trimmed and not trimmed[-1].strip():
                trimmed.pop()
            self.assertLessEqual(
                len(trimmed),
                12,
                f"ROADMAP WIP block exceeds 12 lines ({len(trimmed)}): {trimmed[0]}",
            )

        accept_text = "\n".join(accept_lines)
        self.assertTrue(
            "- [ ]" in accept_text or "暂无" in accept_text,
            "ROADMAP ## 待验收 must list '- [ ]' checks or an explicit empty placeholder",
        )

    def test_shell_agents_md_compact(self):
        """shell/AGENTS.md must stay under 150 lines and link runtime-contracts.md."""
        shell_agents = self.root_dir / "shell" / "AGENTS.md"
        content = shell_agents.read_text(encoding="utf-8")
        lines = content.strip().splitlines()
        self.assertLess(len(lines), 150, f"shell/AGENTS.md should stay < 150 lines, got {len(lines)}")
        self.assertIn("runtime-contracts.md", content)

    def test_known_issues_no_fixed_bloat(self):
        known = (self.wiki_dir / "shell" / "known-issues.md").read_text(encoding="utf-8")
        checked = sum(1 for ln in known.splitlines() if ln.strip().startswith("- [x]"))
        self.assertLessEqual(
            checked,
            10,
            f"known-issues.md has {checked} fixed [x] entries; delete fixed rows",
        )

    def test_agents_harness_valid(self):
        """.agents/hooks.json and .agents/skills/*/SKILL.md must be valid and concise."""
        import json

        hooks_path = self.root_dir / ".agents" / "hooks.json"
        self.assertTrue(hooks_path.is_file(), ".agents/hooks.json must exist")
        hooks_data = json.loads(hooks_path.read_text(encoding="utf-8"))
        self.assertIsInstance(hooks_data, dict)
        seen_events = set()
        for spec in hooks_data.values():
            if isinstance(spec, dict):
                seen_events.update(spec.keys())
        for event in ("SessionStart", "PreToolUse", "Stop"):
            self.assertIn(event, seen_events, f".agents/hooks.json missing event: {event}")

        skills_dir = self.root_dir / ".agents" / "skills"
        skill_files = sorted(skills_dir.glob("*/SKILL.md"))
        self.assertGreaterEqual(len(skill_files), 3, "Expected at least 3 workspace skills")
        for sf in skill_files:
            text = sf.read_text(encoding="utf-8")
            lines = text.splitlines()
            self.assertLessEqual(len(lines), 60, f"{sf.relative_to(self.root_dir)} exceeds 60 lines")
            self.assertTrue(text.startswith("---\n"), f"{sf.name} must start with YAML frontmatter")
            self.assertIn("\nname:", text, f"{sf.name} missing frontmatter name")
            self.assertIn("\ndescription:", text, f"{sf.name} missing frontmatter description")

    # ------------------------------------------------------------------
    # CLI command mapping
    # ------------------------------------------------------------------

    def test_cli_commands_documented_in_operation_map(self):
        """Ensure all CLI commands in cli.py COMMANDS are documented in operation-map.md."""
        from nyxuri.cli import COMMANDS

        op_map = (self.wiki_dir / "operation-map.md").read_text(encoding="utf-8")
        for cmd in COMMANDS:
            if cmd in ("-h", "--help"):
                continue
            self.assertIn(
                f"`{cmd}",
                op_map,
                f"CLI command '{cmd}' is implemented in cli.py but missing from operation-map.md",
            )

    # ------------------------------------------------------------------
    # Humans-wiki and README integrity gates
    # ------------------------------------------------------------------

    def test_human_docs_and_readme_links_resolve(self):
        """Relative links in humans-wiki/ and READMEs must resolve (with .md fallback)."""
        doc_files = [
            self.root_dir / "README.md",
            self.root_dir / "README.zh-CN.md",
        ] + list((self.root_dir / "humans-wiki").glob("*.md"))

        for doc in doc_files:
            text = doc.read_text(encoding="utf-8")
            for link in self._relative_links(text):
                target = (doc.parent / link).resolve()
                target_md = (doc.parent / f"{link}.md").resolve()
                self.assertTrue(
                    target.exists() or target_md.exists(),
                    f"Broken relative link in {doc.relative_to(self.root_dir)}: {link}",
                )

    def test_readme_wiki_anchors_valid(self):
        """GitHub Wiki URLs with anchors in READMEs must match actual heading slugs."""
        humans_wiki = self.root_dir / "humans-wiki"

        def _slugify(heading: str) -> str:
            slug = heading.strip().lower()
            slug = re.sub(r"[^\w\s\u4e00-\u9fff-]", "", slug)
            return re.sub(r"\s+", "-", slug)

        for readme in (self.root_dir / "README.md", self.root_dir / "README.zh-CN.md"):
            content = readme.read_text(encoding="utf-8")
            wiki_links = re.findall(
                r"https://github\.com/[^/]+/Nyxuri/wiki/([A-Za-z0-9_-]+)(?:#([^\s\)\"]+))?",
                content,
            )
            for page_name, anchor in wiki_links:
                page_file = humans_wiki / f"{page_name}.md"
                self.assertTrue(
                    page_file.is_file(),
                    f"README references non-existent wiki page: {page_name} ({page_file})",
                )
                if anchor:
                    headings = re.findall(
                        r"^#+\s+(.+)$",
                        page_file.read_text(encoding="utf-8"),
                        re.MULTILINE,
                    )
                    slugs = [_slugify(h) for h in headings]
                    self.assertIn(
                        anchor,
                        slugs,
                        f"Anchor #{anchor} not found in headings of {page_name}.md (valid: {slugs})",
                    )

    def test_docs_banned_dissolved_paths(self):
        """Humans-wiki, READMEs, and plugin READMEs must not reference dissolved paths."""
        banned = ("configs/", "assets/wallpapers", "template_registry", "modules/gtktheme")
        doc_files = [
            self.root_dir / "README.md",
            self.root_dir / "README.zh-CN.md",
            self.root_dir / "plugins" / "noctalia" / "README.md",
        ] + list((self.root_dir / "humans-wiki").glob("*.md"))

        for doc in doc_files:
            text = doc.read_text(encoding="utf-8")
            for fragment in banned:
                self.assertNotIn(
                    fragment,
                    text,
                    f"{doc.relative_to(self.root_dir)} still references dissolved path: {fragment}",
                )

    def test_cli_help_no_retired_commands(self):
        """CLI help in translations.toml must not advertise retired commands."""
        import tomllib

        data = tomllib.loads(
            (self.root_dir / "nyxuri" / "translations.toml").read_text(encoding="utf-8")
        )
        cli_help = data.get("cli_help", {})
        retired = (
            "nyxuri purge",
            "nyxuri apps",
            "nyxuri wallpapers",
            "nyxuri report",
            "  purge ",
            "  apps ",
            "  wallpapers ",
            "  report ",
            "uninstall [--all|standard|restore|purge]",
            "uninstall [--all\\|standard\\|restore\\|purge]",
            "standard, restore, purge",
            "standard、restore、purge",
        )

        for lang in ("zh", "en"):
            help_text = cli_help.get(lang, "")
            for cmd in retired:
                self.assertNotIn(
                    cmd,
                    help_text,
                    f"cli_help[{lang}] contains retired command reference: '{cmd}'",
                )

    def test_cli_help_and_human_reference_cover_active_commands(self):
        import tomllib
        from nyxuri.cli import COMMANDS

        data = tomllib.loads(
            (self.root_dir / "nyxuri" / "translations.toml").read_text(encoding="utf-8")
        )
        for lang in ("zh", "en"):
            help_text = data.get("cli_help", {}).get(lang, "")
            for cmd in COMMANDS:
                self.assertIn(cmd, help_text, f"cli_help[{lang}] missing command '{cmd}'")
            for flag in ("--json", "--strict", "--no-color", "--keep-custom"):
                self.assertIn(flag, help_text, f"cli_help[{lang}] missing flag '{flag}'")

        for name in ("CLI-Reference.md", "CLI-Reference-zh.md"):
            text = (self.root_dir / "humans-wiki" / name).read_text(encoding="utf-8")
            for banned in (
                "uninstall [--all|standard|restore|purge]",
                "uninstall [--all\\|standard\\|restore\\|purge]",
                "standard, restore, purge",
                "standard、restore、purge",
            ):
                self.assertNotIn(banned, text, f"{name} advertises retired uninstall modes: {banned}")
            for verb in ("repo", "tool", "doctor", "update", "shell", "theme", "rollback", "uninstall"):
                self.assertIn(f"`nyxuri {verb}", text, f"{name} missing active command '{verb}'")
            for flag in ("--json", "--strict", "--keep-custom"):
                self.assertIn(flag, text, f"{name} missing flag '{flag}'")

    def test_documented_forms_contract(self):
        """Whole-axis forms and slot axes must adhere to the documented contract."""
        from nyxuri.deploy.forms import collect_forms
        from nyxuri.deploy.forms import list_slots

        kitty_forms = [name for name, _, _ in collect_forms("kitty")]
        self.assertIn("default", kitty_forms)
        self.assertIn("transparent", kitty_forms)

        niri_forms = [name for name, _, _ in collect_forms("niri")]
        self.assertEqual(niri_forms, ["default"])

        slots = list_slots("niri")
        self.assertIn("glow", slots)
        self.assertIn("effects", slots)
        self.assertEqual(
            set(slots["glow"]["variants"]),
            {"default", "glow", "glow-material-you"},
        )
        self.assertEqual(
            set(slots["effects"]["variants"]),
            {"default", "xray-blur"},
        )


if __name__ == "__main__":
    unittest.main()
