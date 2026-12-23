import json
import subprocess
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

REPO = REPO_ROOT
WEATHER = REPO / "shell" / "services" / "weather"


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


def run_data(expr):
    script = (
        "const WeatherMath = (() => {\n" + load_lib(WEATHER / "WeatherMath.js") + "\n"
        "return {numOrFallback, formatAirQuality}; })();\n"
        "const WeatherCode = (() => {\n" + load_lib(WEATHER / "WeatherCode.js") + "\n"
        "return {textKey}; })();\n"
        "const WeatherData = (() => {\n" + load_lib(WEATHER / "WeatherData.js") + "\n"
        "return {processData, currentSnapshot, normalDaytimeTemperatureC, normalNighttimeTemperatureC}; })();\n"
        + expr
    )
    result = subprocess.run(["node", "-"], input=script, capture_output=True, text=True, check=True)
    return json.loads(result.stdout.strip().splitlines()[-1])


PRELUDE = """
const NOW = 1700000000000;
const env = {
  latitude: 31.23, longitude: 121.47, nowMs: NOW,
  previousAirQuality: null, previousVisibilityM: 10000,
  weatherCodeToText: code => "tr:" + WeatherCode.textKey(code),
  weatherCodeToIcon: (code, isNight) => "icon:" + code + ":" + (isNight ? "n" : "d"),
  calculateMoonPhaseAngle: date => 123,
  calculateMoonTimes: epoch => ({moonrise: epoch + 10, moonset: epoch + 20})
};
"""


