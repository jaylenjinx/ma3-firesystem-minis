-- Position groups (Lyn 2026-12-02): fixtures like the Mini B and the R2X keep pan / tilt on their
-- master instance, so a picker row can use another group (the masters) for its positions and
-- position FX, while the row's group button stays the row's own group.
local ma = require("ma_stub")

local function build(posGroups, groups)
  local stub, main = ma.load("FSPositionPicker")
  stub.objects["Group 3"] = "Front Masters"
  if groups then stub.vars["FSPP_groups"] = groups end
  stub.answer = function(t)
    local r = {result = 1, inputs = {}, states = {}}
    for _, i in ipairs(t and t.inputs or {}) do r.inputs[i.name] = i.value end
    if posGroups and r.inputs["Position groups"] ~= nil then r.inputs["Position groups"] = posGroups end
    return r
  end
  main(nil, "")
  return stub
end
local function seqNamed(stub, label)
  for _, c in ipairs(stub.cmds) do
    local no = c:match('^Label Sequence (%d+) "' .. label:gsub("%p", "%%%0") .. '"$')
    if no then return tonumber(no) end
  end
end
local function has(stub, s)
  for _, c in ipairs(stub.cmds) do if c == s then return true end end
  return false
end
local function firstPan(stub, row)
  for _, c in ipairs(stub.cmds) do
    local no = c:match('^Label Sequence (%d+) "FS PP ' .. row .. ' Pan [^"]*"$')
    if no then return tonumber(no) end
  end
end
local function firstFx(stub, row)
  for _, c in ipairs(stub.cmds) do
    local no = c:match('^Label Sequence (%d+) "FS PP ' .. row .. ' .- FX"$')
    if no then return tonumber(no) end
  end
end

test("the Position Picker asks for position groups, empty by default", function()
  local stub, main = ma.load("FSPositionPicker")
  local seen
  stub.answer = function(t)
    for _, i in ipairs(t and t.inputs or {}) do if i.name == "Position groups" then seen = i.value end end
    return {result = 0, inputs = {}, states = {}}
  end
  main(nil, "")
  t.eq(seen, "")
end)

test("a row with a position group puts that group on its positions and position FX", function()
  local stub = build("1=3")
  local pan, fx = firstPan(stub, "Front"), firstFx(stub, "Front")
  t.ok(pan and fx, "no Front pan / FX button")
  t.ok(has(stub, string.format("Assign Group 3 At Sequence %d Cue 1 Part 0.1", pan)), "Front pan isn't on Group 3")
  t.ok(not has(stub, string.format("Assign Group 1 At Sequence %d Cue 1 Part 0.1", pan)), "Front pan still on Group 1")
  t.ok(has(stub, string.format("Assign Group 3 At Sequence %d Cue 1 Part 0.1", fx)), "Front FX isn't on Group 3")
  -- the other row keeps its own group
  local back = firstPan(stub, "Back")
  t.ok(has(stub, string.format("Assign Group 2 At Sequence %d Cue 1 Part 0.1", back)), "Back pan isn't on Group 2")
  -- the row's group button is still the row's group
  t.ok(has(stub, "Assign Group 1 At Layout " .. (stub.G.GetVar(stub.G.GlobalVars(), "FSPP_layout") or "?")), "no Group 1 button")
  -- the presets are stored for the masters too
  t.ok(has(stub, "Group 1 + 3 + 2"), "presets not stored with the master group selected")
  t.eq(stub.vars["FSPP_posgroups"], "1=3")
end)

test("a position group that doesn't exist is left out", function()
  local stub = build("1=9")
  local pan = firstPan(stub, "Front")
  t.ok(has(stub, string.format("Assign Group 1 At Sequence %d Cue 1 Part 0.1", pan)), "Front pan left without its group")
end)

-- Lyn 2026-12-03: the pan fans were wrong. FS Presets (first in Re-run all, Remake existing on)
-- made the position presets again for the row groups only, so the masters lost their fans.
-- Every preset build takes the Position Picker's master groups along, each after its group.
test("FS Presets stores the position presets with the Position Picker's master groups too", function()
  local stub, main = ma.load("FSPresets")
  stub.objects["Group 3"] = "Front Masters"
  stub.vars["FSPP_posgroups"] = "1=3"
  stub.vars["FSP_groups"] = "1 Thru 2"
  main(nil, "")
  local fan
  for k, c in ipairs(stub.cmds) do
    if c:find("^Label Preset 2%.%d+ \"FS Fan Out\"$") then fan = k break end
  end
  t.ok(fan, "no Fan Out preset")
  local seen = {}
  for k = fan, 1, -1 do
    if stub.cmds[k]:find("^Store Preset") and k < fan - 1 then break end
    local g = stub.cmds[k]:match("^Group (%d+)$")
    if g then seen[#seen + 1] = g end
  end
  -- (walked backwards: group 3, the master, is fanned after group 1)
  t.ok(table.concat(seen, ","):find("^2,3,1") ~= nil, "Fan Out doesn't fan Group 3 after Group 1: " .. table.concat(seen, ","))
end)

-- Lyn 2026-12-03: the row's MAtricks (wings, groups, blocks...) are for the position FX; on the
-- pans / tilts they turned the fans into something else. The pans / tilts get a MAtricks of their
-- own (after the FX ones), set only by the Delay button at the end of the pan / tilt rows.
local function mtxOf(stub, seq, cue)
  for _, c in ipairs(stub.cmds) do
    local m = c:match(string.format("^Assign MAtricks (%%d+) At Sequence %d Cue %d Part 0%%.1$", seq, cue))
    if m then return tonumber(m) end
  end
end
test("the pan / tilt buttons use their own MAtricks, not the position FX one", function()
  local stub = build(nil, "1 Thru 2")
  local mx0 = tonumber(stub.vars["FSPP_mtx"])
  local pan, fx, back = firstPan(stub, "Front"), firstFx(stub, "Front"), firstPan(stub, "Back")
  t.ok(pan and fx and back, "no Front pan / FX button")
  t.eq(mtxOf(stub, fx, 1), mx0)
  local n = 2  -- (2 rows: the FX MAtricks are mx0, mx0 + 1, the positions' come after them)
  t.eq(mtxOf(stub, pan, 1), mx0 + n)
  t.eq(mtxOf(stub, pan, 2), mx0 + n)
  t.eq(mtxOf(stub, back, 1), mx0 + n + 1)
  t.ok(has(stub, string.format('Label MAtricks %d "FS PP Front Pos"', mx0 + n)), "position MAtricks not made")
end)

test("the pan / tilt rows have a Delay button that sets the positions' MAtricks", function()
  local stub = build(nil, "1 Thru 2")
  local mx0 = tonumber(stub.vars["FSPP_mtx"])
  local d = seqNamed(stub, "FS PP Pos Front Delay")
  t.ok(d, "no position Delay button")
  local found
  for _, c in ipairs(stub.cmds) do
    if c:find(string.format('Set Sequence %d Cue 2 Part 0 Property "Command"', d), 1, true)
      and c:find(string.format("Set MAtricks %d Property", mx0 + 2), 1, true) then found = true end
  end
  t.ok(found, "Delay doesn't set MAtricks " .. (mx0 + 2))
  -- and the FX rows' Wings still mirror the FX MAtricks, not the positions'
  t.eq(stub.vars["FSPP_L" .. stub.vars["FSPP_layout"] .. "_g1_sym"], string.format("Set MAtricks %d Property PhaserTransform None", mx0))
end)
