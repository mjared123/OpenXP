#!/usr/bin/env python3
"""Build the OpenXP_<locale>/ language folders (load on demand, only the chosen one loads).

    python3 tools/locale/build_languages.py --polestar <PoleStar clone at HEAD> --pin <PoleStar clone at the route pin>

For each language it writes OpenXP_<locale>/:
  Names.lua  the game's names (from PoleStar's language packs: the client's tables,
             DingDB and pfQuest, GPL-3/MIT; see LICENSE-DATA.txt there) for the NPCs,
             quests, items, objects and flight points our guides use
  Texts.lua  every guide text of OpenXP/Guides/Leveling in that language, keyed by
             the English text: generated steps from tools/locale/lang/templates.json
             plus the game's names, prose from PoleStar's translations
  UI.lua     menus and settings (tools/locale/lang/ui/<locale>.json)
Hungarian and Italian have no game client: their names stay English.
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import harvest as hv  # noqa: E402
import polestar_packs as pp  # noqa: E402
import skeleton2 as sk  # noqa: E402
import ui_keys  # noqa: E402
import check_prose as cp  # noqa: E402

LANGS = {  # folder locale -> (PoleStar pack or None, English name, own name)
    "deDE": ("deDE", "German", "Deutsch"),
    "frFR": ("frFR", "French", "Français"),
    "esES": ("esES", "Spanish (Spain)", "Español (España)"),
    "esMX": ("esMX", "Spanish (Latin America)", "Español (Latinoamérica)"),
    "ptBR": ("ptBR", "Portuguese (Brazil)", "Português (Brasil)"),
    "ruRU": ("ruRU", "Russian", "Русский"),
    "koKR": ("koKR", "Korean", "한국어"),
    "zhCN": ("zhCN", "Chinese (Simplified)", "简体中文"),
    "zhTW": ("zhTW", "Chinese (Traditional)", "繁體中文"),
    "itIT": (None, "Italian", "Italiano"),
    "huHU": (None, "Hungarian", "Magyar"),
}

DECOR = re.compile(r"\|cOXP_(\w+?)_\{(\w+):([^}|]+)(?:\|([^}]*))?\}\|r|\{(\w+):([^}|]+)(?:\|([^}]*))?\}")
TOKEN = re.compile(r"\{(\w+):([^}]+)\}")
BAKED = ("npc", "quest", "item", "object", "taxi")


def lua_str(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\r", "") + '"'


def tokenize_translation(raw, raw_tok, translated):
    """PoleStar's translation of `raw` with each token decorated as in raw_tok."""
    decor = {}
    plain = [m.group(0) for m in TOKEN.finditer(raw)]
    # each token's decorated form in raw_tok, in the same order
    parts = [m.group(0) for m in re.finditer(r"\|cOXP_\w+?_\{[^}]+\}\|r|\{[^}]+\}", raw_tok)]
    if len(parts) != len(plain):
        return None
    for p, d in zip(plain, parts):
        decor[p] = d
    bad = []

    def sub(m):
        d = decor.get(m.group(0))
        if d is None:
            bad.append(m.group(0))
            return m.group(0)
        return d
    out = TOKEN.sub(sub, translated)
    return None if bad else out


class Lang:
    def __init__(self, loc, names, texts, templates, english):
        self.loc, self.names, self.texts, self.tpl, self.english = loc, names, texts, templates, english
        self.stats = {"full": 0, "partial": 0, "english": 0}

    def name(self, kind, ident):
        n = self.names.get(kind, {}).get(str(ident))
        return n or self.english.get(kind, {}).get(str(ident))

    def bake(self, s):
        """Names in: the game's names for npc/quest/item/object/taxi; area/zone/spell stay tokens for the game to fill in."""
        def sub(m):
            if m.group(1):
                tag, kind, ident, eng = m.group(1), m.group(2), m.group(3), m.group(4)
                if kind in BAKED:
                    n = self.name(kind, ident)
                    return "|cOXP_%s_%s|r" % (tag, n) if n else m.group(0)
                return m.group(0)
            kind, ident, eng = m.group(5), m.group(6), m.group(7)
            if kind in BAKED:
                n = self.name(kind, ident) or eng
                if n:
                    return n
            return m.group(0)
        return DECOR.sub(sub, s)

    def translate_template(self, tpl):
        if tpl in self.tpl:
            return self.tpl[tpl], True
        # "<template> ({Z})" -> translated template + " ({Z})"
        m = re.match(r"^(.*) \((\{[A-Z]\})\)$", tpl)
        if m:
            head, ok = self.translate_template(m.group(1))
            if ok:
                return "%s (%s)" % (head, m.group(2)), True
        # "{A}: {B}" style (item: count) is the same everywhere
        if re.fullmatch(r"[\s{}A-Z:(),]*", tpl.replace("{", "").replace("}", "")) and re.fullmatch(r"(\{[A-Z]\}|[\s:(),])*", tpl):
            return tpl, True
        return tpl, False

    def text(self, entry):
        tok, raw = entry["tok"], entry["raw"]
        tpl, slots = sk.skeleton(tok, [r[1] for r in raw])
        out_tpl, tpl_ok = self.translate_template(tpl)
        filled, raw_ok = [], True
        for kind, val in slots:
            if kind == "raw":
                r, rt = raw[val]
                tr = self.texts.get(r)
                t = tokenize_translation(r, rt, tr) if tr else None
                if t is None:
                    raw_ok = False
                    t = rt
                filled.append(t)
            else:
                filled.append(val)
        res = re.sub(r"\{([A-Z])\}", lambda m: filled[ord(m.group(1)) - 65] if ord(m.group(1)) - 65 < len(filled) else m.group(0), out_tpl)
        if tpl_ok and raw_ok:
            self.stats["full"] += 1
        elif tpl_ok or any(k == "raw" for k, _ in slots) and raw_ok:
            self.stats["partial"] += 1
        else:
            self.stats["english"] += 1
        return self.bake(res), (tpl_ok and raw_ok)


