"""Text on each page that no tooltip answers for: python silent.py Char-Name out.json

Paints nothing; takes the painter's own record of where every string landed and
drops those under a mouse target whose tooltip opens."""
import json
import sys
import inventory as I

B = I.B
wow, typ = I.boot(sys.argv[1])
wow.run(I.CAPTURE)
SCAN = r"""
(function() __HIT = {}
  for _, f in ipairs(__H.frames) do
    if f:IsVisible() and (f:GetScript('OnEnter') or f:GetScript('OnClick')) then
      local p = f while p and p ~= WarpathChronicle do p = p:GetParent() end
      if p then
        __TIP = nil GameTooltip:Hide()
        local on = f:GetScript('OnEnter') if on then pcall(on, f) end
        local tip = GameTooltip:IsShown() and __TIP and #__TIP.lines > 0
        __HIT[#__HIT + 1] = { f = f, tip = tip and true or false }
        local off = f:GetScript('OnLeave') if off then pcall(off, f) end
        GameTooltip:Hide()
      end
    end
  end return #__HIT end)()
"""
out = {}
for name, code in I.pages():
    try:
        wow.run(code)
        n = int(wow.eval(SCAN))
        p = B.measure_book(wow, typ)
        hits = wow.lua.globals()["__HIT"]
        boxes = []
        for i in range(1, n + 1):
            r = p.tree.rect(hits[i]["f"])
            if r:
                boxes.append((tuple(v / p.ss for v in p.px_box(r)), hits[i]["tip"]))
        rows = []
        for rec in p.records:
            if rec["kind"] != "text" or not rec.get("ink"):
                continue
            x0, y0, x1, y1 = rec["ink"]
            cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
            c = rec["clip"]
            if c and not (c[0] <= cx <= c[2] and c[1] <= cy <= c[3]):
                continue
            under = [t for b, t in boxes if b[0] <= cx <= b[2] and b[1] <= cy <= b[3]]
            if any(under):
                continue
            rows.append((round(cy), round(x0), rec["text"], "click" if under else ""))
        out[name] = sorted(rows)
    except Exception as e:
        print("!!", name, str(e)[:200])
json.dump(out, open(sys.argv[2], "w", encoding="utf-8"), ensure_ascii=False)
seen = set()
for name, rows in out.items():
    print("##", name)
    for side in ("L", "R"):
        L = {}
        for y, x, t, c in rows:
            if (x < 546) == (side == "L") and (y, x, t) not in seen:
                seen.add((y, x, t))
                L.setdefault(y // 6, []).append((x, t + ("*" if c else "")))
        print("  ", side, " / ".join(" ".join(t for _, t in sorted(v)) for _, v in sorted(L.items()))[:1500])
