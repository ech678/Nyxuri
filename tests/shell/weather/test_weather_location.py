import json
import subprocess
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

REPO = REPO_ROOT
WEATHER = REPO / "shell" / "services" / "weather"
VISUALS = REPO / "shell" / "commons" / "WeatherVisuals.js"


def load_lib(path):
    lines = path.read_text(encoding="utf-8").splitlines()
    out = []
    for line in lines:
        if line.strip() == ".pragma library":
            continue
        if line.lstrip().startswith(".import "):
            continue
        out.append(line)
    return "\n".join(out)


def run_helpers(expr):
    script = (
        "const WeatherCache = (() => {\n" + load_lib(WEATHER / "WeatherCache.js") + "\n"
        "return {locationKey, cacheCoordinates, decodeCache, encodeCache, locationResetRequired}; })();\n"
        "const WeatherVisuals = (() => {\n" + load_lib(VISUALS) + "\n"
        "return {parseCoordinatePair, movedEnough, normalizeGeocodingResults, geocodingLanguage}; })();\n"
        "const WeatherLocation = (() => {\n" + load_lib(WEATHER / "WeatherLocation.js") + "\n"
        "return {manualLocation, sameLocation, fromPreferences, recordCity, searchRequest, searchResponse,\n"
        "  resolveQuery, emptyQueryOutcome, coordinateOutcome, searchOutcome, applyIpLookup}; })();\n"
        "const WeatherSchedule = (() => {\n" + load_lib(WEATHER / "WeatherSchedule.js") + "\n"
        "return {nextPollIntervalMs, nextRetryDelayMs, retryPlan}; })();\n"
        + expr
    )
    result = subprocess.run(["node", "-"], input=script, capture_output=True, text=True, check=True)
    return json.loads(result.stdout.strip().splitlines()[-1])


