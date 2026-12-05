local _, ns = ...

ns.Channel = { channels = {}, joined = {} }
local C = ns.Channel

local function isBankaiChannel(name)
  return type(name) == "string" and (name == "BankaiHubData" or name:match("^BankaiHubData%d+$") ~= nil)
end

local function isHeadHunterChannel(name)
  if type(name) ~= "string" then return false end
  local low = name:lower()
  return low == "headhuntersync" or low == "headhuntersync2"
end

local function join(name)
  if type(GetChannelName) == "function" then
    local id = tonumber((GetChannelName(name))) or 0
    if id > 0 then
      C.joined[name] = true
      return
    end
  end
  local fn = JoinChannelByName or (C_ChatInfo and C_ChatInfo.JoinChannelByName)
  if type(fn) ~= "function" then return end
  pcall(fn, name)
  if type(GetChannelName) == "function" then
    local id = tonumber((GetChannelName(name))) or 0
    if id > 0 then C.joined[name] = true end
  end
end

local function leave(name)
  local fn = LeaveChannelByName or (C_ChatInfo and C_ChatInfo.LeaveChannelByName)
  if C.joined[name] and type(fn) == "function" then pcall(fn, name) end
  C.joined[name] = nil
end

function C.SyncBankai()
  local settings = ns.DB.Get() and ns.DB.Get().settings or {}
  local state = ns.Adapter.State("BankaiHub", "BankaiHub")
  local names = { "BankaiHubData" }
  if settings.bankaiLanes ~= false then
    for lane = 1, 9 do names[#names + 1] = "BankaiHubData" .. lane end
  end
  if state == "absent" and settings.bankaiChannel ~= false then
    for _, name in ipairs(names) do join(name) end
  else
    for _, name in ipairs(names) do leave(name) end
  end
  local hhState = ns.Adapter.State("HeadHunter", "HeadHunter_DB")
  if hhState ~= "loaded" then
    join("HeadHunterSync")
  end
end

local function refresh()
  local channels = C.channels
  for key in pairs(channels) do channels[key] = nil end
  if not GetNumDisplayChannels or not GetChannelDisplayInfo then return end
  for index = 1, GetNumDisplayChannels() do
    local name, _, channelID = GetChannelDisplayInfo(index)
    if isBankaiChannel(name) or name == "KenshokinNet" then channels[channelID or index] = name end
  end
end

function C.Init()
  if not C.frame then
    C.frame = CreateFrame("Frame")
    C.frame:RegisterEvent("PLAYER_LOGIN")
    C.frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    C.frame:RegisterEvent("CHAT_MSG_CHANNEL")
    C.frame:SetScript("OnEvent", function(_, event, message, sender, _, channelName)
      if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        C.SyncBankai()
        refresh()
        if C_Timer and C_Timer.After then
          C_Timer.After(2, function()
            C.SyncBankai()
            refresh()
          end)
        end
        return
      end
      if type(message) == "string" and isBankaiChannel(channelName) and message:sub(1, 4) == "#BH " then
        ns.Events.Emit("BANKAIHUB_TEXT", message, sender, channelName)
      elseif type(message) == "string" and isHeadHunterChannel(channelName) and message:sub(1, 4) == "HH1:" then
        if ns.Adapter and ns.Adapter.Touch then ns.Adapter.Touch("HeadHunter") end
        if ns.HeadHunterAdapter and ns.HeadHunterAdapter.OnMessage then
          ns.HeadHunterAdapter.OnMessage(message:sub(5), sender)
        end
      end
    end)
  end
  C.SyncBankai()
  refresh()
end
