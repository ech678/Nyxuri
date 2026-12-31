import os
import unittest
from tests.utils import REPO_ROOT as REPO_ROOT_PATH

REPO_ROOT = str(REPO_ROOT_PATH)
SHELL = os.path.join(REPO_ROOT, "shell")


def read(relative):
    with open(os.path.join(SHELL, relative), "r", encoding="utf-8") as handle:
        return handle.read()


class RecordingServiceContracts(unittest.TestCase):
    def test_video_service_state_machine(self):
        source = read("services/media/RecordingService.qml")
        for token in (
            "pragma Singleton",
            "wf-recorder",
            "backendAvailable",
            "function start(",
            "function startRegion(",
            "function startGif(",
            "function stop()",
            "recorder.signal(2)",
            "function elapsedText(",
            "Component.onDestruction",
            "recordingVideoDirectory",
            "recordingGifDirectory",
            "mkdir",
            "completeWithPath",
            "convertGif",
            "gifConvertDelay",
            "palettegen",
        ):
            self.assertIn(token, source, "RecordingService missing " + token)

    def test_audio_service_state_machine(self):
        source = read("services/media/AudioRecordingService.qml")
        for token in (
            "pragma Singleton",
            "parecord",
            "function start(",
            "function stop()",
            "recorder.signal(2)",
            "recordingMicrophoneDirectory",
            "recordingSystemAudioDirectory",
            "sinkMonitorName",
            "Component.onDestruction",
        ):
            self.assertIn(token, source, "AudioRecordingService missing " + token)

    def test_island_recording_face_wiring(self):
        island = read("plugins/bar/island/DynamicIsland.qml")
        for token in (
            'id: "recording"',
            "DiRecording",
            "RecordingService",
            "AudioRecordingService",
            "function recordingElapsedText(",
            "function recordingStop(",
            'method === "recording"',
        ):
            self.assertIn(token, island, "island recording wiring missing " + token)
        self.assertNotIn("stopRecording", island, "legacy stopRecording IPC must stay retired")
        face = read("plugins/bar/island/DiRecording.qml")
        self.assertIn("di.recordingStop()", face)
        self.assertIn("di.recordingElapsedText()", face)

    def test_recording_ipc_surface(self):
        bar = read("plugins/bar/host/BarIpc.qml")
        for token in (
            'target: "recording"',
            "function start(): string",
            "function startRegion(): string",
            "function startGif(): string",
            "function stop(): string",
            "function audioStart(",
            "function audioStop(): string",
        ):
            self.assertIn(token, bar, "bar recording IPC missing " + token)

    def test_island_settings_recording_directories(self):
        page = read("plugins/bar/island/IslandPage.qml")
        for key in (
            "recordingVideoDirectory",
            "recordingGifDirectory",
            "recordingMicrophoneDirectory",
            "recordingSystemAudioDirectory",
        ):
            self.assertIn(key, page, "island recording settings missing " + key)
        self.assertIn("FilePickerWindow", page)
        self.assertIn("FilePickerWindow.Folders", page)
        self.assertIn("RecordingDirectoryField", page)


if __name__ == "__main__":
    unittest.main()