class WeatherLocationTest(unittest.TestCase):
    def test_manual_location_validation_and_name_fallback(self):
        out = run_helpers("""
console.log(JSON.stringify({
  named: WeatherLocation.manualLocation(29.563, 106.5516, "  Chongqing  "),
  unnamed: WeatherLocation.manualLocation(29.563, 106.5516, "   "),
  stringLat: WeatherLocation.manualLocation("29.5", 106.5, "x"),
  latHigh: WeatherLocation.manualLocation(91, 106.5, "x"),
  lonLow: WeatherLocation.manualLocation(29.5, -181, "x"),
  nan: WeatherLocation.manualLocation(NaN, 106.5, "x")
}));
""")
        self.assertEqual(out["named"], {
            "latitude": 29.563, "longitude": 106.5516,
            "name": "Chongqing", "rawName": "Chongqing",
        })
        self.assertEqual(out["unnamed"]["name"], "29.5630, 106.5516")
        self.assertEqual(out["unnamed"]["rawName"], "")
        for invalid in ("stringLat", "latHigh", "lonLow", "nan"):
            with self.subTest(invalid):
                self.assertIsNone(out[invalid])

    def test_preferences_sync_and_same_location(self):
        out = run_helpers("""
const manual = WeatherLocation.fromPreferences(true, "manual", "29.563", "106.5516", "");
const identical = WeatherLocation.sameLocation(29.563, 106.5516, "", manual);
const renamed = WeatherLocation.sameLocation(29.563, 106.5516, "Chongqing", manual);
const moved = WeatherLocation.sameLocation(29.57, 106.5516, "", manual);
console.log(JSON.stringify({
  manual: manual,
  notReady: WeatherLocation.fromPreferences(false, "manual", "29.563", "106.5516", "x"),
  auto: WeatherLocation.fromPreferences(true, "auto", "29.563", "106.5516", "x"),
  invalid: WeatherLocation.fromPreferences(true, "manual", "91", "106.5516", "x"),
  identical: identical,
  renamed: renamed,
  moved: moved
}));
""")
        self.assertEqual(out["manual"]["name"], "29.5630, 106.5516")
        self.assertEqual(out["manual"]["rawName"], "")
        for invalid in ("notReady", "auto", "invalid"):
            with self.subTest(invalid):
                self.assertIsNone(out[invalid])
        self.assertTrue(out["identical"])
        self.assertFalse(out["renamed"])
        self.assertFalse(out["moved"])

    def test_record_city_merges_without_mutating(self):
        out = run_helpers("""
const original = {"31.23,121.47": "Shanghai"};
const added = WeatherLocation.recordCity(original, 35.68, 139.69, "Tokyo");
console.log(JSON.stringify({
  added: added,
  original: original,
  same: WeatherLocation.recordCity(original, 31.2304, 121.4737, "Shanghai"),
  blank: WeatherLocation.recordCity(original, 31.23, 121.47, "  "),
  invalid: WeatherLocation.recordCity(original, NaN, 121.47, "X")
}));
""")
        self.assertEqual(out["added"], {"31.23,121.47": "Shanghai", "35.68,139.69": "Tokyo"})
        self.assertEqual(out["original"], {"31.23,121.47": "Shanghai"})
        for unchanged in ("same", "blank", "invalid"):
            with self.subTest(unchanged):
                self.assertIsNone(out[unchanged])

    def test_geocoding_request_response_and_query_resolution(self):
        out = run_helpers("""
const sample = [{name: "Chongqing", admin1: "Chongqing", country: "China", country_code: "CN",
  latitude: 29.563, longitude: 106.5516, population: 32000000, feature_code: "PPLA"}];
const translate = s => "T:" + s;
const cached = {"29.56,106.55": "Chongqing"};
console.log(JSON.stringify({
  short: WeatherLocation.searchRequest(" c ", "en"),
  request: WeatherLocation.searchRequest("  chongqing  ", "zh"),
  ok: WeatherLocation.searchResponse(200, JSON.stringify({results: sample}), "chongqing", translate),
  badJson: WeatherLocation.searchResponse(200, "{oops", "chongqing", translate),
  badStatus: WeatherLocation.searchResponse(500, "", "chongqing", translate),
  queries: [
    WeatherLocation.resolveQuery("   ", cached),
    WeatherLocation.resolveQuery("29.5630, 106.5516", cached),
    WeatherLocation.resolveQuery("29.5630, 106.5516", {}),
    WeatherLocation.resolveQuery("chongqing", cached)
  ]
}));
""")
        self.assertTrue(out["short"]["immediate"])
        self.assertEqual(out["short"]["result"], {"ok": True, "results": [], "error": ""})
        self.assertFalse(out["request"]["immediate"])
        self.assertEqual(out["request"]["query"], "chongqing")
        self.assertEqual(
            out["request"]["url"],
            "https://geocoding-api.open-meteo.com/v1/search?name=chongqing&count=6&language=zh&format=json",
        )
        self.assertTrue(out["ok"]["ok"])
        self.assertEqual(out["ok"]["results"][0]["displayName"], "Chongqing, China")
        self.assertEqual(out["ok"]["results"][0]["countryCode"], "CN")
        self.assertEqual(out["badJson"], {"ok": False, "results": [], "error": "T:Search failed"})
        self.assertEqual(out["badStatus"], {"ok": False, "results": [], "error": "T:Search failed"})
        self.assertEqual(out["queries"][0], {"kind": "empty"})
        self.assertEqual(out["queries"][1], {
            "kind": "coordinate", "latitude": 29.563, "longitude": 106.5516, "label": "Chongqing",
        })
        self.assertEqual(out["queries"][2]["label"], "29.5630, 106.5516")
        self.assertEqual(out["queries"][3], {"kind": "search", "query": "chongqing"})

    def test_query_outcomes_preserve_callback_shape(self):
        out = run_helpers("""
const translate = s => "T:" + s;
const resolution = {label: "29.5630, 106.5516", latitude: 29.563, longitude: 106.5516};
const best = {displayName: "Chongqing, China", latitude: 29.563, longitude: 106.5516};
console.log(JSON.stringify({
  empty: WeatherLocation.emptyQueryOutcome(translate),
  coordOk: WeatherLocation.coordinateOutcome(true, resolution, translate),
  coordFail: WeatherLocation.coordinateOutcome(false, resolution, translate),
  missing: WeatherLocation.searchOutcome(null, translate),
  failed: WeatherLocation.searchOutcome({ok: false, error: "T:Search failed"}, translate),
  none: WeatherLocation.searchOutcome({ok: true, results: []}, translate),
  found: WeatherLocation.searchOutcome({ok: true, results: [best]}, translate)
}));
""")
        self.assertEqual(out["empty"], {"ok": False, "error": "T:Enter a city name or coordinates", "location": None})
        self.assertEqual(out["coordOk"], {
            "ok": True, "error": "", "location": {
                "displayName": "29.5630, 106.5516", "latitude": 29.563, "longitude": 106.5516,
            },
        })
        self.assertEqual(out["coordFail"], {"ok": False, "error": "T:Invalid coordinates", "location": None})
        self.assertEqual(out["missing"], {"ok": False, "error": "T:Search failed", "location": None})
        self.assertEqual(out["failed"], {"ok": False, "error": "T:Search failed", "location": None})
        self.assertEqual(out["none"], {"ok": False, "error": "T:Location not found", "location": None})
        self.assertEqual(out["found"], {
            "ok": True, "error": "", "location": {
                "displayName": "Chongqing, China", "latitude": 29.563, "longitude": 106.5516,
            },
        })

    def test_ip_lookup_updates_plugin_state_and_error_message(self):
        out = run_helpers("""
const events = [];
const record = (lat, lon, name) => events.push([lat, lon, name]);
const fresh = {hasValidData: false, latitude: 0, longitude: 0, locationName: "", locationSource: "auto", errorMessage: ""};
const freshResult = WeatherLocation.applyIpLookup(fresh, 200, JSON.stringify({success: true, latitude: 31.2, longitude: 121.4, city: "Shanghai"}), record);
const jitter = {hasValidData: true, latitude: 31.2304, longitude: 121.4737, locationName: "Shanghai", locationSource: "auto", errorMessage: ""};
const jitterResult = WeatherLocation.applyIpLookup(jitter, 200, JSON.stringify({success: true, latitude: 31.2349, longitude: 121.4701, city: "Elsewhere"}), record);
const moved = {hasValidData: true, latitude: 40, longitude: 116, locationName: "Beijing", locationSource: "auto", errorMessage: ""};
const movedResult = WeatherLocation.applyIpLookup(moved, 200, JSON.stringify({success: true, latitude: 31.2, longitude: 121.4, city: "Shanghai"}), record);
const badJson = {hasValidData: false, latitude: 0, longitude: 0, locationName: "", locationSource: "auto", errorMessage: ""};
const badJsonResult = WeatherLocation.applyIpLookup(badJson, 200, "{oops", record);
const badStatus = {hasValidData: false, errorMessage: ""};
const badStatusResult = WeatherLocation.applyIpLookup(badStatus, 500, "", record);
const rejected = {hasValidData: false, errorMessage: ""};
const rejectedResult = WeatherLocation.applyIpLookup(rejected, 200, JSON.stringify({success: false}), record);
console.log(JSON.stringify({
  freshResult, fresh, jitterResult, jitter, movedResult, moved,
  badJsonResult, badJsonError: badJson.errorMessage.length > 0,
  badStatusResult, badStatus, rejectedResult, rejected,
  events
}));
""")
        self.assertTrue(out["freshResult"])
        self.assertEqual(out["fresh"], {
            "hasValidData": False, "latitude": 31.2, "longitude": 121.4,
            "locationName": "Shanghai", "locationSource": "auto", "errorMessage": "",
        })
        self.assertTrue(out["jitterResult"])
        self.assertEqual(out["jitter"]["latitude"], 31.2304)
        self.assertEqual(out["jitter"]["longitude"], 121.4737)
        self.assertEqual(out["jitter"]["locationName"], "Shanghai")
        self.assertTrue(out["movedResult"])
        self.assertEqual((out["moved"]["latitude"], out["moved"]["longitude"]), (31.2, 121.4))
        self.assertEqual(out["moved"]["locationName"], "Beijing")
        self.assertFalse(out["badJsonResult"])
        self.assertTrue(out["badJsonError"])
        self.assertFalse(out["badStatusResult"])
        self.assertEqual(out["badStatus"]["errorMessage"], "")
        self.assertFalse(out["rejectedResult"])
        self.assertEqual(out["events"], [[31.2, 121.4, "Shanghai"]])


