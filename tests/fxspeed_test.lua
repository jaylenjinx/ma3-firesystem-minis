-- FX speed multipliers (each FX row's Speed button), FS LOS blocks, more tilts.
local ma = require("ma_stub")

local function build(tool)
  local stub, main = ma.load(tool)
  main(nil, "")
  return stub
end
local function seqNamed(stub, label)
  for _, c in ipairs(stub.cmds) do
    local no = c:match('^Label Sequence (%d+) "' .. label:gsub("%p", "%%%0") .. '"$')
    if no then return tonumber(no) end
  end
end
-- the command of cue k of sequence seq
local function cueCmdOf(stub, seq, k)
  local got
  for _, c in ipairs(stub.cmds) do
    if c:find("^Set Sequence " .. seq .. " Cue " .. k .. " Part 0 Property \"Command\" ") then got = c end
  end
  return got
end

for _, x in ipairs({{"FSDimmerFX", "FS DF Front Speed"}, {"FSColourFX", "FS CF Front Speed"},
                    {"FSPositionPicker", "FS PP Front Speed"}}) do
  test(x[1] .. ": each FX row has a Speed button that scales its FX (x1 x2 x4 1/4 1/2)", function()
    local stub = build(x[1])
    local s = seqNamed(stub, x[2])
    t.ok(s, "no " .. x[2])
    for k, sc in ipairs({"One", "Mul2", "Mul4", "Div4", "Div2"}) do
      local c = cueCmdOf(stub, s, k)
      t.ok(c and c:find("SpeedScale", 1, true) and c:find(sc, 1, true), x[2] .. " cue " .. k .. ": " .. tostring(c))
    end
    t.ok(seqNamed(stub, (x[2]:gsub("Front", "ALL"))), "no ALL Speed")
  end)
end

test("FS LOS: each bank has Blocks 0 and a Blocks input (XBlock on the bank's MAtricks)", function()
  local stub = build("FSLOS")
  local have = {}
  for _, c in ipairs(stub.cmds) do
    local l = c:match('^Label Macro %d+ "(FS LO LOS%d Blocks.-)"$')
    if l then have[l] = true end
  end
  for _, l in ipairs({"FS LO LOS1 Blocks 0", "FS LO LOS1 Blocks", "FS LO LOS2 Blocks"}) do t.ok(have[l], "no " .. l) end
end)

test("FS Presets / Position Picker: more tilts, in angle order", function()
  local stub = build("FSPositionPicker")
  local want = {"Tilt -90", "Tilt -60", "Tilt -45", "Tilt -30", "Tilt Back", "Tilt -10", "Tilt Down", "Tilt 10", "Tilt 15",
                "Tilt 20", "Tilt 30", "Tilt 45", "Tilt 60", "Tilt 75", "Tilt Flat"}
  local order = {}
  for _, c in ipairs(stub.cmds) do
    local n = c:match('^Label Sequence %d+ "FS PP Front (Tilt.-)"$')
    if n and not n:find(" FX$") then order[#order + 1] = n end
  end
  t.eq(order, want)
end)

test("FS Position Picker: a Figure 8 FX button after Circle", function()
  local stub = build("FSPositionPicker")
  local order = {}
  for _, c in ipairs(stub.cmds) do
    local n = c:match('^Label Sequence %d+ "FS PP Front (.-) FX"$')
    if n then order[#order + 1] = n end
  end
  t.eq(order[#order], "Figure 8", table.concat(order, ", "))
  t.eq(order[#order - 1], "Circle")
end)

-- the element a sequence was placed as, and whether its Action was set to Goto
local function actionOf(stub, seq)
  local placed
  for _, c in ipairs(stub.cmds) do
    if c:find("^Assign Sequence " .. seq .. " At Layout %d+$") then placed = true
    elseif placed and c:find("^Assign ") then return nil
    elseif placed then
      local a = c:match('^Set Layout %d+%.%d+ Property "Action" "(%a+)"$')
      if a then return a end
    end
  end
end
local function cueCount(stub, seq)
  local n = 0
  for _, c in ipairs(stub.cmds) do
    local k = tonumber(c:match("^Store Sequence " .. seq .. " Cue (%d+) /Overwrite$"))
    if k and k > n then n = k end
  end
  return n
end

for _, x in ipairs({{"FSPositionPicker", "FS PP"}, {"FSDimmerFX", "FS DF"}, {"FSColourFX", "FS CF"}}) do
  test(x[1] .. ": Wings, Groups, Blocks and Phase are Goto lists with an Enter cue for any number", function()
    local stub = build(x[1])
    for _, m in ipairs({{"Wings", "XWings"}, {"Groups", "XGroup"}, {"Blocks", "XBlock"}, {"Phase", "PhaseToX"}}) do
      for _, row in ipairs({"Front", "ALL"}) do
        local s = seqNamed(stub, x[2] .. " " .. row .. " " .. m[1])
        t.ok(s, "no " .. row .. " " .. m[1])
        t.eq(actionOf(stub, s), "Goto", row .. " " .. m[1] .. " action")
        local n = cueCount(stub, s)
        local lab = false
        for _, c in ipairs(stub.cmds) do
          if c == string.format('Label Sequence %d Cue %d "Enter %s"', s, n, m[1]) then lab = true end
        end
        t.ok(lab, row .. " " .. m[1] .. ": last cue isn't Enter " .. m[1])
        local c = cueCmdOf(stub, s, n)
        local var = c and c:match("SetGlobalVariable '(FS%u+_[%w_]+)' %('" .. m[1] .. "'%)")
        t.ok(var, row .. " " .. m[1] .. ": no number popup: " .. tostring(c))
        t.ok(c:find("'" .. m[2] .. "' $" .. var, 1, true), row .. " " .. m[1] .. ": doesn't set " .. m[2] .. ": " .. c)
        t.ok(c:find("'CustomTextText' $" .. var, 1, true), row .. " " .. m[1] .. ": button text")
      end
    end
    -- the rest still cycle
    local f = seqNamed(stub, x[2] .. " Front Speed")
    t.eq(actionOf(stub, f), nil, "Speed is still a cycling button")
  end)
end
