local _, ns = ...

ns.GankYouAdapter = {}
local A = ns.GankYouAdapter

function A.Decode(message, sender)
  if type(message) ~= "string" or #message == 0 or #message > 255 then return nil end
  local fields = {}
  for field in (message .. "^"):gmatch("(.-)%^") do fields[#fields + 1] = field end
  if fields[1] ~= "1" then return nil end
  return fields
end

local function applyCounter(name, realm, count, field, zone, className)
  name = ns.Util.SafeName(name)
  count = tonumber(count)
  if not name or not count or count < 0 or count > 1000000 then return end
  if type(realm) == "string" and realm ~= "" then name = ns.Util.SafeName(name .. "-" .. realm) or name end
  local target = ns.Targets.Touch(name, { class = className, zone = zone })
  if target then target[field] = math.max(tonumber(target[field]) or 0, count) end
end

function A.Apply(fields, sender)
  if type(fields) ~= "table" then return end
  local kind = fields[2]
  if kind == "S" then
    local top = ns.Util.SafeName(fields[5])
    local topCount = tonumber(fields[6])
    if top and topCount and topCount > 0 then applyCounter(top, nil, topCount, "kills") end
    return
  end
  if kind ~= "D" and kind ~= "K" then
    ns.Events.Emit("GANKYVM_SIGNAL", fields, sender)
    return
  end
  local field = kind == "K" and "kills" or "deaths"
  applyCounter(fields[3], fields[4], 1, field, fields[12], fields[7])
  local target = ns.Targets.Get(ns.Util.NameKey(fields[3]))
  if target and fields[12] and fields[12] ~= "" then target.zone = fields[12] end
end

function A.OnMessage(prefix, message, distribution, sender)
  if prefix ~= "GankYVM" or distribution ~= "GUILD" or type(sender) ~= "string" then return end
  local fields = A.Decode(message, sender)
  if fields then A.Apply(fields, sender) end
end

local function importTable(source, field)
  if type(source) ~= "table" then return end
  for key, record in pairs(source) do
    if type(record) == "table" then
      local name = record.name or tostring(key)
      if type(record.realm) == "string" and record.realm ~= "" and not tostring(name):find("-", 1, true) then
        name = name .. "-" .. record.realm
      end
      applyCounter(name, nil, record.kills, field, record.zone, record.class)
    else
      applyCounter(tostring(key):gsub("%-", " "), nil, record, field)
    end
  end
end

function A.ImportSavedVariables()
  local db = _G.GankYouVeryMuchDB
  if type(db) ~= "table" then return end
  importTable(db.killers, "deaths")
  importTable(db.victims, "kills")
end

function A.Init()
  local register = C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix
  if type(register) == "function" then pcall(register, "GankYVM") end
  A.ImportSavedVariables()
end
