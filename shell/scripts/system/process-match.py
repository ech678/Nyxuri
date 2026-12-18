#!/usr/bin/env python3
import os
import sys


def main():
    if len(sys.argv) != 3:
        print("usage: process-match.py <name> <arg>", file=sys.stderr)
        return 2
    name = sys.argv[1]
    wanted = sys.argv[2]
    if name == "" or wanted == "":
        return 2
    me = os.getpid()
    for entry in os.listdir("/proc"):
        if not entry.isdigit() or int(entry) == me:
            continue
        try:
            raw = open("/proc/" + entry + "/cmdline", "rb").read()
        except OSError:
            continue
        if not raw:
            continue
        parts = [part.decode("utf-8", "replace") for part in raw.split(b"\0") if part]
        if not parts:
            continue
        first = os.path.basename(parts[0])
        start = 0
        if first == "env":
            start = 1
            while start < len(parts) and "=" in parts[start]:
                start += 1
        candidates = [parts[start]] if start < len(parts) else []
        if candidates and os.path.basename(candidates[0]) in ("bash", "sh", "dash", "zsh", "python", "python3"):
            if start + 1 < len(parts):
                candidates.append(parts[start + 1])
        for index, candidate in enumerate(candidates):
            if os.path.basename(candidate) != name:
                continue
            arg_start = start + index + 1
            if wanted in parts[arg_start:]:
                return 0
    return 1


if __name__ == "__main__":
    sys.exit(main())
