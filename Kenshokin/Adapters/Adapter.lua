local _, ns = ...

ns.Adapter = { sources = {}, lookup = {} }
local A = ns.Adapter

local ADDONS = {
  { name = "Spy", global = "Spy", tier = "KOS bridge", passive = "Native warnings stay available" },
  { name = "WantedDeadOrDead", global = "Wanted", tier = "API read and advisory plugin", passive = "Guild traffic is serialized; readable when Wanted is loaded" },
  { name = "HeadHunter", global = "HeadHunter", tier = "Decode only", passive = "Whisper records only; nothing on the guild channel" },
  { name = "BankaiHub", global = "BankaiHub", tier = "Saved variables and channel text", passive = "Plain-text channel, unverified" },
  { name = "DeathNote", global = "DeathNote", tier = "Saved variables and codec", passive = "Guild bounty and receipt text" },
  { name = "Hitlist", global = "Hitlist", tier = "Read guild records", passive = "Guild points, unverified" },
  { name = "GankYouVeryMuch", global = "GankYouVeryMuch", tier = "Kill counters", passive = "Guild counters when sharing is on" },
  { name = "LayerSwap", global = "LayerSwap", tier = "Label only", passive = "Own layer read, private on current builds" },
  { name = "OpenMap", global = "OpenMapAPI", tier = "Stitched map", passive = "Blizzard map path" },
}

for _, entry in ipairs(ADDONS) do A.lookup[entry.name] = entry end

function A.State(name, globalName)
  local entry = A.lookup[name]
  local folder = entry and entry.name or name
  local global = globalName or (entry and entry.global)
  if C_AddOns and C_AddOns.IsAddOnLoaded then
    local ok, loaded = pcall(C_AddOns.IsAddOnLoaded, folder)
    if ok and loaded then return "loaded" end
  end
  if global and type(_G[global]) == "table" then return "loaded" end
  if C_AddOns and C_AddOns.GetAddOnInfo then
    local ok, title = pcall(C_AddOns.GetAddOnInfo, folder)
    if ok and type(title) == "string" and title ~= "" then return "disabled" end
  end
  return "absent"
end

local function describe(entry, state)
  if state == "loaded" then return entry.name .. " is loaded (" .. entry.tier .. ")." end
  if state == "disabled" then
    return entry.name .. " is installed but disabled. Enable it for full sync. " .. entry.passive .. "."
  end
  return "Install " .. entry.name .. " for full sync. " .. entry.passive .. "."
end

local function stamp(epoch)
  if type(epoch) ~= "number" or epoch <= 0 then return "none" end
  if type(date) ~= "function" then return tostring(math.floor(epoch)) end
  return date("%m-%d %H:%M", epoch)
end

function A.Touch(name)
  if type(name) ~= "string" or name == "" then return end
  local source = A.sources[name] or A.Refresh(name)
  if source then source.last = ns.Util.Now() end
end

function A.Refresh(name)
  local function one(entry)
    local state = A.State(entry.name)
    local previous = A.sources[entry.name]
    A.sources[entry.name] = {
      name = entry.name, state = state, tier = entry.tier, detail = describe(entry, state),
      last = previous and previous.last or nil,
    }
    return A.sources[entry.name]
  end
  if name then
    local entry = A.lookup[name] or { name = name, global = name, tier = "unknown", passive = "No passive path" }
    return one(entry)
  end
  for _, entry in ipairs(ADDONS) do one(entry) end
  return A.sources
end

function A.Init()
  A.Refresh()
  local active = 0
  for _, entry in ipairs(ADDONS) do
    if A.sources[entry.name].state == "loaded" then active = active + 1 end
  end
  A.activeCount = active
  A.header = active .. " of " .. #ADDONS .. " sources active"
end

function A.Get(name)
  return A.sources[name] or A.Refresh(name)
end

function A.Lines()
  local lines = { A.header or "" }
  for _, entry in ipairs(ADDONS) do
    local source = A.sources[entry.name]
    local detail = (source and source.detail) or entry.name
    lines[#lines + 1] = detail .. " Last packet: " .. stamp(source and source.last)
  end
  return lines
end
