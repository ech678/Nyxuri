"""Comprehensive contracts for the Noctalia v5 orthogonal bar overhaul.

Covers pure-JS behavior (BarCornerShape, BarGestureActions, BarDefaults,
PersonalizationBarNormalize) and static QML architectural invariants.
"""

from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import unittest
from pathlib import Path

from tests.utils import SHELL_DIR

BAR_DIR = SHELL_DIR / "plugins" / "bar"
BAR_SERVICES = SHELL_DIR / "services" / "bar"
PERS_DIR = SHELL_DIR / "services" / "personalization"


def _strip_pragmas(src: str) -> str:
    return "\n".join(
        line for line in src.splitlines()
        if not line.strip().startswith((".pragma", ".import"))
    )


def _node_eval(script: str) -> dict:
    node = shutil.which("node")
    if not node:
        raise unittest.SkipTest("node is required for JS contract tests")
    res = subprocess.run([node, "-"], input=script, capture_output=True, text=True, check=False)
    if res.returncode != 0:
        raise AssertionError(f"node exited {res.returncode}\nSTDERR:\n{res.stderr}")
    return json.loads(res.stdout)


def _bar_defaults_src() -> str:
    return _strip_pragmas((BAR_SERVICES / "BarDefaults.js").read_text(encoding="utf-8"))


def _corner_shape_src() -> str:
    return _strip_pragmas((BAR_DIR / "common" / "lib" / "BarCornerShape.js").read_text(encoding="utf-8"))


def _gesture_actions_src() -> str:
    return _strip_pragmas((BAR_SERVICES / "BarGestureActions.js").read_text(encoding="utf-8"))


def _bar_style_src() -> str:
    return _strip_pragmas((BAR_DIR / "common" / "lib" / "BarStyle.js").read_text(encoding="utf-8"))


def _normalize_src() -> str:
    return _strip_pragmas((PERS_DIR / "PersonalizationBarNormalize.js").read_text(encoding="utf-8"))


