'''Behavior tests for shell/commons/weather/WeatherVisuals.js and suncalc.js.

Executes the actual JS libraries under node (with `.pragma library` stripped).'''

import json
import subprocess
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

REPO = REPO_ROOT
WEATHER_JS = REPO / 'shell' / 'commons' / 'WeatherVisuals.js'
SUNCALC_JS = REPO / 'shell' / 'commons' / 'SunCalc.js'
WEATHER_CHART_JS = REPO / 'shell' / 'plugins' / 'sidebars' / 'dashboard' / 'weather' / 'WeatherChartMath.js'
AIR_QUALITY_JS = REPO / 'shell' / 'plugins' / 'sidebars' / 'dashboard' / 'weather' / 'AirQualityMath.js'
WEATHER_MATH_JS = REPO / 'shell' / 'services' / 'weather' / 'WeatherMath.js'
WEATHER_CODE_JS = REPO / 'shell' / 'services' / 'weather' / 'WeatherCode.js'
WEATHER_CACHE_JS = REPO / 'shell' / 'services' / 'weather' / 'WeatherCache.js'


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


def run_dashboard_math(expr):
    script = load_lib(WEATHER_CHART_JS) + '\n' + load_lib(AIR_QUALITY_JS) + '\n' + expr
    out = subprocess.run(['node', '-'], input=script, capture_output=True, text=True, check=True)
    return json.loads(out.stdout.strip().splitlines()[-1])


def run_weather_math(expr):
    out = subprocess.run(['node', '-'], input=load_lib(WEATHER_MATH_JS) + '\n' + expr,
                         capture_output=True, text=True, check=True)
    return json.loads(out.stdout.strip().splitlines()[-1])


def run_weather_code(expr):
    out = subprocess.run(['node', '-'], input=load_lib(WEATHER_CODE_JS) + '\n' + expr,
                         capture_output=True, text=True, check=True)
    return json.loads(out.stdout.strip().splitlines()[-1])


def run_weather_cache(expr):
    out = subprocess.run(['node', '-'], input=load_lib(WEATHER_CACHE_JS) + '\n' + expr,
                         capture_output=True, text=True, check=True)
    return json.loads(out.stdout.strip().splitlines()[-1])


class TestWeatherCodeAndCache(unittest.TestCase):
    def test_weather_code_text_keys(self):
        out = run_weather_code('''
console.log(JSON.stringify({
  keys: [0, 1, 2, 3, 45, 48, 51, 55, 56, 61, 66, 71, 77, 80, 85, 95, 96, 999].map(textKey)
}));
''')
        self.assertEqual(out['keys'], [
            'Clear sky', 'Mainly clear', 'Partly cloudy', 'Overcast', 'Fog', 'Fog',
            'Drizzle', 'Drizzle', 'Freezing drizzle', 'Rain', 'Freezing rain', 'Snow',
            'Snow grains', 'Rain showers', 'Snow showers', 'Thunderstorm',
            'Thunderstorm with hail', 'Cloudy',
        ])

    def test_cache_codec_and_coordinate_guard(self):
        out = run_weather_cache('''
const now = 1700000000000;
const text = encodeCache(now - 1000, "31.23,121.47", 31.23, 121.47, {current: {t: 1}}, {aqi: 2}, {"31.23,121.47": "Shanghai"});
const data = JSON.parse(text);
console.log(JSON.stringify({
  text: Object.keys(data),
  valid: decodeCache(text, now, 3600000) !== null,
  expired: decodeCache(text, now + 3600001, 3600000) !== null,
  future: decodeCache(JSON.stringify(Object.assign({}, data, {savedAt: now + 360001})), now, 3600000) !== null,
  coords: [cacheCoordinates(data), cacheCoordinates({locationKey: "31.23,121.47"}), cacheCoordinates({locationKey: "200,10"}), cacheCoordinates({locationKey: "bad"}), cacheCoordinates(null)],
  keys: [locationKey(31.2304, 121.4737), locationKey(31.2349, 121.4701), locationKey(31.30, 121.4737)]
}));
''')
        self.assertEqual(out['text'], ['schemaVersion', 'savedAt', 'locationKey', 'latitude', 'longitude', 'forecast', 'air', 'cities'])
        self.assertTrue(out['valid'])
        self.assertFalse(out['expired'])
        self.assertFalse(out['future'])
        self.assertEqual(out['coords'][0], {'latitude': 31.23, 'longitude': 121.47})
        self.assertEqual(out['coords'][1], {'latitude': 31.23, 'longitude': 121.47})
        self.assertIsNone(out['coords'][2])
        self.assertIsNone(out['coords'][3])
        self.assertIsNone(out['coords'][4])
        self.assertEqual(out['keys'], ['31.23,121.47', '31.23,121.47', '31.30,121.47'])


