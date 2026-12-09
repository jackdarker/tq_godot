#!/usr/bin/env python3
"""
Converts the object definitions of the Inform 7 extensions (clothing, equippables, bags,
consumables, furniture, ...) into JSON for the Godot ItemCatalog.

Only STRUCTURE is extracted, never descriptions or message texts:
  - kinds and their parent kind          ("A miniskirt is a kind of skirt.")
  - adjectives (certain and "usually")   ("A sword is usually metal.")
  - enumerated properties with values    ("Clothing can be cotton, latex ... (this is the clothing-material property).")
  - number fields                        ("A sword has a number called charge.")
  - fixed numbers                        ("The skirt-length of a miniskirt is 4." / "... decide on 2.")
  - yes/no flags                         ("Definition: a skirt is magic-enhanceable: decide no.")
  - how many exist                       ("There is 1 pink backpack of holding.")
  - words the player can type            ("Understand "sword" as sword.")
  - text shortcut, image file name, short name and the plain part of the printed name
Everything else (rule bodies, long descriptions, say-statements with substitutions) is ignored.

Scope: a conservative default list of neutral folders. Files whose names contain a word from
EXCLUDE_KEYWORDS (sexual, fetish and age-play themed content) are skipped and listed in the
index. Edit GROUPS / EXCLUDE_KEYWORDS below to change the scope.

Usage:
    python3 convert_items.py <path/to/Extensions> <output folder> [--groups "Skirts,Shoes"] [--list]
"""
import json
import re
import sys
from pathlib import Path

import convert_rooms as rooms   # reuse the Inform tokenizer (comments, strings, sentences)

# Default folders (relative to the Extensions folder).
GROUPS = [
    "Objects", "Clothing", "Equippables", "Bags of Holding", "Collectibles", "Consumables",
    "Crafting", "Drinks", "Food", "Furniture", "Accessories", "Skirts", "Trousers", "Shoes",
    "Headgear", "Stockings", "Dresses", "Corsets", "Belts Suspenders","Knickers","Piercings Modules"
]
#TODO needs framework: "Bondage","Bra","Sex Toys","Tattoos"
#TODO "Action","Every Turn","Fetish Settings","Miscellaneous Backend","Miscellaneous Frontend","Monster","Player","Player Description","TQ only Stuff"
#TODO ad to catalog "Traps"

# Files containing any of these words (lower case) are not converted.
EXCLUDE_KEYWORDS = ["NONE"]
"""    "sex", "fetish", "bondage", "piercing", "tattoo", "slut", "cum", "fuck", "diaper", "baby",
    "childish", "bib", "gape", "condom", "lubric", "collar", "dominat", "dildo", "gloryhole",
    "tentacle", "breeder", "slimegirl", "soiled", "orifice", "imprint", "nintendoll",
    "airhancer", "hot tub", "pink sphere", "whip", "puppy", "kitty", "pom pom", "stuffies",
]"""

# Names (kinds, adjectives, enum values, fields, numbers, flags, aliases, printed names) that contain one of
# these WORDS are not exported. Kinds with such a name, or whose parent kind has one, are dropped completely.
EXPLICIT_TOKENS = {"NONE"}
"""    "sex", "sexual", "semen", "cum", "cumslut", "cumdumpster", "fuck", "fuckable", "fucking", "fuckdoll",
    "anal", "vagina", "vaginal", "vagina-plugging", "orgasm", "orgasms", "condom", "condoms", "dildo",
    "dildos", "diaper", "diapers", "urine", "bladder", "rectum", "enema", "nipple", "nipples", "crotch",
    "ass", "assless", "butt", "titfuck", "bbc", "milk", "milking", "erection", "erections", "slut",
    "slutty", "sluts", "bondage", "bdsm", "gag", "gagged", "fetish", "sissifying", "sissy", "incontinence",
    "incontinent", "bsounding", "plug", "plugging", "lube", "lubricant", "masturbation", "penis", "cock",
    "pussy", "tits", "boobs", "breast-play", "orifice", "orifices", "baby", "babydoll", "infantilising",
}"""

# Additional substring checks for compound words ("facefucker", "crybaby", "ringagged" ...).
EXPLICIT_SUBSTRINGS = ("NONE")
"""    "fuck", "slut", "dildo", "diaper", "nappy", "nappies", "semen", "orgasm", "condom", "vagin", "nipple",
    "crotch", "sissy", "sissif", "bimbo", "boob", "tentacle", "whore", "stripper", "dominat", "submissive",
    "slave", "baby", "pregnan", "milking", "bondage", "fetish", "urine", "enema", "lube", "masturb",
    "erect", "incontinen", "bukkake", "ringag", "cumslut", "breeder",
)"""

