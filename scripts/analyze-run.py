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


def read_log(path):
    marks = {}
    for line in path.read_text(errors="replace").splitlines():
        for name, text in (("start", "nx2bench: start"), ("end", "nx2bench: end"), ("quit", "Quitting peacefully")):
            if text in line:
                marks[name] = log_time(line)
    return marks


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
    return [frames[number] for number in sorted(frames) if "Viewer:Reference time" in frames[number]]


def percentile(values, fraction):
    values = sorted(values)
    return values[min(len(values) - 1, int(fraction * len(values)))]


def main():
    parser = argparse.ArgumentParser(description="Summarise an nx2bench run: openmw.log and osg_stats.txt")
    parser.add_argument("run", nargs="+", type=pathlib.Path, help="folders with openmw.log and osg_stats.txt")
    arguments = parser.parse_args()

    for run in arguments.run:
        marks = read_log(run / "openmw.log")
        if not {"start", "end", "quit"} <= marks.keys():
            sys.exit(f"{run}: openmw.log has no complete nx2bench run")
        frames = read_stats(run / "osg_stats.txt")
        offset = marks["quit"] - frames[-1]["Viewer:Reference time"]
        begin, end = marks["start"] - offset, marks["end"] - offset
        selected = [frame for frame in frames if begin <= frame["Viewer:Reference time"] < end]
        durations = [frame["Viewer:Frame duration"] * 1000 for frame in selected if "Viewer:Frame duration" in frame]

        print(f"== {run.name}: {len(selected)} frames in {end - begin:.1f} s, {len(selected) / (end - begin):.1f} fps")
        print(
            f"   frame ms: median {statistics.median(durations):.2f}, p90 {percentile(durations, 0.9):.2f}, "
            f"p99 {percentile(durations, 0.99):.2f}; over 18 ms {100 * sum(d > 18 for d in durations) / len(durations):.1f}%, "
            f"over 34 ms {100 * sum(d > 34 for d in durations) / len(durations):.1f}%"
        )
        for name, owner, key in TIMINGS[1:]:
            values = [frame[f"{owner}:{key}"] * 1000 for frame in selected if f"{owner}:{key}" in frame]
            if values:
                print(f"   {name:10s} median {statistics.median(values):6.2f}  p90 {percentile(values, 0.9):6.2f} ms")


if __name__ == "__main__":
    main()