class BarCornerShapeTest(unittest.TestCase):
    def _eval(self, tail: str) -> dict:
        script = (
            "const Normalize = (function() {\n" + _strip_pragmas((SHELL_DIR / "services" / "PersonalizationNormalize.js").read_text(encoding="utf-8")) + "\n"
            "return { normalizedEdgePosition, normalizedOption, normalizedBarCommandList, clampedInt, cloneMap, arraysEqual, uniqueStrings };\n})();\n"
            "const BarDefaults = (function() {\n" + _bar_defaults_src() + "\n"
            "return { DEFAULTS, STYLE_PRESETS, cornerRadii, resolveLengthSpec, parseLengthSpec, formatLengthSpec, isPercentLength, cloneDeadZone };\n})();\n"
            "const BarCornerShape = (function() {\n" + _corner_shape_src() + "\n"
            "return { compute, innerEdgeCorners };\n})();\n"
            "const BarStyle = (function() {\n" + _bar_style_src() + "\n"
            "return { resolve, isTinted };\n})();\n"
            + tail
        )
        return _node_eval(script)

    def test_modes_across_edges_and_floating_vs_flush(self):
        out = self._eval("""
        const floating = BarCornerShape.compute(Object.assign({}, BarDefaults.DEFAULTS, {
            position: "top", marginEdge: 12, splitSections: true, concaveEdgeCorners: true,
            radius: 16, radiusTopLeft: 16, radiusTopRight: 16, radiusBottomLeft: 16, radiusBottomRight: 16
        }), 16);
        const sectionHug = BarCornerShape.compute(Object.assign({}, BarDefaults.DEFAULTS, {
            position: "top", marginEdge: 0, splitSections: true, concaveEdgeCorners: true,
            thickness: 36, radius: 16, radiusTopLeft: 16, radiusTopRight: 16, radiusBottomLeft: 16, radiusBottomRight: 16
        }), 0);
        const innerTop = BarCornerShape.compute(Object.assign({}, BarDefaults.DEFAULTS, {
            position: "top", marginEdge: 0, splitSections: false, concaveEdgeCorners: true,
            thickness: 36, radius: 16, radiusTopLeft: 16, radiusTopRight: 16, radiusBottomLeft: 14, radiusBottomRight: 10
        }), 0);
        const innerBottom = BarCornerShape.compute(Object.assign({}, BarDefaults.DEFAULTS, {
            position: "bottom", marginEdge: 0, splitSections: false, concaveEdgeCorners: true,
            thickness: 36, radiusTopLeft: 12, radiusTopRight: 8, radiusBottomLeft: 16, radiusBottomRight: 16
        }), 0);
        const innerLeft = BarCornerShape.compute(Object.assign({}, BarDefaults.DEFAULTS, {
            position: "left", marginEdge: 0, splitSections: false, concaveEdgeCorners: true,
            thickness: 36, radiusTopLeft: 16, radiusTopRight: 14, radiusBottomLeft: 16, radiusBottomRight: 12
        }), 0);
        const innerRight = BarCornerShape.compute(Object.assign({}, BarDefaults.DEFAULTS, {
            position: "right", marginEdge: 0, splitSections: false, concaveEdgeCorners: true,
            thickness: 36, radiusTopLeft: 14, radiusTopRight: 16, radiusBottomLeft: 10, radiusBottomRight: 16
        }), 0);
        const flareTop = BarCornerShape.compute(Object.assign({}, BarDefaults.DEFAULTS, {
            position: "top", marginEdge: 0, splitSections: false, concaveEdgeCorners: true,
            thickness: 36, radiusTopLeft: 16, radiusTopRight: 16, radiusBottomLeft: 10, radiusBottomRight: 10
        }), 12);
        const flareDisabled = BarCornerShape.compute(Object.assign({}, BarDefaults.DEFAULTS, {
            position: "top", marginEdge: 0, splitSections: false, concaveEdgeCorners: false,
            thickness: 36, radiusTopLeft: 16, radiusTopRight: 16, radiusBottomLeft: 10, radiusBottomRight: 10
        }), 12);
        const framed = BarCornerShape.compute(Object.assign({}, BarDefaults.DEFAULTS, {
            position: "top", marginEdge: 0, screenFrame: true, concaveEdgeCorners: true,
            thickness: 36, radius: 16
        }), 0);
        const sectionHugInset = BarCornerShape.compute(Object.assign({}, BarDefaults.DEFAULTS, {
            position: "top", marginEdge: 0, splitSections: true, concaveEdgeCorners: true,
            thickness: 36, radius: 16
        }), 12);
        const fitFlush = BarCornerShape.compute(Object.assign({}, BarDefaults.DEFAULTS, {
            position: "top", marginEdge: 0, splitSections: false, fitContent: true, concaveEdgeCorners: true,
            thickness: 36, radius: 16, radiusTopLeft: 16, radiusTopRight: 16, radiusBottomLeft: 10, radiusBottomRight: 10
        }), 0);
        const nyxStyle = BarStyle.resolve(BarDefaults.DEFAULTS, { axisLength: 1920 });
        console.log(JSON.stringify({ floating, sectionHug, sectionHugInset, innerTop, innerBottom, innerLeft, innerRight, flareTop, flareDisabled, framed, fitFlush, nyxStyle }));
        """)
        self.assertEqual(out["floating"]["mode"], "none")
        self.assertEqual(out["floating"]["convexRadii"], {"tl": 16, "tr": 16, "br": 16, "bl": 16})
        self.assertEqual(out["floating"]["concaveRadii"], {"tl": 0, "tr": 0, "br": 0, "bl": 0})
        self.assertEqual(out["sectionHug"]["mode"], "sectionHug")
        self.assertEqual(out["sectionHug"]["hugRadius"], 16)
        self.assertEqual(out["sectionHugInset"]["mode"], "none")
        # Inner-edge mode: barBackground MUST keep all 4 convex radii at 0 so concave ears join cleanly.
        self.assertEqual(out["innerTop"]["mode"], "inner")
        self.assertEqual(out["innerTop"]["convexRadii"], {"tl": 0, "tr": 0, "br": 0, "bl": 0})
        self.assertEqual(out["innerTop"]["radii"], {"tl": 0, "tr": 0, "br": 0, "bl": 0})
        self.assertEqual(out["innerTop"]["concaveRadii"], {"tl": 0, "tr": 0, "br": 10, "bl": 14})
        self.assertEqual(out["innerBottom"]["convexRadii"], {"tl": 0, "tr": 0, "br": 0, "bl": 0})
        self.assertEqual(out["innerBottom"]["concaveRadii"], {"tl": 12, "tr": 8, "br": 0, "bl": 0})
        self.assertEqual(out["innerLeft"]["convexRadii"], {"tl": 0, "tr": 0, "br": 0, "bl": 0})
        self.assertEqual(out["innerLeft"]["concaveRadii"], {"tl": 0, "tr": 14, "br": 12, "bl": 0})
        self.assertEqual(out["innerRight"]["convexRadii"], {"tl": 0, "tr": 0, "br": 0, "bl": 0})
        self.assertEqual(out["innerRight"]["concaveRadii"], {"tl": 14, "tr": 0, "br": 0, "bl": 10})
        # Flare clamped to marginEndsPx (12 < thickness*0.5 = 18); screen-edge convex corners MUST be 0.
        self.assertEqual(out["flareTop"]["mode"], "screenFlare")
        self.assertEqual(out["flareTop"]["convexRadii"], {"tl": 0, "tr": 0, "br": 10, "bl": 10})
        self.assertEqual(out["flareTop"]["concaveRadii"], {"tl": 12, "tr": 12, "br": 0, "bl": 0})
        self.assertEqual(out["flareTop"]["flareStart"], 12)
        self.assertEqual(out["flareTop"]["flareEnd"], 12)
        # fitContent flush bar uses screenFlare (not inner).
        self.assertEqual(out["fitFlush"]["mode"], "screenFlare")
        self.assertEqual(out["fitFlush"]["convexRadii"], {"tl": 0, "tr": 0, "br": 10, "bl": 10})
        self.assertEqual(out["fitFlush"]["concaveRadii"], {"tl": 16, "tr": 16, "br": 0, "bl": 0})
        self.assertEqual(out["flareDisabled"]["mode"], "none")
        self.assertEqual(out["framed"]["mode"], "none")
        # Nyxuri default projection preserves transparent island + section pills + fused tint
        self.assertTrue(out["nyxStyle"]["isSectionPills"])
        self.assertTrue(out["nyxStyle"]["islandTransparent"])
        self.assertTrue(out["nyxStyle"]["capsuleFused"])
        self.assertTrue(out["nyxStyle"]["capsuleTint"])


