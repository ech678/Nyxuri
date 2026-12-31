import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

import qs.services.media
import qs.services.net
import qs.services.shell
import qs.services.system
Scope {
    id: root
    property var bar: null

    function islandState(): string {
        return ActionGateway.islandHost ? ActionGateway.islandHost.invoke("state") : "UNAVAILABLE";
    }

    function islandLyricsState(): string {
        return ActionGateway.islandHost ? ActionGateway.islandHost.invoke("lyrics") : "UNAVAILABLE";
    }

    function primaryOutputName(): string {
        return Quickshell.screens && Quickshell.screens.length > 0 ? String(Quickshell.screens[0].name || "") : "";
    }

    IpcHandler {
        target: "bar"

        function toggle(): string {
            GlobalStates.barOpen = !GlobalStates.barOpen;
            return GlobalStates.barOpen ? "OPEN" : "CLOSED";
        }

        function close(): string {
            GlobalStates.barOpen = false;
            return "CLOSED";
        }

        function open(): string {
            GlobalStates.barOpen = true;
            return "OPEN";
        }

        function status(): string {
            return JSON.stringify({
                barOpen: GlobalStates.barOpen,
                screenLocked: GlobalStates.screenLocked,
                horizontalWanted: bar.horizontalWanted,
                horizontalReady: bar.horizontalReady,
                screens: bar.screenSnapshots(),
                hosts: bar.hostStatusReport()
            });
        }
    }

    IpcHandler {
        target: "island"

        function state(): string {
            return ActionGateway.islandHost ? ActionGateway.islandHost.invoke("state") : "UNAVAILABLE";
        }

        function timer(): string {
            return ActionGateway.islandHost ? ActionGateway.islandHost.invoke("timer") : "UNAVAILABLE";
        }

        function recording(): string {
            return ActionGateway.islandHost ? ActionGateway.islandHost.invoke("recording") : "UNAVAILABLE";
        }

        function lyrics(): string {
            return ActionGateway.islandHost ? ActionGateway.islandHost.invoke("lyrics") : "UNAVAILABLE";
        }
    }

    IpcHandler {
        target: "timer"

        function status(): string {
            return JSON.stringify({
                kind: TimerState.activeKind,
                pomodoroRunning: TimerState.pomodoroRunning,
                pomodoroSecondsLeft: TimerState.pomodoroSecondsLeft,
                stopwatchRunning: TimerState.stopwatchRunning,
                stopwatchTime: TimerState.stopwatchTime,
                active: TimerState.hasActiveTimer,
                running: TimerState.activeTimerRunning,
                value: TimerState.activeTimerText,
                icon: TimerState.activeTimerIcon,
                content: root.islandState()
            });
        }

        function start(): string {
            if (!TimerState.activeTimerRunning)
                TimerState.toggleActiveTimer();
            return status();
        }

        function pause(): string {
            if (TimerState.pomodoroRunning)
                TimerState.togglePomodoro();
            else if (TimerState.stopwatchRunning)
                TimerState.toggleStopwatch();
            return status();
        }

        function reset(): string {
            TimerState.resetActiveTimer();
            return status();
        }

        function pomodoro(): string {
            TimerState.togglePomodoro();
            return status();
        }

        function stopwatch(): string {
            TimerState.toggleStopwatch();
            return status();
        }
    }

    IpcHandler {
        target: "lyrics"

        function status(): string {
            return root.islandLyricsState();
        }

        function refresh(): string {
            LyricsService.refresh();
            return status();
        }

        function setEnabled(value: string): string {
            PersonalizationConfig.setIslandShowLyrics(String(value) !== "false");
            return status();
        }

        function mediaLine(value: string): string {
            PersonalizationConfig.setLyricMediaFaceEnabled(String(value) === "true");
            return status();
        }

        function setSource(value: string): string {
            PersonalizationConfig.setLyricSource(String(value));
            LyricsService.refresh();
            return status();
        }

        function setTranslation(value: string): string {
            PersonalizationConfig.setLyricShowTranslation(String(value) !== "false");
            return status();
        }

        function offset(value: string): string {
            PersonalizationConfig.setLyricOffsetMs(Number(value));
            return status();
        }
    }

    IpcHandler {
        target: "recording"

        function status(): string {
            return JSON.stringify({
                video: {
                    state: RecordingService.state,
                    backend: RecordingService.backendState,
                    available: RecordingService.backendAvailable,
                    type: RecordingService.recordingType,
                    elapsed: RecordingService.elapsedText(),
                    path: RecordingService.outputPath,
                    error: RecordingService.errorMessage
                },
                audio: {
                    state: AudioRecordingService.state,
                    backend: AudioRecordingService.backendState,
                    available: AudioRecordingService.backendAvailable,
                    target: AudioRecordingService.targetKind,
                    elapsed: AudioRecordingService.elapsedText(),
                    path: AudioRecordingService.outputPath,
                    error: AudioRecordingService.errorMessage
                },
                island: root.islandState()
            });
        }

        function start(): string {
            RecordingService.startOutput(root.primaryOutputName());
            return status();
        }

        function startRegion(): string {
            RecordingService.startRegion(root.primaryOutputName());
            return status();
        }

        function startGif(): string {
            RecordingService.startGif({
                "outputName": root.primaryOutputName()
            });
            return status();
        }

        function stop(): string {
            RecordingService.stop();
            return status();
        }

        function audioStart(target: string): string {
            AudioRecordingService.start(String(target || "microphone"));
            return status();
        }

        function audioStop(): string {
            AudioRecordingService.stop();
            return status();
        }

        function clear(): string {
            RecordingService.clear();
            AudioRecordingService.clear();
            return status();
        }
    }

    IpcHandler {
        target: "bluetoothPairing"

        function status(): string {
            return JSON.stringify({
                available: BluetoothPairingAgent.available,
                running: BluetoothPairingAgent.running,
                state: BluetoothPairingAgent.state,
                kind: BluetoothPairingAgent.requestKind,
                deviceName: BluetoothPairingAgent.deviceName,
                deviceAddress: BluetoothPairingAgent.deviceAddress,
                passkey: BluetoothPairingAgent.passkey,
                prompt: BluetoothPairingAgent.promptActive,
                result: BluetoothPairingAgent.lastResult,
                answer: BluetoothPairingAgent.lastAnswer,
                error: BluetoothPairingAgent.errorMessage
            });
        }

        function start(): string {
            BluetoothPairingAgent.start();
            return status();
        }

        function stop(): string {
            BluetoothPairingAgent.stop();
            return status();
        }

        function accept(): string {
            BluetoothPairingAgent.accept();
            return status();
        }

        function reject(): string {
            BluetoothPairingAgent.reject();
            return status();
        }

        function passkey(value: string): string {
            BluetoothPairingAgent.submitPasskey(String(value || ""));
            return status();
        }

        function pin(value: string): string {
            BluetoothPairingAgent.submitPin(String(value || ""));
            return status();
        }
    }

    IpcHandler {
        target: "dockToPanel"

        function status(): string {
            return JSON.stringify({
                ready: DockPinned.ready,
                pinned: DockPinned.pinned.map(id => {
                    const entry = ApplicationService.findById(id);
                    return {
                        id: id,
                        name: entry ? String(entry.name || "") : "",
                        icon: entry ? String(entry.icon || "") : ""
                    };
                })
            });
        }

        function setPinned(value: string): string {
            const raw = String(value || "").trim();
            let list = [];
            if (raw.startsWith("[")) {
                try {
                    list = JSON.parse(raw);
                } catch (error) {
                    return JSON.stringify({
                        error: String(error)
                    });
                }
            } else if (raw.length > 0) {
                list = raw.split(/[|,]/).map(item => item.trim()).filter(item => item.length > 0);
            }
            if (Array.isArray(list))
                DockPinned.setPinnedIds(list);
            return status();
        }

        function toggle(appId: string): string {
            DockPinned.toggle(String(appId || ""));
            return status();
        }
    }

    IpcHandler {
        target: "updates"

        function status(): string {
            return JSON.stringify({
                state: UpdatesService.state,
                count: UpdatesService.count,
                official: UpdatesService.officialCount,
                aur: UpdatesService.aurCount,
                advised: UpdatesService.updateAdvised,
                stronglyAdvised: UpdatesService.updateStronglyAdvised,
                officialPackages: UpdatesService.officialPackages,
                aurPackages: UpdatesService.aurPackages,
                error: UpdatesService.errorMessage
            });
        }

        function refresh(): string {
            UpdatesService.refresh();
            return status();
        }
    }
}