# Stricter checks that only apply to NAMES of kinds, printed names and short names (not to coverage
# adjectives such as "belly exposing", which the clothing model needs).
EXPLICIT_NAME_SUBSTRINGS = ("NONE")
"""    "exposing", "sexy", "schoolgirl", "sissies", "ahegao", "knocked", "fertility", "buttockless", "vibe",
    "negligee", "birth control", "gender bender", "playdude", "high maintenance", "dark magician", "maternity",
    "handmaiden", "immodest", "hooker", "tramp", "naughty", "lipstick",
)"""
# Slogan shirts ("... t-shirt", "... vest top" with several words in front) are dropped completely.
SLOGAN_RE = re.compile(r"(?:\bNONEt-shirt|\bNONEvest top)$")

NAME = r"[a-z0-9][a-z0-9' -]*?"
ART = r"(?:an? |the )?"
STR = r"(\x00\d+\x00)"

KIND_RE = re.compile(rf"^{ART}({NAME}) is a (?:kind of |)({NAME})$")
USUALLY_RE = re.compile(rf"^{ART}({NAME}) (?:is|are) usually ([a-z0-9' ,-]+?(?: (?:or|and) [a-z0-9' -]+)*)$")
CAN_BE_RE = re.compile(rf"^{ART}({NAME}) can be ([a-z0-9' ,-]+?(?: or [a-z0-9' -]+)?)(?: \(this is the ({NAME}) property\))?$")
HAS_RE = re.compile(rf"^{ART}({NAME}) has an? ({NAME}) called ({NAME})$")
IS_RE = re.compile(rf"^{ART}({NAME}) is ([a-z0-9' ,-]+?(?: (?:or|and) [a-z0-9' -]+)*)$")
NUMVAL_RE = re.compile(rf"^the ({NAME}) of {ART}({NAME}) is (usually )?(-?\d+)$")
COUNT_RE = re.compile(rf"^there (?:is|are) (\d+) ({NAME})$")
UNDERSTAND_RE = re.compile(rf"^understand ((?:\x00\d+\x00)(?:, ?\x00\d+\x00)*) as ({NAME})$")
SHORTCUT_RE = re.compile(rf"^the text-shortcut of {ART}({NAME}) is {STR}$")
PRINTED_RE = re.compile(rf"^the printed name of {ART}({NAME}) is (?:usually )?{STR}$")
SHORTDESC_RE = re.compile(rf"^to say shortdesc of \(\w+ - {ART}({NAME})\): say {STR}$")
FIGURE_RE = re.compile(rf"^figure of ({NAME}) is the file {STR}$")
DEFINITION_RE = re.compile(rf"^definition: {ART}({NAME}) is ({NAME}): decide (yes|no)$")
NUMMETHOD_RE = re.compile(rf"^to decide which number is the ({NAME}) of \(\w+ - {ART}({NAME})\): decide on (-?\d+)$")

# Sentences that look like adjective statements but are something else.
IS_FORBIDDEN_WORDS = (" in ", " on ", " the ", " of ", " to ", " at ", " from ", " by ", " with ", " than ")
# "A clothing is wearable" style statements only apply to kind names, never to these words.
SKIP_SUBJECTS = {"it", "there", "this", "that", "player", "the player", "he", "she", "they"}


def slug(name: str) -> str:
    return re.sub(r"[^a-z0-9]+", "_", name.lower()).strip("_")


def split_list(text: str):
    parts = re.split(r",\s*|\s+or\s+|\s+and\s+", text.strip())
    out = []
    for p in parts:
        p = re.sub(r"^(?:or|and)\s+", "", p.strip())
        if p:
            out.append(p)
    return out


def plain_name(template: str) -> str:
    """Printed names are templates like '[clothing-title-before]pink backpack[clothing-title-after]'.
    Keep only the static words; skip templates that have none."""
    plain = re.sub(r"\[[^\]]*\]", "", template)
    plain = re.sub(r"\(\s*\)", "", plain)         # leftovers like "()"
    plain = re.sub(r"\s+", " ", plain).strip(" ,.;:-")
    return plain


def is_explicit(text: str) -> bool:
    low = str(text).lower()
    if any(sub in low for sub in EXPLICIT_SUBSTRINGS):
        return True
    return any(tok in EXPLICIT_TOKENS for tok in re.split(r"[^a-z0-9]+", low) if tok)


def is_explicit_name(text: str) -> bool:
    low = str(text).lower()
    if is_explicit(low) or any(sub in low for sub in EXPLICIT_NAME_SUBSTRINGS):
        return True
    return bool(SLOGAN_RE.search(low)) and len(low.split()) > 2