class TestWeatherMath(unittest.TestCase):
    def test_forecast_model_and_numeric_fallback(self):
        out = run_weather_math('''
const source = [{id: "a"}, {id: "b"}];
const model = makeForecastModel(source);
model[0].id = "changed";
const prim = [1, 2];
const primModel = makeForecastModel(prim);
primModel[0] = 9;
console.log(JSON.stringify({
  count: [model.count(), Number(model.count), String(model.count)],
  first: model.get(0),
  missing: model.get(5),
  negative: model.get(-1),
  isolated: source[0].id,
  primIsolated: prim[0],
  empty: makeForecastModel(null).count(),
  nums: [numOrFallback(3, 9), numOrFallback(NaN, 9), numOrFallback(Infinity, 9), numOrFallback("3", 9), numOrFallback(null, 9)]
}));
''')
        self.assertEqual(out['count'], [2, 2, '2'])
        self.assertEqual(out['first'], {'id': 'changed'})
        self.assertEqual(out['missing'], {})
        self.assertEqual(out['negative'], {})
        self.assertEqual(out['isolated'], 'changed')
        self.assertEqual(out['primIsolated'], 1)
        self.assertEqual(out['empty'], 0)
        self.assertEqual(out['nums'], [3, 9, 9, 9, 9])

    def test_moon_helpers_and_air_quality_formatting(self):
        out = run_weather_math('''
const start = 1000000;
const fakeSun = {
  getMoonIllumination: d => ({phase: 0.25}),
  getMoonPosition: (d, lat, lon) => ({altitude: d.getTime() / 1000 - (start + 3600)})
};
const throwingSun = {getMoonIllumination: () => { throw new Error("no"); }, getMoonPosition: () => { throw new Error("no"); }};
console.log(JSON.stringify({
  phase: [calculateMoonPhaseAngle(new Date(), fakeSun), calculateMoonPhaseAngle(new Date(Date.UTC(2000, 0, 6, 18, 14, 0)), throwingSun)],
  times: [calculateMoonTimes(start, 10, 20, fakeSun), calculateMoonTimes(0, 10, 20, fakeSun)],
  aq: formatAirQuality({pm2_5: 3, pm10: 5, nitrogen_dioxide: 7, ozone: 9, us_aqi: 11}),
  aqIndex: formatAirQuality({pm2_5: [1, 2], pm10: [3, 4], nitrogen_dioxide: [5, 6], ozone: [7, 8], us_aqi: [9, 10]}, 1),
  aqMissing: formatAirQuality({pm2_5: 4}),
  aqNull: formatAirQuality(null)
}));
''')
        self.assertEqual(out['phase'], [90, 0])
        self.assertEqual(out['times'][0], {'moonrise': 1000000 + 3600, 'moonset': 0})
        self.assertEqual(out['times'][1], {'moonrise': 0, 'moonset': 0})
        self.assertEqual(out['aq'], {'pm25': 3, 'pm10': 5, 'nitrogenDioxide': 7, 'ozone': 9, 'aqi': 11})
        self.assertEqual(out['aqIndex'], {'pm25': 2, 'pm10': 4, 'nitrogenDioxide': 6, 'ozone': 8, 'aqi': 10})
        self.assertEqual(out['aqMissing']['pm25'], 4)
        self.assertIsNone(out['aqMissing']['pm10'])
        self.assertIsNone(out['aqNull'])

    def test_backend_delegates_to_weather_math(self):
        backend = (REPO / 'shell' / 'services' / 'weather' / 'WeatherBackend.qml').read_text(encoding='utf-8')
        self.assertIn('import "WeatherMath.js" as WeatherMath', backend)
        for call in ('WeatherMath.makeForecastModel(arr)',
                     'WeatherMath.calculateMoonPhaseAngle(date, SunCalc)',
                     'WeatherMath.calculateMoonTimes(dayStartEpoch, lat, lon, SunCalc)',
                     'WeatherMath.formatAirQuality(source, index)'):
            self.assertIn(call, backend)


