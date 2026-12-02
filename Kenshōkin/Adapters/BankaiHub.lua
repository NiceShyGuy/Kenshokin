local _, ns = ...

ns.BankaiHubAdapter = {}
local A = ns.BankaiHubAdapter

local function split(payload)
  local fields = {}
  for field in (payload .. "~"):gmatch("(.-)~") do fields[#fields + 1] = field end
  return fields
end

local function moneyCopper(value)
  if type(value) ~= "string" and type(value) ~= "number" then return nil end
  value = tostring(value)
  local gold, silver, copper = value:match("^(%d+)g%s*(%d+)s%s*(%d+)c$")
  if gold then return tonumber(gold) * 10000 + tonumber(silver) * 100 + tonumber(copper) end
  gold, silver = value:match("^(%d+)g%s*(%d+)s$")
  if gold then return tonumber(gold) * 10000 + tonumber(silver) * 100 end
  gold = value:match("^(%d+)g$")
  if gold then return tonumber(gold) * 10000 end
  return tonumber(value)
end

function A.ImportSavedVariables()
  if ns.Adapter.State("BankaiHub", "BankaiHub") ~= "loaded" then return 0 end
  local db = _G.BankaiHubDB
  if type(db) ~= "table" or type(db.posts) ~= "table" then return 0 end
  local count, now = 0, ns.Util.Now()
  for id, post in pairs(db.posts) do
    if type(post) == "table" and post.kind == "bounty" and not post.del then
      local target, poster = ns.Util.SafeName(post[1]), ns.Util.SafeName(post.author)
      local amount, created = moneyCopper(post[2]), tonumber(post.ts)
      if target and amount and amount >= 0 and amount <= 2147480000 and created and created <= now + 300 and created + 30 * 86400 > now then
        local paid = type(db.paid) == "table" and db.paid[id] ~= nil
        if ns.Bounties.Import({
          target = target, poster = poster or "BankaiHub", origin = "bankaihub", originRef = tostring(id),
          reward = { kind = amount > 0 and "gold" or "none", amount = amount },
          note = tostring(post[3] or ""):sub(1, 60), created = created, sourceExpires = created + 7 * 86400,
          expires = created + 30 * 86400, verified = true, passive = false,
        }) then count = count + 1 end
        if paid then ns.Bounties.NoteSource("bankaihub", id, "paid", true) end
      end
    end
  end
  return count
end

function A.Apply(fields, sender, verified)
  local tag = fields[1]
  if tag == "P" and #fields >= 8 and fields[3] == "bounty" then
    local id, poster, created = fields[2], ns.Util.SafeName(fields[4]), tonumber(fields[5])
    local target, amount = ns.Util.SafeName(fields[6]), moneyCopper(fields[7])
    if id and #id <= 80 and target and amount and amount >= 0 and amount <= 2147480000 and created and created > 0 then
      ns.Bounties.Import({
        target = target, poster = poster or sender, origin = "bankaihub", originRef = id,
        reward = { kind = amount > 0 and "gold" or "none", amount = amount },
        note = tostring(fields[8] or ""):sub(1, 60), created = created, sourceExpires = created + 7 * 86400,
        expires = created + 30 * 86400, passive = not verified, verified = verified == true,
      })
    end
  elseif tag == "X" and #fields >= 5 then
    ns.Bounties.NoteSource("bankaihub", fields[2], "void", verified == true)
  elseif tag == "BP" and #fields >= 4 then
    ns.Bounties.NoteSource("bankaihub", fields[2], "paid", verified == true)
    ns.Events.Emit("BANKAIHUB_PAID", fields[2], fields[3], tonumber(fields[4]), sender)
  elseif tag == "PD" and #fields >= 6 then
    ns.Events.Emit("BANKAIHUB_DETAILS", fields, sender)
  end
end

function A.Init()
  A.ImportSavedVariables()
  if A.initialized then return end
  A.initialized = true
  ns.Events.On("BANKAIHUB_TEXT", function(text, sender, channel)
    if ns.Adapter.State("BankaiHub", "BankaiHub") == "loaded" then return end
    if type(text) ~= "string" or text:sub(1, 4) ~= "#BH " or type(sender) ~= "string" then return end
    if tostring(channel or ""):match("^BankaiHubData%d*$") == nil then return end
    local payload = text:sub(5):match("^(.-)~#%x%x%x%x%x%x%x%x$") or text:sub(5)
    payload = payload:gsub("~#%x%x%x%x%x%x%x%x$", "")
    if #payload == 0 or #payload > 240 or payload:find("|", 1, true) then return end
    A.Apply(split(payload), sender, false)
    if ns.Adapter and ns.Adapter.Touch then ns.Adapter.Touch("BankaiHub") end
  end)
end