def clean_kind(k: dict) -> dict:
    """Drop every property entry that mentions an explicit word."""
    for key in ("adjectives", "adjectives_usually", "optional_adjectives", "aliases"):
        if key in k:
            k[key] = [v for v in k[key] if not is_explicit(v)]
    for key in ("fields", "numbers", "flags"):
        if key in k:
            k[key] = {n: v for n, v in k[key].items() if not is_explicit(n)}
    if "enums" in k:
        k["enums"] = {n: [v for v in vals if not is_explicit(v)] for n, vals in k["enums"].items() if not is_explicit(n)}
    for key in ("print_name", "short_name"):
        if key in k and is_explicit_name(k[key]):
            del k[key]
    if "image" in k and is_explicit(k["image"]):
        del k["image"]
    return k


def drop_explicit_kinds(kinds: dict) -> int:
    """Remove kinds with explicit names and (iteratively) all of their descendants."""
    gone = {n for n, k in kinds.items() if is_explicit_name(n) or is_explicit_name(k.get("parent", ""))}
    changed = True
    while changed:
        changed = False
        for n, k in kinds.items():
            if n not in gone and k.get("parent") in gone:
                gone.add(n)
                changed = True
    for n in gone:
        del kinds[n]
    return len(gone)


def kind_entry(kinds: dict, name: str, file: str) -> dict:
    key = name.strip().lower()
    if key not in kinds:
        kinds[key] = {
            "id": slug(key), "name": key, "parent": "", "file": file,
            "adjectives": [], "adjectives_usually": [], "enums": {}, "fields": {},
            "numbers": {}, "flags": {}, "count": 0, "aliases": [], "optional_adjectives": [],
        }
    return kinds[key]


def find_kind(kinds: dict, name: str):
    """Look up a kind by name, tolerating simple English plurals ('swords')."""
    n = name.strip().lower()
    if n in kinds:
        return kinds[n]
    for cand in (n[:-1] if n.endswith("s") else None, n[:-2] if n.endswith("es") else None,
                 n[:-3] + "y" if n.endswith("ies") else None):
        if cand and cand in kinds:
            return kinds[cand]
    return None


def add_unique(lst: list, value):
    if value not in lst:
        lst.append(value)


def parse_file(path: Path, kinds: dict, stats: dict):
    text = path.read_text(encoding="utf-8", errors="replace").replace("\r", "")
    sentences, strings = rooms.strip_source(text)
    file = path.stem
    sents = [s.lower() for s in sentences]

    # Pass 1: kinds (so that later statements can tell kinds from other subjects)
    for s in sents:
        m = KIND_RE.match(s)
        if m and m.group(2) not in ("value", "object", "number", "text", "list","rulebook"):
            e = kind_entry(kinds, m.group(1), file)
            e["parent"] = m.group(2)
            stats["kinds"] += 1

    def known(name):
        return find_kind(kinds, name)

    # Pass 2: properties of known kinds
    for s in sents:
        if KIND_RE.match(s):
            continue

        m = USUALLY_RE.match(s)
        if m and known(m.group(1)):
            for adj in split_list(m.group(2)):
                add_unique(known(m.group(1))["adjectives_usually"], adj)
            continue

        m = NUMVAL_RE.match(s)
        if m and known(m.group(2)):
            known(m.group(2))["numbers"][m.group(1)] = int(m.group(4))
            stats["numbers"] += 1
            continue

        m = NUMMETHOD_RE.match(s)
        if m and known(m.group(2)):
            known(m.group(2))["numbers"][m.group(1)] = int(m.group(3))
            stats["numbers"] += 1
            continue

        m = HAS_RE.match(s)
        if m and known(m.group(1)):
            known(m.group(1))["fields"][re.sub(r"^(?:an? |the )", "", m.group(3))] = m.group(2)
            continue

        m = CAN_BE_RE.match(s)
        if m and known(m.group(1)):
            values = split_list(m.group(2))
            e = known(m.group(1))
            if m.group(3):
                e["enums"][m.group(3)] = values
                stats["enums"] += 1
            else:
                for v in values:
                    add_unique(e["optional_adjectives"], v)
            continue

        m = DEFINITION_RE.match(s)
        if m and known(m.group(1)):
            known(m.group(1))["flags"][m.group(2)] = (m.group(3) == "yes")
            stats["flags"] += 1
            continue

        m = COUNT_RE.match(s)
        if m and known(m.group(2)):
            known(m.group(2))["count"] += int(m.group(1))
            stats["counts"] += 1
            continue

        m = UNDERSTAND_RE.match(s)
        if m and known(m.group(2)):
            for sid in re.findall(r"\x00(\d+)\x00", m.group(1)):
                add_unique(known(m.group(2))["aliases"], strings[int(sid)].lower())
            continue

        m = SHORTCUT_RE.match(s)
        if m and known(m.group(1)):
            known(m.group(1))["shortcut"] = strings[int(m.group(2).strip("\x00"))]
            continue

        m = PRINTED_RE.match(s)
        if m and known(m.group(1)):
            base = plain_name(strings[int(m.group(2).strip("\x00"))])
            if base:
                known(m.group(1))["print_name"] = base
            continue

        m = SHORTDESC_RE.match(s)
        if m and known(m.group(1)):
            short = strings[int(m.group(2).strip("\x00"))]
            if "[" not in short:
                known(m.group(1))["short_name"] = short
            continue

        m = FIGURE_RE.match(s)
        if m and known(m.group(1)):
            known(m.group(1))["image"] = strings[int(m.group(2).strip("\x00"))]
            continue

        # certain adjectives: "A bag of holding is unique."
        m = IS_RE.match(s)
        if m and known(m.group(1)) and m.group(1) not in SKIP_SUBJECTS:
            body = " " + m.group(2) + " "
            if any(w in body for w in IS_FORBIDDEN_WORDS):
                continue
            for adj in split_list(m.group(2)):
                add_unique(known(m.group(1))["adjectives"], adj)


