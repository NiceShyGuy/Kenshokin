local addonName, ns = ...
ns.name = addonName
ns.version = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version")) or (GetAddOnMetadata and GetAddOnMetadata(addonName, "Version")) or "?"
local frame = CreateFrame("Frame")
ns.frame = frame
for _, event in ipairs({
  "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_DEAD", "CHAT_MSG_ADDON", "CHAT_MSG_CHANNEL", "CHAT_MSG_SYSTEM",
  "NAME_PLATE_UNIT_ADDED", "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT",
  "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED",
  "PLAYER_GUILD_UPDATE", "GUILD_ROSTER_UPDATE", "MAIL_SHOW", "MAIL_SEND_SUCCESS", "MAIL_INBOX_UPDATE",
}) do frame:RegisterEvent(event) end
pcall(frame.RegisterEvent, frame, "PARTY_KILL")
pcall(frame.RegisterEvent, frame, "UNIT_DIED")
pcall(frame.RegisterEvent, frame, "CHAT_MSG_COMBAT_HOSTILE_DEATH")
pcall(frame.RegisterEvent, frame, "CHAT_MSG_COMBAT_HONOR_GAIN")
pcall(frame.RegisterEvent, frame, "PLAYER_PVP_KILLS_CHANGED")
local lastPollAt = 0
local function pollAdapters(force)
  local now = GetTime and GetTime() or 0
  if not force and lastPollAt > 0 and now - lastPollAt < 5 then return end
  lastPollAt = now
  if ns.BankaiHubAdapter and ns.BankaiHubAdapter.Init then ns.BankaiHubAdapter.Init() end
  if ns.WantedAdapter and ns.WantedAdapter.Init then ns.WantedAdapter.Init() end
  if ns.HeadHunterAdapter and ns.HeadHunterAdapter.Init then ns.HeadHunterAdapter.Init() end
  if WorldMapFrame and WorldMapFrame:IsShown() then
    if ns.MapOpen and ns.MapOpen.Redraw then ns.MapOpen.Redraw()
    elseif ns.MapBlizzard and ns.MapBlizzard.Refresh then ns.MapBlizzard.Refresh() end
  end
end

local REFRESH_EVERY = 60

local function refreshTick()
  if ns.Bounties and ns.Bounties.Sweep then ns.Bounties.Sweep() end
  if ns.MainWindow and ns.MainWindow.RefreshBounties and ns.MainWindow.frame and ns.MainWindow.frame:IsShown() then ns.MainWindow.RefreshBounties() end
end

local function startTicker()
  if ns.refreshTicker or not (C_Timer and C_Timer.NewTicker) then return end
  ns.refreshTicker = C_Timer.NewTicker(REFRESH_EVERY, refreshTick)
end

local KNOWN_ADDON_PREFIXES = {
  WNTD = true,
  HeadHunter = true,
}

-- WantedDeadOrDead already handles its own guild traffic when it is loaded, so Kenshokin only
-- needs its passive WNTD reader when that addon is absent/disabled. WNTD messages are extremely
-- frequent (tens of thousands per session), so cache the answer instead of doing a pcall'd
-- C_AddOns lookup for every single one.
local wantedLoaded = false
local function refreshWantedLoaded()
  wantedLoaded = _G.Wanted ~= nil
  if not wantedLoaded and ns.Adapter and ns.Adapter.State then
    wantedLoaded = ns.Adapter.State("WantedDeadOrDead", "WantedDeadOrDead") == "loaded"
  end
end

