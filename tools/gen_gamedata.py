"""Generate BlackwellUI's GameData.lua from the game's own data.

Usage: python -I gen_gamedata.py <AzerothSurvivors.exe> <patch.MPQ> <out GameData.lua>

These tables come out:

* B.GAME_ICONS: record key and English name -> icon file. The game keeps its
  abilities, talents, relics and cards as records in the executable, in which
  the text references (address + length, 16 bytes each) follow each other as
  key, name, icon. The references are read, not the text: equal strings are
  merged in the file, so neighbouring text says nothing about who uses it.
* B.SPELL_SCHOOLS: English ability name -> damage school, from the School
  column of DBFilesClient\\Spell.dbc. Abilities without a magic school are left
  out (= Physical).
* B.BOSS_NAMES / B.ELITE_NAMES: names (all game languages) of the zone bosses
  and of each zone's elite enemies, as name -> true. Every zone lists twelve
  enemies; the last three are its elites.
"""
import collections
import os
import re
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gen_abilitynames import extract_blocks, lua_str  # noqa: E402
from gen_spellicons import COL_ID, COL_NAME, cstr, parse_dbc  # noqa: E402
from mpq import MPQ  # noqa: E402

ICON = re.compile(r"(?:INV|Spell|Ability|Racial|Trade)_\w+")
KEY = re.compile(r"[a-z][a-z0-9_]*")
MAX_TEXT = 400

COL_SCHOOL, COL_EFFECT = 1, 61
EFFECT_LEARN = 36
SCHOOLS = {1: "Holy", 2: "Fire", 3: "Nature", 4: "Frost", 5: "Shadow", 6: "Arcane"}


def sections(exe):
    """[(name, virtual address, raw size, raw offset)] of a 64-bit PE file."""
    pe = struct.unpack_from("<I", exe, 0x3C)[0]
    if exe[pe:pe + 4] != b"PE\0\0":
        raise ValueError("not a PE file")
    count = struct.unpack_from("<H", exe, pe + 6)[0]
    opt_size = struct.unpack_from("<H", exe, pe + 20)[0]
    base = struct.unpack_from("<Q", exe, pe + 24 + 24)[0]
    out = []
    for i in range(count):
        o = pe + 24 + opt_size + 40 * i
        _, va, raw_size, raw_off = struct.unpack_from("<IIII", exe, o + 8)
        out.append((exe[o:o + 8].rstrip(b"\0").decode("ascii"), base + va, raw_size, raw_off))
    return out