class BarGestureActionsTest(unittest.TestCase):
    def _eval(self, tail: str) -> dict:
        script = (
            "const GA = (function() {\n" + _gesture_actions_src() + "\n"
            "return { GESTURES, BUILTIN_GLOBAL_DEFAULTS, DEAD_ZONE_DEFAULTS, TYPE_DEFAULTS, ACTION_IDS, normalizeActionSpec, normalizeActionMap, inheritedActionFor, resolveBindings, resolveDeadZoneBindings, scrollRepeatsEveryStep, isExecSpec };\n})();\n"
            + tail
        )
        return _node_eval(script)

    def test_nine_gestures_four_layer_precedence_and_validation(self):
        out = self._eval("""
        const resolved = GA.resolveBindings(
            "volume",
            { middle: "launcher", right: "dashboard", back: "overview" },
            { right: "none", scroll_up: { exec: ["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", "5%+"] } },
            ["back"]
        );
        const sys = GA.resolveBindings("cpuUsage", {}, {}, []);
        const deadZone = GA.resolveDeadZoneBindings({ left: "overview", right: "none" });
        const invalidSpecs = [
            GA.normalizeActionSpec("sh -c 'id'"),
            GA.normalizeActionSpec("unknown-action"),
            GA.normalizeActionSpec({ exec: [] }),
            GA.normalizeActionSpec({ exec: ["wpctl", ""] }),
            GA.normalizeActionSpec({ exec: [123] }),
            GA.normalizeActionSpec("  ")
        ];
        const validExec = GA.normalizeActionSpec({ exec: ["notify-send", "hi"] });
        console.log(JSON.stringify({
            gestures: GA.GESTURES,
            resolved,
            sys,
            deadZone,
            invalidSpecs,
            validExec,
            inheritedMiddle: GA.inheritedActionFor("volume", "middle", { middle: "settings" }),
            autoCycle: GA.scrollRepeatsEveryStep("auto", "workspace-next"),
            autoContinuous: GA.scrollRepeatsEveryStep("auto", "volume-up"),
            forceSteps: GA.scrollRepeatsEveryStep("steps", "workspace-next"),
            forceGesture: GA.scrollRepeatsEveryStep("gesture", "volume-up")
        }));
        """)
        self.assertEqual(
            out["gestures"],
            ["left", "right", "middle", "back", "forward", "scroll_up", "scroll_down", "scroll_left", "scroll_right"],
        )
        # Layer precedence: type default (left), bar override (middle), widget unbind ("none" removes right), reserved (omits back), widget exec (scroll_up)
        self.assertEqual(out["resolved"]["left"], "quicksettings")
        self.assertEqual(out["resolved"]["middle"], "launcher")
        self.assertNotIn("right", out["resolved"])
        self.assertNotIn("back", out["resolved"])
        self.assertEqual(out["resolved"]["scroll_up"], {"exec": ["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", "5%+"]})
        self.assertEqual(out["resolved"]["scroll_down"], "volume-down")
        self.assertEqual(out["sys"]["left"], "dashboard")
        self.assertEqual(out["deadZone"], {"left": "overview"})
        self.assertEqual(out["invalidSpecs"], [None, None, None, None, None, None])
        self.assertEqual(out["validExec"], {"exec": ["notify-send", "hi"]})
        self.assertEqual(out["inheritedMiddle"], "settings")
        self.assertFalse(out["autoCycle"])
        self.assertTrue(out["autoContinuous"])
        self.assertTrue(out["forceSteps"])
        self.assertFalse(out["forceGesture"])