def excluded(path: Path) -> bool:
    low = path.stem.lower()
    return any(k in low for k in EXCLUDE_KEYWORDS) or is_explicit(low) or any(s_ in low for s_ in EXPLICIT_NAME_SUBSTRINGS)


def main():
    args = sys.argv[1:]
    list_only = "--list" in args
    groups = GROUPS
    if "--groups" in args:
        i = args.index("--groups")
        groups = [g.strip() for g in args[i + 1].split(",")]
        del args[i:i + 2]
    args = [a for a in args if not a.startswith("--")]
    if len(args) < 2 and not list_only:
        print(__doc__)
        sys.exit(1)
    src = Path(args[0])
    dst = Path(args[1]) if len(args) > 1 else None
    if dst and not list_only:
        dst.mkdir(parents=True, exist_ok=True)
    print(src)
    print(dst)
    index = {"groups": {}, "excluded_files": 0}
    total = {"kinds": 0, "numbers": 0, "enums": 0, "flags": 0, "counts": 0}
    for group in groups:
        folder = src / group
        if not folder.is_dir():
            print(f"[skipped] folder {group} not found")
            continue
        kinds: dict = {}
        stats = {"kinds": 0, "numbers": 0, "enums": 0, "flags": 0, "counts": 0}
        used, skipped = [], []
        for f in sorted(folder.glob("*.i7x")):
            if excluded(f):
                skipped.append(f.stem)
                index["excluded_files"] += 1
                continue
            used.append(f.stem)
            if not list_only:
                parse_file(f, kinds, stats)
        if list_only:
            print(f"{group}: {len(used)} files converted, {len(skipped)} excluded by keyword")
            continue
        removed = drop_explicit_kinds(kinds)
        for k in kinds.values():
            clean_kind(k)
        out_kinds = sorted(kinds.values(), key=lambda k: (k["file"], k["name"]))
        for k in out_kinds:                      # keep the files small: drop empty fields
            for key in ("adjectives", "adjectives_usually", "optional_adjectives", "enums", "fields", "numbers", "flags", "aliases"):
                if not k[key]:
                    del k[key]
            if not k["count"]:
                del k["count"]
            if not k["parent"]:
                del k["parent"]
        out = {"group": group, "files": used, "kinds": out_kinds}
        fname = slug(group) + ".json"
        (dst / fname).write_text(json.dumps(out, ensure_ascii=False, indent=1), encoding="utf-8")
        index["groups"][group] = {"file": fname, "kinds": len(out_kinds), "files": len(used),
                                  "excluded": len(skipped), "kinds_filtered": removed}
        for k in total:
            total[k] += stats[k]
        unresolved = sorted({k.get("parent") for k in out_kinds if k.get("parent")} - {k["name"] for k in out_kinds})
        print(f"{group:16s} {len(out_kinds):4d} kinds from {len(used):2d} files ({len(skipped)} files excluded, {removed} kinds filtered)"
              f"{' | parents defined elsewhere: ' + ', '.join(unresolved[:6]) if unresolved else ''}")
    if not list_only:
        (dst / "index.json").write_text(json.dumps(index, ensure_ascii=False, indent=1), encoding="utf-8")
        print(f"Total: {total['kinds']} kinds, {total['numbers']} numbers, {total['enums']} enumerated properties, "
              f"{total['flags']} flags, {total['counts']} counts -> {dst}")


if __name__ == "__main__":
    main()
