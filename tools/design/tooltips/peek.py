"""Print a Lua expression's table from a real character's booted book: python peek.py Char-Name 'code that returns a string'"""
import sys
import inventory as I
DUMP = r"""
function __D(v, d, ind) d, ind = d or 3, ind or '' if type(v) ~= 'table' then return tostring(v) end if d == 0 then return '{..}' end
  local ks, o = {}, {} for k in pairs(v) do ks[#ks + 1] = k end table.sort(ks, function(a, b) return tostring(a) < tostring(b) end)
  for i, k in ipairs(ks) do if i > 40 then o[#o + 1] = '... ' .. #ks break end o[#o + 1] = tostring(k) .. '=' .. __D(v[k], d - 1, ind) end return '{' .. table.concat(o, ', ') .. '}' end
"""
wow, typ = I.boot(sys.argv[1])
wow.run(DUMP)
wow.run("ns.Chron.Go('dungeons')")
for code in sys.argv[2:]:
    print(wow.eval("(function() " + code + " end)()"))
    print("--")