def write_folder(loc, info, texts_out, names_out, ui, version):
    pack, en_name, own = info
    d = os.path.join(ROOT, "OpenXP_" + loc)
    os.makedirs(d, exist_ok=True)
    head = "-- Generated by tools/locale/build_languages.py. Do not edit: rebuild with that command.\n"
    toc = ["## Interface: 11509, 16001",
           "## Title: OpenXP - %s" % en_name,
           "## Notes: %s for OpenXP: the game's names, guide texts and menus. Loaded only when OpenXP's language is %s." % (en_name, own),
           "## Author: OpenXP contributors",
           "## Version: %s" % version,
           "## LoadOnDemand: 1",
           "## X-License: GPL-3.0 (see LICENSE-DATA.txt for the names)",
           "", "Init.lua", "Names.lua", "Texts.lua", "UI.lua", ""]
    # Optional hand-translated lines for routes outside the generator's
    # coverage. Load first so a later generated translation takes priority.
    if os.path.isfile(os.path.join(d, "GuideExtras.lua")):
        toc.insert(toc.index("Texts.lua"), "GuideExtras.lua")
    open(os.path.join(d, "OpenXP_%s.toc" % loc), "w", encoding="utf-8", newline="\n").write("\n".join(toc))
    open(os.path.join(d, "Init.lua"), "w", encoding="utf-8", newline="\n").write(
        head + "local _, L = ...\nL.locale = %s\nL.names = L.names or {}\nL.texts = L.texts or {}\nL.ui = L.ui or {}\n"
        "OpenXP_Lang_%s = L -- OpenXP finds it here after LoadAddOn(\"OpenXP_%s\")\n" % (lua_str(loc), loc, loc))
    lines = [head, "local _, L = ...", "local N = L.names"]
    for kind in sorted(names_out):
        lines.append("N.%s = {" % kind)
        for k in sorted(names_out[kind], key=lambda x: (str(type(x)), x)):
            key = "[%s]" % k if isinstance(k, int) else "[%s]" % lua_str(k)
            lines.append("  %s = %s," % (key, lua_str(names_out[kind][k])))
        lines.append("}")
    open(os.path.join(d, "Names.lua"), "w", encoding="utf-8", newline="\n").write("\n".join(lines) + "\n")
    lines = [head, "local _, L = ...", "local T = L.texts"]
    # chunks of 2000 so no Lua function has too many constants
    keys = sorted(texts_out)
    for i in range(0, len(keys), 2000):
        lines.append("do local t = {")
        for k in keys[i:i + 2000]:
            lines.append("  [%s] = %s," % (lua_str(k), lua_str(texts_out[k])))
        lines.append("} for k, v in pairs(t) do T[k] = v end end")
    open(os.path.join(d, "Texts.lua"), "w", encoding="utf-8", newline="\n").write("\n".join(lines) + "\n")
    lines = [head, "local _, L = ...", "local U = L.ui"]
    for k in sorted(ui):
        lines.append("U[%s] = %s" % (lua_str(k), lua_str(ui[k])))
    open(os.path.join(d, "UI.lua"), "w", encoding="utf-8", newline="\n").write("\n".join(lines) + "\n")
    return d


