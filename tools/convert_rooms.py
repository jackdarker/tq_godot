#!/usr/bin/env python3
"""
Converts the room definitions of the Inform 7 extensions (Rooms/Dungeon.i7x,
Woods.i7x, Hotel.i7x, Mansion.i7x, School.i7x, Predicament World.i7x) into JSON for
the Godot RegionBuilder.

Only structure is taken over: ID, kind, display name, doors (shape), fixed grid
position, flags (pinned, mandatory, important, untrappable ...), forbidden
directions and explicit neighbour relations. Description texts are deliberately
NOT copied; "description" stays empty and is maintained in Godot.

Usage:
    python3 convert_rooms.py <path/to/Extensions/Rooms> <output folder>
"""
import json
import re
import sys
from pathlib import Path

REGIONS = {
    # File name        -> region name (as TrapData.sticky_regions expects it)
    "Dungeon.i7x": "Dungeon",
    "Woods.i7x": "Woods",
    "Hotel.i7x": "Hotel",
    "Mansion.i7x": "Mansion",
    "School.i7x": "School",
    "Predicament World.i7x": "Predicament",
}

# Regions with a fixed map: exits come from the explicit relations
# ("X is east of Y"), not from doors. Many rooms there only carry the default shape.
FIXED_MAP_REGIONS = {"Predicament"}

# Bit flags as in Dirs.gd
N, E, S, W = 1, 2, 4, 8
DIR_BITS = {"north": N, "east": E, "south": S, "west": W}
DIR_NAMES = set(DIR_BITS)
OPP_NAME = {"north": "south", "south": "north", "east": "west", "west": "east"}

FLAG_WORDS = {
    "pinned", "mandatory", "important", "significant", "untrappable", "unspawnable",
    "bossed", "itemstatic", "no-roof", "gluey", "pink-smoky", "garlic", "garlic-waned",
    "discovered", "seen",
}
VALUE_WORDS = {
    # Properties with several values, or plain tags
    "sandy", "dodgy", "creaky", "guest", "corporate", "water-bodied", "toilets", "urinals",
}
IGNORED_WORDS = {"roofed", "ungarlic", "trappable", "unpinned", "unbossed", "use-the-floor"}

# Start room of the procedural regions. In the sources the position is in the
# "Scramble <Region>" routines (Region Building <Region>.i7x): maze level 2/3/4,
# easting 12, northing 12. Here as [x=east, y=north, z=level].
START_POS = {
    "Woods01": [12, 12, 2],
    "Hotel01": [12, 12, 3],
    "Mansion01": [12, 12, 4],
}

# Connections that do not follow from the grid and doors. Vertical connections
# ("X is above Y") are read from the sources automatically; these here live
# in code routines and were transcribed by hand:
STATIC_LINKS = [
    {"from": "School33", "dir": "west", "to": "School07",
     "note": "Region Building School.i7x: one-way so the player does not get stuck"},
    {"from": "School07", "dir": "east", "to": "School33", "reveal_on_enter": "School33",
     "note": "School.i7x: appears as soon as the player enters School33"},
    {"from": "Predicament20", "dir": "north", "to": "School01",
     "note": "Predicament World.i7x, game universe initialisation rule: one-way back to the school"},
]

# Warp portals (Objects/Warp Portal.i7x, lines 9-13): room, region, covered direction.
STATIC_PORTALS = [
    {"id": "dungeon", "room": "Dungeon10", "region": "Dungeon", "covered": "north"},
    {"id": "hotel", "room": "Hotel40", "region": "Hotel", "covered": "north"},
    {"id": "mansion", "room": "Mansion32", "region": "Mansion", "covered": "north"},
    {"id": "school", "room": "School01", "region": "School", "covered": "north"},
]

# Role of the rooms from Static Rooms.i7x
STATIC_ROLES = {"Start": "meta", "Loading": "meta", "Capsule": "intro", "Holding Pen": "stasis"}