class BarDefaultsAndPresetsTest(unittest.TestCase):
    def _eval(self, tail: str) -> dict:
        script = (
            "const Normalize = (function() {\n" + _strip_pragmas((SHELL_DIR / "services" / "PersonalizationNormalize.js").read_text(encoding="utf-8")) + "\n"
            "return { normalizedEdgePosition, normalizedOption, normalizedBarCommandList, clampedInt, cloneMap, arraysEqual, uniqueStrings };\n})();\n"
            "const BarDefaults = (function() {\n" + _bar_defaults_src() + "\n"
            "return { DEFAULTS, STYLE_PRESETS, parseLengthSpec, isPercentLength, resolveLengthSpec, formatLengthSpec, presetById, listStylePresets };\n})();\n"
            + tail
        )
        return _node_eval(script)

    def test_length_spec_and_style_presets(self):
        out = self._eval("""
        const parsed = {
            num: BarDefaults.parseLengthSpec(24, 16),
            pxStr: BarDefaults.parseLengthSpec("12px", 16),
            pct: BarDefaults.parseLengthSpec("10%", 16),
            pctClamp: BarDefaults.parseLengthSpec("80%", 16),
            bad: BarDefaults.parseLengthSpec("nope", 16)
        };
        const resolved = {
            px: BarDefaults.resolveLengthSpec(24, 1920),
            pct: BarDefaults.resolveLengthSpec("10%", 1920),
            pctZeroSpan: BarDefaults.resolveLengthSpec("10%", 0)
        };
        console.log(JSON.stringify({
            defaults: BarDefaults.DEFAULTS,
            presets: Object.keys(BarDefaults.STYLE_PRESETS),
            nyx: BarDefaults.presetById("nyxuriDefault").axes,
            minimal: BarDefaults.presetById("noctaliaMinimal").axes,
            flush: BarDefaults.presetById("noctaliaFlushConcave").axes,
            parsed,
            resolved,
            fmtPx: BarDefaults.formatLengthSpec(16),
            fmtPct: BarDefaults.formatLengthSpec("12%")
        }));
        """)
        self.assertEqual(out["parsed"]["num"], 24)
        self.assertEqual(out["parsed"]["pxStr"], 12)
        self.assertEqual(out["parsed"]["pct"], "10%")
        self.assertEqual(out["parsed"]["pctClamp"], "49%")
        self.assertEqual(out["parsed"]["bad"], 16)
        self.assertEqual(out["resolved"]["px"], 24)
        self.assertEqual(out["resolved"]["pct"], 192)
        self.assertEqual(out["resolved"]["pctZeroSpan"], 0)
        self.assertEqual(out["fmtPx"], "16 px")
        self.assertEqual(out["fmtPct"], "12%")
        self.assertEqual(set(out["presets"]), {"nyxuriDefault", "noctaliaMinimal", "noctaliaFlushConcave"})
        # Factory default preserves Nyxuri floating 3-section pills + fused M3-tinted capsules
        # and follows the global Frost material by default (Stage 2).
        nyx = out["nyx"]
        self.assertEqual(nyx["marginEdge"], 12)
        self.assertEqual(nyx["marginEnds"], 16)
        self.assertTrue(nyx["splitSections"])
        self.assertEqual(nyx["backgroundOpacity"], 0.97)
        self.assertFalse(nyx["blurEnabled"])
        self.assertEqual(out["defaults"]["backgroundOpacity"], 0.97)
        self.assertFalse(out["defaults"]["blurEnabled"])
        self.assertTrue(nyx["capsule"])
        self.assertEqual(nyx["capsuleJoin"], "fused")
        self.assertTrue(nyx["capsuleTint"])
        self.assertEqual(out["defaults"]["marginEdge"], 12)
        self.assertEqual(out["defaults"]["marginEnds"], 16)
        self.assertFalse(out["minimal"]["splitSections"])
        self.assertEqual(out["flush"]["marginEdge"], 0)
        self.assertFalse(out["flush"]["splitSections"])


