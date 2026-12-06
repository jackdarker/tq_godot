#!/usr/bin/env python3
"""
Python mirror of scripts/region_builder.gd to check the converted regions
(data/regions/*.json) without Godot. Per region over many seeds it measures:
success rate, attempts, rooms placed, reachability from the start room,
symmetry of exits and compliance with the forbidden directions.

    python3 verify_regions.py ../data/regions [seeds=200]
"""
import json, random, sys
from pathlib import Path
from collections import deque

N, E, S, W = 1, 2, 4, 8
DIRS = {N: (0, 1), E: (1, 0), S: (0, -1), W: (-1, 0)}
OPP = {N: S, S: N, E: W, W: E}
NAMES = {"north": N, "east": E, "south": S, "west": W}
LO, HI, MAX_STEPS = 1, 23, 5000
START = {"Dungeon": "Dungeon12", "Woods": "Woods01", "Hotel": "Hotel01",
         "Mansion": "Mansion01", "School": "School01"}


def step(c, d):
    return (c[0] + DIRS[d][0], c[1] + DIRS[d][1], c[2])


def load(path):
    out = []
    for e in json.load(open(path, encoding="utf-8")):
        if not e.get("puzzle", True):
            continue
        out.append(dict(id=e["id"], doors=e["doors"], pinned=e["pinned"], mandatory=e["mandatory"],
                        forbidden=[NAMES[w] for w in e.get("forbidden", [])],
                        pos=tuple(e["pos"]) if e.get("pos") else None, region=e["region"]))
    return out


def build(pieces, rng, max_attempts=20):
    by = {p["id"]: p for p in pieces}
    for attempt in range(max_attempts):
        pos = {p["id"]: (p["pos"] if p["pinned"] else None) for p in pieces}
        grid = {v: k for k, v in pos.items() if v}
        imp = {p["id"]: set() for p in pieces}

        def sockets(pid):
            p = by[pid]
            return [d for d in DIRS if p["doors"] & d and d not in imp[pid] and step(pos[pid], d) not in grid]

        def allowed(p, tgt):
            for f in p["forbidden"]:
                if step(tgt, f) in grid:
                    return False
            for d in DIRS:
                nb = grid.get(step(tgt, d))
                if nb and OPP[d] in by[nb]["forbidden"]:
                    return False
            return True

        def lines_up(p, tgt):
            for dd in DIRS:
                nb = grid.get(step(tgt, dd))
                if nb and bool(p["doors"] & dd) != bool(by[nb]["doors"] & OPP[dd]):
                    return False
            return True

        only_singles = False
        for _ in range(MAX_STEPS):
            solv = [pid for pid in pos if pos[pid] and sockets(pid)]
            if not solv:
                if only_singles:
                    break
                only_singles = True
                for k in imp:
                    imp[k].clear()
                continue
            pid = rng.choice(solv)
            d = rng.choice(sockets(pid))
            final = all(q == pid or d not in sockets(q) for q in pos if pos[q])
            forbid = final and not only_singles
            tgt = step(pos[pid], d)
            if not (LO <= tgt[0] <= HI and LO <= tgt[1] <= HI):
                imp[pid].add(d)
                continue

            def cands(full):
                r = []
                for p in pieces:
                    if pos[p["id"]] or not p["doors"] & OPP[d]:
                        continue
                    if forbid and bin(p["doors"]).count("1") == 1 and not p["mandatory"]:
                        continue
                    if not allowed(p, tgt):
                        continue
                    if full and not lines_up(p, tgt):
                        continue
                    r.append(p)
                return r

            c = cands(True) or cands(False)
            if not c:
                imp[pid].add(d)
                continue
            ch = rng.choice(c)
            pos[ch["id"]] = tgt
            grid[tgt] = ch["id"]
        if all(pos[p["id"]] for p in pieces if p["mandatory"]):
            exits = {}
            for p in pieces:
                if not pos[p["id"]]:
                    continue
                for d in DIRS:
                    if p["doors"] & d:
                        nb = grid.get(step(pos[p["id"]], d))
                        if nb and by[nb]["doors"] & OPP[d]:
                            exits.setdefault(p["id"], {})[d] = nb
            return pos, exits, attempt + 1
    return None, None, max_attempts


def check(pieces, pos, exits, start):
    by = {p["id"]: p for p in pieces}
    problems = []
    for a, ex in exits.items():
        for d, b in ex.items():
            if exits.get(b, {}).get(OPP[d]) != a:
                problems.append(f"exit {a}->{b} is not symmetric")
    grid = {v: k for k, v in pos.items() if v}
    for pid, c in pos.items():
        if not c:
            continue
        for f in by[pid]["forbidden"]:
            if step(c, f) in grid:
                problems.append(f"{pid} has a neighbour in a forbidden direction")
    seen, q = {start}, deque([start])
    while q:
        x = q.popleft()
        for b in exits.get(x, {}).values():
            if b not in seen:
                seen.add(b)
                q.append(b)
    placed = [p for p in pos if pos[p]]
    unreachable = [p for p in placed if p not in seen]
    return problems, unreachable, len(placed)


def main():
    folder = Path(sys.argv[1] if len(sys.argv) > 1 else "../data/regions")
    seeds = int(sys.argv[2]) if len(sys.argv) > 2 else 200
    for f in sorted(folder.glob("*_region.json")):
        pieces = load(f)
        region = pieces[0]["region"]
        if region not in START:      # fixed-map regions (Predicament) are checked in verify_universe.py
            print(f"{region:8s} skipped (fixed map, see verify_universe.py)")
            continue
        ok = bad = 0
        att, placed_n, unreach_n, probs = [], [], 0, 0
        for s in range(seeds):
            pos, exits, a = build(pieces, random.Random(s))
            if pos is None:
                bad += 1
                continue
            pr, un, n = check(pieces, pos, exits, START[region])
            ok += 1
            att.append(a)
            placed_n.append(n)
            unreach_n += bool(un)
            probs += len(pr)
        if ok:
            print(f"{region:8s} {len(pieces):3d} pieces | success {ok}/{seeds} | attempts avg {sum(att)/ok:.2f} "
                  f"(max {max(att)}) | placed avg {sum(placed_n)/ok:.1f} (min {min(placed_n)}) | "
                  f"unreachable runs {unreach_n} | rule violations {probs}")
        else:
            print(f"{region:8s} {len(pieces):3d} pieces | success 0/{seeds}")


if __name__ == "__main__":
    main()
