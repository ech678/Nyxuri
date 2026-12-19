'''Behavior tests for shell/commons/weather/WeatherVisuals.js and suncalc.js.

Executes the actual JS libraries under node (with `.pragma library` stripped).'''

import json
import subprocess
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
WEATHER_JS = REPO / 'shell' / 'commons' / 'WeatherVisuals.js'
SUNCALC_JS = REPO / 'shell' / 'commons' / 'SunCalc.js'


def load_lib(path):
    text = Path(path).read_text(encoding='utf-8')
    lines = text.splitlines()
    if lines and lines[0].strip() == '.pragma library':
        lines = lines[1:]
    return '\n'.join(lines)


def run_node(expr):
    script = load_lib(WEATHER_JS) + '\n' + load_lib(SUNCALC_JS) + '\n' + expr
    out = subprocess.run(['node', '-'], input=script, capture_output=True, text=True, check=True)
    return json.loads(out.stdout.strip().splitlines()[-1])


class TestWeatherVisuals(unittest.TestCase):
    def test_wmo_codes_map_to_material_symbols_never_freedesktop(self):
        codes = [0, 1, 2, 3, 45, 48, 51, 53, 55, 56, 57, 61, 63, 65, 66, 67,
                 71, 73, 75, 77, 80, 81, 82, 85, 86, 95, 96, 99, 999]
        out = run_node(
            'const codes = ' + json.dumps(codes) + ';'
            'console.log(JSON.stringify(codes.map(c => ({code: c, day: iconForCode(c, true), night: iconForCode(c, false)}))));'
        )
        for row in out:
            with self.subTest(code=row['code']):
                self.assertFalse(row['day'].startswith('weather-'), row)
                self.assertFalse(row['night'].startswith('weather-'), row)
                self.assertTrue(len(row['day']) > 0)
                self.assertTrue(len(row['night']) > 0)
        by_code = {r['code']: r for r in out}
        self.assertEqual(by_code[0]['day'], 'clear_day')
        self.assertEqual(by_code[0]['night'], 'clear_night')
        self.assertEqual(by_code[2]['day'], 'partly_cloudy_day')
        self.assertEqual(by_code[2]['night'], 'partly_cloudy_night')
        self.assertEqual(by_code[85]['day'], 'cloudy_snowing')
        self.assertEqual(by_code[86]['day'], 'snowing_heavy')
        self.assertEqual(by_code[95]['day'], 'thunderstorm')
        self.assertEqual(by_code[999]['day'], 'cloud')

    def test_coordinate_pair_parsing_accepts_coords_and_rejects_city_names(self):
        out = run_node('''
console.log(JSON.stringify({
  comma: parseCoordinatePair("29.5630, 106.5516"),
  space: parseCoordinatePair("-33.8688 151.2093"),
  city: parseCoordinatePair("chongqing"),
  cityZh: parseCoordinatePair("重庆"),
  empty: parseCoordinatePair(""),
  latOut: parseCoordinatePair("91, 100"),
  lonOut: parseCoordinatePair("30, 181"),
  singleNum: parseCoordinatePair("42"),
  mixed: parseCoordinatePair("29.5, chongqing"),
}));
''')
        self.assertEqual(out['comma'], {'latitude': 29.563, 'longitude': 106.5516})
        self.assertEqual(out['space'], {'latitude': -33.8688, 'longitude': 151.2093})
        for bad in ('city', 'cityZh', 'empty', 'latOut', 'lonOut', 'singleNum', 'mixed'):
            with self.subTest(bad):
                self.assertIsNone(out[bad])

    def test_moved_enough_filters_small_jitter(self):
        out = run_node('''
console.log(JSON.stringify({
  same: movedEnough(29.563, 106.551, 29.563, 106.551),
  tinyJitter: movedEnough(29.563, 106.551, 29.568, 106.556),
  realMove: movedEnough(29.563, 106.551, 29.59, 106.551),
}));
''')
        self.assertFalse(out['same'])
        self.assertFalse(out['tinyJitter'])
        self.assertTrue(out['realMove'])

    def test_geocoding_language_and_ranking(self):
        out = run_node('''
const sample = [
  {name: "Chongqing Village", admin1: "Test", country: "Nowhere", latitude: 1.0, longitude: 2.0, population: 200, feature_code: "PPL"},
  {name: "Chongqing", admin1: "Chongqing", country: "China", country_code: "CN", latitude: 29.563, longitude: 106.5516, population: 32000000, feature_code: "PPLA"},
  {name: "Chongqing", admin1: "Chongqing", country: "China", country_code: "CN", latitude: 29.5631, longitude: 106.5515, population: 1000, feature_code: "PPL"},
];
console.log(JSON.stringify({
  zh: geocodingLanguage("zh_CN"),
  en: geocodingLanguage("en-US"),
  blank: geocodingLanguage(""),
  ranked: normalizeGeocodingResults(sample, "chongqing", 6),
}));
''')
        self.assertEqual(out['zh'], 'zh')
        self.assertEqual(out['en'], 'en')
        self.assertEqual(out['blank'], 'en')
        self.assertEqual(len(out['ranked']), 2)
        self.assertEqual(out['ranked'][0]['displayName'], 'Chongqing, China')
        self.assertEqual(out['ranked'][0]['countryCode'], 'CN')

    def test_suncalc_moon_illumination_and_position_sanity(self):
        out = run_node('''
const d = new Date(Date.UTC(2026, 11, 20, 4, 0, 0));
const illum = getMoonIllumination(d);
const pos = getMoonPosition(d, 29.563, 106.5516);
console.log(JSON.stringify({phase: illum.phase, fraction: illum.fraction, alt: pos.altitude}));
''')
        self.assertGreaterEqual(out['phase'], 0.0)
        self.assertLessEqual(out['phase'], 1.0)
        self.assertGreaterEqual(out['fraction'], 0.0)
        self.assertLessEqual(out['fraction'], 1.0)
        self.assertTrue(-1.7 < out['alt'] < 1.7)


if __name__ == '__main__':
    unittest.main()
