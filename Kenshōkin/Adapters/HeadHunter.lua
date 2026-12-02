local _, ns = ...

ns.HeadHunterAdapter = {}
local A = ns.HeadHunterAdapter
local REASONS = { "camped", "mobs", "lowlevel", "group" }
local MIN_GOLD, MAX_GOLD, MAX_DURATION = 20000, 150000, 7 * 86400

local function fromBase36(value)
  if type(value) ~= "string" or value == "" or #value > 12 or not value:match("^[0-9a-z]+$") then return nil end
  return tonumber(value, 36)
end

local function split(text, separator)
  local out = {}
  for value in (text .. separator):gmatch("(.-)" .. separator) do out[#out + 1] = value end
  return out
end

local function poster(fields, sender, faction)
  if #fields ~= 6 then return nil end
  local reason, gold = fromBase36(fields[3]), fromBase36(fields[4])
  local untilT, created = fromBase36(fields[5]), fromBase36(fields[6])
  local owner = ns.Util.SafeName(fields[1])
  local target = fields[2]
  if not owner or target == "" or not REASONS[reason] or not gold or not untilT or not created then return nil end
  if gold < MIN_GOLD or gold > MAX_GOLD then return nil end
  if untilT <= created or untilT - created > MAX_DURATION + 300 then return nil end
  if target:sub(1, 5) == "guid:" then return nil end
  target = ns.Util.SafeName(target:gsub("%-", " "))
  if not target then return nil end
  return {
    target = target, poster = owner, reward = { kind = "gold", amount = gold }, note = REASONS[reason],
    created = created, sourceExpires = untilT, expires = created + 30 * 86400,
    origin = "headhunter", originRef = owner .. ":" .. created, verified = false, passive = true, faction = faction,
    sender = sender,
  }
end

function A.Decode(message, sender)
  if type(message) ~= "string" or #message == 0 or #message > 255 then return nil end
  local version, faction, tag, payload = message:match("^(%d)([AH])([^:]):(.*)$")
  if version ~= "1" or (tag ~= "W" and tag ~= "R" and tag ~= "K" and tag ~= "L") then return nil end
  local decoded = {}
  for _, raw in ipairs(split(payload, "~")) do
    if raw ~= "" then
      local fields = split(raw, ";")
      if tag == "W" then
        local report = poster(fields, sender, faction)
        if report then decoded[#decoded + 1] = report end
      elseif tag == "R" and #fields == 5 and (fields[3] == "c" or fields[3] == "p" or fields[3] == "u") then
        local claimedAt, at = fromBase36(fields[4]), fromBase36(fields[5])
        if claimedAt and at then
          decoded[#decoded + 1] = {
            receipt = true, posterID = fields[1], hunter = ns.Util.SafeName(fields[2]),
            state = fields[3] == "p" and "paid" or fields[3] == "u" and "unpaid" or "claimed",
            claimedAt = claimedAt, created = at, faction = faction,
          }
        end
      elseif tag == "K" or tag == "L" then
        decoded[#decoded + 1] = { signal = tag, fields = fields, faction = faction }
      end
    end
  end
  if #decoded == 0 then return nil end
  return decoded
end

function A.OnMessage(prefix, message, _, sender)
  if prefix ~= "HeadHunter" or type(sender) ~= "string" or ns.Util.IsSecret(sender) then return end
  local reports = A.Decode(message, sender)
  if not reports then return end
  if ns.Adapter and ns.Adapter.Touch then ns.Adapter.Touch("HeadHunter") end
  for _, report in ipairs(reports) do
    if report.receipt then
      if report.posterID and ns.Util.SameCharacter(sender, report.hunter) then
        ns.Events.Emit("HEADHUNTER_RECEIPT", report, sender)
      end
    elseif report.signal then
      ns.Events.Emit("HEADHUNTER_SIGNAL", report.signal, report.fields, sender, report.faction)
    elseif ns.Util.SameCharacter(sender, report.poster) then
      ns.Bounties.Import(report)
    end
  end
end

function A.ImportSavedVariables()
  local root = _G.HeadHunter_DB
  if type(root) ~= "table" or type(root.homes) ~= "table" then return 0 end
  local count = 0
  for _, home in pairs(root.homes) do
    if type(home) == "table" and type(home.posters) == "table" then
      for _, record in pairs(home.posters) do
        if type(record) == "table" then
          local owner = ns.Util.SafeName(record.owner)
          local target = type(record.target) == "string" and ns.Util.SafeName(record.target:gsub("%-", " ")) or nil
          local gold, created = tonumber(record.gold), tonumber(record.t)
          local reason = REASONS[tonumber(record.reason) or 0]
          if owner and target and reason and gold and created and gold >= MIN_GOLD and gold <= MAX_GOLD then
            if ns.Bounties.Import({
              target = target, poster = owner, origin = "headhunter", originRef = owner .. ":" .. created,
              reward = { kind = "gold", amount = gold }, note = reason, created = created,
              sourceExpires = tonumber(record["until"]), expires = created + 30 * 86400, verified = false, passive = true,
            }) then count = count + 1 end
          end
        end
      end
    end
  end
  return count
end

function A.Init()
  local register = C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix
  if type(register) == "function" then pcall(register, "HeadHunter") end
  if not A.listening then
    A.listening = true
    ns.Events.On("CHAT_MSG_ADDON", A.OnMessage)
  end
  A.ImportSavedVariables()
end