class WeatherScheduleTest(unittest.TestCase):
    def test_poll_jitter_and_retry_backoff(self):
        out = run_helpers("""
const steps = [];
let short = 0;
let persistent = 0;
for (let i = 0; i < 7; ++i) {
  const plan = WeatherSchedule.retryPlan(short, persistent, 3, 30000, 300000);
  steps.push(plan);
  short = plan.shortRetryCount;
  persistent = plan.persistentRetryCount;
}
console.log(JSON.stringify({
  polls: [0, 0.5, 1].map(r => WeatherSchedule.nextPollIntervalMs(r, 900000, 7500)),
  floor: WeatherSchedule.nextPollIntervalMs(0, 1000, 7500),
  nextRetry: [
    WeatherSchedule.nextRetryDelayMs(0, 3, 30000, 300000, 0),
    WeatherSchedule.nextRetryDelayMs(3, 3, 30000, 300000, 0),
    WeatherSchedule.nextRetryDelayMs(3, 3, 30000, 300000, 1),
    WeatherSchedule.nextRetryDelayMs(3, 3, 30000, 300000, 5)
  ],
  steps: steps
}));
""")
        self.assertEqual(out["polls"], [892500, 900000, 907500])
        self.assertEqual(out["floor"], 60000)
        self.assertEqual(out["nextRetry"], [30000, 60000, 120000, 300000])
        self.assertEqual(weather_plan(out["steps"][0]), (30000, 1, 0))
        self.assertEqual(weather_plan(out["steps"][2]), (30000, 3, 0))
        self.assertEqual(weather_plan(out["steps"][3]), (60000, 3, 1))
        self.assertEqual(weather_plan(out["steps"][4]), (120000, 3, 2))
        self.assertEqual(weather_plan(out["steps"][5]), (240000, 3, 3))
        self.assertEqual(weather_plan(out["steps"][6]), (300000, 3, 4))


