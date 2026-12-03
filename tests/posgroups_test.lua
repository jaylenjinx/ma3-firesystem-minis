-- Position groups (Lyn 2026-12-02): fixtures like the Mini B and the R2X keep pan / tilt on their
-- master instance, so a picker row can use another group (the masters) for its positions and
-- position FX, while the row's group button stays the row's own group.
local ma = require("ma_stub")

local function build(posGroups)
  local stub, main = ma.load("FSPositionPicker")
  stub.objects["Group 3"] = "Front Masters"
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