def write_place_areas(areas):
    """OpenXP/Data/PlaceAreas.lua: the game's area id of each place the guides name
    (hearthstone, graveyards, zones), so the game can give the name in its language."""
    lines = ["-- Generated by tools/locale/build_languages.py from PoleStar's guides (GPL-3.0). Do not edit.",
             "-- The game's AreaTable id of each place a guide names: C_Map.GetAreaInfo(id) gives",
             "-- the name in the client's language (Core/Locale.lua, Locale.GameNames).",
             "local _, OXP = ...", "OXP.placeAreas = {"]
    for name in sorted(areas):
        lines.append("    [%s] = %d," % (lua_str(name), int(areas[name])))
    lines.append("}")
    open(os.path.join(ROOT, "OpenXP", "Data", "PlaceAreas.lua"), "w", encoding="utf-8", newline="\n").write("\n".join(lines) + "\n")


def guide_name_fields():
    """English names the guides use outside text: target/mob names, fly/fp/home/zone names."""
    out = {"npc": set(), "place": set()}
    for base, _, files in os.walk(os.path.join(ROOT, "OpenXP", "Guides")):
        for f in files:
            if f.endswith(".lua"):
                s = open(os.path.join(base, f), encoding="utf-8").read()
                for m in re.finditer(r'\{ "(target|mob|fly|fp|home|zone)", (?:[^{}]*?)name = "((?:[^"\\]|\\.)*)"', s):
                    out["npc" if m.group(1) in ("target", "mob") else "place"].add(m.group(2).replace('\\"', '"'))
    return out


# the dungeon guides (Guides/Dungeons, converted from 1.x): only three kinds of
# text, so they get the step templates without going through PoleStar's importer
DUNGEON_AREAS = {
    "Ragefire Chasm": 2437, "Wailing Caverns": 718, "The Deadmines": 1581, "Shadowfang Keep": 209,
    "Blackfathom Deeps": 719, "The Stockade": 717, "The Stockades": 717, "Gnomeregan": 721,
    "Razorfen Kraul": 491, "Scarlet Monastery": 796, "Razorfen Downs": 722, "Uldaman": 1337,
    "Zul'Farrak": 1176, "Maraudon": 2100, "The Temple of Atal'Hakkar": 1477, "Sunken Temple": 1477,
    "Blackrock Depths": 1584, "Dire Maul": 2557, "Scholomance": 2057, "Stratholme": 2017,
    "Blackrock Spire": 1583, "Lower Blackrock Spire": 1583, "Upper Blackrock Spire": 1583,
}


def dungeon_entries(english):
    npc_ids = {}
    for ident, n in english["npc"].items():
        npc_ids.setdefault(n, ident)
    # NPCs the leveling route never meets: the addon's quest database names them
    db = open(os.path.join(ROOT, "OpenXP", "Data", "QuestDB.lua"), encoding="utf-8").read()
    for m in re.finditer(r'^N\[(\d+)\] = \{"((?:[^"\\]|\\.)*)"', db, re.M):
        npc_ids.setdefault(m.group(2), m.group(1))
    out = {}
    goal = re.compile(r'\{ "(\w+)",([^\n]*?)text = "((?:[^"\\]|\\.)*)"')
    for f in sorted(os.listdir(os.path.join(ROOT, "OpenXP", "Guides", "Dungeons"))):
        src = open(os.path.join(ROOT, "OpenXP", "Guides", "Dungeons", f), encoding="utf-8").read()
        for m in goal.finditer(src):
            kind, rest, text = m.groups()
            q = re.search(r"quest = (\d+)", rest)
            tok = None
            if kind in ("accept", "turnin") and q:
                verb = "Accept " if kind == "accept" else "Turn in "
                if text.startswith(verb):
                    tok = verb + "{quest:%s}" % q.group(1)
                    english["quest"].setdefault(q.group(1), text[len(verb):])
            else:
                t = re.fullmatch(r"Talk to \|cOXP_FRIENDLY_(.+?)\|r", text)
                if t and npc_ids.get(t.group(1)):
                    tok = "Talk to |cOXP_FRIENDLY_{npc:%s}|r" % npc_ids[t.group(1)]
                    english["npc"].setdefault(npc_ids[t.group(1)], t.group(1))
                r = re.fullmatch(r"Run \|cOXP_WARN_(.+?)\|r( and finish these quests\. Skip any you didn't pick up)", text)
                if r:
                    area = DUNGEON_AREAS.get(r.group(1))
                    name = "{area:%d|%s}" % (area, r.group(1)) if area else r.group(1)
                    tok = "Run |cOXP_WARN_%s|r%s" % (name, r.group(2))
            if tok:
                out.setdefault(text, {"tok": tok, "raw": []})
    return out


