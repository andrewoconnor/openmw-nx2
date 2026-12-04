#!/usr/bin/env python3
import argparse
import bisect
import collections
import csv
import math
import statistics

CAMERA_CLASSES = {0: 'main', 1: 'reflection', 2: 'refraction', 3: 'shadow', 4: 'intersection'}
MANAGERS = {0: 'terrain', 1: 'object'}
LATE_WINDOW_MS = 10000.0


def load(path):
    events = collections.defaultdict(list)
    with open(path) as f:
        for row in csv.DictReader(f):
            e = {
                'time': float(row['time_ms']),
                'frame': int(row['frame']),
                'id': int(row['id']),
                'v': [float(row[f'v{i}']) for i in range(9)],
            }
            events[row['event']].append(e)
    return events


def chunk_key(manager, cx, cy, size, lod_flags):
    if manager == 0:
        return (0, cx, cy, int(lod_flags))
    return (1, cx, cy, size)


def percentiles(values):
    if not values:
        return 'none'
    values = sorted(values)
    pick = lambda q: values[min(len(values) - 1, int(q * (len(values) - 1) + 0.5))]
    return f'n={len(values)} min {values[0]:.0f} p10 {pick(0.1):.0f} median {pick(0.5):.0f} max {values[-1]:.0f}'


