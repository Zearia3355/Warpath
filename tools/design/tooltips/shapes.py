"""One example of each different tooltip on each page, from inventory.py's output: python shapes.py inventory.json [out.json]"""
import json
import re
import sys

strip = lambda s: re.sub(r"\|T.*?\|t ?", "", re.sub(r"\|r", "", re.sub(r"\|c\w{8}", "", s or "")))
COMMON = {"Back to where you left off"}


def shapes(path):
    d, out, seen = json.load(open(path, encoding="utf-8")), {}, set()
    for page, hs in d.items():
        for h in hs:
            if not h["tip"]:
                continue
            L = [strip(x["l"]) + (": " + strip(x["r"]) if x["r"] else "") for x in h["tip"]]
            if L[0] in COMMON:
                continue
            sig = "|".join(re.sub(r"[\d.,:]+", "#", x.split(":")[0] if x.count(":") else x)[:14] for x in L[1:4]) or L[0]
            key = (h["kind"], round(h["w"] / 12), h["h"], h["gold"], re.sub(r"[A-Z]\w+", "X", sig)[:40])
            if key in seen:
                continue
            seen.add(key)
            out.setdefault(page, []).append({"lines": [x.strip() for x in L if x.strip()], "gold": h["gold"], "click": h["click"], "kind": h["kind"], "tpl": h["tpl"]})
    return out


if __name__ == "__main__":
    s = shapes(sys.argv[1])
    if len(sys.argv) > 2:
        json.dump(s, open(sys.argv[2], "w", encoding="utf-8"), ensure_ascii=False)
    for p, v in s.items():
        print("##", p)
        for t in v:
            print("  ", "G" if t["gold"] else "-", t["kind"] or t["tpl"][:8], "|", " / ".join(t["lines"][:7])[:260], "..." * (len(t["lines"]) > 7))
