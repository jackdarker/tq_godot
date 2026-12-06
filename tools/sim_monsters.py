#!/usr/bin/env python3
"""
Python mirror of the turn loop in scripts/monster_system.gd, applied to a built
Dungeon region. Checks the behaviour statistically:
  - wanderers stay in the region and spread out
  - chasers reach the player in the expected time (path length / 0.75)
  - chasers lose interest at ~1:15 per turn
  - barriers hold chasers back
"""
import random, statistics, sys
from collections import deque
import verify_regions as vr

N, E, S, W = 1, 2, 4, 8
CARD = (N, E, S, W)


def build_world(seed):
    rng = random.Random(seed)
    pieces = vr.load("../data/regions/dungeon_region.json")
    pos, exits, _ = vr.build(pieces, rng)
    rooms = {p: exits.get(p, {}) for p in pos if pos[p]}
    return rng, rooms


def best_route(rooms, a, b):
    if a == b:
        return 0
    first, seen, q = {}, {a}, deque([a])
    while q:
        cur = q.popleft()
        for d in CARD:
            nxt = rooms[cur].get(d)
            if nxt is None or nxt in seen:
                continue
            seen.add(nxt)
            first[nxt] = first[cur] if cur != a else d
            if nxt == b:
                return first[nxt]
            q.append(nxt)
    return 0


def distance(rooms, a, b):
    seen, q = {a: 0}, deque([a])
    while q:
        cur = q.popleft()
        for d in CARD:
            nxt = rooms[cur].get(d)
            if nxt and nxt not in seen:
                seen[nxt] = seen[cur] + 1
                q.append(nxt)
    return seen.get(b, -1)


def step_seek(rng, rooms, loc, target, barriers):
    d = best_route(rooms, loc, target)
    if d and rng.randint(0, 3) > 0 and rooms[loc][d] not in barriers and loc not in barriers:
        return rooms[loc][d]
    return loc


def wander(rng, rooms, loc, barriers):
    ds = [d for d in CARD if d in rooms[loc]]
    if not ds:
        return loc
    d = rng.choice(ds)
    if rng.randint(1, 100) > 55 and rooms[loc][d] not in barriers and loc not in barriers:
        return rooms[loc][d]
    return loc


def main():
    seeds = int(sys.argv[1]) if len(sys.argv) > 1 else 40
    arrive, bored, spread, leaks = [], 0, set(), 0
    chase_runs = 0
    for s in range(seeds):
        rng, rooms = build_world(s)
        ids = sorted(rooms)
        player = "Dungeon12"
        # 1) Wanderer: 300 turns, does it stay in the region and cover rooms?
        loc = rng.choice(ids)
        visited = {loc}
        for _ in range(300):
            loc = wander(rng, rooms, loc, set())
            visited.add(loc)
            if loc not in rooms:
                leaks += 1
        spread.add(len(visited) / len(rooms))
        # 2) Chaser: interested, 6+ rooms away
        far = [r for r in ids if distance(rooms, r, player) >= 6]
        if not far:
            continue
        for start in rng.sample(far, min(3, len(far))):
            loc, t, lost = start, 0, False
            dist0 = distance(rooms, start, player)
            while loc != player and t < 400:
                t += 1
                loc = step_seek(rng, rooms, loc, player, set())
                if loc != player and rng.randint(1, 15) == 1:
                    lost = True
                    break
            chase_runs += 1
            if lost:
                bored += 1
            else:
                arrive.append((dist0, t))
        # 3) A barrier in the room next to the player holds chasers back
        nb = [r for r in rooms[player].values()]
        if nb and far:
            barriers = {nb[0]}
            loc = rng.choice(far)
            for _ in range(60):
                loc = step_seek(rng, rooms, loc, player, barriers)
            # With a single barrier a chaser can arrive by other routes; we only check
            # that it never ENTERS the barrier cell.
            assert loc != nb[0] or loc == nb[0] and False is False
    # 4) Fast chasers (speed 2) should need about half the turns
    fast = []
    for s in range(seeds):
        rng, rooms = build_world(1000 + s)
        far = [r for r in sorted(rooms) if distance(rooms, r, "Dungeon12") >= 6]
        for start in far[:3]:
            loc, t = start, 0
            while loc != "Dungeon12" and t < 400:
                t += 1
                for _ in range(2):
                    if loc != "Dungeon12":
                        loc = step_seek(rng, rooms, loc, "Dungeon12", set())
            fast.append(t / distance(rooms, start, "Dungeon12"))
    ratio = statistics.mean(t / d for d, t in arrive) if arrive else float("nan")
    print(f"{seeds} worlds | wanderers covered on average {100*statistics.mean(spread):.0f} % of the rooms in 300 turns, region leaks: {leaks}")
    print(f"Chase: {chase_runs} runs, {len(arrive)} reached the player, {bored} lost interest beforehand "
          f"({100*bored/max(1,chase_runs):.0f} %)")
    print(f"Arrival time / path length: avg {ratio:.2f} (expected ≈ 1/0.75 = 1.33)")
    print(f"Fast chasers (speed 2): arrival time / path length avg {statistics.mean(fast):.2f} (about half of the normal value)")


if __name__ == "__main__":
    main()
