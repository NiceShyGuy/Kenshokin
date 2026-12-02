local _, ns = ...

ns.DeathNoteAdapter = {}
local A = ns.DeathNoteAdapter

local function unescape(value)
  if type(value) ~= "string" or value:find("%%([^%x])") or value:find("%%$", 1) then return nil end
  local result = value:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end)
  if result:find("[%c]") then return nil end
  return result
end

local function fieldsOf(message)
  local fields = {}
  for field in (message .. "\t"):gmatch("(.-)\t") do fields[#fields + 1] = field end
  return fields
end

function A.ImportSavedVariables()
  local db = _G.DeathNoteDB
  if type(db) ~= "table" or type(db.bounty) ~= "table" then return 0 end
  local count, now = 0, ns.Util.Now()
  for key, perCharacter in pairs(db.bounty) do
    if type(key) == "string" and type(perCharacter) == "table" then
      for author, record in pairs(perCharacter) do
        if type(record) == "table" then
          local target = ns.Util.SafeName(tostring(key):gsub("%-", " "))
          local gold, created = tonumber(record.g), tonumber(record.t) or now
          if target and gold and gold >= 0 and gold <= 99999 and created <= now + 300 then
            local ref = tostring(key) .. ":" .. tostring(author) .. ":" .. tostring(created)
            if ns.Bounties.Import({
              target = target, poster = ns.Util.SafeName(tostring(author):gsub("%-", " ")) or "DeathNote",
              reward = { kind = gold > 0 and "gold" or "none", amount = gold * 10000 },
              created = created, expires = created + 30 * 86400, origin = "deathnote", originRef = ref,
              note = "DeathNote bounty", verified = ns.Adapter.State("DeathNote", "DeathNote") == "loaded",
              passive = ns.Adapter.State("DeathNote", "DeathNote") ~= "loaded",
            }) then count = count + 1 end
          end
        end
      end
    end
  end
  return count
end

function A.Decode(message, sender)
  if type(message) ~= "string" or #message > 255 then return nil end
  local fields = fieldsOf(message)
  if fields[1] ~= "1" then return nil end
  if fields[2] == "B" and (#fields == 6 or #fields == 7) then
    local target, poster = unescape(fields[3]), unescape(fields[4])
    local gold, created = tonumber(fields[5]), tonumber(fields[6])
    if not target or not poster or not gold or gold < 0 or gold > 99999 or not created then return nil end
    return { {
      target = target:gsub("%-", " "), poster = poster:gsub("%-", " "),
      reward = { kind = gold > 0 and "gold" or "none", amount = gold * 10000 },
      created = created, expires = created + 30 * 86400, origin = "deathnote",
      originRef = table.concat({ fields[3], fields[4], fields[6] }, ":"), verified = false, passive = true,
    } }
  elseif fields[2] == "Q" and #fields == 8 then
    local target, by, owner = unescape(fields[3]), unescape(fields[4]), unescape(fields[6])
    local timestamp, state, gold = tonumber(fields[5]), tonumber(fields[7]), tonumber(fields[8])
    if not target or not by or not owner or not timestamp or not state or state < 0 or state > 3 or not gold then return nil end
    return { { receipt = true, target = target, by = by, timestamp = timestamp, owner = owner, state = state, gold = gold } }
  elseif fields[2] == "C" and #fields == 7 then
    local target, by, owner = unescape(fields[3]), unescape(fields[4]), unescape(fields[6])
    local timestamp, gold = tonumber(fields[5]), tonumber(fields[7])
    if not target or not by or not owner or not timestamp or not gold then return nil end
    return { { receipt = true, claim = true, target = target, by = by, timestamp = timestamp, owner = owner, state = 0, gold = gold } }
  end
  return nil
end

function A.OnMessage(prefix, message, distribution, sender)
  if prefix ~= "DeathNote" or distribution ~= "GUILD" or type(sender) ~= "string" then return end
  local reports = A.Decode(message, sender)
  if not reports then return end
  for _, report in ipairs(reports) do
    if report.receipt then ns.Events.Emit("DEATHNOTE_RECEIPT", report, sender)
    else ns.Bounties.Import(report) end
  end
end

function A.Init()
  local register = C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix
  if type(register) == "function" then pcall(register, "DeathNote") end
  A.ImportSavedVariables()
end
