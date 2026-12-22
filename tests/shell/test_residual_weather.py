import re
import subprocess
import unittest
from pathlib import Path

from tests.utils import TempEnv

REPO_ROOT = Path(__file__).resolve().parents[2]
SHELL = REPO_ROOT / "shell"


def read(relative):
    return (SHELL / relative).read_text(encoding="utf-8")


class ResidualWeatherContracts(unittest.TestCase):
    def setUp(self):
        self._env = TempEnv()
        self._env.__enter__()

    def tearDown(self):
        self._env.__exit__(None, None, None)

    def test_weather_timezone_helpers(self):
        source = read("services/weather/WeatherBackend.qml")
        data = read("services/weather/WeatherData.js")
        combined = source + "\n" + data
        self.assertIn("&timezone=auto&past_days=1", source)
        self.assertEqual(source.count("&timezone=auto&past_days=1"), 2)
        self.assertIn("parseLocalEpoch(timeStr)", combined)
        self.assertIn("parseLocalEpoch(dStr + \"T00:00:00\")", combined)
        self.assertIn("timeSec <= nowSec - 3600", combined)
        self.assertIn("if (dStr >= todayDateStr) {", combined)
        block = data[data.index("const offsetSec ="):data.index("const nowSec =")]
        script = (
            "const forecast = {utc_offset_seconds: 28800};\n" + block + "\n"
            + "const assert = require('assert');\n"
            + "assert.strictEqual(parseLocalEpoch('2026-12-15T13:00'), Date.UTC(2026, 11, 15, 5, 0, 0) / 1000);\n"
            + "assert.strictEqual(parseLocalEpoch('2026-12-15T00:00:00'), Date.UTC(2026, 11, 14, 16, 0, 0) / 1000);\n"
            + "assert.strictEqual(localDateKey(Date.UTC(2026, 11, 14, 16, 0, 0) / 1000), '2026-12-15');\n"
            + "assert.strictEqual(localDateKey(Date.UTC(2026, 11, 15, 15, 59, 0) / 1000), '2026-12-15');\n"
            + "assert.strictEqual(localDateKey(Date.UTC(2026, 11, 15, 16, 0, 0) / 1000), '2026-12-16');\n"
            + "console.log('ok');\n"
        )
        result = subprocess.run(["node", "-e", script], capture_output=True, text=True, timeout=20)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), "ok")

    def test_weather_lease_owners_are_unique(self):
        for relative, prefix in (
            ("plugins/sidebars/dashboard/WeatherView.qml", "weather-view"),
            ("plugins/settings/LocationPicker.qml", "location-picker"),
            ("plugins/lock/cards/WeatherCard.qml", "lock-weather-card"),
        ):
            source = read(relative)
            self.assertIn('allocateLeaseId("%s")' % prefix, source, relative)
            self.assertIn('if (weatherLeaseId !== "")', source, relative)
        self.assertNotIn('"weather-view:" + root', read("plugins/sidebars/dashboard/WeatherView.qml"))
        self.assertNotIn('"location-picker:" + root', read("plugins/settings/LocationPicker.qml"))


if __name__ == "__main__":
    unittest.main()