DECL_RE = re.compile(r"^([A-Z][A-Za-z]*\d+) is an? (.+? room)$")
NAME_RE = re.compile(r'^The printed name of ([A-Z][A-Za-z]*\d+) is (\x00\d+\x00)$')
SHAPE_RE = re.compile(r"^The shape of ([A-Z][A-Za-z]*\d+) is L(\d+)/(\d)-(\d)-(\d)-(\d)-(\d)-(\d)$")
SHAPE_DEFAULT_RE = re.compile(r"^The shape of an? ([a-z -]+?) room is usually L(\d+)/(\d)-(\d)-(\d)-(\d)-(\d)-(\d)$")
POS_RE = re.compile(r"^The grid position of ([A-Z][A-Za-z]*\d+) is <(\d+),(\d+),(\d+)>$")
REL_RE = re.compile(r"^([A-Z][A-Za-z]*\d+) is (north of|south of|east of|west of|above|below) ([A-Z][A-Za-z]*\d+)$")
FORBID_RE = re.compile(r"^The (first|second) forbidden direction of ([A-Z][A-Za-z]*\d+) is (north|south|east|west|up|down)$")
KIND_RE = re.compile(r"^An? ([a-z -]+?) room is a kind of ([a-z -]*?) ?room$")
NAME_DEFAULT_RE = re.compile(r'^The printed name of an? ([a-z -]+?) room is (\x00\d+\x00)$')
PINNED_DEFAULT_RE = re.compile(r"^An? ([a-z -]+?) room is usually pinned$")
PROP_RE = re.compile(r"^([A-Z][A-Za-z]*\d+) is ([a-z][a-z -]*)$")
DEF_RE = re.compile(r"^Definition: ([A-Z][A-Za-z]*\d+) is ([a-z-]+): decide yes$")


def strip_source(text: str):
    """Removes [comments], replaces "strings" with \\x00<n>\\x00 and returns sentences."""
    out = []
    strings = []
    i, n = 0, len(text)
    depth = 0
    while i < n:
        c = text[i]
        if c == '"':
            j = i + 1
            buf = []
            while j < n and text[j] != '"':
                buf.append(text[j])
                j += 1
            strings.append("".join(buf))
            if depth == 0:
                out.append("\x00%d\x00" % (len(strings) - 1))
            i = j + 1
            continue
        if c == "[":
            depth += 1
        elif c == "]":
            depth = max(0, depth - 1)
        elif depth == 0:
            out.append(c)
        i += 1
    flat = "".join(out)
    # Paragraph breaks end a sentence. Needed because rule bodies end with ";" instead of "."
    # and would otherwise merge with the next room declaration.
    flat = re.sub(r"\n[ \t]*\n", ".\n\n", flat)
    flat = re.sub(r";[ \t]*\n(?=[A-Z])", ".\n", flat)
    flat = re.sub(r"\.{2,}", ".", flat)     # strings are already removed, ellipses do not occur
    sentences = re.split(r"\.(?:\s+|$)", flat)
    cleaned = [re.sub(r"\s+", " ", s).strip() for s in sentences]
    return [s for s in cleaned if s], strings


def parse_shape(groups):
    # L<open>/<U>-<D>-<N>-<E>-<S>-<W>
    _open, u, d, n, e, s, w = map(int, groups)
    doors = (N if n else 0) | (E if e else 0) | (S if s else 0) | (W if w else 0)
    return doors, bool(u), bool(d)


