-- FS Utility: reimport the tools (console folder / USB / a typed folder), re-run the built ones,
-- delete everything they made.
local ma = require("ma_stub")

local function sent(stub, pattern)
  local l = {}
  for _, c in ipairs(stub.cmds) do if c:find(pattern) then l[#l + 1] = c end end
  return l
end
-- answer the utility's main dialog with `command` (its name) and its confirm dialog with its first button
local function pick(stub, command, inputs, states)
  stub.answer = function(t)
    local r = {result = t.commands and t.commands[1] and t.commands[1].value or 1, inputs = {}, states = {}}
    for _, i in ipairs(t.inputs or {}) do r.inputs[i.name] = i.value end
    for _, s in ipairs(t.states or {}) do r.states[s.name] = s.state end
    for _, c in ipairs(t.commands or {}) do if c.name == command then r.result = c.value end end
    for k, v in pairs(inputs or {}) do r.inputs[k] = v end
    for k, v in pairs(states or {}) do r.states[k] = v end
    return r
  end
end
local function tmpdir()
  local d = os.tmpname()
  os.remove(d)
  os.execute('mkdir -p "' .. d .. '/datapools/plugins"')
  return d
end
local function touch(path) local f = assert(io.open(path, "w")) f:write("x") f:close() end

test("FS Utility: its tool list is every other plugin in plugins/", function()
  local _, main = ma.load("FSUtility")
  local TOOLS = ma.find(main, "TOOLS")
  local names = {}
  for _, tl in ipairs(TOOLS) do names[tl.file:gsub("%.xml$", "")] = true end
  for _, tool in ipairs(ma.tools()) do
    if tool ~= "FSUtility" then t.ok(names[tool], tool .. " is not in FS Utility's list") end
  end
  for n in pairs(names) do
    local f = io.open("plugins/" .. n .. ".xml")
    t.ok(f, n .. ".xml is not in plugins/")
    local x = f:read("a") f:close()
    for _, tl in ipairs(TOOLS) do
      if tl.file == n .. ".xml" then t.ok(x:find('Name="' .. tl.name .. '"', 1, true), tl.name .. " is not " .. n .. ".xml's name") end
    end
  end
  t.eq(TOOLS[#TOOLS].name, "FS Icons", "FS Icons runs last")
  t.eq(TOOLS[1].name, "FS Presets", "FS Presets runs first")
end)

test("FS Utility: Re-run all runs only the tools that were built, in order, with \"rebuild\"", function()
  local stub, main = ma.load("FSUtility")
  stub.vars.FSP_groups = "1 Thru 2"
  stub.vars.FSLO_groups = "1 Thru 2"
  stub.vars.FSIC_keep = "0"
  pick(stub, "Re-run all")
  main(nil, "")
  t.eq(sent(stub, "^Plugin "), {'Plugin "FS Presets" "rebuild"', 'Plugin "FS LOS" "rebuild"', 'Plugin "FS Icons" "rebuild"'})
end)

test("a tool run with \"rebuild\" answers its own dialogs: no popups, and it builds", function()
  local stub, main = ma.load("FSLOS")
  local asked = 0
  stub.answer = function() asked = asked + 1 return {result = 0} end
  main(nil, "rebuild")
  t.eq(asked, 0, "MessageBox was shown")
  t.ok(#sent(stub, "^Store Layout") > 0, "nothing built")
  -- and the next normal run asks again
  main(nil, "")
  t.ok(asked > 0, "MessageBox stayed replaced")
end)

-- Lyn 2026-12-02: after Re-run all, the tools' dialogs stayed skipped. The plugins share MA's
-- globals and Re-run all's Plugin commands run side by side (MA runs each plugin as its own task,
-- and a command can hand over to another one): a second tool's rebuild starts while the first is
-- still going, saves the first one's auto-answer as "the real MessageBox", and puts that back once
-- the first has finished. A rebuild must not touch the global MessageBox at all.
test("rebuilds running side by side leave MessageBox as it was", function()
  local stub, los = ma.load("FSLOS")
  local bumps = ma.loadInto(stub, "FSBumps")
  local real = stub.G.MessageBox
  local cmd = stub.G.Cmd
  stub.G.Cmd = function(c)
    if coroutine.isyieldable() then coroutine.yield() end
    return cmd(c)
  end
  local a = coroutine.create(function() los(nil, "rebuild") end)
  local b = coroutine.create(function() bumps(nil, "rebuild") end)
  assert(coroutine.resume(a))   -- LOS starts and waits on its first command
  assert(coroutine.resume(b))   -- Bumps starts meanwhile
  while coroutine.status(a) ~= "dead" do assert(coroutine.resume(a)) end   -- LOS finishes first
  while coroutine.status(b) ~= "dead" do assert(coroutine.resume(b)) end
  stub.G.Cmd = cmd
  t.ok(rawequal(stub.G.MessageBox, real), "the global MessageBox was left changed")
  local asked = 0
  stub.answer = function() asked = asked + 1 return {result = 0} end
  los(nil, "")
  bumps(nil, "")
  t.eq(asked, 2, "a normal run after the rebuilds didn't ask")
end)

test("FS Utility: Delete all removes the tools' own objects and settings, and leaves the rest", function()
  local stub, los = ma.load("FSLOS")
  los(nil, "")
  local util = ma.loadInto(stub, "FSUtility")
  stub.objects["Sequence 1"] = "My chase"
  stub.objects["Appearance 9101"] = "FS ic tilt_m90 on"
  stub.objects["Image 3.3101"] = "FS fs_m_tilt_m90"
  stub.objects["Appearance 2001"] = "FS r sine i"
  local presets = 0
  for p, v in pairs(stub.objects) do if p:find("^Preset [1-6]%.") and type(v) == "string" and not v:find("^FS LO") then presets = presets + 1 end end
  t.ok(presets > 0 and stub.vars.FSLO_groups, "LOS didn't build")
  pick(stub, "Delete all")
  util(nil, "")
  for p, v in pairs(stub.objects) do
    t.ok(not (type(v) == "string" and v:find("^FS LO ")), "left " .. p .. " " .. tostring(v))
  end
  t.eq(stub.objects["Sequence 1"], "My chase")
  t.eq(stub.objects["Appearance 9101"], nil, "FS Icons' disc")
  t.eq(stub.objects["Image 3.3101"], nil, "FS Icons' image")
  t.eq(stub.objects["Appearance 2001"], "FS r sine i", "FireSystem's shared disc (not ticked)")
  local left = 0
  for p, v in pairs(stub.objects) do if p:find("^Preset [1-6]%.") and type(v) == "string" then left = left + 1 end end
  t.eq(left, presets, "FS Presets' presets (not ticked)")
  for k in pairs(stub.vars) do t.ok(not k:find("^FSLO_"), "left var " .. k) end
  t.ok(#sent(stub, "^Delete Image 3%.3101 /NC$") == 1, "image deleted one by one")
end)

test("FS Utility: Delete all with both boxes ticked also takes the shared presets and discs", function()
  local stub, pre = ma.load("FSPresets")
  pre(nil, "")
  local util = ma.loadInto(stub, "FSUtility")
  stub.objects["Appearance 2001"] = "FS r sine i"
  stub.objects["Appearance 5"] = "Blue"
  pick(stub, "Delete all", nil, {["Also FS Presets' presets"] = true, ["Also FireSystem's shared icon discs"] = true})
  util(nil, "")
  for p, v in pairs(stub.objects) do
    t.ok(not (p:find("^Preset") and type(v) == "string" and v:find("^FS ")), "left " .. p .. " " .. tostring(v))
  end
  t.eq(stub.objects["Appearance 2001"], nil)
  t.eq(stub.objects["Appearance 5"], "Blue")
  t.eq(stub.vars.FSP_groups, nil)
end)

test("FS Utility: Cancel on the delete confirm deletes nothing", function()
  local stub, los = ma.load("FSLOS")
  los(nil, "")
  local util = ma.loadInto(stub, "FSUtility")
  local n = 0
  stub.answer = function(t)
    n = n + 1
    if n == 1 then for _, c in ipairs(t.commands) do if c.name == "Delete all" then return {result = c.value, inputs = {}, states = {}} end end end
    return {result = 0, inputs = {}, states = {}}
  end
  util(nil, "")
  t.eq(#sent(stub, "^Delete "), 0)
end)

test("FS Utility: Reimport from console replaces each tool in its own slot, new ones in free slots", function()
  local lib = tmpdir()
  local dir = lib .. "/datapools/plugins"
  touch(dir .. "/FSLOS.xml") touch(dir .. "/FSLOS.lua")
  touch(dir .. "/FSPresets.xml") touch(dir .. "/FSPresets.lua")
  local stub, main = ma.load("FSUtility")
  stub.G.GetPath = function() return lib end
  stub.objects["Plugin 1"] = "FS Utility"
  stub.objects["Plugin 7"] = "FS LOS"
  pick(stub, "Reimport from console")
  main(nil, "")
  t.eq(sent(stub, "Plugin %d"), {
    'Import Plugin 2 /File "FSPresets.xml" /Path "' .. dir .. '" /NoConfirm',
    'Delete Plugin 7 /NC',
    'Import Plugin 7 /File "FSLOS.xml" /Path "' .. dir .. '" /NoConfirm',
  })
  os.execute('rm -rf "' .. lib .. '"')
end)

test("FS Utility: Reimport from USB takes a typed folder, and says when nothing is there", function()
  local lib = tmpdir()
  local dir = lib .. "/datapools/plugins"
  touch(dir .. "/FSBumps.xml") touch(dir .. "/FSBumps.lua")
  local stub, main = ma.load("FSUtility")
  pick(stub, "Reimport from USB", {["USB folder"] = dir})
  main(nil, "")
  t.eq(sent(stub, "^Import Plugin"), {'Import Plugin 1 /File "FSBumps.xml" /Path "' .. dir .. '" /NoConfirm'})
  local s2, m2 = ma.load("FSUtility")
  pick(s2, "Reimport from USB", {["USB folder"] = ""})
  m2(nil, "")
  t.eq(#sent(s2, "^Import"), 0)
  t.ok((s2.messages[#s2.messages] or ""):find("No FS plugin files"), s2.messages[#s2.messages])
  os.execute('rm -rf "' .. lib .. '"')
end)

test("a tool run with \"rebuild 7000\" puts its layout and every First ... number at 7000", function()
  local stub, main = ma.load("FSLOS")
  main(nil, "rebuild 7000")
  t.ok(#sent(stub, "^Store Layout 7000") > 0, "layout not at 7000")
  t.ok(#sent(stub, "^Store Sequence 7000 ") > 0, "sequences don't start at 7000")
  t.ok(#sent(stub, "^Store Sequence 1%d%d ") == 0, "a sequence left at 101+")
  t.ok(#sent(stub, "^Store Macro 7000") > 0, "macros don't start at 7000")
  t.ok(#sent(stub, "^Store MAtricks 7000") > 0, "MAtricks don't start at 7000")
  t.ok(#sent(stub, "^Store Preset 21%.7000") > 0, "the LOS preset isn't at 21.7000")
  t.eq(tostring(stub.vars.FSLO_layout), "7000", "saved layout")
  t.eq(tostring(stub.vars.FSLO_seq), "7000", "saved first sequence")
  -- a plain rebuild afterwards stays there
  stub.cmds = {}
  main(nil, "rebuild")
  t.ok(#sent(stub, "Layout 7000") > 0 and #sent(stub, "Layout 1[ .]") == 0, "plain rebuild moved it")
end)

test("FS Utility: Delete + rebuild all clears the old objects, keeps the settings, and renumbers 1000 apart", function()
  local stub, los = ma.load("FSLOS")
  los(nil, "")
  local util = ma.loadInto(stub, "FSUtility")
  for _, k in ipairs({"FSP_groups", "FSDF_groups", "FSPP_groups", "FSIC_keep"}) do stub.vars[k] = "1" end
  stub.objects["Sequence 1"] = "My chase"
  stub.cmds = {}
  pick(stub, "Delete + rebuild all", {["Renumber from"] = "1000", ["Gap"] = "1000"})
  util(nil, "")
  for p, v in pairs(stub.objects) do
    t.ok(not (type(v) == "string" and v:find("^FS LO ")), "left " .. p .. " " .. tostring(v))
  end
  t.eq(stub.objects["Sequence 1"], "My chase")
  t.ok(stub.vars.FSLO_groups, "LOS settings deleted: it wouldn't rebuild")
  -- every tool with numbers has its own fixed thousand (whether or not the others were built)
  -- (appearances half a gap in: 1000 / 2000 ... would be FireSystem's disc slots, which FS Icons uses)
  t.eq(sent(stub, "^Plugin "), {'Plugin "FS Presets" "rebuild"', 'Plugin "FS Dimmer FX" "rebuild 1000 1500"',
    'Plugin "FS Position Picker" "rebuild 4000 4500"', 'Plugin "FS LOS" "rebuild 7000 7500"', 'Plugin "FS Icons" "rebuild"'})
  -- deletes come before the rebuilds
  local lastDel, firstPlug = 0, math.huge
  for i, c in ipairs(stub.cmds) do
    if c:find("^Delete ") then lastDel = i end
    if c:find("^Plugin ") then firstPlug = math.min(firstPlug, i) end
  end
  t.ok(lastDel < firstPlug, "deleted after rebuilding")
end)

test("FS Utility: Delete + rebuild all with no number keeps each tool's numbers", function()
  local stub, util = ma.load("FSUtility")
  stub.vars.FSLO_groups = "1"
  pick(stub, "Delete + rebuild all", {["Renumber from"] = ""})
  util(nil, "")
  t.eq(sent(stub, "^Plugin "), {'Plugin "FS LOS" "rebuild"'})
end)

test("FS Utility: the main menu has a states box, and a box that returns 1 unseen does nothing", function()
  -- onPC returns 1 straight away, without showing, from a MessageBox with only buttons (Lyn
  -- 2026-12-01): a states box makes it show, and no button is 1 in case it is skipped anyway
  local stub, main = ma.load("FSUtility")
  stub.vars.FSLO_groups = "1"
  local menu
  stub.answer = function(t)
    menu = menu or t
    return {result = 1, inputs = {}, states = {}}
  end
  main(nil, "")
  t.ok(menu.states and #menu.states > 0, "main menu has no states")
  for _, c in ipairs(menu.commands) do t.ok(c.value ~= 1, c.name .. " is button 1") end
  t.eq(#stub.cmds, 0, "a skipped menu ran something")
end)

test("FS Utility: the Report state off builds without the closing message", function()
  local stub, main = ma.load("FSUtility")
  stub.vars.FSLO_groups = "1"
  pick(stub, "Re-run all", nil, {["Show a report when done"] = false})
  main(nil, "")
  t.eq(#sent(stub, "^Plugin "), 1)
  t.eq(#stub.messages, 1, "report shown")
end)

test("a tool run with \"rebuild 2000 2500\" puts its appearances after FireSystem's disc slots", function()
  local stub, main = ma.load("FSColourFX")
  main(nil, "rebuild 2000 2500")
  t.ok(#sent(stub, "^Store Layout 2000") > 0, "layout not at 2000")
  for _, c in ipairs(stub.cmds) do
    local n = tonumber(c:match("Appearance (%d+)") or "")
    t.ok(not n or n < 2001 or n > 2900, "FireSystem disc slot used: " .. c)
  end
  t.eq(tostring(stub.vars.FSCF_ap), "2901", "saved first appearance")
end)