class WeatherDataTest(unittest.TestCase):
    def test_current_hourly_daily_and_air_quality(self):
        out = run_data(PRELUDE + """
const forecast = {
  utc_offset_seconds: 0,
  current: {is_day: 1, temperature_2m: 23.5, apparent_temperature: 24.1, relative_humidity_2m: 60, dew_point_2m: 15.2, weather_code: 2, cloud_cover: 40, surface_pressure: 1008, wind_speed_10m: 18, wind_direction_10m: 120, wind_gusts_10m: 36, uv_index: 5.2},
  hourly: {
    time: ["2023-11-14T12:00", "2023-11-14T13:00"],
    weather_code: [1, 61], is_day: [1, 0],
    temperature_2m: [23.0, 22.0], apparent_temperature: [23.5, 21.4],
    wind_speed_10m: [10.0, 0], wind_direction_10m: [90, 100], wind_gusts_10m: [20.0, 0],
    uv_index: [4.0, 0], relative_humidity_2m: [55, 70], dew_point_2m: [13.0, 14.0],
    surface_pressure: [1008.0, 1009.0], cloud_cover: [20, 80], visibility: [9000, 5000],
    precipitation_probability: [0, 60], precipitation: [0, 2.0], rain: [0, 1.5], showers: [0, 0.5], snowfall: [0, 0]
  },
  daily: {
    time: ["2023-11-14", "2023-11-15"], sunrise: ["2023-11-14T06:10", "2023-11-15T06:11"],
    sunset: ["2023-11-14T17:20", "2023-11-15T17:19"], weather_code: [2, 61],
    temperature_2m_max: [24.0, 19.0], temperature_2m_min: [16.0, 14.0],
    apparent_temperature_max: [25.0, 18.0], apparent_temperature_min: [15.5, 13.0],
    precipitation_sum: [0.2, 3.0], rain_sum: [0.2, 2.5], snowfall_sum: [0, 0],
    precipitation_probability_max: [20, 70], wind_speed_10m_max: [21.6, 25.2],
    wind_direction_10m_dominant: [130, 150], wind_gusts_10m_max: [39.6, 46.8],
    uv_index_max: [5.5, 4.2], sunshine_duration: [18000, 2400]
  }
};
const air = {
  current: {pm2_5: 12, pm10: 20, nitrogen_dioxide: 10, ozone: 80, us_aqi: 45},
  hourly: {time: ["2023-11-14T12:00", "2023-11-14T13:00"], pm2_5: [10, 14], pm10: [18, 22], nitrogen_dioxide: [8, 12], ozone: [70, 75], us_aqi: [40, 50]}
};
const data = WeatherData.processData(forecast, air, env);
console.log(JSON.stringify({
  current: data.current,
  air: data.airQuality,
  visibility: data.visibilityM,
  status: data.status,
  lastUpdated: data.lastUpdated,
  hourly: data.hourly,
  daily: data.daily.map(d => ({date: d.date, code: d.weatherCode, text: d.weatherText, max: d.temperatureMaxC, min: d.temperatureMinC, moon: [d.moonrise, d.moonset, d.moonPhaseAngle], air: d.airQuality, day: d.day, night: d.night})),
  trendLen: data.dailyTrend.length
}));
""")
        self.assertEqual(out["current"], {
            "temperatureC": 23.5, "feelsLikeC": 24.1, "relativeHumidity": 60,
            "dewPointC": 15.2, "weatherCode": 2, "weatherText": "tr:Partly cloudy",
            "iconName": "icon:2:d", "cloudCover": 0.4, "pressureHpa": 1008,
            "windSpeedMs": 5, "windDirection": 120, "windGustsMs": 10, "uvIndex": 5.2,
        })
        self.assertEqual(out["air"], {"pm25": 12, "pm10": 20, "nitrogenDioxide": 10, "ozone": 80, "aqi": 45})
        self.assertEqual(out["visibility"], 9000)
        self.assertEqual(out["status"], "fresh")
        self.assertEqual(out["lastUpdated"], "2023-11-14T22:13:20.000Z")
        self.assertEqual(len(out["hourly"]), 2)
        first = out["hourly"][0]
        self.assertEqual(first["weatherText"], "tr:Mainly clear")
        self.assertEqual(first["iconName"], "icon:1:d")
        self.assertEqual(first["windSpeedMs"], 10 / 3.6)
        self.assertEqual(first["airQuality"], {"pm25": 10, "pm10": 18, "nitrogenDioxide": 8, "ozone": 70, "aqi": 40})
        second = out["hourly"][1]
        self.assertEqual(second["iconName"], "icon:61:n")
        self.assertEqual(second["isDaylight"], False)
        self.assertEqual(second["rainMm"], 2.0)
        self.assertEqual(second["cloudCover"], 0.8)
        self.assertEqual(len(out["daily"]), 2)
        day = out["daily"][0]
        self.assertEqual(day["date"], "2023-11-14")
        self.assertEqual(day["text"], "tr:Partly cloudy")
        self.assertEqual((day["max"], day["min"]), (24.0, 16.0))
        self.assertEqual(day["moon"], [1699920010, 1699920020, 123])
        self.assertEqual(day["day"]["precipitationMm"], 0.2 * 0.6)
        self.assertEqual(day["night"]["windSpeedMs"], 21.6 / 3.6 * 0.8)
        self.assertEqual(day["air"], {"pm25": 12, "pm10": 20, "nitrogenDioxide": 10, "ozone": 72.5, "aqi": 45})
        self.assertEqual(out["trendLen"], 2)

    def test_null_air_keeps_previous_values_and_invalid_forecast_returns_null(self):
        out = run_data(PRELUDE.replace("previousAirQuality: null", 'previousAirQuality: {aqi: 7}').replace("previousVisibilityM: 10000", "previousVisibilityM: 1234") + """
const forecast = {current: {weather_code: 0}, utc_offset_seconds: 0};
const data = WeatherData.processData(forecast, null, env);
console.log(JSON.stringify({
  invalid: WeatherData.processData(null, null, env),
  air: data.airQuality,
  visibility: data.visibilityM,
  status: data.status,
  dayAir: data.hourly.length
}));
""")
        self.assertIsNone(out["invalid"])
        self.assertEqual(out["air"], {"aqi": 7})
        self.assertEqual(out["visibility"], 1234)
        self.assertEqual(out["status"], "partial")
        self.assertEqual(out["dayAir"], 0)

    def test_backend_delegates_to_data_module(self):
        backend = (WEATHER / "WeatherBackend.qml").read_text(encoding="utf-8")
        self.assertIn('import "WeatherData.js" as WeatherData', backend)
        self.assertIn("const data = WeatherData.processData(forecast, airQuality, {", backend)
        self.assertIn("hourlyForecast = makeForecastModel(data.hourly);", backend)
        self.assertIn("dailyForecast = makeForecastModel(data.daily);", backend)
        self.assertIn("dailyTrendForecast = makeForecastModel(data.dailyTrend);", backend)
        self.assertIn("dataChanged();", backend)
        self.assertNotIn("const airHourlyMap = {};", backend)
        for call in (
            "return WeatherData.currentSnapshot(plugin);",
            "return WeatherData.normalDaytimeTemperatureC(plugin.latitude, month);",
            "return WeatherData.normalNighttimeTemperatureC(plugin.latitude, month);",
        ):
            self.assertIn(call, backend)

    def test_current_snapshot_and_normals_derivation(self):
        out = run_data("""
const source = {
  currentTemperatureC: 21.5, currentFeelsLikeC: 22, currentWeatherCode: 3,
  currentWeatherText: "Overcast", currentIconName: "cloudy_night",
  currentWindSpeedMs: 4, currentWindDirection: 180, currentWindGustsMs: 9,
  currentRelativeHumidity: 70, currentDewPointC: 15, currentPressureHpa: 1005,
  currentUvIndex: 1.5, currentCloudCover: 0.7, currentVisibilityM: 8000,
  currentAirQuality: {aqi: 42}
};
console.log(JSON.stringify({
  snapshot: WeatherData.currentSnapshot(source),
  daySnapshot: WeatherData.currentSnapshot(Object.assign({}, source, {currentIconName: "weather-cloudy"})).isDaylight,
  normals: [
    WeatherData.normalDaytimeTemperatureC(30, 7),
    WeatherData.normalDaytimeTemperatureC(-33, 1),
    WeatherData.normalDaytimeTemperatureC(0, 7),
    WeatherData.normalNighttimeTemperatureC(30, 7)
  ]
}));
""")
        self.assertEqual(out["snapshot"], {
            "temperatureC": 21.5, "feelsLikeC": 22, "weatherCode": 3,
            "weatherText": "Overcast", "iconName": "cloudy_night",
            "windSpeedMs": 4, "windDirection": 180, "windGustsMs": 9,
            "humidity": 70, "dewPointC": 15, "pressureHpa": 1005,
            "uvIndex": 1.5, "cloudCover": 0.7, "visibilityM": 8000,
            "isDaylight": False, "airQuality": {"aqi": 42},
        })
        self.assertTrue(out["daySnapshot"])
        self.assertAlmostEqual(out["normals"][0], 28.5)
        self.assertAlmostEqual(out["normals"][1], 28.35)
        self.assertAlmostEqual(out["normals"][2], 28.5)
        self.assertAlmostEqual(out["normals"][3], 20.5)


if __name__ == "__main__":
    unittest.main()