class TestWeatherChartMath(unittest.TestCase):
    def test_wind_scale_and_formatting_are_single_sourced(self):
        out = run_dashboard_math('''
console.log(JSON.stringify({
  bf: [-1, 0.2, 0.3, 1.6, 5.5, 10.8, 32.7, 40].map(v => beaufortLevel(v)),
  colors: [0, 11, 14, 21, 29, 40].map(v => windColor(v)),
  upper: [0, 5, 8, 12, 15, 16].map(v => windUpperBound(v)),
  speed: [null, 0, 1.25, 12.04, 3.05].map(v => formatSpeedValue(v)),
  rounded: [rounded(null, 1), rounded(12.34, 1), rounded(12.04, 1), rounded(12.6, 0)],
  padded: [paddedRange(NaN, 5, false), paddedRange(0, 10, true), paddedRange(3, 3, false), paddedRange(0, 10, false)]
}));
''')
        self.assertEqual(out['bf'], [0, 0, 1, 2, 4, 6, 12, 12])
        self.assertEqual(out['colors'], ['#72d572', '#ffa726', '#ffa726', '#e52f35', '#99004c', '#7e0023'])
        self.assertEqual(out['upper'], [5, 5, 8, 12, 15, 20])
        self.assertEqual(out['speed'], ['--', '0', '1.3', '12', '3.1'])
        self.assertEqual(out['rounded'], ['--', '12.3', '12', '13'])
        self.assertEqual(out['padded'][0], [0, 1])
        self.assertEqual(out['padded'][1][0], 0)
        self.assertAlmostEqual(out['padded'][1][1], 11.2)
        self.assertEqual(out['padded'][2:], [[2, 4], [-2, 12]])

    def test_forecast_domains_and_chart_geometry_are_single_sourced(self):
        out = run_dashboard_math('''
const model = {
  count: () => 2,
  get: i => i === 0
    ? {temperatureC: 10, rainMm: 2, day: {temperatureC: 5}, night: {temperatureC: 1}}
    : {temperatureC: 12, rainMm: 0}
};
const normals = {
  normalsAvailable: true,
  normalDaytimeTemperatureC: () => 8,
  normalNighttimeTemperatureC: () => 2
};
console.log(JSON.stringify({
  count: [modelCount(null), modelCount(model), sourceCount(model, 1), sourceCount(model, 5)],
  hourly: forecastTemperatures(model, 5, false),
  daily: forecastTemperatures(model, 5, true),
  normals: [normalTemperature(normals, 12, true), normalTemperature(normals, 12, false), normalTemperature(null, 12, true)],
  domain: temperatureDomain([10, 12], 8, 2),
  pointX: pointX(2, 100),
  chartY: chartY(5, 0, 10, 20, 120),
  rain: [rainMaximum([2, 0, 5]), rainBarHeight(2, 5, 100), rainBarHeight(0, 5, 100)]
}));
''')
        self.assertEqual(out['count'], [0, 2, 1, 2])
        self.assertEqual(out['hourly'], [10, 12])
        self.assertEqual(out['daily'], [5, 1])
        self.assertEqual(out['normals'], [8, 2, None])
        self.assertEqual(out['domain'], [0.5, 13.5])
        self.assertEqual(out['pointX'], 250)
        self.assertEqual(out['chartY'], 70)
        self.assertEqual(out['rain'], [5, 40, 0])

    def test_air_quality_math_is_single_sourced(self):
        out = run_dashboard_math('''
console.log(JSON.stringify({
  levels: [levelIndex(-1), levelIndex(0), levelIndex(19), levelIndex(20), levelIndex(100), levelIndex(250), levelIndex(NaN)],
  palette: [palette(-1), palette(2), palette(9)],
  pollutants: [pollutantIndex(100, [0, 50, 100, 160, 240, 480]), pollutantIndex(25, [0, 10, 25, 200, 400, 1000]), pollutantIndex(null, [0, 1])],
  aqi: aqiValue({ozone: 100, nitrogenDioxide: 25, pm10: 15, pm25: 5}),
  empty: aqiValue(null),
  upper: [upperBound(0), upperBound(100), upperBound(120), upperBound(250), upperBound(260)]
}));
''')
        self.assertEqual(out['levels'], [-1, 0, 0, 1, 3, 5, -1])
        self.assertEqual(out['palette'], ['#00e59b', '#ff712b', '#9930ff'])
        self.assertEqual(out['pollutants'], [50, 50, None])
        self.assertEqual(out['aqi'], 50)
        self.assertIsNone(out['empty'])
        self.assertEqual(out['upper'], [100, 100, 150, 250, 300])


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