def main():
    parser = argparse.ArgumentParser(description='Summarise an OPENMW_TERRAIN_TRACE file.')
    parser.add_argument('trace')
    parser.add_argument('--from-ms', type=float, default=0.0, help='ignore chunk uses before this trace time')
    parser.add_argument('--list', action='store_true', help='list every chunk built during culling')
    args = parser.parse_args()
    ev = load(args.trace)

    view_class = {}
    view_updates = collections.Counter()
    for e in ev['V']:
        cls = CAMERA_CLASSES.get(int(e['v'][4]), '?')
        view_class[e['id']] = cls
        view_updates[cls] += 1

    print('Camera track (P events)')
    dists = [math.hypot(e['v'][3] - e['v'][0], e['v'][4] - e['v'][1]) for e in ev['P'] if e['id'] == 2]
    modes = collections.Counter(e['id'] for e in ev['P'])
    print(f'  modes {dict(modes)} (1 first person, 2 third person, 0 static)')
    if dists:
        print(f'  third-person horizontal camera-player distance: {percentiles(dists)}')
        dists3 = [math.dist(e['v'][3:6], e['v'][0:3]) for e in ev['P'] if e['id'] == 2]
        print(f'  third-person camera-player distance with height: {percentiles(dists3)}')

    requests = {e['id']: e for e in ev['Q']}
    begins = collections.defaultdict(dict)
    ends = collections.defaultdict(dict)
    for e in ev['S']:
        begins[e['id']][int(e['v'][0])] = e
    for e in ev['E']:
        ends[e['id']][int(e['v'][0])] = e
    deferrals = {e['id']: e for e in ev['D']}

    print('\nPreload requests (Q events)')
    waits, durations, deferred = collections.defaultdict(list), collections.defaultdict(list), []
    aborted = 0
    for rid, q in sorted(requests.items()):
        for index, s in begins[rid].items():
            if index == 0:
                waits['queue'].append(s['time'] - q['time'])
            if index in ends[rid]:
                durations[index].append(ends[rid][index]['time'] - s['time'])
                aborted += ends[rid][index]['v'][1] > 0
        if rid - 1 in deferrals:
            deferred.append(q['time'] - deferrals[rid - 1]['time'])
    print(f'  {len(requests)} requests, {aborted} aborted positions')
    print(f'  request to start, ms: {percentiles(waits["queue"])}')
    for index in sorted(durations):
        print(f'  position {index} preload, ms: {percentiles(durations[index])}')
    print(f'  wanted while busy, until requested, ms: {percentiles(deferred)}')

    builds = collections.defaultdict(list)
    for e in ev['B']:
        v = e['v']
        key = chunk_key(e['id'], v[0], v[1], v[2], v[4])
        builds[key].append({'start': e['time'], 'end': e['time'] + v[7], 'preload': v[6] > 0, 'ms': v[7]})
    for key in builds:
        builds[key].sort(key=lambda b: b['start'])

    request_windows = []
    for rid, q in requests.items():
        for index, s in begins[rid].items():
            end = ends[rid].get(index)
            request_windows.append((s['time'], end['time'] if end else math.inf, rid, index, q['time']))
    request_windows.sort()
    window_starts = [w[0] for w in request_windows]

    def request_for(build_time):
        i = bisect.bisect_right(window_starts, build_time) - 1
        while i >= 0:
            start, end, rid, index, qtime = request_windows[i]
            if start <= build_time <= end:
                return rid, index, qtime
            i -= 1
        return None

    preloaded = collections.defaultdict(list)
    for u in ev['U']:
        v = u['v']
        if v[8] > 0:
            for manager in (0, 1):
                preloaded[chunk_key(manager, v[0], v[1], v[2], v[3])].append(
                    {'start': u['time'], 'end': u['time'] + v[5] + v[6] + v[7]})
    for key in preloaded:
        preloaded[key].sort(key=lambda p: p['start'])

    print('\nChunk uses during culling (U events)')
    per_view = collections.defaultdict(collections.Counter)
    miss_ms = collections.defaultdict(float)
    lead = collections.defaultdict(list)
    request_to_build = []
    missed = []
    for u in ev['U']:
        v = u['v']
        if v[8] > 0 or u['time'] < args.from_ms:
            continue
        cls = view_class.get(u['id'], '?')
        for manager in (0, 1):
            key = chunk_key(manager, v[0], v[1], v[2], v[3])
            history = builds.get(key, [])
            loads = preloaded.get(key, [])
            cull_build = next((b for b in history if not b['preload'] and
                               u['time'] - 0.01 <= b['start'] <= u['time'] + v[5] + v[6] + 0.01), None)
            if cull_build:
                miss_ms[cls] += cull_build['ms']
                in_progress = next((p for p in loads if p['start'] <= u['time'] < p['end']), None)
                later = next((p for p in loads if u['time'] < p['start'] <= u['time'] + LATE_WINDOW_MS), None)
                earlier = [p for p in loads if p['end'] <= u['time']]
                gap = None
                if in_progress:
                    cause = 'late: preload still building'
                    gap = in_progress['end'] - u['time']
                elif later:
                    cause = 'late: preloaded afterwards'
                    gap = later['start'] - u['time']
                elif earlier:
                    cause = 'preloaded earlier, gone from the cache'
                    gap = earlier[-1]['end'] - u['time']
                else:
                    cause = 'wrong position: never preloaded'
                per_view[cls][f'{MANAGERS[manager]} {cause}'] += 1
                missed.append((u['time'], u['frame'], cls, MANAGERS[manager], key, cull_build['ms'], cause, gap))
                continue
            earlier = [p for p in loads if p['end'] <= u['time']]
            if earlier:
                per_view[cls][f'{MANAGERS[manager]} hit, preloaded'] += 1
                lead[cls].append(u['time'] - earlier[-1]['end'])
                built = [b for b in history if b['preload'] and b['end'] <= u['time']]
                if built:
                    found = request_for(built[-1]['start'])
                    if found:
                        request_to_build.append(built[-1]['end'] - found[2])
            elif any(b['end'] <= u['time'] for b in history):
                per_view[cls][f'{MANAGERS[manager]} hit, from an earlier cull build'] += 1
            else:
                per_view[cls][f'{MANAGERS[manager]} hit, cached before the trace'] += 1

    for cls, counts in sorted(per_view.items()):
        print(f'  {cls}: {view_updates[cls]} view rebuilds; {miss_ms[cls]:.1f} ms building chunks during culling')
        for name, n in sorted(counts.items()):
            print(f'    {n:5d} {name}')
        print(f'    preload finished before first use, ms: {percentiles(lead[cls])}')
    print(f'  request to preload build finished, for chunks used later, ms: {percentiles(request_to_build)}')

    if args.list and missed:
        print('\nChunks built during culling')
        for t, frame, cls, manager, key, ms, cause, gap in missed:
            gap_text = '' if gap is None else f', preload {gap:+.0f} ms from use'
            print(f'  {t:10.1f} ms frame {frame:6d} {cls:<10} {manager:<7} center ({key[1]:.4f}, {key[2]:.4f}) '
                  f'{ms:6.1f} ms  {cause}{gap_text}')


main()