class MonitorOverrideNormalizationTest(unittest.TestCase):
    def _eval(self, tail: str) -> dict:
        script = (
            "const Normalize = (function() {\n" + _strip_pragmas((SHELL_DIR / "services" / "PersonalizationNormalize.js").read_text(encoding="utf-8")) + "\n"
            "return { normalizedEdgePosition, normalizedOption, normalizedBarCommandList, clampedInt, cloneMap, arraysEqual, uniqueStrings };\n})();\n"
            "const BarDefaults = (function() {\n" + _bar_defaults_src() + "\n"
            "return { DEFAULTS, LAYERS, CAPSULE_JOINS, DEAD_ZONE_SCROLL_MODES, SCROLL_ACTIONS, LANE_OVERFLOW_MODES, DEFAULT_DEAD_ZONE, BEHAVIOR_KEYS, isCustomColor, parseLengthSpec, isPercentLength, resolveLengthSpec, formatLengthSpec, cloneDeadZone, cornerRadii };\n})();\n"
            "const BarWidgetDefaults = (function() {\n" + _strip_pragmas((BAR_SERVICES / "BarWidgetDefaults.js").read_text(encoding="utf-8")) + "\n"
            "return { IDS, CONTAINER_IDS, COMMON_DEFAULTS, GLOBAL_DEFAULTS, DEFAULTS, SINGLETON_IDS, isKnownId, isContainerId, option, setPluginSingletonIds, workspaceNumberMap };\n})();\n"
            "const GestureActions = (function() {\n" + _gesture_actions_src() + "\n"
            "return { GESTURES, normalizeActionSpec, normalizeActionMap, sameActionSpec };\n})();\n"
            "const host = {\n"
            "  barConfigs: [],\n"
            "  edgePositions: [{ value: 'top' }, { value: 'bottom' }, { value: 'left' }, { value: 'right' }],\n"
            "  defaultBarLayoutLeft: ['launcherButton'],\n"
            "  defaultBarLayoutMiddle: ['workspaces'],\n"
            "  defaultBarLayoutRight: ['clock'],\n"
            "  defaultRailLayoutLeft: ['launcherButton'],\n"
            "  defaultRailLayoutMiddle: ['workspaces'],\n"
            "  defaultRailLayoutRight: ['clock'],\n"
            "  clampedBarInt: function(v, lo, hi, fb) { const n = Math.round(Number(v)); return isFinite(n) ? Math.max(lo, Math.min(hi, n)) : fb; },\n"
            "  normalizedScreenList: function(v) { return Array.isArray(v) ? v.filter(x => typeof x === 'string') : []; },\n"
            "  defaultBarLayoutsFor: function(pos) { return BN.defaultBarLayoutsFor(pos); },\n"
            "  defaultBarConfigs: function() { return BN.defaultBarConfigs(); },\n"
            "  normalizeBarConfigs: function(c) { return BN.normalizeBarConfigs(c); }\n"
            "};\n"
            "const ConfigService = { barSectionRaw: function() { return {}; }, declarativeSection: function(k, fb) { return fb; } };\n"
            "const BN = (function() {\n" + _normalize_src() + "\n"
            "return { bind, defaultBarConfigs, defaultBarLayoutsFor, normalizeBarConfigs, outputMatchesSelector, resolveBarConfigForScreen, serializeMonitorOverride, serializeBarEntry, sparseBarConfigs };\n})();\n"
            "BN.bind(host, BarDefaults, BarWidgetDefaults, ConfigService);\n"
            + tail
        )
        return _node_eval(script)

    def test_sparse_monitor_overrides_and_output_matching(self):
        out = self._eval("""
        const raw = [{
            id: "main",
            name: "Main",
            axes: { position: "top", marginEdge: 12 },
            monitorOverrides: [
                { match: "DP-1", axes: { thickness: 42, position: "bottom", deadZone: { clickThrough: true, actions: { left: "overview" } } } },
                { match: "Dell", enabled: false }
            ]
        }];
        const norm = BN.normalizeBarConfigs(raw);
        host.barConfigs = norm;
        const resolvedDp1 = BN.resolveBarConfigForScreen(norm[0], { name: "DP-1", model: "LG", description: "LG UltraGear" });
        const resolvedHdmi = BN.resolveBarConfigForScreen(norm[0], { name: "HDMI-A-1", model: "Dell U2723QE", description: "" });
        const resolvedOther = BN.resolveBarConfigForScreen(norm[0], { name: "eDP-1", model: "BOE", description: "eDP" });
        const serializedOvr = BN.serializeMonitorOverride(norm[0].monitorOverrides[0]);
        const serializedEntry = BN.serializeBarEntry({ widgetId: "clock", uid: "secret-uid", enabled: true, overrides: {} });
        const sparse = BN.sparseBarConfigs();
        console.log(JSON.stringify({
            matchExact: BN.outputMatchesSelector("DP-1", { name: "DP-1", model: "", description: "" }),
            matchToken: BN.outputMatchesSelector("U2723QE", { name: "HDMI-A-1", model: "Dell U2723QE", description: "" }),
            matchNoSubstring: BN.outputMatchesSelector("DP-1", { name: "DP-10", model: "DP-100", description: "" }),
            resolvedDp1Axes: { pos: resolvedDp1.axes.position, thickness: resolvedDp1.axes.thickness, marginEdge: resolvedDp1.axes.marginEdge, dz: resolvedDp1.axes.deadZone },
            resolvedHdmiEnabled: resolvedHdmi.enabled,
            resolvedOtherAxes: { pos: resolvedOther.axes.position, thickness: resolvedOther.axes.thickness },
            serializedOvr,
            serializedEntry,
            sparse
        }));
        """)
        self.assertTrue(out["matchExact"])
        self.assertTrue(out["matchToken"])
        self.assertFalse(out["matchNoSubstring"])
        self.assertEqual(out["resolvedDp1Axes"]["pos"], "bottom")
        self.assertEqual(out["resolvedDp1Axes"]["thickness"], 42)
        self.assertEqual(out["resolvedDp1Axes"]["marginEdge"], 12)
        self.assertTrue(out["resolvedDp1Axes"]["dz"]["clickThrough"])
        self.assertEqual(out["resolvedDp1Axes"]["dz"]["actions"]["left"], "overview")
        self.assertFalse(out["resolvedHdmiEnabled"])
        self.assertEqual(out["resolvedOtherAxes"]["pos"], "top")
        self.assertEqual(out["resolvedOtherAxes"]["thickness"], 36)
        self.assertEqual(out["serializedOvr"]["match"], "DP-1")
        self.assertEqual(out["serializedOvr"]["thickness"], 42)
        self.assertNotIn("marginEdge", out["serializedOvr"])
        self.assertEqual(out["serializedEntry"], "clock")
        self.assertEqual(out["sparse"][0]["monitorOverrides"][0]["match"], "DP-1")