def text_refs(exe):
    """Yield (word index, text) for every text reference, None between sections."""
    secs = sections(exe)
    low = min(s[1] for s in secs)
    high = max(s[1] + s[2] for s in secs)
    for name, _, raw_size, raw_off in secs:
        if name not in (".rdata", ".data"):
            continue
        yield None
        words = struct.unpack_from("<%dQ" % (raw_size // 8), exe, raw_off)
        i = 0
        while i < len(words) - 1:
            ptr, length = words[i], words[i + 1]
            if low <= ptr < high and 0 < length <= MAX_TEXT:
                text = read_text(exe, secs, ptr, length)
                if text is not None:
                    yield i, text
                    i += 2
                    continue
            i += 1


def read_text(exe, secs, ptr, length):
    for _, va, raw_size, raw_off in secs:
        if va <= ptr < va + raw_size:
            off = raw_off + ptr - va
            try:
                text = exe[off:off + length].decode("utf-8")
            except UnicodeDecodeError:
                return None
            return text if text.isprintable() else None
    return None


def is_name(text):
    return 2 < len(text) <= 48 and " " in text or re.fullmatch(r"[A-Z][a-z']+(?:-[a-z]+)*", text) is not None


def icon_records(exe):
    """[(key or None, name, icon)] in file order. Costumes and companions have
    no key next to the name."""
    records = []
    before, last = None, None  # the two references before the current one
    for ref in text_refs(exe):
        if ref is None:
            before, last = None, None
            continue
        pos, text = ref
        if (last and last[0] == pos - 2 and is_name(last[1])
                and ICON.fullmatch(text) and not text.endswith("QuestionMark")):
            keyed = before and before[0] == pos - 4 and KEY.fullmatch(before[1])
            records.append((before[1] if keyed else None, last[1], text))
        before, last = last, ref
    return records


def spell_schools(mpq_path, names):
    recs, strings = parse_dbc(MPQ(mpq_path).read("DBFilesClient\\Spell.dbc"))
    votes = collections.defaultdict(collections.Counter)
    for r in sorted(recs, key=lambda x: x[COL_ID]):
        name = cstr(strings, r[COL_NAME]).decode("latin-1")
        # "Learn this spell" records carry the name without the school.
        if name in names and r[COL_EFFECT] != EFFECT_LEARN:
            votes[name][r[COL_SCHOOL]] += 1
    out = {}
    for name, count in votes.items():
        school = max(count, key=lambda s: (count[s], s > 0))
        if school in SCHOOLS:
            out[name] = SCHOOLS[school]
    return out


def unit_names(blocks):
    """Two sets: boss names and elite names in every language."""
    zones = collections.defaultdict(list)
    for k in blocks["en"]:
        m = re.fullmatch(r"enemy\.(\d+)", k)
        if m:
            zones[int(m.group(1)) // 100].append(k)
    elite_keys = [k for keys in zones.values() if len(keys) == 12 for k in keys[-3:]]
    bosses, elites = set(), set()
    for texts in blocks.values():
        bosses.update(v for k, v in texts.items() if re.fullmatch(r"boss\.\d+\.name", k))
        elites.update(texts[k] for k in elite_keys if k in texts)
    return bosses, elites - bosses


def main():
    exe_path, mpq_path, out_path = sys.argv[1], sys.argv[2], sys.argv[3]
    with open(exe_path, "rb") as fh:
        exe = fh.read()
    blocks = extract_blocks(exe)
    english = blocks["en"]
    abilities = {}
    for k, v in english.items():
        m = re.fullmatch(r"ability\.([a-z0-9_]+)\.name", k)
        if m:
            abilities[m.group(1)] = v

    records = icon_records(exe)
    # Abilities first, records without a key last: on equal names the ability wins.
    records.sort(key=lambda r: (abilities.get(r[0], "") != r[1], r[0] is None))
    icons = {}
    for key, name, icon in records:
        if key:
            icons.setdefault(key, icon)
        icons.setdefault(name, icon)
    schools = spell_schools(mpq_path, set(abilities.values()))
    bosses, elites = unit_names(blocks)

    lines = [
        "-------------------------------------------------------------------------------",
        "--  BlackwellUI for Azeroth Survivors  -  GameData.lua",
        "--  Copyright (c) 2026 Blackwell Code. All rights reserved. See LICENSE.",
        "--  Icon per game record (key and English name), damage school per ability,",
        "--  boss and elite names, generated by BlackwellUI's own build tool (tools/gen_gamedata.py)",
        "--  from the game's data. The names themselves belong to the game; see",
        "--  THIRD-PARTY-NOTICES.md. Do not edit by hand.",
        "-------------------------------------------------------------------------------",
        "",
        "local B = BlackwellUI",
        "",
        "B.GAME_ICONS = {",
    ]
    lines += ["    [%s] = %s," % (lua_str(k), lua_str(icons[k])) for k in sorted(icons)]
    lines += ["}", "", "B.SPELL_SCHOOLS = {"]
    lines += ["    [%s] = %s," % (lua_str(k), lua_str(schools[k])) for k in sorted(schools)]
    for table, names in (("BOSS_NAMES", bosses), ("ELITE_NAMES", elites)):
        lines += ["}", "", "B.%s = {" % table]
        lines += ["    [%s] = true," % lua_str(n) for n in sorted(names)]
    lines += ["}", ""]
    with open(out_path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(lines))
    print("records", len(records), "icon names", len(icons), "schools", len(schools), "bosses", len(bosses), "elites", len(elites),
          "abilities without icon", sorted(k for k in abilities if k not in icons))


if __name__ == "__main__":
    main()
