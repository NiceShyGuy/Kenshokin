local _, ns = ...

ns.Util = {}
local U = ns.Util

U.DAY = 86400
U.THIRTY_DAYS = 30 * U.DAY
U.NINETY_DAYS = 90 * U.DAY

function U.Now()
  return time()
end

function U.Trim(value)
  return (tostring(value or ""):match("^%s*(.-)%s*$"))
end

function U.SafeName(value)
  if U.IsSecret(value) or type(value) == "nil" then return nil end
  local name = U.Trim(value):gsub("|", "")
  if name == "" or #name > 64 or name:find("[%c;~,]") then return nil end
  return name
end

function U.NameKey(value)
  local name = U.SafeName(value)
  if not name then return nil end
  name = name:gsub("%-.+$", " " .. (name:match("%-(.+)$") or ""))
  name = name:lower():gsub("%-", " "):gsub("%s+", " ")
  return U.Trim(name)
end

function U.NameToKey(value) return U.NameKey(value) end

function U.KeyToSpy(key)
  key = U.NameKey(key)
  if not key then return nil end
  return (key:gsub(" ", "-"))
end

function U.KeyToRealmName(key, realm)
  local name = U.SafeName(key)
  if not name then return nil end
  if realm and realm ~= "" then return name .. "-" .. realm end
  return name
end

function U.IsPlayerGUID(guid)
  return not U.IsSecret(guid) and type(guid) == "string" and guid:find("^Player%-") ~= nil
end

function U.IsPlayerUnit(unit)
  if not unit or not UnitIsPlayer then return false end
  local okPl, isPlayer = pcall(UnitIsPlayer, unit)
  if not okPl or U.IsSecret(isPlayer) or isPlayer ~= true then return false end
  if UnitIsOtherPlayersPet then
    local okPet, isPet = pcall(UnitIsOtherPlayersPet, unit)
    if okPet and not U.IsSecret(isPet) and isPet == true then return false end
  end
  if UnitGUID then
    local okG, guid = pcall(UnitGUID, unit)
    if okG and not U.IsSecret(guid) and type(guid) == "string" and guid ~= "" and not U.IsPlayerGUID(guid) then
      return false
    end
  end
  return true
end

local function unitNameIfGUID(unit, guid)
  if not U.IsPlayerGUID(guid) or not UnitGUID then return nil end
  if not U.IsPlayerUnit(unit) then return nil end
  local ok, ug = pcall(UnitGUID, unit)
  if not ok or U.IsSecret(ug) or ug ~= guid then return nil end
  return U.FullUnitName(unit)
end