class BarV5QmlInvariantsTest(unittest.TestCase):
    def test_structural_and_zero_baggage_invariants(self):
        bar_qml = (BAR_DIR / "Bar.qml").read_text(encoding="utf-8")
        content_qml = (BAR_DIR / "host" / "BarContent.qml").read_text(encoding="utf-8")
        page_qml = (BAR_DIR / "GeneralBarPage.qml").read_text(encoding="utf-8")
        click_qml = (BAR_SERVICES / "BarClickActions.qml").read_text(encoding="utf-8")

        self.assertFalse((BAR_DIR / "common" / "BarWidgetActions.qml").exists())
        self.assertFalse((BAR_DIR / "options" / "WidgetClickRows.qml").exists())
        self.assertIn("tabHost", page_qml)
        self.assertIn("id: overflowTimer", content_qml)
        self.assertIn("interval: 1", content_qml)
        click_code = "\n".join(l for l in click_qml.splitlines() if not l.strip().startswith("//"))
        self.assertNotIn("sh -c", click_code)
        for real_service in ("IdleInhibitorService.toggle()", "DisplayColor.setPreference(", "PowerProfiles.profile", "UiPreferences.toggleDnd()", "CompositorDriver.switchKeyboardLayout()", "MprisController.playPauseForPlayer("):
            self.assertIn(real_service, click_qml)
        for dead_service in ("IdleService", "NightLightService", "PowerProfileService"):
            self.assertNotIn(dead_service, click_qml)

        # Standard collapsed PreferenceCollapsibleGroup drawers (matching original 873da75e Settings UI)
        style_qml = (BAR_DIR / "settings" / "BarStyleSection.qml").read_text(encoding="utf-8")
        layout_qml = (BAR_DIR / "settings" / "BarLayoutSection.qml").read_text(encoding="utf-8")
        self.assertIn("PreferenceCollapsibleGroup", layout_qml)
        self.assertIn("PreferenceCollapsibleGroup", style_qml)

        # No dead onActivated/onMiddleActivated/onWheeled handlers left on AtomicBarPillWidget subclasses
        for qml in list((BAR_DIR / "widgets" / "controls").glob("*.qml")) + list((BAR_DIR / "widgets" / "system").glob("*.qml")):
            src = qml.read_text(encoding="utf-8")
            self.assertNotRegex(src, r"\bon(Activated|MiddleActivated|RightActivated|Wheeled)\s*:", str(qml))

        # Zero legacy UI/NexusStyle/Metrics imports across bar + services/bar
        for root in (BAR_DIR, BAR_SERVICES):
            for qml in root.rglob("*.qml"):
                src = qml.read_text(encoding="utf-8")
                self.assertNotRegex(src, r"import\s+qs\.ui\.legacy\b|\bNexusStyle\.|\bMetrics\.", str(qml))

        # No conditional anchor resets inside Bar.qml or BarContent.qml
        for name, src in (("Bar.qml", bar_qml), ("BarContent.qml", content_qml)):
            self.assertNotRegex(src, r"anchors\.\w+\s*:\s*[^;\n]*\?\s*undefined", name)

        # Retained behavioral & UI architecture invariants from retired D4/end4 snapshots
        self.assertIn("sourceComponent: BarFrameOverlay", bar_qml)
        for axis in ("superReveal", "autoHideSmart", "peekOnWorkspaceSwitch"):
            self.assertIn(axis, bar_qml)
        modules_qml = (BAR_DIR / "settings" / "BarModulesSection.qml").read_text(encoding="utf-8")
        self.assertIn("BarSectionGrid", modules_qml)
        custom_qml = (BAR_DIR / "widgets" / "controls" / "CustomButton.qml").read_text(encoding="utf-8")
        self.assertNotIn("sh -c", custom_qml)
        self.assertNotIn("TapHandler", custom_qml)
        for tab in ('"Layout"', '"Style"', '"Widgets"', '"Behavior"'):
            self.assertIn(tab, page_qml)
        self.assertFalse((BAR_DIR / "settings" / "BarAppearanceSection.qml").exists())
        self.assertFalse((BAR_DIR / "settings" / "BarPresetStrip.qml").exists())
        self.assertFalse((BAR_DIR / "common" / "lib" / "BarColorHelper.js").exists())

        # Flush concave, vertical ear orientation, slideOffset, and smart auto-hide invariants
        self.assertIn("barRoot.concave.concaveRadii", bar_qml)
        self.assertIn("RoundCorner.CornerEnum.TopRight : RoundCorner.CornerEnum.TopLeft", bar_qml)
        self.assertIn("RoundCorner.CornerEnum.BottomRight : RoundCorner.CornerEnum.BottomLeft", bar_qml)
        self.assertIn("(barRoot.thickness + barRoot.innerBulge)", bar_qml)
        self.assertIn("barRoot.smartHideAxis ? barRoot.workspaceHasWindows : (barRoot.axes.autoHide === true)", bar_qml)
        self.assertIn("root.styleContext.convexRadii.tl", content_qml)
        self.assertIn("readonly property bool shellTR: root.axis.isVertical && !root.onRight", content_qml)

        # PersonalizationConfig smart autohide & dead-code removal
        pers_qml = (SHELL_DIR / "services" / "PersonalizationConfig.qml").read_text(encoding="utf-8")
        self.assertIn('setBarAutoHide(mode === "on");', pers_qml)
        for dead in ("barStyleHeightBoost", "barVerticalThickness", "clampedBarSentinelInt"):
            self.assertNotIn(dead, pers_qml)

        # Pure M3 BarColorSpecRow (role-filtered dropdown Popup, zero inline 20-pill Flow wall)
        color_row = (BAR_DIR / "settings" / "BarColorSpecRow.qml").read_text(encoding="utf-8")
        self.assertIn('property string colorRole: "surface"', color_row)
        self.assertIn("Popup {", color_row)
        self.assertNotIn("Flow {", color_row)

        # Zero Appearance.rounding, dead rightClickAction, consumesRightClick, showModifiedOnly, or showAdvanced in bar/
        for qml in BAR_DIR.rglob("*.qml"):
            src = qml.read_text(encoding="utf-8")
            self.assertNotIn("Appearance.rounding", src, str(qml))
            self.assertNotIn("rightClickAction", src, str(qml))
            self.assertNotIn("consumesRightClick", src, str(qml))
            self.assertNotIn("showModifiedOnly", src, str(qml))
            self.assertNotIn("showAdvanced", src, str(qml))

        # 100% zh_CN translation coverage for bar I18n.tr("...") literals
        import tomllib
        zh_raw = tomllib.loads((SHELL_DIR / "commons" / "i18n" / "zh_CN.toml").read_text(encoding="utf-8"))
        zh_top = {k for k, v in zh_raw.items() if isinstance(v, str)}
        tr_re = re.compile(r'I18n\.tr\(\s*"([^"]+)"')
        missing_tr = set()
        for root in (BAR_DIR, BAR_SERVICES):
            for f in root.rglob("*"):
                if f.is_file() and f.suffix in (".qml", ".js"):
                    for m in tr_re.finditer(f.read_text(encoding="utf-8")):
                        key = m.group(1).replace("\\\\", "\\")
                        if key not in zh_top:
                            missing_tr.add(key)
        self.assertEqual(missing_tr, set(), f"Missing zh_CN translations: {sorted(missing_tr)}")

        # Explicit imports required for attached/singleton types used in bar QML
        for qml in BAR_DIR.rglob("*.qml"):
            code = "\n".join(l for l in qml.read_text(encoding="utf-8").splitlines() if not l.strip().startswith("//"))
            if "QsWindow" in code:
                self.assertRegex(code, r"(?m)^import Quickshell\b", str(qml))
            if "PopupInputRegionService" in code:
                self.assertRegex(code, r"(?m)^import qs\.services\.shell\b", str(qml))

    def test_capsule_padding_and_import_hygiene(self):
        capsule_qml = (BAR_DIR / "host" / "BarCapsule.qml").read_text(encoding="utf-8")
        content_qml = (BAR_DIR / "host" / "BarContent.qml").read_text(encoding="utf-8")
        ws_qml = (BAR_DIR / "widgets" / "compositor" / "Workspaces.qml").read_text(encoding="utf-8")
        tray_menu_qml = (BAR_DIR / "widgets" / "tray" / "SysTrayMenu.qml").read_text(encoding="utf-8")
        island_qml = (BAR_DIR / "island" / "DynamicIsland.qml").read_text(encoding="utf-8")

        # Unpainted / blacklisted capsules must not leak horizontal padding inside section pills
        self.assertIn("if (!root.showsBackground)\n            return 0;", capsule_qml)
        self.assertIn("if (root.styleContext.showSectionPills && !root.paintMaterialPill)\n            return 0;", capsule_qml)
        self.assertIn("root.isGroup && root.paintMaterialPill && !root.hasExplicitBarPadding", capsule_qml)
        self.assertIn("root.barAxes.capsulePadding !== BarDefaults.defaults.capsulePadding", capsule_qml)
        self.assertIn("Math.max(0, 6 - root.memberSpacing)", capsule_qml)

        # sectionPillPad derives from the exact rounded capsuleCross math
        self.assertIn("Math.round((root.thickness - Math.max(16, Math.round(root.thickness * root.styleContext.capsuleThickness))) * 0.5)", content_qml)

        # No duplicate M3 imports or stale 0.72 capsuleThickness fallbacks
        self.assertEqual(ws_qml.count("import qs.ui.m3 as M3"), 1)
        self.assertEqual(tray_menu_qml.count("import qs.ui.m3 as M3"), 1)
        self.assertNotIn("capsuleThickness ?? 0.72", ws_qml)
        self.assertNotIn("capsuleThickness ?? 0.72", island_qml)


if __name__ == "__main__":
    unittest.main()
