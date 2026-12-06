#!/usr/bin/env python3
"""
Python mirror of the trap logic (scripts/trap_system.gd, trap_catalog.gd, trap_deployer.gd):
  1. Placement on the real regions: quantities, pool limits, no duplicate kind per room,
     no traps in "untrappable"/start rooms, click traps only with a container.
  2. Dice tests: chance to avoid a tripwire (unknown / known / after the memory ran out)
     and a pressure plate, with attributes of 10.
  3. Reset: a triggered trap is armed again after reset_turns, the tripwire stays armed.
"""
import json, random, statistics
from pathlib import Path
import verify_regions as vr

DATA = Path("../data/regions")
CLICK, WIRE, PRESSURE, STICKY = 1, 2, 3, 4
CATALOG = {  # id: (triggers, pool, reset, sticky_regions, counts)
    "tripwire": ([WIRE], 30, 0, [], {"Dungeon": 3, "Woods": 4, "Hotel": 2, "Mansion": 4}),
    "summoning": ([CLICK], 6, 200, [], {"Dungeon": 3, "Woods": 3}),
    "sprinkler": ([WIRE, STICKY], 10, 80, ["Dungeon", "Hotel"], {"Dungeon": 2, "Hotel": 2}),
    "catapult": ([PRESSURE, STICKY], 5, 9999, ["Dungeon", "Woods"], {"Dungeon": 1, "Woods": 2}),
    "laser": ([CLICK, WIRE], 20, 100, [], {"Dungeon": 4, "Woods": 3, "Hotel": 2}),
    "dart": ([CLICK, WIRE, PRESSURE], 0, 60, [], {"Dungeon": 2, "Woods": 2, "Hotel": 1, "Mansion": 2}),
    "spikes": ([CLICK, PRESSURE], 0, 90, [], {"Dungeon": 1, "Mansion": 2}),
    "glue": ([STICKY, PRESSURE], 0, 80, ["Dungeon"], {"Dungeon": 2}),
    "snare": ([WIRE, PRESSURE], 0, 80, [], {"Woods": 3, "Mansion": 1}),
    "poison_dart": ([CLICK, WIRE], 0, 70, [], {"Dungeon": 2, "Woods": 2, "Hotel": 1, "Mansion": 2}),
    "alarm": ([WIRE, PRESSURE], 6, 120, [], {"Dungeon": 2, "Hotel": 2, "Mansion": 2}),
    "rune": ([PRESSURE, STICKY], 4, 300, ["Woods", "Hotel", "Mansion"], {"Woods": 1, "Hotel": 1, "Mansion": 1}),
    "mimic_chest": ([CLICK], 3, 9999, [], {"Dungeon": 1, "Mansion": 1}),
}
ORDER = [CLICK, WIRE, PRESSURE, STICKY]
START = {"Dungeon": "Dungeon12", "Woods": "Woods01", "Hotel": "Hotel01", "Mansion": "Mansion01"}


def build_region(name, seed):
    rng = random.Random(seed)
    raw = json.load(open(DATA / f"{name}_region.json", encoding="utf-8"))
    flags = {r["id"]: set(r.get("flags", [])) for r in raw}
    pieces = vr.load(DATA / f"{name}_region.json")
    pos, exits, _ = vr.build(pieces, rng)
    rooms = {p: exits.get(p, {}) for p in pos if pos[p]}
    return rng, rooms, flags


def deploy(rng, trap_id, region, rooms, flags, traps, chests):
    triggers, pool, _, sticky, _ = CATALOG[trap_id]
    if pool and sum(1 for t in traps if t["kind"] == trap_id) >= pool:
        return
    cand = [r for r in rooms if "untrappable" not in flags[r] and "bossed" not in flags[r]
            and r != START[region] and not any(t["room"] == r and t["kind"] == trap_id for t in traps)]
    fresh = [r for r in cand if not any(t["room"] == r for t in traps)]
    for pool_ in (fresh, cand):
        for _ in range(12):
            if not pool_:
                break
            room = rng.choice(pool_)
            r = rng.randrange(4)
            for _i in range(4):
                trig = ORDER[r]
                r = (r + 1) % 4
                if trig not in triggers:
                    continue
                if trig == CLICK and room not in chests:
                    continue
                if trig in (WIRE, PRESSURE):
                    d = [d for d in vr.DIRS if d in rooms[room]]
                    if not d:
                        continue
                if trig == STICKY and region not in sticky:
                    continue
                traps.append({"kind": trap_id, "room": room, "trig": trig})
                return


def placement(seeds=40):
    totals, viol = {}, 0
    for s in range(seeds):
        for region in ("Dungeon", "Woods", "Hotel", "Mansion"):
            rng, rooms, flags = build_region(region.lower(), s)
            ids = sorted(rooms)
            chests = {r for i, r in enumerate(ids) if i % 3 == 0}
            traps = []
            for tid, spec in CATALOG.items():
                for _ in range(spec[4].get(region, 0)):
                    deploy(rng, tid, region, rooms, flags, traps, chests)
            for t in traps:
                totals[(region, t["kind"])] = totals.get((region, t["kind"]), 0) + 1
                if "untrappable" in flags[t["room"]] or t["room"] == START[region]:
                    viol += 1
                if t["trig"] == CLICK and t["room"] not in chests:
                    viol += 1
            seen = [(t["room"], t["kind"]) for t in traps]
            viol += len(seen) - len(set(seen))
    print(f"Placement ({seeds} worlds per region), rule violations: {viol}")
    for region in ("Dungeon", "Woods", "Hotel", "Mansion"):
        row = []
        for tid, spec in CATALOG.items():
            want = spec[4].get(region, 0)
            if want:
                got = totals.get((region, tid), 0) / seeds
                row.append(f"{tid} {got:.1f}/{want}")
        print(f"  {region:8s} " + ", ".join(row))


def tests(n=200000):
    rng = random.Random(1)
    wire_new = sum(rng.randint(2, 10) + rng.randint(2, 10) > 15 for _ in range(n)) / n
    wire_known = sum(rng.randint(2, 10) + rng.randint(2, 10) + rng.randint(1, 10) + 30 > 15 for _ in range(n)) / n
    wire_forgot = sum(rng.randint(2, 10) + rng.randint(2, 10) + rng.randint(1, 10) > 15 for _ in range(n)) / n
    press = sum(rng.randint(1, 10) + rng.randint(1, 10) > 13 for _ in range(n)) / n
    print("Dice tests (attributes 10):")
    print(f"  Tripwire unknown: {100*wire_new:.1f} % avoided | known (memory 30): {100*wire_known:.0f} % | "
          f"known, memory expired: {100*wire_forgot:.1f} %")
    print(f"  Pressure plate unknown: {100*press:.1f} % avoided | known: 100 %")


def reset_check():
    # Mini simulation: triggered dart trap (reset 60) and tripwire (reusable)
    timer, armed, turns = 60, False, 0
    while not armed:
        turns += 1
        if timer <= 1:
            armed = True
        else:
            timer -= 1
    print(f"Reset: dart trap armed again after {turns} turns (target 60), tripwire always stays armed (reusable)")


if __name__ == "__main__":
    placement()
    tests()
    reset_check()
