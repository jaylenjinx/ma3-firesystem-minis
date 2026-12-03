-- Pixel FX: an Axis button (X / Y) per row switches the row's MAtricks buttons between the X and
-- Y axis, with no plugin at run time (Lyn 2026-12-02): every MAtricks cue sets its setting on
-- both axes and then runs the row's "clear the other axis" command from a global variable; the
-- Axis button swaps those commands and replays each MAtricks button's current cue.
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
local function cueCmdOf(stub, seq, k)
  local got
  for _, c in ipairs(stub.cmds) do
    if c:find("^Set Sequence " .. seq .. " Cue " .. k .. " Part 0 Property \"Command\" ") then got = c end
  end
  return got
end
local function cueLabels(stub, seq)
  local l = {}
  for _, c in ipairs(stub.cmds) do
    local k, n = c:match("^Label Sequence " .. seq .. ' Cue (%d+) "(.-)"$')
    if k then l[tonumber(k)] = n end
  end
  return l
end
local function has(s, sub) return s ~= nil and s:find(sub, 1, true) ~= nil end

for _, x in ipairs({{"FSPositionPicker", "FS PP"}, {"FSDimmerFX", "FS DF"}, {"FSColourFX", "FS CF"}}) do
  test(x[1] .. ": an Axis button per row switches its MAtricks between X and Y", function()
    local stub = build(x[1])
    local ax = seqNamed(stub, x[2] .. " Front Axis")
    local wings = seqNamed(stub, x[2] .. " Front Wings")
    local delay = seqNamed(stub, x[2] .. " Front Delay")   -- (Colour FX has none)
    t.ok(ax and wings, "no Front Axis / Wings")
    local labs = cueLabels(stub, ax)
    t.eq(labs[1], "Axis X") t.eq(labs[2], "Axis Y")

    -- Wings 2 sets both axes, then clears the other one through the row's variable, and keeps its cue number
    local c = cueCmdOf(stub, wings, 2)
    t.ok(has(c, "'XWings' '2'") and has(c, "'YWings' '2'"), "Wings 2: " .. tostring(c))
    local clear = c:match("%$(FS%u+_[%w_]+_xclr_Wings)")
    t.ok(clear, "Wings 2 runs no clear variable: " .. c)
    local cuev = c:match("SetGlobalVariable '(FS%u+_[%w_]+_cue_Wings)' '2'")
    t.ok(cuev, "Wings 2 doesn't keep its cue: " .. c)
    -- built on X: the clear variable takes Y off
    t.eq(stub.vars[clear], "Set MAtricks " .. c:match("Set MAtricks (%d+)") .. " Property YWings None")

    -- Axis Y: the clear commands take X off, then each MAtricks button replays its current cue
    local y = cueCmdOf(stub, ax, 2)
    t.ok(has(y, "SetGlobalVariable '" .. clear .. "' 'Set MAtricks"), "Axis Y doesn't set " .. clear .. ": " .. tostring(y))
    t.ok(has(y, "XWings None"), "Axis Y doesn't clear XWings: " .. y)
    t.ok(has(y, string.format("Goto Sequence %d Cue $%s", wings, cuev)), "Axis Y doesn't replay Wings: " .. y)
    t.ok(not has(y, "Speed"), "Axis Y replays Speed")
    local xc = cueCmdOf(stub, ax, 1)
    t.ok(has(xc, "YWings None"), "Axis X doesn't clear YWings: " .. tostring(xc))
    if delay then
      local d = cueCmdOf(stub, delay, 2)
      t.ok(has(d, "'DelayToX'") and has(d, "'DelayToY'"), "Delay on both axes: " .. tostring(d))
      t.ok(has(y, "DelayFromX None DelayToX None"), "Axis Y doesn't clear the X delay")
    end

    -- Enter: still the last cue; "Last typed" before it sets both axes from the typed number, no popup
    local wl = cueLabels(stub, wings)
    local n = #wl
    t.eq(wl[n], "Enter Wings")
    t.eq(wl[n - 1], "Last typed")
    local lt = cueCmdOf(stub, wings, n - 1)
    t.ok(lt and not lt:find("%(") and has(lt, "'XWings' $") and has(lt, "'YWings' $") and has(lt, "$" .. clear), "Last typed: " .. tostring(lt))
    local en = cueCmdOf(stub, wings, n)
    t.ok(has(en, "SetGlobalVariable '" .. cuev .. "' '" .. (n - 1) .. "'"), "Enter doesn't point the replay at Last typed: " .. tostring(en))

    -- ALL: Axis X / Y on every row
    local allAx = seqNamed(stub, x[2] .. " ALL Axis")
    t.ok(has(cueCmdOf(stub, allAx, 2), string.format("Goto Sequence %d Cue 2", ax)), "ALL Axis Y")
  end)
end

test("FS Bumps' and the colour picker's MAtricks buttons have no Axis button", function()
  for _, x in ipairs({{"FSBumps", "FS BS"}, {"FSColourPicker", "FS CP"}}) do
    local stub = build(x[1])
    t.ok(not seqNamed(stub, x[2] .. " Front Axis"), x[1])
  end
end)
