#!/usr/bin/env python3
import argparse
import collections
import datetime
import pathlib
import re
import statistics
import sys

TIMINGS = [
    ("frame", "Viewer", "Frame duration"),
    ("update", "Viewer", "Update traversal time taken"),
    ("cull", "Camera", "Cull traversal time taken"),
    ("draw", "Camera", "Draw traversal time taken"),
    ("mechanics", "Viewer", "mechanics_time_taken"),
    ("physics", "Viewer", "physicsworker_time_taken"),
    ("lua", "Viewer", "lua_time_taken"),
]


def log_time(line):
    match = re.match(r"\[(\d\d):(\d\d):(\d\d)\.(\d\d\d) ", line)
    if not match:
        return None
    hours, minutes, seconds, milliseconds = map(int, match.groups())
    return datetime.timedelta(hours=hours, minutes=minutes, seconds=seconds, milliseconds=milliseconds).total_seconds()


SOUND_COUNTERS = [
    ("loaded on demand", "Sound Buffer Misses", 1),
    ("on-demand load ms", "Sound Buffer Miss Time", 1000),
    ("failed loads", "Sound Buffer Failed Loads", 1),
    ("evictions", "Sound Buffer Evictions", 1),
    ("preloaded evicted", "Sound Buffer Evicted Preloaded", 1),
]


def read_log(path):
    marks = {}
    preload = []
    for line in path.read_text(errors="replace").splitlines():
        if "first" not in marks and log_time(line) is not None:
            marks["first"] = log_time(line)
        for name, text in (("start", "nx2bench: start"), ("end", "nx2bench: end"), ("quit", "Quitting peacefully")):
            if text in line:
                marks[name] = log_time(line)
        if "cell" not in marks and "Loading cell" in line:
            marks["cell"] = log_time(line)
        if "Sound preload" in line or "Sound buffers:" in line:
            preload.append(line.split("] ", 1)[-1])
    return marks, preload


def read_stats(path):
    frames = collections.defaultdict(dict)
    current = None
    with path.open(errors="replace") as stream:
        for line in stream:
            match = re.match(r"Stats (\S+) FrameNumber (\d+)", line)
            if match:
                current = (int(match.group(2)), match.group(1))
                continue
            if current and "\t" in line:
                key, value = line.strip().rsplit("\t", 1)
                try:
                    frames[current[0]][current[1] + ":" + key.strip()] = float(value)
                except ValueError:
                    pass
    for number in frames:
        frames[number]["number"] = number
    return [frames[number] for number in sorted(frames) if "Viewer:Reference time" in frames[number]]


def percentile(values, fraction):
    values = sorted(values)
    return values[min(len(values) - 1, int(fraction * len(values)))]


def main():
    parser = argparse.ArgumentParser(description="Summarise an nx2bench run: openmw.log and osg_stats.txt")
    parser.add_argument("run", nargs="+", type=pathlib.Path, help="folders with openmw.log and osg_stats.txt")
    arguments = parser.parse_args()

    for run in arguments.run:
        marks, preload = read_log(run / "openmw.log") if (run / "openmw.log").exists() else ({}, [])
        frames = read_stats(run / "osg_stats.txt")
        if {"start", "end", "quit"} <= marks.keys():
            offset = marks["quit"] - frames[-1]["Viewer:Reference time"]
            begin, end = marks["start"] - offset, marks["end"] - offset
            kind = "nx2bench"
        else:
            loading = [
                frame["Viewer:Reference time"]
                for frame in frames[: len(frames) // 2]
                if frame.get("Viewer:Frame duration", 0) > 0.3
            ]
            begin = (max(loading) if loading else frames[0]["Viewer:Reference time"]) + 5
            end = frames[-1]["Viewer:Reference time"]
            kind = "no nx2bench marks, from 5 s after loading to the end"
        selected = [frame for frame in frames if begin <= frame["Viewer:Reference time"] < end]
        durations = [frame["Viewer:Frame duration"] * 1000 for frame in selected if "Viewer:Frame duration" in frame]

        print(
            f"== {run.name} ({kind}): {len(selected)} frames in {end - begin:.1f} s, "
            f"{len(selected) / (end - begin):.1f} fps"
        )
        if "first" in marks and "cell" in marks:
            print(f"   startup: {marks['cell'] - marks['first']:.1f} s from the first log line to the first cell load")
        for line in preload:
            print(f"   {line}")
        print(
            f"   frame ms: median {statistics.median(durations):.2f}, p90 {percentile(durations, 0.9):.2f}, "
            f"p99 {percentile(durations, 0.99):.2f}, p99.9 {percentile(durations, 0.999):.2f}; over 18 ms {100 * sum(d > 18 for d in durations) / len(durations):.1f}%, "
            f"over 34 ms {100 * sum(d > 34 for d in durations) / len(durations):.1f}%"
        )
        for name, owner, key in TIMINGS[1:]:
            values = [frame[f"{owner}:{key}"] * 1000 for frame in selected if f"{owner}:{key}" in frame]
            if values:
                print(f"   {name:10s} median {statistics.median(values):6.2f}  p90 {percentile(values, 0.9):6.2f} ms")
        parity = []
        for remainder, name in ((0, "even"), (1, "odd")):
            group = [frame for frame in selected if frame["number"] % 2 == remainder]
            values = {
                label: [frame[key] * 1000 for frame in group if key in frame]
                for label, key in (
                    ("frame", "Viewer:Frame duration"),
                    ("cull", "Camera:Cull traversal time taken"),
                    ("draw", "Camera:Draw traversal time taken"),
                )
            }
            if all(values.values()):
                parity.append(
                    f"{name} frames median "
                    + ", ".join(f"{label} {statistics.median(v):.2f}" for label, v in values.items())
                    + f", over 18 ms {sum(d > 18 for d in values['frame'])}"
                )
        if parity:
            print("   " + "; ".join(parity))
        counters = []
        for name, key, scale in SOUND_COUNTERS:
            values = [frame[f"Viewer:{key}"] for frame in selected if f"Viewer:{key}" in frame]
            if values:
                counters.append(f"{name} {(values[-1] - values[0]) * scale:.0f}")
        if counters:
            print("   sound buffers while measuring: " + ", ".join(counters))


if __name__ == "__main__":
    main()
