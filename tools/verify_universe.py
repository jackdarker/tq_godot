#!/usr/bin/env python3
"""
Builds all regions (mirror of the GDScript builder), appends links.json and uses a
breadth-first search from the start room Dungeon12 to check which rooms are reachable.

    python3 verify_universe.py ../data/regions [seeds=100]
"""
import json, random, sys
from collections import deque
from pathlib import Path
import verify_regions as vr

REGIONS = ["dungeon", "woods", "hotel", "mansion", "school"]
VERT = {"up": 16, "down": 32}


def check_fixed_and_portals(folder, links):
    """Check the Predicament map (fixed exits + links) and the portal rooms."""
    pred = json.load(open(folder / "predicament_region.json", encoding="utf-8"))
    by = {r["id"]: r for r in pred}
    edges = {r["id"]: set(r.get("exits", {}).values()) for r in pred}
    asym = sum(1 for a, ex in edges.items() for b in ex if a not in edges.get(b, ()))
    for l in links:
        if l["from"] in edges and not l.get("reveal_on_enter"):
            edges[l["from"]].add(l["to"])
    seen, q = {"Predicament01"}, deque(["Predicament01"])
    while q:
        x = q.popleft()
        for y in edges.get(x, ()):
            if y in edges and y not in seen:
                seen.add(y)
                q.append(y)
    arena = {r["id"] for r in pred if r["kind"] == "arena"}
    rest = [i for i in by if i not in seen and i not in arena]
    print(f"Predicament: {len(seen)}/{len(by)} reachable from Predicament01, "
          f"arena (event only) {len(arena)}, otherwise unreachable: {rest}, asymmetric exits: {asym}")
    allrooms = set()
    for name in REGIONS + ["predicament"]:
        allrooms |= {r["id"] for r in json.load(open(folder / f"{name}_region.json", encoding="utf-8"))}
    for p in json.load(open(folder / "portals.json", encoding="utf-8")):
        print(f"  Portal {p['id']:8s} in {p['room']:10s} {'present' if p['room'] in allrooms else 'MISSING'}")


def main():
    folder = Path(sys.argv[1] if len(sys.argv) > 1 else "../data/regions")
    seeds = int(sys.argv[2]) if len(sys.argv) > 2 else 100
    links = json.load(open(folder / "links.json", encoding="utf-8"))
    ok = 0
    unreach = {}
    missing_link_rooms = set()
    for seed in range(seeds):
        rng = random.Random(seed)
        edges, rooms_by_region, placed = {}, {}, set()
        failed = False
        for name in REGIONS:
            pieces = vr.load(folder / f"{name}_region.json")
            pos, exits, _ = vr.build(pieces, rng)
            if pos is None:
                failed = True
                break
            for a, ex in exits.items():
                edges.setdefault(a, set()).update(ex.values())
            for p in pieces:
                if pos[p["id"]]:
                    placed.add(p["id"])
                    rooms_by_region.setdefault(pieces[0]["region"], set()).add(p["id"])
        if failed:
            continue
        # special rooms that only exist via links
        for l in links:
            for r in (l["from"], l["to"]):
                if r not in placed:
                    # special room (e.g. WoodsBoss01) counts as present
                    placed.add(r)
        for l in links:
            if l.get("reveal_on_enter"):
                continue
            edges.setdefault(l["from"], set()).add(l["to"])
        seen, q = {"Dungeon12"}, deque(["Dungeon12"])
        while q:
            x = q.popleft()
            for y in edges.get(x, ()):
                if y not in seen:
                    seen.add(y)
                    q.append(y)
        ok += 1
        for pid in ("Dungeon10", "Hotel40", "Mansion32"):
            if pid in placed and pid not in seen:
                unreach["Portal " + pid] = unreach.get("Portal " + pid, 0) + 1
        for region, ids in rooms_by_region.items():
            miss = ids - seen
            unreach[region] = unreach.get(region, 0) + (1 if miss else 0)
            if miss and region != "School":
                missing_link_rooms |= miss
    print(f"{ok}/{seeds} seeds fully built")
    check_fixed_and_portals(folder, links)
    for region in ["Dungeon", "Woods", "Hotel", "Mansion", "School"]:
        print(f"  {region:8s} runs with rooms not reachable from the start Dungeon12: {unreach.get(region, 0)}/{ok}")
    for k in sorted(k for k in unreach if k.startswith("Portal")):
        print(f"  {k}: not reachable in {unreach[k]}/{ok} runs")
    if missing_link_rooms:
        print("  Examples not reachable:", sorted(missing_link_rooms)[:8])


if __name__ == "__main__":
    main()
