-- FS tools library "common": loads this plugin's copy of the FireSystem modules, dialogs, group lists
-- (needs TITLE set before it)

-- the same modules (and order) as FireSystem.lua: the presets code calls into most of them
local MODULES = {"Config", "Core", "Art", "Looks", "State", "Fire", "Bumps", "Layouts", "Actions",
                 "Setup", "Views", "Home", "Timecode", "TCEditor", "Commands"}

local G = _ENV
-- a rebuild's answers to this plugin's dialogs. Kept here, never in the global MessageBox: the
-- plugins share MA's globals and Re-run all's rebuilds run side by side, so one tool could save
-- another's auto-answer as the real MessageBox and put it back for good (Lyn 2026-12-02)
local AUTO
local function MessageBox(t)
  if AUTO then return AUTO(t) end
  return G.MessageBox(t)
end
-- position FX FireSystem doesn't have (Lyn 2026-12-01): FS Presets makes them from its Circle,
-- FS Position Picker gives them buttons after Circle, FS Icons gives them their own disc
local EXTRA_FX = {"Figure 8"}
local MAX_GROUPS = 20   -- groups a tool takes (8 by default: Groups 1-8 that exist)
local env

-- this plugin's own copy of the FireSystem modules (filled in by tools/make_tools.py)
local MODS = {}
--@MODULES@

-- one table for this plugin's copy of the modules (state doesn't mix with FireSystem's own)
local function build()
  local E = setmetatable({}, {__index = G})
  E.MessageBox = MessageBox  -- (FireSystem's own dialogs: answered too in a rebuild)
  for _, name in ipairs(MODULES) do
    if type(MODS[name]) ~= "function" then error(TITLE .. ": module " .. name .. " is missing (rebuild with tools/make_tools.py)", 0) end
    MODS[name](E)
  end
  E.CFG.DEBUG_LOG = false  -- (FireSystem's per-command log file: slow, and not this tool's)
  return E
end

local function say(msg)
  Printf(msg)
  pcall(MessageBox, {title = TITLE, message = msg, commands = {{value = 1, name = "OK"}}})
end

-- "1 Thru 4 + 7", "1-4,7" or "1 2 3" -> {1, 2, 3, 4, 7}
local function parseGroups(s)
  local t, seen = {}, {}
  s = tostring(s or ""):lower():gsub("thru", "-"):gsub("%s*%-%s*", "-")
  for a, b in s:gmatch("(%d+)%-?(%d*)") do
    local from, to = tonumber(a), tonumber(b) or tonumber(a)
    if to < from then from, to = to, from end
    for n = from, math.min(to, from + 99) do
      if not seen[n] then seen[n] = true; t[#t + 1] = n end
    end
  end
  return t
end

-- the groups to offer: this tool's last run (var), then FireSystem's own (FS_groups), then Groups 1-8 that exist
local function defaultGroups(E, var1)
  for _, var in ipairs({var1, "FSP_groups", "FS_groups"}) do
    local v = GetVar(GlobalVars(), var)
    if type(v) == "string" and v:find("%d") then return v end
  end
  local t = {}
  for n = 1, 8 do if E.obj("Group " .. n) then t[#t + 1] = n end end
  return #t > 0 and E.rangeList(t) or "1 Thru 8"
end


-- A tool's entry point (`return rerunnable(main)`). Run with the argument "rebuild" (FS Utility's
-- Re-run all: Plugin "FS LOS" "rebuild") it builds again with no popups: every dialog is answered
-- with its first button (Build / Apply) and the values it offers, which are the last run's.
-- "rebuild <n>" (FS Utility's Delete + rebuild all) also moves it: the layout and every "First ..."
-- number (sequence, macro, appearance, MAtricks, its All pool presets) start at n.
-- FS Icons' appearance slots (FireSystem's icon / text / swatch discs, its number discs, the
-- later number discs and FS Icons' own): FS Icons fills them, so a tool's appearances stay out
local ICON_APS = {{2001, 2900}, {4001, 4240}, {8501, 9999}}
-- the first appearance from no on with n free of them (no itself when there is no room after)
local function apClear(no, n)
  local start, moved = no, true
  while moved do
    moved = false
    for _, r in ipairs(ICON_APS) do
      if start <= r[2] and start + n - 1 >= r[1] then start, moved = r[2] + 1, true end
    end
  end
  return start + n - 1 <= 9999 and start or no
end
-- answers a tool's dialogs as they come (its last settings); base = every number from there,
-- ap = the appearances from there (else base)
local function autoAnswer(base, ap)
  return function(t)
    local r = {result = t and t.commands and t.commands[1] and t.commands[1].value or 1, inputs = {}, states = {}}
    for _, i in ipairs(t and t.inputs or {}) do
      r.inputs[i.name] = i.value
      if base and (i.name == "Layout" or tostring(i.name):find("^First ")) then r.inputs[i.name] = tostring(base) end
      if ap and i.name == "First appearance" then r.inputs[i.name] = tostring(ap) end
    end
    for _, st in ipairs(t and t.states or {}) do r.states[st.name] = st.state end
    return r
  end
end
local function rerunnable(main)
  return function(displayHandle, argument)
    local word, base, ap = tostring(argument or ""):lower():match("^%s*(%a+)%s*(%d*)%s*(%d*)%s*$")
    if word ~= "rebuild" then return main(displayHandle, argument) end
    base, ap = tonumber(base), tonumber(ap)
    Printf(TITLE .. ": rebuilding with the last run's settings" .. (base and (", from " .. base) or ""))
    local had = AUTO
    AUTO = autoAnswer(base, ap)
    local ok, err = pcall(main, displayHandle, argument)
    AUTO = had
    if not ok then error(err, 0) end
  end
end
