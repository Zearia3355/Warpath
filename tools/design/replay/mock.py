"""A playable mock of the replay, from real saved data (read only).

    python tools/design/replay/mock.py --night <character Warpath.lua> "2026-11-26 18:36"
        --zone <character Warpath.lua> "2026-12-13 17:51" --account <account Warpath.lua>

Writes tools/out/design/replay/replay.html (names and map art in it are real: keep it local).
Run assets.py first: the maps and sounds come from the installed game.
--night, --zone: a campaign's own trail, kills and deaths.
--account: the Arathi half, rebuilt from the 3.8.6-probe3 log: messages, score, subzone, deaths,
honour and reputation. Only the shape of the damage line is made up (its total is real).
"""
import argparse
import base64
import datetime
import json
import re
from pathlib import Path

from lupa import lua51

HERE = Path(__file__).resolve().parent
ZONES = {1411: "Durotar", 1412: "Mulgore", 1413: "The Barrens", 1441: "Thousand Needles", 1456: "Thunder Bluff", 1416: "Alterac Mountains", 1417: "Arathi Highlands", 1420: "Tirisfal Glades",
         1421: "Silverpine Forest", 1424: "Hillsbrad Foothills", 1431: "Duskwood", 1434: "Stranglethorn Vale",
         1437: "Wetlands", 1454: "Orgrimmar", 1458: "Undercity"}
CITIES = {1454, 1456, 1458}


def load(path):
    lua = lua51.LuaRuntime(encoding="utf-8")
    lua.execute(Path(path).read_text(encoding="utf-8", errors="replace"))
    return lua.globals()


ASSETS = HERE.parents[2] / "tools/out/design/replay/assets"


def blob(path, kind):
    return f"data:{kind};base64," + base64.b64encode(path.read_bytes()).decode()


def art():
    """The client's own maps (assets.py): the continents, Arathi Basin and every zone the trips touch."""
    return {m: blob(ASSETS / f"map{m}.jpg", "image/jpeg") for m in (1414, 1415, 1461, *ZONES)}


def sounds():
    return {p.stem: blob(p, "audio/ogg") for p in sorted(ASSETS.glob("*.ogg"))}


def rects():
    """Each zone's place on its continent, from the client's own figures (the harness's capture)."""
    table = lua51.LuaRuntime(encoding="utf-8").execute(
        (HERE.parents[1] / "harness/map_rects.lua").read_text(encoding="utf-8"))
    return {r[1]: [r[2], r[3], r[4], r[5], r[6]] for r in table.rects.values()}