def convert_file(path: Path, region: str):
    text = path.read_text(encoding="utf-8", errors="replace").replace("\r", "")
    sentences, strings = strip_source(text)

    rooms = {}
    order = []
    default_shape = {}     # kind -> (doors, up, down)
    default_up_down = {}
    forbidden = {}
    relations = []
    warnings = []

    def room(rid):
        if rid not in rooms:
            rooms[rid] = {"id": rid, "region": region, "tags": [], "flags": [],
                          "name": rid, "doors": None, "up": False, "down": False,
                          "pos": None, "forbidden": [], "exits": {}, "extra": {}}
            order.append(rid)
        return rooms[rid]

    pinned_kinds = set()
    kind_parent = {}       # letztes Wort des Typs -> letztes Wort des Obertyps
    default_name = {}
    for s in sentences:
        m = KIND_RE.match(s)
        if m:
            child = m.group(1).split()[-1]
            parent = m.group(2).split()[-1] if m.group(2).strip() else ""
            kind_parent[child] = parent
        m = NAME_DEFAULT_RE.match(s)
        if m:
            default_name[m.group(1).split()[-1]] = strings[int(m.group(2).strip("\x00"))]
        m = PINNED_DEFAULT_RE.match(s)
        if m:
            pinned_kinds.add(m.group(1).split()[-1])
        m = DECL_RE.match(s)
        if m:
            rid, phrase = m.group(1), m.group(2)
            words = phrase.split()[:-1]            # without the last word "room"
            r = room(rid)
            leftover = []
            for w in words:
                if w in FLAG_WORDS:
                    r["flags"].append(w)
                elif w in VALUE_WORDS:
                    r["tags"].append(w)
                elif w in IGNORED_WORDS:
                    pass
                else:
                    leftover.append(w)
            r["kind"] = leftover[-1] if leftover else "room"
            r["tags"].extend(leftover[:-1])

    for s in sentences:
        m = SHAPE_DEFAULT_RE.match(s)
        if m:
            kind = m.group(1).split()[-1]
            default_shape[kind] = parse_shape(m.groups()[1:])
            continue


        m = NAME_RE.match(s)
        if m:
            if m.group(1) in rooms:
                idx = int(m.group(2).strip("\x00"))
                rooms[m.group(1)]["name"] = strings[idx]
            continue

        m = SHAPE_RE.match(s)
        if m:
            if m.group(1) in rooms:
                doors, up, down = parse_shape(m.groups()[1:])
                r = rooms[m.group(1)]
                r["doors"], r["up"], r["down"] = doors, up, down
            continue

        m = POS_RE.match(s)
        if m:
            if m.group(1) in rooms:
                lvl, east, north = map(int, m.groups()[1:])
                rooms[m.group(1)]["pos"] = [east, north, lvl]    # x=Osten, y=Norden, z=Ebene
            continue

        m = REL_RE.match(s)
        if m:
            relations.append((m.group(1), m.group(2).split()[0], m.group(3)))
            continue

        m = FORBID_RE.match(s)
        if m:
            if m.group(2) in rooms and m.group(3) in DIR_BITS:   # up/down = "keine"
                rooms[m.group(2)]["forbidden"].append(m.group(3))
            continue

        m = DEF_RE.match(s)
        if m and m.group(1) in rooms:
            rooms[m.group(1)]["tags"].append(m.group(2))
            continue

        m = PROP_RE.match(s)
        if m and m.group(1) in rooms:
            words = m.group(2).split()
            if all(w in FLAG_WORDS | VALUE_WORDS | IGNORED_WORDS for w in words):
                r = rooms[m.group(1)]
                for w in words:
                    if w in FLAG_WORDS and w not in r["flags"]:
                        r["flags"].append(w)
                    elif w in VALUE_WORDS and w not in r["tags"]:
                        r["tags"].append(w)

    def chain(kind):
        seen = []
        while kind and kind not in seen:
            seen.append(kind)
            kind = kind_parent.get(kind, "")
        return seen

    # default shapes, special rooms, fixed positions
    for rid in order:
        r = rooms[rid]
        r["puzzle"] = "nonstandard" not in r["tags"]
        if any(k in pinned_kinds for k in chain(r.get("kind"))) and "pinned" not in r["flags"]:
            r["flags"].append("pinned")
        if r["name"] == rid:
            for k in chain(r.get("kind")):
                if k in default_name:
                    r["name"] = default_name[k]
                    break
        if rid in START_POS and r["pos"] is None:
            r["pos"] = START_POS[rid]
        if r["doors"] is None and not r["puzzle"]:
            r["doors"] = 0
            continue
        if r["doors"] is None:
            ds = next((default_shape[k] for k in chain(r.get("kind", "")) if k in default_shape), None)
            if ds:
                r["doors"], r["up"], r["down"] = ds
            else:
                r["doors"] = 0
                warnings.append(f"{rid}: no shape found")

    # check relations for consistency with doors
    for a, rel, b in relations:
        if a not in rooms or b not in rooms or region in FIXED_MAP_REGIONS:
            continue
        if rel in DIR_BITS:
            # "A is east of B" -> A has a door to the west, B to the east
            bit = DIR_BITS[rel]
            opp = {N: S, S: N, E: W, W: E}[bit]
            if not (rooms[a]["doors"] & opp) or not (rooms[b]["doors"] & bit):
                warnings.append(f"Relation {a} {rel} of {b} does not match the doors")

    if region in FIXED_MAP_REGIONS:
        for a, rel, b in relations:
            if rel in DIR_NAMES and a in rooms and b in rooms:
                # "A is east of B": A.west -> B, B.east -> A
                rooms[a]["exits"][OPP_NAME[rel]] = b
                rooms[b]["exits"][rel] = a
    return [rooms[r] for r in order], relations, warnings