frame:SetScript("OnEvent", function(_, event, ...)
  if event == "CHAT_MSG_ADDON" then
    local prefix = ...
    if prefix == (ns.Protocol and ns.Protocol.PREFIX) then
      ns.Events.Emit(event, ...)
      return
    end
    if not KNOWN_ADDON_PREFIXES[prefix] then return end
    if prefix == "WNTD" and wantedLoaded then return end
    ns.Events.Emit(event, ...)
    return
  end
  if event == "ADDON_LOADED" and ... == addonName then
    refreshWantedLoaded()
    ns.DB.Init()
    ns.Adapter.Init()
    ns.Transport.Init()
    ns.Passive.Init()
    ns.Channel.Init()
    pollAdapters()
    if ns.Sightings.Init then ns.Sightings.Init() end
    if ns.Layer.Init then ns.Layer.Init() end
    ns.MapBlizzard.Init()
    ns.MapOpen.Init()
    ns.Dunning.Init()
    if ns.Bounties.PruneSettledKills then ns.Bounties.PruneSettledKills() end
    if ns.MinimapButton then ns.MinimapButton.Init() end
    if ns.Nearby then ns.Nearby.Init() end
    if ns.Tooltip then ns.Tooltip.Init() end
    startTicker()
  elseif event == "ADDON_LOADED" then
    if ... == "WantedDeadOrDead" then refreshWantedLoaded() end
    ns.Adapter.Refresh()
    if ... == "OpenMap" then ns.MapOpen.Init() end
    if ... == "WantedDeadOrDead" then ns.WantedAdapter.Init() end
    if ... == "BankaiHub" then
      ns.BankaiHubAdapter.Init()
      if ns.Channel.SyncBankai then ns.Channel.SyncBankai() end
    end
    if ... == "HeadHunter" then ns.HeadHunterAdapter.Init() end
  elseif event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
    if event == "PLAYER_LOGIN" and ns.SettingsUI and ns.SettingsUI.ApplyNameplateDistance then
      ns.SettingsUI.ApplyNameplateDistance()
    end
    if event == "PLAYER_ENTERING_WORLD" and ns.SettingsUI and ns.SettingsUI.ApplyNameplateDistance then
      ns.SettingsUI.ApplyNameplateDistance()
    end
    if event == "PLAYER_ENTERING_WORLD" then
      if ns.Beri and ns.Beri.RecordSelf then ns.Beri.RecordSelf() end
      pollAdapters()
      if C_Timer and C_Timer.After then
        C_Timer.After(2, function() pollAdapters(true) end)
        C_Timer.After(3, function()
          if ns.Beri and ns.Beri.PublishLeaderboard then ns.Beri.PublishLeaderboard() end
        end)
      end
    end
  elseif event == "MAIL_SHOW" and ns.Mail then
    ns.Mail.OnShow()
  elseif event == "MAIL_SEND_SUCCESS" and ns.Mail then
    ns.Mail.OnSendSuccess()
  elseif event == "MAIL_INBOX_UPDATE" and ns.Mail then
    (ns.Mail.QueueScan or ns.Mail.ScanInbox)()
  elseif event == "PARTY_KILL" then
    local a, b = ...
    if ns.Util.IsSecret(a) or ns.Util.IsSecret(b) then
      if ns.Nearby and ns.Nearby.OnSecretPartyKill then ns.Nearby.OnSecretPartyKill() end
    elseif ns.Payments and ns.Payments.OnPartyKill then
      ns.Payments.OnPartyKill(a, b)
    end
  elseif event == "UNIT_DIED" then
    local guid = ...
    if ns.Nearby and ns.Nearby.OnUnitDied then ns.Nearby.OnUnitDied(guid) end
  elseif event == "CHAT_MSG_COMBAT_HOSTILE_DEATH" or event == "CHAT_MSG_COMBAT_HONOR_GAIN" then
    local msg = ...
    if not ns.Util.IsSecret(msg) and type(msg) == "string" and ns.Nearby and ns.Nearby.OnCombatMessage then
      ns.Nearby.OnCombatMessage(event, msg)
    end
  elseif event == "PLAYER_PVP_KILLS_CHANGED" then
    if ns.Nearby and ns.Nearby.OnPvPKillCredit then ns.Nearby.OnPvPKillCredit() end
  elseif event == "PLAYER_DEAD" and ns.DB.Get() then
    local key = ns.Util.PlayerKey()
    local stats = ns.DB.Get().stats[key] or {}
    stats.deaths = (tonumber(stats.deaths) or 0) + 1
    ns.DB.Get().stats[key] = stats
  end
  ns.Events.Emit(event, ...)
end)
SLASH_KENSHOKIN1 = "/kk"
SlashCmdList.KENSHOKIN = function(message) ns.Commands.Run(message or "") end
BINDING_HEADER_KENSHOKIN = "Kenshokin"
BINDING_NAME_KENSHOKIN_TOGGLE = "Toggle window"
function Kenshokin_Toggle()
  if ns.MainWindow and ns.MainWindow.Toggle then ns.MainWindow.Toggle() end
end