def campaign(path, start):
    db = load(path).WarpathDB
    want = datetime.datetime.strptime(start, "%Y-%m-%d %H:%M").timestamp()
    every = [c for c in [db.campaign, *db.campaigns.values()] if c]
    c = min(every, key=lambda c: abs(c.start - want))
    events = [dict(kind="kill", t=k.t, n=k.n, c=k.c, z=k.z, x=k.x, y=k.y, tag=k.tag, st=k.st) for k in c.kl.values()]
    events += [dict(kind="death", t=k.t, n=k.n, c=k.c, z=k.z, x=k.x, y=k.y) for k in c.dl.values()]
    strokes = []
    for mid, z in db.maps.items():
        if mid not in ZONES:
            continue
        events += [dict(kind="fall", t=m[3], z=mid, x=m[1], y=m[2]) for m in z.marks.values()
                   if m.how == "fall" and c.start <= m[3] <= c.stop]
        for s in [*z.strokes.values(), *z.runs.values()]:
            if s.e < c.start or s.t > c.stop:
                continue
            ts = list(s.ts.values()) if s.ts else []
            pts = [[s[2 * i + 1], s[2 * i + 2], s.t + (ts[i] if i < len(ts) else 0)] for i in range(len(s) // 2)]
            strokes.append(dict(z=mid, k=s.k, p=pts))
    strokes.sort(key=lambda s: s["p"][0][2])
    events.sort(key=lambda e: e["t"])
    return dict(start=c.start, stop=c.stop, events=events, strokes=strokes, zones=ZONES, cities=sorted(CITIES))


BASES = dict(ST=("Stables", .375, .292, "stable"), GM=("Gold Mine", .575, .312, "mine"),
             BS=("Blacksmith", .466, .452, "blacksmith"), LM=("Lumber Mill", .402, .558, "lumber"),
             FA=("Farm", .560, .601, "farm"))


def match(path, index):
    lines = list(load(path).WarpathGlobal.bgProbe.matches[index].lines.values())
    ev, score, place, gains, flag = [], [[0, 0, 0]], [], [], []
    for line in lines:
        m = re.match(r"\S+ \+(\d+) (\w+) (\S+) ?(.*)", line)
        if not m:
            continue
        t, kind, rest = int(m[1]), m[3], m[4]
        if not flag or flag[-1][1] != (m[2] == "fight"):
            flag.append([t, m[2] == "fight"])
        if kind == "SCORE" and (s := re.search(r"leftBarValue=(\d+).*rightBarValue=(\d+)", rest)):
            score.append([t, int(s[1]), int(s[2])])
        elif kind == "WHERE" and (s := re.search(r'^(\S+).*sub="([^"]*)"', rest)):
            if s[1] == "death":
                ev.append(dict(t=t, kind="death", at=s[2]))
                gains.append([t, "dead", 0])
            if s[1] == "unghost":
                gains.append([t, "up", 0])
            elif s[1] in ("subzone", "unghost"):
                place.append([t, s[2]])
        elif kind == "HONOR" and (s := re.search(r"awarded (\d+)", rest)):
            gains.append([t, "honour", int(s[1])])
        elif "Defilers increased" in rest and (s := re.search(r"by (\d+)", rest)):
            gains.append([t, "rep", int(s[1])])
        elif kind == "FIGURES" and rest.startswith("own END"):
            own = {k: int(v) for k, v in re.findall(r"(\w+)=(\d+)", rest)}
        elif kind == "MSG" and (s := re.match(r'(\w+) "([^"]*)"', rest)):
            side, text = s[1], s[2]
            base = next((k for k, b in BASES.items() if b[3] in text.lower()), None)
            verb = next((v for w, v in (("claims", "contest"), ("assaulted", "contest"), ("defended", "hold"),
                                        ("has taken", "hold")) if w in text), None)
            if "has begun" in text:
                ev.append(dict(t=t, kind="gates", text=text))
            elif base and verb:
                ev.append(dict(t=t, kind=verb, side=side, base=base, text=text))
            elif "wins" in text:
                ev.append(dict(t=t, kind="end", side=side, text=text))
                score.append([t, 2000, score[-1][2]] if "Alliance" in text else [t, score[-1][1], 2000])
    fights = [[a[0], b[0]] for a, b in zip(flag, flag[1:]) if a[1]]
    return dict(events=ev, score=score, place=place, gains=gains, fights=fights, own=own, bases={k: v[:3] for k, v in BASES.items()},
                den=[.695, .679])


if __name__ == "__main__":
    a = argparse.ArgumentParser()
    a.add_argument("--night", nargs=2, required=True, metavar=("FILE", "START"))
    a.add_argument("--zone", nargs=2, required=True, metavar=("FILE", "START"))
    a.add_argument("--account", required=True)
    a.add_argument("--match", type=int, default=3)
    o = a.parse_args()
    data = dict(night=dict(campaign(*o.night), home=1431, title="26 November"),
                zone=dict(campaign(*o.zone), home=1424, title="13 December"),
                art=art(), sounds=sounds(),
                poi=blob(ASSETS / "poi.png", "image/png"), arathi=match(o.account, o.match), rects=rects())
    out = HERE.parents[2] / "tools/out/design/replay/replay.html"
    out.parent.mkdir(parents=True, exist_ok=True)
    page = (HERE / "page.html").read_text(encoding="utf-8")
    page = page.replace("/*DATA*/null", json.dumps(data, separators=(",", ":")))
    for mark, name in (("/*STAGE*/", "stage.js"), ("/*PAINT*/", "paint.js")):
        page = page.replace(mark, (HERE / name).read_text(encoding="utf-8"))
    out.write_text(page, encoding="utf-8")
    for k in ("night", "zone"):
        print(k, len(data[k]["strokes"]), "strokes", len(data[k]["events"]), "events")
    print(out, {k: v for k, v in data["arathi"].items() if k in ("own", "fights")})
