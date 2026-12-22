"""The real figures behind the preview's tooltips, worked out from a character's records."""
import json
import sys
import inventory as I

LUA = r"""
(function()
  local function Esc(s) return (tostring(s):gsub('[%z\1-\31"\\]', function(c) return ('\\u%04x'):format(c:byte()) end)) end
  local function J(v)
    if type(v) == 'table' then
      if #v > 0 or next(v) == nil then local o = {} for i, x in ipairs(v) do o[i] = J(x) end return '[' .. table.concat(o, ',') .. ']' end
      local o = {} for k, x in pairs(v) do if type(x) ~= 'function' then o[#o + 1] = '"' .. Esc(k) .. '":' .. J(x) end end return '{' .. table.concat(o, ',') .. '}'
    elseif type(v) == 'number' or type(v) == 'boolean' then return tostring(v) end
    return '"' .. Esc(v) .. '"'
  end
  local rec, DL = ns.Chron.book.dg.rec, ns.DungeonLore
  local out = { mate = { runs = 0, bosses = 0, at = {}, last = 0, won = 0 } }
  for _, o in ipairs(rec.rows) do
    if o.name == 'Blackrock Spire' then
      local b = { runs = o.runs, secs = o.secs, cn = o.cn, csecs = o.csecs, deaths = o.deaths, gold = o.gold, kills = o.kills, bosses = {}, fast = {}, last = 0, total = {} }
      for n, k in pairs(o.bosses) do b.bosses[#b.bosses + 1] = { n, k } end
      for k, f in pairs(o.fast or {}) do b.fast[#b.fast + 1] = { DL.FullName(o.id, k), f.len, f.t } end
      for _, r in ipairs(o.log) do b.last = math.max(b.last, r.t) end
      local info = DL.Adopt(o.id, o.name)
      b.info = J(info):sub(1, 3000)
      out.brs = b
    end
    for _, r in ipairs(o.log or {}) do
      for _, p in ipairs(r.party or {}) do
        if p.full == 'Danika Patrik' or p.name == 'Danika' then
          local m = out.mate
          m.runs, m.bosses, m.last = m.runs + 1, m.bosses + #(r.bosses or {}), math.max(m.last, r.t)
          m.at[o.name] = (m.at[o.name] or 0) + 1
          if r.t == m.last then m.lastAt = o.name end
        end
      end
      if o.name == 'Scholomance' then
        local n = 0 for _, d in ipairs(r.drops or {}) do if d.me then n = n + 1 end end
        if n >= 9 then
          local feats = {}
          for _, k in ipairs(r.feats or {}) do for _, f in ipairs(DL.Feats(o.id)) do if f.key == k then feats[#feats + 1] = f.name end end end
          out.run = { t = r.t, len = r.len, bosses = #r.bosses, deaths = r.deaths, kills = r.kills, gold = r.gold, party = r.party, drops = r.drops, feats = feats, best = o.best, est = r.estimated }
        end
        for _, d in ipairs(r.drops or {}) do if tostring(d.item):find('Headmaster') then out.charge = d out.charge_t = r.t end end
      end
      if o.raid then for _, d in ipairs(r.drops or {}) do
        if tostring(d.item):find('Lockbox') then out.box = d if d.boss and d.boss:find('Eclipse') then out.lock = d end end if tostring(d.item):find('Starshaper') then out.star = d end end end
    end
  end
  for _, m in ipairs(rec.mateList) do if m.name == 'Danika' then out.mate.total = m.n end end
  local M = ns.Battle.Store().matches
  local m = M[#M]
  out.match = { at = m.at, honor = m.honor, hk = m.hk, score = m.score, place = m.place, road = m.road }
  return J(out)
end)()
"""
wow, typ = I.boot(sys.argv[1])
wow.run("ns.Chron.Go('dungeons')")
f = json.loads(wow.eval(LUA))
json.dump(f, open(sys.argv[2], "w", encoding="utf-8"), ensure_ascii=False, indent=1)
for k in f:
    print(k, json.dumps(f[k], ensure_ascii=False)[:1500])