FMT = re.compile(r"%[-+#0]*\d*(?:\.\d+)?[sdifgxXc%]")


def same_format(en, tr):
    """A translation keeps the English's %s/%d in the same order (string.format)."""
    return FMT.findall(en) == FMT.findall(tr)


def main(argv):
    args = dict(zip(argv[::2], argv[1::2]))
    ps, pin = args["--polestar"], args["--pin"]
    print("harvesting guide texts ...")
    texts, conflicts, english = hv.harvest(pin)
    tpl_all = json.load(open(os.path.join(HERE, "lang", "templates.json"), encoding="utf-8"))
    tpl_all.setdefault("esMX", tpl_all["esES"])
    fields = guide_name_fields()
    version = re.search(r"^## Version:\s*(\S+)", open(os.path.join(ROOT, "OpenXP", "OpenXP.toc"), encoding="utf-8").read(), re.M).group(1)
    eng_by_name = {}
    for ident, n in english["npc"].items():
        eng_by_name.setdefault(n, ident)
    db = open(os.path.join(ROOT, "OpenXP", "Data", "QuestDB.lua"), encoding="utf-8").read()
    for m in re.finditer(r'^N\[(\d+)\] = \{"((?:[^"\\]|\\.)*)"', db, re.M):
        eng_by_name.setdefault(m.group(2), m.group(1))   # dungeon guides' NPCs too
    write_place_areas(english["area"])
    for eng, entry in dungeon_entries(english).items():
        texts.setdefault(eng, entry)
    ui_wanted = ui_keys.keys()
    for loc, info in LANGS.items():
        pack = info[0]
        names = pp.read_names(ps, pack) if pack else {}
        ptexts = pp.read_texts(ps, pack) if pack else {}
        # menus and messages: PoleStar's where the English is the same, then ours
        # (tools/locale/lang/ui/<locale>.json); only texts the addon still shows
        iface = pp.read_interface(ps, pack) if pack else {}
        uip = os.path.join(HERE, "lang", "ui", loc + ".json")
        ours = json.load(open(uip, encoding="utf-8")) if os.path.exists(uip) else {}
        ui = {}
        for k in ui_wanted:
            tr = ours.get(k) or iface.get(k)
            if tr and tr != k and same_format(k, tr):
                ui[k] = tr
        # our own translations of what PoleStar has none for (tools/locale/lang/prose/<locale>.json):
        # sentences ({kind:id} tokens) and step templates ({A} slots)
        tpl = dict(tpl_all.get(loc, {}))
        pr = os.path.join(HERE, "lang", "prose", loc + ".json")
        for en, tr in (json.load(open(pr, encoding="utf-8")) if os.path.exists(pr) else {}).items():
            if not isinstance(tr, str) or not tr.strip() or cp.parts(en) != cp.parts(tr):
                continue   # check_prose.py would flag it: a name or slot lost, so keep the English
            if re.search(r"\{[A-Z]\}", en):
                tpl.setdefault(en, tr)
            else:
                ptexts.setdefault(en, tr)
        lang = Lang(loc, names, ptexts, tpl, english)
        out = {}
        for eng, entry in texts.items():
            t, ok = lang.text(entry)
            if t != eng:
                out[eng] = t
        # names the game shows, by English name (target buttons, macros, nameplates)
        nout = {"npc": {}, "quest": {}, "place": {}, "taxi": {}}
        for ident, n in names.get("taxi", {}).items():
            nout["taxi"][int(ident)] = n
        for n in sorted(fields["npc"] | set(english["npc"].values())):
            ident = eng_by_name.get(n)
            loc_n = ident and names.get("npc", {}).get(ident)
            if loc_n and loc_n != n:
                nout["npc"][n] = loc_n
        for ident, n in english["quest"].items():
            loc_n = names.get("quest", {}).get(ident)
            if loc_n and loc_n != n:
                nout["quest"][int(ident)] = loc_n
        taxi_by_name = {n: i for i, n in english["taxi"].items()}
        for n in fields["place"]:
            i = taxi_by_name.get(n)
            loc_n = i and names.get("taxi", {}).get(i)
            if loc_n and loc_n != n:
                nout["place"][n] = loc_n
        d = write_folder(loc, info, out, nout, ui, version)
        print("%s: %d texts (%s), %d NPC names, %d quests, %d places, %d menu strings -> %s" % (
            loc, len(out), ", ".join("%s %d" % kv for kv in lang.stats.items()), len(nout["npc"]),
            len(nout["quest"]), len(nout["place"]), len(ui), os.path.relpath(d, ROOT)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
