local _, ns = ...

ns.Channel = { channels = {}, joined = {} }
local C = ns.Channel

local function isBankaiChannel(name)
  return type(name) == "string" and (name == "BankaiHubData" or name:match("^BankaiHubData%d+$") ~= nil)
end

local function join(name)
  local fn = JoinChannelByName or (C_ChatInfo and C_ChatInfo.JoinChannelByName)
  if type(fn) ~= "function" or C.joined[name] then return end
  local ok = pcall(fn, name)
  if ok then C.joined[name] = true end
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
end

local function refresh()
  local channels = C.channels
  for key in pairs(channels) do channels[key] = nil end
  if not GetNumDisplayChannels or not GetChannelDisplayInfo then return end
  for index = 1, GetNumDisplayChannels() do
    local name, _, channelID = GetChannelDisplayInfo(index)
    if isBankaiChannel(name) or name == "KenshōkinNet" then channels[channelID or index] = name end
  end
end

function C.Init()
  if not C.frame then
    C.frame = CreateFrame("Frame")
    C.frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    C.frame:RegisterEvent("CHAT_MSG_CHANNEL")
    C.frame:SetScript("OnEvent", function(_, event, message, sender, _, channelName)
      if event == "PLAYER_ENTERING_WORLD" then
        C.SyncBankai()
        refresh()
        return
      end
      if type(message) == "string" and isBankaiChannel(channelName) then
        ns.Events.Emit("BANKAIHUB_TEXT", message, sender, channelName)
      end
    end)
  end
  C.SyncBankai()
  refresh()
end