def weather_plan(plan):
    return (plan["delayMs"], plan["shortRetryCount"], plan["persistentRetryCount"])


class WeatherCacheLocationGuardTest(unittest.TestCase):
    def test_location_reset_guard_matches_cache_state(self):
        out = run_helpers("""
console.log(JSON.stringify([
  [WeatherCache.locationResetRequired("31.23,121.47", false, "", "31.23,121.47", false), false],
  [WeatherCache.locationResetRequired("", true, "31.23,121.47", "31.23,121.47", false), false],
  [WeatherCache.locationResetRequired("", false, "", "31.23,121.47", false), false],
  [WeatherCache.locationResetRequired("", true, "31.23,121.47", "35.68,139.69", true), true],
  [WeatherCache.locationResetRequired("", false, "", "35.68,139.69", true), true],
  [WeatherCache.locationResetRequired("31.23,121.47", true, "31.23,121.47", "35.68,139.69", true), true]
]));
""")
        for item in out:
            with self.subTest(item):
                self.assertEqual(item[0], item[1])

    def test_backend_uses_location_schedule_and_cache_helpers(self):
        backend = (WEATHER / "WeatherBackend.qml").read_text(encoding="utf-8")
        for expected in (
            'import "WeatherLocation.js" as WeatherLocation',
            'import "WeatherSchedule.js" as WeatherSchedule',
            "WeatherLocation.applyIpLookup(plugin, ipXhr.status, ipXhr.responseText, root.recordCityName)",
            "WeatherLocation.searchRequest(query, WeatherVisuals.geocodingLanguage(UiPreferences.language))",
            "WeatherLocation.searchResponse(xhr.status, xhr.responseText, request.query, text => I18n.tr(text))",
            "WeatherLocation.resolveQuery(query, root.cachedCities)",
            "WeatherLocation.searchOutcome(res, text => I18n.tr(text))",
            "WeatherSchedule.nextPollIntervalMs(Math.random(), root.basePollIntervalMs, root.pollJitterMs)",
            "WeatherSchedule.retryPlan(root.shortRetryCount, root.persistentRetryCount, root.maxShortRetries, root.shortRetryDelayMs, root.maxPersistentRetryDelayMs)",
            "WeatherCache.locationResetRequired(root.forecastLocationKey, root.cacheRestored, root.cachedKey, key, plugin.hasValidData)",
        ):
            self.assertIn(expected, backend)


if __name__ == "__main__":
    unittest.main()