def to_engine_json(rooms):
    """Format read by RoomPiece.load_json() (plus extra fields)."""
    out = []
    for r in rooms:
        e = {
            "id": r["id"],
            "name": r["name"],
            "description": "",
            "doors": r["doors"],
            "pinned": "pinned" in r["flags"],
            "mandatory": "mandatory" in r["flags"],
            "puzzle": r["puzzle"],
            "kind": r.get("kind", "room"),
            "region": r["region"],
            "flags": sorted(f for f in r["flags"] if f not in ("pinned", "mandatory")),
            "tags": [t for t in r["tags"] if t != "nonstandard"],
        }
        if r["up"] or r["down"]:
            e["vertical"] = {"up": r["up"], "down": r["down"]}
        if r["forbidden"]:
            e["forbidden"] = r["forbidden"]
        if r["pos"]:
            e["pos"] = r["pos"]
        if r["exits"]:
            e["exits"] = r["exits"]
        out.append(e)
    return out


def convert_static(path: Path):
    """Static Rooms.i7x: Start, Loading, Capsule, Holding Pen (rooms without a grid position)."""
    text = path.read_text(encoding="utf-8", errors="replace").replace("\r", "")
    sentences, strings = strip_source(text)
    ids, names = [], {}
    for s_ in sentences:
        m = re.match(r"^([A-Z][A-Za-z ]+?) is a room$", s_)
        if m:
            ids.append(m.group(1))
        m = re.match(r"^The printed name of ([A-Z][A-Za-z ]+?) is (\x00\d+\x00)$", s_)
        if m:
            names[m.group(1)] = strings[int(m.group(2).strip("\x00"))]
    out = []
    for rid in ids:
        out.append({"id": rid.replace(" ", ""), "name": names.get(rid, rid), "description": "",
                    "doors": 0, "pinned": False, "mandatory": False, "puzzle": False,
                    "kind": "static", "region": "Static", "flags": [], "tags": [STATIC_ROLES.get(rid, "meta")]})
    return out


def build_links(relations):
    """Translate vertical relations into exits, plus the hand-maintained special links."""
    seen, out = set(), []
    for a, rel, b in relations:
        if rel == "above":      # a lies above b: a.down -> b, b.up -> a
            pairs = [(a, "down", b), (b, "up", a)]
        elif rel == "below":
            pairs = [(a, "up", b), (b, "down", a)]
        else:
            continue
        for src, d, dst in pairs:
            if (src, d) not in seen:
                seen.add((src, d))
                out.append({"from": src, "dir": d, "to": dst})
    return out + STATIC_LINKS


def main():
    if len(sys.argv) != 3:
        print(__doc__)
        sys.exit(1)
    src, dst = Path(sys.argv[1]), Path(sys.argv[2])
    dst.mkdir(parents=True, exist_ok=True)
    total_warn = 0
    all_relations = []
    for fname, region in REGIONS.items():
        p = src / fname
        if not p.exists():
            print(f"[skipped] {fname} not found")
            continue
        rooms, relations, warnings = convert_file(p, region)
        all_relations.extend(relations)
        data = to_engine_json(rooms)
        out = dst / f"{region.lower()}_region.json"
        out.write_text(json.dumps(data, ensure_ascii=False, indent=1), encoding="utf-8")
        pinned = sum(1 for r in data if r["pinned"])
        mand = sum(1 for r in data if r["mandatory"])
        print(f"{region:8s} {len(data):3d} rooms, {pinned} pinned, {mand} mandatory, "
              f"{len(relations)} relations -> {out.name}")
        for w in warnings:
            print("   Warning:", w)
        total_warn += len(warnings)
    static_path = src / "Static Rooms.i7x"
    if static_path.exists():
        static_rooms = convert_static(static_path)
        (dst / "static_rooms.json").write_text(json.dumps(static_rooms, ensure_ascii=False, indent=1), encoding="utf-8")
        print(f"static_rooms.json: {len(static_rooms)} rooms ({', '.join(r['id'] for r in static_rooms)})")
    (dst / "portals.json").write_text(json.dumps(STATIC_PORTALS, ensure_ascii=False, indent=1), encoding="utf-8")
    links = build_links(all_relations)
    (dst / "links.json").write_text(json.dumps(links, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"links.json: {len(links)} connections")
    print("Done." if not total_warn else f"Done with {total_warn} warning(s).")


if __name__ == "__main__":
    main()