function U.KeyFromGUID(guid)
  if not U.IsPlayerGUID(guid) then return nil end
  local direct = unitNameIfGUID("target", guid) or unitNameIfGUID("mouseover", guid) or unitNameIfGUID("focus", guid)
  if not direct and C_NamePlate and type(C_NamePlate.GetNamePlates) == "function" then
    local ok, plates = pcall(C_NamePlate.GetNamePlates)
    if ok and type(plates) == "table" then
      for _, plate in ipairs(plates) do
        local unit = type(plate) == "table" and (plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit))
        if unit then
          direct = unitNameIfGUID(unit, guid)
          if direct then break end
        end
      end
    end
  end
  if not direct and ns.DB and ns.DB.Get then
    local db = ns.DB.Get()
    if type(db) == "table" then
      for _, t in pairs(type(db.targets) == "table" and db.targets or {}) do
        if type(t) == "table" and t.guid == guid and type(t.name) == "string" and t.name ~= "" then
          direct = U.SafeName(t.name)
          if direct then break end
        end
      end
      if not direct then
        for _, rec in pairs(type(db.enemySightings) == "table" and db.enemySightings or {}) do
          if type(rec) == "table" and rec.guid == guid and type(rec.name) == "string" and rec.name ~= "" then
            direct = U.SafeName(rec.name)
            if direct then break end
          end
        end
      end
    end
  end
  if not direct and ns.Nearby and type(ns.Nearby.NameForGUID) == "function" then
    direct = U.SafeName(ns.Nearby.NameForGUID(guid))
  end
  if direct then
    return U.NameKey(direct), direct
  end
  if not GetPlayerInfoByGUID then return nil end
  local ok, _, _, _, _, _, name, realm = pcall(GetPlayerInfoByGUID, guid)
  if not ok or U.IsSecret(name) or type(name) ~= "string" or name == "" then return nil end
  if not U.IsSecret(realm) and type(realm) == "string" and realm ~= "" then name = name .. " " .. realm end
  local safe = U.SafeName(name)
  local key = U.NameKey(name)
  -- WoW Forever's GetPlayerInfoByGUID omits surname; match unique "first ..." if known.
  if key and not key:find(" ", 1, true) and ns.DB and ns.DB.Get then
    local db = ns.DB.Get()
    local prefix = key .. " "
    local matchKey, matchName, ambiguous = nil, nil, false
    local function scanDict(tbl, nameField)
      if ambiguous or type(tbl) ~= "table" then return end
      for k, v in pairs(tbl) do
        local tk = (type(v) == "table" and v.targetKey) or k
        if type(tk) == "string" and tk:sub(1, #prefix) == prefix then
          if matchKey and matchKey ~= tk then
            ambiguous = true
            return
          end
          matchKey = tk
          matchName = (type(v) == "table" and (v[nameField] or v.name or v.target)) or tk
        end
      end
    end
    if type(db) == "table" then
      scanDict(db.enemySightings, "name")
      scanDict(db.targets, "name")
      scanDict(db.reports, "target")
    end
    if matchKey and not ambiguous then
      return matchKey, U.SafeName(matchName) or safe
    end
  end
  return key, safe
end

function U.FullUnitName(unit)
  if not UnitName then return nil end
  local name, surname = UnitName(unit)
  if U.IsSecret(name) or type(name) ~= "string" or name == "" then return nil end
  if not U.IsSecret(surname) and type(surname) == "string" and surname ~= "" then
    return U.SafeName(name .. " " .. surname)
  end
  return U.SafeName(name)
end

function U.NewID(prefix)
  return (prefix or "r") .. ":" .. tostring(U.Now()) .. ":" .. tostring(math.random(100000, 999999))
end

function U.IsSecret(value)
  return type(issecretvalue) == "function" and issecretvalue(value) and true or false
end

function U.Unsecret(value, expectedType)
  if U.IsSecret(value) then return nil end
  if expectedType and type(value) ~= expectedType then return nil end
  return value
end

function U.Bool(value)
  if U.IsSecret(value) or type(value) ~= "boolean" then return nil end
  return value
end

function U.InPvPInstance()
  if IsInInstance then
    local ok, inInst, kind = pcall(IsInInstance)
    if ok and not U.IsSecret(inInst) and inInst == true and not U.IsSecret(kind) and (kind == "pvp" or kind == "arena") then
      return true
    end
  end
  if C_PvP and C_PvP.IsBattleground then
    local ok, bg = pcall(C_PvP.IsBattleground)
    if ok and not U.IsSecret(bg) and bg == true then return true end
  end
  return false
end

function U.PlayerName()
  return U.FullUnitName("player") or "Unknown"
end

function U.PlayerKey()
  return U.NameKey(U.PlayerName()) or "unknown"
end

function U.FactionCode()
  local faction = UnitFactionGroup and UnitFactionGroup("player")
  if faction == "Horde" then return "H" end
  return "A"
end

local RACE_FACTION = {
  human = "A", humano = "A", humana = "A", humain = "A", mensch = "A",
  dwarf = "A", enano = "A", enana = "A", ["anão"] = "A", nain = "A", zwerg = "A",
  ["night elf"] = "A", nightelf = "A", ["elfo nocturno"] = "A", ["elfa nocturna"] = "A",
  ["elfo de la noche"] = "A", ["elfa de la noche"] = "A", ["elfo noturno"] = "A",
  ["elfe de la nuit"] = "A", nachtelf = "A",
  gnome = "A", gnomo = "A", gnoma = "A",
  draenei = "A",
  ["high elf"] = "A", highelf = "A", ["elfo noble"] = "A", ["elfo nobre"] = "A",
  ["haut-elfe"] = "A", hochelf = "A",
  worgen = "A", huargen = "A",
  orc = "H", orco = "H", orque = "H", ork = "H",
  undead = "H", scourge = "H", ["morto-vivo"] = "H", ["no-muerto"] = "H", ["no-muerta"] = "H",
  ["mort-vivant"] = "H", untoter = "H",
  tauren = "H",
  troll = "H", trol = "H",
  ["blood elf"] = "H", bloodelf = "H", ["elfo de sangre"] = "H", ["elfa de sangre"] = "H",
  ["elfo sangrento"] = "H", ["elfe de sang"] = "H", blutelf = "H",
  goblin = "H",
}

function U.TargetFaction(target, report)
  if type(target) == "table" then
    if type(target.faction) == "string" and target.faction ~= "" then
      local f = target.faction:lower()
      if f == "a" or f == "alliance" then return "A" end
      if f == "h" or f == "horde" then return "H" end
    end
    if type(target.race) == "string" and target.race ~= "" then
      local rf = RACE_FACTION[target.race:lower()]
      if rf then return rf end
    end
  end
  if type(report) == "table" and (report.faction == "A" or report.faction == "H") then
    return report.faction == "A" and "H" or "A"
  end
  return nil
end

function U.IsEnemyTarget(target, report)
  local myFaction = UnitFactionGroup and UnitFactionGroup("player")
  if myFaction ~= "Alliance" and myFaction ~= "Horde" then return true end
  local myCode = myFaction == "Horde" and "H" or "A"
  local tf = U.TargetFaction(target, report)
  if not tf then return true end
  return tf ~= myCode
end

function U.SameCharacter(a, b)
  local left, right = U.NameKey(a), U.NameKey(b)
  return left ~= nil and left == right
end

function U.Sanitize(value, limit)
  local text = tostring(value or ""):gsub("[%c;~,|:#]", " ")
  limit = limit or 60
  if #text > limit then text = text:sub(1, limit) end
  return text
end

function U.CopperToGold(copper)
  copper = math.floor(tonumber(copper) or 0)
  if copper <= 0 then return "" end
  local gold = math.floor(copper / 10000)
  local silver = math.floor((copper % 10000) / 100)
  local rest = copper % 100
  local parts = {}
  if gold > 0 then parts[#parts + 1] = gold .. "g" end
  if silver > 0 then parts[#parts + 1] = silver .. "s" end
  if rest > 0 then parts[#parts + 1] = rest .. "c" end
  return table.concat(parts, " ")
end

function U.Hash(text)
  local hash = 2166136261
  text = tostring(text or "")
  for i = 1, #text do
    hash = (hash * 16777619 + text:byte(i)) % 4294967296
  end
  return string.format("%08x", hash)
end

function U.Print(msg)
  local text = "|cffd4af37Kenshokin|r: " .. tostring(msg or "")
  if _G.DEFAULT_CHAT_FRAME and type(_G.DEFAULT_CHAT_FRAME.AddMessage) == "function" then
    _G.DEFAULT_CHAT_FRAME:AddMessage(text)
  elseif type(_G.print) == "function" then
    _G.print(text)
  end
end

local zoneMapCache
local mapNameCache = {}

function U.MapName(mapID)
  mapID = tonumber(mapID)
  if not mapID or mapID <= 0 then return nil end
  local cached = mapNameCache[mapID]
  if cached ~= nil then return cached ~= false and cached or nil end
  if _G.C_Map and type(_G.C_Map.GetMapInfo) == "function" then
    local ok, info = pcall(_G.C_Map.GetMapInfo, mapID)
    if ok and type(info) == "table" and type(info.name) == "string" and info.name ~= "" then
      mapNameCache[mapID] = info.name
      return info.name
    end
  end
  mapNameCache[mapID] = false
  return nil
end

function U.ZoneNameToMapID(zoneName)
  if type(zoneName) ~= "string" or zoneName == "" then return nil end
  if not zoneMapCache then
    zoneMapCache = {}
    if _G.C_Map and type(_G.C_Map.GetMapChildrenInfo) == "function" then
      local ok, list = pcall(_G.C_Map.GetMapChildrenInfo, 947, nil, true)
      if ok and type(list) == "table" then
        for _, info in ipairs(list) do
          if type(info) == "table" and type(info.name) == "string" and info.name ~= "" and tonumber(info.mapID) then
            local k = info.name:lower()
            if not zoneMapCache[k] then zoneMapCache[k] = tonumber(info.mapID) end
          end
        end
      end
    end
  end
  return zoneMapCache[zoneName:lower()]
end
