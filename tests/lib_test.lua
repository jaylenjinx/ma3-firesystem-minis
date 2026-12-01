-- Shared tool code (src/lib) that needs nothing from MA, reached through ma_stub.find.
local ma = require("ma_stub")
local stub, main = ma.load("FSPresets")
main(nil, "")  -- builds the plugin's own copy of the FireSystem modules (env)
local function f(name) return assert(ma.find(main, name), name .. " not found") end

test("parseGroups reads Thru, dashes, commas and spaces", function()
  local parseGroups = f("parseGroups")
  t.eq(parseGroups("1 Thru 4 + 7"), {1, 2, 3, 4, 7})
  t.eq(parseGroups("1-3,5"), {1, 2, 3, 5})
  t.eq(parseGroups("2 1 2"), {2, 1})
  t.eq(parseGroups("4 thru 2"), {2, 3, 4})
  t.eq(parseGroups(""), {})
end)

test("poolOf: phasers go in All, static presets in the pool of their attributes", function()
  local poolOf = f("poolOf")
  t.eq(poolOf({"Step 1", 'Attribute "Dimmer" At 0'}), 21)
  t.eq(poolOf({'Attribute "Dimmer" At 50'}), 1)
  t.eq(poolOf({'Attribute "Pan" At 10', 'Attribute "Tilt" At 20'}), 2)
  t.eq(poolOf({'Attribute "ColorRGB_R" At 100', '?Attribute "ColorRGB_W" At 0'}), 4)
  t.eq(poolOf({'Attribute "Dimmer" At 100', 'Attribute "ColorRGB_R" At 100'}), 21, "mixed pools")
  t.eq(poolOf({'Attribute "Mystery" At 1'}), 21, "unknown attribute")
end)

test("every planned preset has its own number in its pool", function()
  local recs = f("plan")(f("env"), false)
  local seen = {}
  for _, r in ipairs(recs) do
    local k = r.pool .. "." .. r.no
    t.ok(not seen[k], "Preset " .. k .. " planned twice (" .. r.label .. ")")
    seen[k] = true
  end
end)

test("the colour-only plan numbers colours the same as the full plan", function()
  local plan, E = f("plan"), f("env")
  local full = {}
  for _, r in ipairs(plan(E, false)) do if r.pool == 4 then full[r.label] = r.no end end
  for _, r in ipairs(plan(E, true)) do
    t.eq(r.no, full[r.label], "colour " .. r.label)
  end
end)

test("Figure 8: a position FX in three sizes, at fixed numbers in the All pool (21.801-803)", function()
  local plan, E = f("plan"), f("env")
  local groups = E.CFG.GROUPS
  -- the per-group strobe presets come before it in the All pool, and each tool plans with its own
  -- groups (FS Bumps with the bump groups): numbered after them, the Position Picker's Figure 8 landed
  -- on FS Bumps' strobe presets in a show with more bump groups, so it played a strobe (Lyn 2026-12-01)
  local byGroups = {}
  for _, gs in ipairs({{groups[1]}, groups, {1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12}}) do
    E.CFG.GROUPS = gs
    local nos, other = {}, {}
    for _, r in ipairs(plan(E, false)) do
      if r.label:find("^Figure 8") then nos[r.label] = r.no
      elseif r.pool == 21 then other[r.no] = r.label end
    end
    for i, l in ipairs({"Figure 8 -", "Figure 8", "Figure 8 +"}) do
      t.eq(nos[l], 800 + i, l .. " with " .. #gs .. " groups")
      t.ok(not other[800 + i], l .. " shares 21." .. (800 + i) .. " with " .. tostring(other[800 + i]))
    end
    byGroups[#byGroups + 1] = nos
  end
  E.CFG.GROUPS = groups
  local recs = plan(E, false)
  local fig = {}
  for _, r in ipairs(recs) do if r.label:find("^Figure 8") then fig[r.label] = r end end
  for _, l in ipairs({"Figure 8 -", "Figure 8", "Figure 8 +"}) do
    t.eq(fig[l].pool, 21, l .. " pool")
    t.eq(fig[l].fam, "pfx", l .. " family")
  end
  -- the shape: pan once round, tilt twice (a sideways 8), on the Relative layer, 12 steps
  local pan, tilt, steps = {}, {}, 0
  for _, line in ipairs(fig["Figure 8"].lines) do
    if line:match("^Step %d+$") then steps = steps + 1 end
    local p = line:match('^Attribute "Pan" At Relative (%-?[%d%.]+)$')
    local tl = line:match('^Attribute "Tilt" At Relative (%-?[%d%.]+)$')
    if p then pan[#pan + 1] = tonumber(p) end
    if tl then tilt[#tilt + 1] = tonumber(tl) end
  end
  t.eq(steps, 11, "Step 2-12")
  t.eq(#pan, 12) t.eq(#tilt, 12)
  t.eq(fig["Figure 8"].lines[1], "Relative")
  local function crossings(v)
    local n = 0
    for i = 1, #v do local a, b = v[i], v[i % #v + 1] if a <= 0 and b > 0 then n = n + 1 end end
    return n
  end
  t.eq(crossings(pan), 1, "pan goes round once")
  t.eq(crossings(tilt), 2, "tilt goes round twice")
  local function span(v) local lo, hi = math.huge, -math.huge for _, x in ipairs(v) do lo, hi = math.min(lo, x), math.max(hi, x) end return hi - lo end
  local small, big = {}, {}
  for _, line in ipairs(fig["Figure 8 -"].lines) do local p = line:match('^Attribute "Pan" At Relative (%-?[%d%.]+)$') if p then small[#small + 1] = tonumber(p) end end
  for _, line in ipairs(fig["Figure 8 +"].lines) do local p = line:match('^Attribute "Pan" At Relative (%-?[%d%.]+)$') if p then big[#big + 1] = tonumber(p) end end
  t.ok(span(small) < span(pan) and span(pan) < span(big), "sizes - < normal < +")
end)

test("apClear moves a tool's appearances out of FS Icons' disc slots", function()
  local _, cfx = ma.load("FSColourFX")   -- (FS Presets has no appearances)
  local apClear = assert(ma.find(cfx, "apClear"), "apClear not found")
  t.eq(apClear(101, 10), 101)
  t.eq(apClear(1000, 6), 1000)
  t.eq(apClear(2000, 50), 2901, "FireSystem's icon / text / swatch discs 2001-2900")
  t.eq(apClear(2500, 140), 2901)
  t.eq(apClear(3990, 20), 4241, "number discs 4001-4240")
  t.eq(apClear(4500, 20), 4500)
  t.eq(apClear(8450, 20), 8450)
  t.eq(apClear(8490, 20), 8490, "no room after 8501+: left where it is (the clash check says so)")
end)
