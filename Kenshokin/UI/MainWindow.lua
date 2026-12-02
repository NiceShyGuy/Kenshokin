local _, ns = ...

ns.MainWindow = {}
local M = ns.MainWindow

local BACKDROP = {
  bgFile = "Interface\\Buttons\\WHITE8X8",
  edgeFile = "Interface\\Buttons\\WHITE8X8",
  edgeSize = 1,
}

local C = {
  bg = { 0.045, 0.052, 0.070, 0.97 },
  panel = { 0.075, 0.086, 0.112, 0.95 },
  card = { 0.095, 0.108, 0.140, 0.95 },
  rowA = { 0.070, 0.080, 0.105, 0.88 },
  rowB = { 0.085, 0.096, 0.125, 0.88 },
  rowSel = { 0.170, 0.135, 0.065, 0.96 },
  border = { 0.22, 0.25, 0.32, 0.90 },
  gold = { 0.95, 0.72, 0.22, 1.0 },
  goldDim = { 0.62, 0.46, 0.16, 0.90 },
  text = { 0.93, 0.94, 0.97, 1.0 },
  muted = { 0.60, 0.64, 0.72, 1.0 },
}

local function skin(f, bg, border)
  f:SetBackdrop(BACKDROP)
  local c = bg or C.panel
  local b = border or C.border
  f:SetBackdropColor(c[1], c[2], c[3], c[4])
  f:SetBackdropBorderColor(b[1], b[2], b[3], b[4])
end

local frame = CreateFrame("Frame", "KenshokinMainWindow", UIParent, "BackdropTemplate")
frame:SetSize(920, 660)
frame:SetPoint("CENTER")
frame:SetFrameStrata("FULLSCREEN_DIALOG")
frame:SetToplevel(true)
frame:SetClampedToScreen(true)
frame:SetMovable(true)
frame:EnableMouse(true)
frame:RegisterForDrag("LeftButton")
frame:SetScript("OnDragStart", frame.StartMoving)
frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
skin(frame, C.bg, C.goldDim)
frame:Hide()
M.frame = frame

if type(UISpecialFrames) == "table" then
  table.insert(UISpecialFrames, "KenshokinMainWindow")
end

-- Header
local header = CreateFrame("Frame", nil, frame, "BackdropTemplate")
header:SetHeight(52)
header:SetPoint("TOPLEFT", 1, -1)
header:SetPoint("TOPRIGHT", -1, -1)
skin(header, { 0.035, 0.040, 0.056, 1 }, C.border)

local emblem = header:CreateTexture(nil, "ARTWORK")
emblem:SetSize(30, 30)
emblem:SetPoint("LEFT", 16, 0)
emblem:SetTexture("Interface\\AddOns\\Kenshokin\\icon")

local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
title:SetPoint("LEFT", emblem, "RIGHT", 10, 5)
title:SetText("KENSHOKIN")
title:SetTextColor(C.gold[1], C.gold[2], C.gold[3])

local subtitle = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -1)
subtitle:SetText("WORLD PVP BOUNTY BOARD")
subtitle:SetTextColor(C.muted[1], C.muted[2], C.muted[3])

local headerMeta = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
headerMeta:SetPoint("RIGHT", -56, 0)
headerMeta:SetTextColor(C.muted[1], C.muted[2], C.muted[3])

local function makeBtn(parent, label, w, h, fn, accent)
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b:SetSize(w or 110, h or 26)
  b._accent = accent
  skin(b, accent and { 0.24, 0.17, 0.06, 0.95 } or C.card, accent and C.gold or C.border)
  b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.label:SetPoint("CENTER")
  b.label:SetText(label)
  b.label:SetTextColor(accent and C.gold[1] or C.text[1], accent and C.gold[2] or C.text[2], accent and C.gold[3] or C.text[3])
  b:SetScript("OnEnter", function(self)
    if self._disabled then return end
    self:SetBackdropBorderColor(C.gold[1], C.gold[2], C.gold[3], 1)
  end)
  b:SetScript("OnLeave", function(self)
    if self._disabled then
      self:SetBackdropBorderColor(0.18, 0.20, 0.25, 0.65)
      return
    end
    local bc = self._active and C.gold or (accent and C.gold or C.border)
    self:SetBackdropBorderColor(bc[1], bc[2], bc[3], bc[4])
  end)
  b:SetScript("OnClick", fn)
  return b
end

local function setBtnEnabled(b, enabled)
  b._disabled = not enabled
  if b.SetEnabled then b:SetEnabled(enabled) end
  if enabled then
    local accent = b._accent
    skin(b, accent and { 0.24, 0.17, 0.06, 0.95 } or C.card, accent and C.gold or C.border)
    b.label:SetTextColor(accent and C.gold[1] or C.text[1], accent and C.gold[2] or C.text[2], accent and C.gold[3] or C.text[3])
  else
    skin(b, { 0.06, 0.07, 0.09, 0.6 }, { 0.18, 0.20, 0.25, 0.65 })
    b.label:SetTextColor(0.42, 0.45, 0.50)
  end
end

local closeBtn = makeBtn(header, "X", 28, 28, function() frame:Hide() end)
closeBtn:SetPoint("RIGHT", -12, 0)

local function makeInput(parent, w, h)
  local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  box:SetSize(w, h or 28)
  skin(box, { 0.03, 0.036, 0.05, 1 }, C.border)
  local eb = CreateFrame("EditBox", nil, box)
  eb:SetPoint("TOPLEFT", 8, -4)
  eb:SetPoint("BOTTOMRIGHT", -8, 4)
  eb:SetFontObject(GameFontHighlight)
  eb:SetAutoFocus(false)
  eb:SetScript("OnEscapePressed", eb.ClearFocus)
  box.eb = eb
  return box, eb
end

-- Tabs (5 tabs: Board, Leaders, Blacklist, Settings, Post)
local tabDefs = { "Board", "Leaders", "Blacklist", "Settings", "Post" }
local tabButtons, pages, activeTab = {}, {}, 1

local nav = CreateFrame("Frame", nil, frame, "BackdropTemplate")
nav:SetHeight(36)
nav:SetPoint("TOPLEFT", 12, -60)
nav:SetPoint("TOPRIGHT", -12, -60)
skin(nav, { 0.055, 0.064, 0.086, 0.95 }, C.border)

for i, name in ipairs(tabDefs) do
  local b = CreateFrame("Button", nil, nav, "BackdropTemplate")
  b:SetSize(168, 30)
  b:SetPoint("LEFT", 6 + (i - 1) * 174, 0)
  skin(b, C.panel, C.border)
  b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  b.text:SetPoint("CENTER")
  b.text:SetText(name)
  b.bar = b:CreateTexture(nil, "OVERLAY")
  b.bar:SetHeight(2)
  b.bar:SetPoint("BOTTOMLEFT", 2, 1)
  b.bar:SetPoint("BOTTOMRIGHT", -2, 1)
  b.bar:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 1)
  b.bar:Hide()
  b:SetScript("OnClick", function() M.ShowTab(i) end)
  tabButtons[i] = b

  local p = CreateFrame("Frame", nil, frame)
  p:SetPoint("TOPLEFT", 12, -104)
  p:SetPoint("BOTTOMRIGHT", -12, 12)
  p:Hide()
  pages[i] = p
end

local function makeList(parent, topOffset, bottomOffset)
  local wrap = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  wrap:SetPoint("TOPLEFT", 0, topOffset or 0)
  wrap:SetPoint("BOTTOMRIGHT", 0, bottomOffset or 0)
  skin(wrap, C.panel, C.border)
  local sf = CreateFrame("ScrollFrame", nil, wrap, "UIPanelScrollFrameTemplate")
  sf:SetPoint("TOPLEFT", 6, -6)
  sf:SetPoint("BOTTOMRIGHT", -24, 6)
  local c = CreateFrame("Frame", nil, sf)
  c:SetSize(846, 1)
  sf:SetScrollChild(c)
  sf:HookScript("OnSizeChanged", function(self, w)
    if w and w > 0 then c:SetWidth(w) end
  end)
  c.rows = {}
  return c, wrap
end

local function paintRows(content, rows, onClick)
  for i, item in ipairs(rows) do
    local r = content.rows[i]
    if not r then
      r = CreateFrame("Button", nil, content, "BackdropTemplate")
      r:SetHeight(34)
      r:SetPoint("TOPLEFT", 2, -((i - 1) * 38))
      r:SetPoint("TOPRIGHT", -2, -((i - 1) * 38))
      r.mark = r:CreateTexture(nil, "OVERLAY")
      r.mark:SetSize(3, 24)
      r.mark:SetPoint("LEFT", 4, 0)
      r.mark:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 1)
      r.right = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
      r.right:SetPoint("RIGHT", -12, 0)
      r.right:SetJustifyH("RIGHT")
      r.left = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      r.left:SetPoint("LEFT", 14, 0)
      r.left:SetPoint("RIGHT", r.right, "LEFT", -12, 0)
      r.left:SetJustifyH("LEFT")
      content.rows[i] = r
    end
    local selBg, selBorder, markColor = C.rowSel, C.gold, C.gold
    if item.selected and item.class and _G.RAID_CLASS_COLORS and _G.RAID_CLASS_COLORS[item.class] then
      local cc = _G.RAID_CLASS_COLORS[item.class]
      selBg = { (cc.r or 1) * 0.18, (cc.g or 0.8) * 0.18, (cc.b or 0.3) * 0.18, 0.92 }
      selBorder = { cc.r or 1, cc.g or 0.8, cc.b or 0.3, 0.95 }
      markColor = selBorder
    end
    local bg = item.selected and selBg or ((i % 2 == 1) and C.rowA or C.rowB)
    skin(r, bg, item.selected and selBorder or C.border)
    r.mark:SetColorTexture(markColor[1], markColor[2], markColor[3], 1)
    r.mark:SetShown(item.selected == true)
    r.left:SetText(item.left or "")
    r.right:SetText(item.right or "")
    r.right:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
    r:SetScript("OnClick", function(_, btn) if onClick then onClick(item, btn) end end)
    r:Show()
  end
  for i = #rows + 1, #content.rows do content.rows[i]:Hide() end
  content:SetHeight(math.max(1, #rows * 38))
end

-- TAB 1: Board
local selectedReport, sortBy = nil, "beri"
local boardSearchBox, boardSearch = makeInput(pages[1], 240, 28)
boardSearchBox:SetPoint("TOPLEFT", 0, 0)
boardSearch:SetScript("OnTextChanged", function() M.RefreshBounties() end)

local sortBtn = makeBtn(pages[1], "Sort: Beri", 110, 28, function(self)
  sortBy = sortBy == "beri" and "gold" or "beri"
  self.label:SetText(sortBy == "beri" and "Sort: Beri" or "Sort: Gold")
  M.RefreshBounties()
end)
sortBtn:SetPoint("LEFT", boardSearchBox, "RIGHT", 8, 0)

local quickPostBtn = makeBtn(pages[1], "+ Post Bounty", 120, 28, function() M.ShowTab(5) end, true)
quickPostBtn:SetPoint("TOPRIGHT", 0, 0)

local boardList = makeList(pages[1], -36, 92)

local detailCard = CreateFrame("Frame", nil, pages[1], "BackdropTemplate")
detailCard:SetHeight(84)
detailCard:SetPoint("BOTTOMLEFT", 0, 0)
detailCard:SetPoint("BOTTOMRIGHT", 0, 0)
skin(detailCard, C.card, C.goldDim)

local detailText = detailCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
detailText:SetPoint("TOPLEFT", 14, -12)
detailText:SetPoint("TOPRIGHT", -14, -12)
detailText:SetJustifyH("LEFT")
detailText:SetText("Select a bounty above to prepare claim mail (requires confirmed combat-log kill) or copy Discord announcement.")

local claimBtn = makeBtn(detailCard, "Claim", 110, 26, function()
  if not selectedReport or not ns.Payments or not ns.Payments.RequestClaimMail then return end
  local ok, msg = ns.Payments.RequestClaimMail(selectedReport)
  if msg then print("Kenshokin: " .. msg) end
  if ok then M.Refresh() end
end, true)
claimBtn:SetPoint("BOTTOMLEFT", 14, 10)

local closeClaimBtn = makeBtn(detailCard, "Reward Claimed", 120, 26, function()
  if not selectedReport or not ns.Payments or not ns.Payments.ConfirmReceived then return end
  if ns.Payments.ConfirmReceived(selectedReport.id) then
    print("Kenshokin: bounty closed out as reward claimed.")
    selectedReport = nil
    M.Refresh()
  else
    print("Kenshokin: only the hunter with a confirmed kill on a killed bounty can close it out.")
  end
end)
closeClaimBtn:SetPoint("LEFT", claimBtn, "RIGHT", 8, 0)

local function lastSightingLocation(key)
  local target = key and ns.Targets and ns.Targets.Get and ns.Targets.Get(key)
  if not target then return nil end
  if type(target.lastSighting) == "table" and tonumber(target.lastSighting.mapID) then
    return tonumber(target.lastSighting.mapID), tonumber(target.lastSighting.x), tonumber(target.lastSighting.y)
  end
  local list = target.sightings or {}
  for i = #list, 1, -1 do
    local s = list[i]
    if type(s) == "table" and tonumber(s.mapID) then
      return tonumber(s.mapID), tonumber(s.x), tonumber(s.y)
    end
  end
  return nil
end

local function openMapTo(mapID, x, y)
  if not mapID then return end
  if type(OpenWorldMap) == "function" then
    pcall(OpenWorldMap, mapID)
  elseif WorldMapFrame then
    if type(ShowUIPanel) == "function" then pcall(ShowUIPanel, WorldMapFrame)
    elseif WorldMapFrame.Show then WorldMapFrame:Show() end
  end
  if WorldMapFrame and WorldMapFrame.SetMapID then pcall(WorldMapFrame.SetMapID, WorldMapFrame, mapID) end
  if x and y then
    local api = _G.OpenMapAPI
    if type(api) == "table" and type(api.IsStitched) == "function" and api.IsStitched()
      and type(api.WorldFromMap) == "function" and type(api.ShowWorld) == "function" then
      local ok, u, v = pcall(api.WorldFromMap, mapID, x, y)
      if ok and type(u) == "number" and type(v) == "number" then
        pcall(api.ShowWorld, u, v)
      end
    elseif WorldMapFrame and WorldMapFrame.ScrollContainer and type(WorldMapFrame.ScrollContainer.SetPanTarget) == "function" then
      pcall(WorldMapFrame.ScrollContainer.SetPanTarget, WorldMapFrame.ScrollContainer, x, y)
    end
  end
  if ns.MapOpen and ns.MapOpen.Redraw then ns.MapOpen.Redraw()
  elseif ns.MapBlizzard and ns.MapBlizzard.Refresh then ns.MapBlizzard.Refresh() end
end

local discordBtn = makeBtn(detailCard, "Copy for Discord", 130, 26, function()
  if not selectedReport or not ns.Discord then return end
  if not (ns.Payments and ns.Payments.HasConfirmedKill and ns.Payments.HasConfirmedKill(selectedReport.targetKey)) then return end
  M.ShowCopy(ns.Discord.ClaimText(selectedReport))
end)
discordBtn:SetPoint("LEFT", closeClaimBtn, "RIGHT", 8, 0)

local mapBtn = makeBtn(detailCard, "Map", 90, 26, function()
  if not selectedReport then return end
  local mapID, x, y = lastSightingLocation(selectedReport.targetKey)
  if mapID then openMapTo(mapID, x, y) end
end)
mapBtn:SetPoint("LEFT", discordBtn, "RIGHT", 8, 0)

local function updateBoardButtons()
  local hasSel = selectedReport ~= nil
  local hasKill = hasSel and ns.Payments and ns.Payments.HasConfirmedKill and ns.Payments.HasConfirmedKill(selectedReport.targetKey) or false
  setBtnEnabled(claimBtn, hasKill)
  setBtnEnabled(closeClaimBtn, hasKill)
  setBtnEnabled(discordBtn, hasKill)
  setBtnEnabled(mapBtn, hasSel and lastSightingLocation(selectedReport.targetKey) ~= nil)
end
updateBoardButtons()

-- TAB 2: Leaders (Day, Week, Month, All)
local period = "all"
local leaderControls = CreateFrame("Frame", nil, pages[2])
leaderControls:SetHeight(30)
leaderControls:SetPoint("TOPLEFT", 0, 0)
leaderControls:SetPoint("TOPRIGHT", 0, 0)

local periodBtns = {}
for idx, pName in ipairs({ "day", "week", "month", "all" }) do
  local b = makeBtn(leaderControls, pName:sub(1, 1):upper() .. pName:sub(2), 76, 26, function()
    period = pName
    M.RefreshLeaderboard()
  end)
  b:SetPoint("LEFT", (idx - 1) * 82, 0)
  periodBtns[pName] = b
end

local shareBtn = makeBtn(leaderControls, "Share / Refresh", 132, 26, function()
  if ns.Beri and ns.Beri.PublishLeaderboard then ns.Beri.PublishLeaderboard() end
  if ns.Transport then
    ns.Transport.Send("SCORE_QUERY", { ns.Util.Now() })
    ns.Transport.Flush()
  end
  M.RefreshLeaderboard()
end, true)
shareBtn:SetPoint("RIGHT", 0, 0)

local leaderDiscordBtn = makeBtn(leaderControls, "Copy for Discord", 126, 26, function()
  if ns.Discord and ns.Beri then
    M.ShowCopy(ns.Discord.LeaderboardText(period, ns.Beri.Leaderboard(period, false)))
  end
end)
leaderDiscordBtn:SetPoint("RIGHT", shareBtn, "LEFT", -8, 0)

local leaderList = makeList(pages[2], -36, 0)

-- TAB 3: Blacklist
local banNameBox, banName = makeInput(pages[3], 180, 28)
banNameBox:SetPoint("TOPLEFT", 0, 0)
local banReasonBox, banReason = makeInput(pages[3], 280, 28)
banReasonBox:SetPoint("LEFT", banNameBox, "RIGHT", 8, 0)
local banBtn = makeBtn(pages[3], "Ban Poster", 104, 28, function()
  if banName:GetText() ~= "" and ns.BlacklistUI then
    ns.BlacklistUI.Add(banName:GetText(), banReason:GetText())
    banName:SetText("")
    banReason:SetText("")
    M.RefreshBlacklist()
  end
end, true)
banBtn:SetPoint("LEFT", banReasonBox, "RIGHT", 8, 0)
local banList = makeList(pages[3], -36, 0)

-- TAB 4: Settings + Copy Panel
local settingsCard = CreateFrame("Frame", nil, pages[4], "BackdropTemplate")
settingsCard:SetPoint("TOPLEFT", 0, 0)
settingsCard:SetPoint("TOPRIGHT", 0, 0)
settingsCard:SetHeight(248)
skin(settingsCard, C.panel, C.border)

local settingCBs = {}

local function syncSettingCBs()
  for key, cb in pairs(settingCBs) do
    local val = ns.SettingsUI and ns.SettingsUI.Get(key)
    cb:SetChecked(val == true)
  end
end

local function addToggle(label, key, x, y)
  local cb = CreateFrame("CheckButton", nil, settingsCard, "UICheckButtonTemplate")
  cb:SetPoint("TOPLEFT", x, y)
  cb.text = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  cb.text:SetPoint("LEFT", cb, "RIGHT", 6, 0)
  cb.text:SetText(label)
  cb:SetScript("OnShow", function(self) self:SetChecked(ns.SettingsUI and ns.SettingsUI.Get(key) == true) end)
  cb:SetScript("OnClick", function(self) if ns.SettingsUI then ns.SettingsUI.Set(key, self:GetChecked() == true) end end)
  settingCBs[key] = cb
  return cb
end

addToggle("Popup alerts", "popup", 14, -14)
addToggle("Popup flash", "popupFlash", 14, -46)
addToggle("Subtle sound", "sound", 14, -78)
addToggle("Take a proof screenshot when I kill a bounty target", "proofShots", 14, -110)
addToggle("World-map heat", "heatMap", 420, -14)
addToggle("Peer sync", "sync", 420, -46)

local nearbyCB = CreateFrame("CheckButton", nil, settingsCard, "UICheckButtonTemplate")
nearbyCB:SetPoint("TOPLEFT", 420, -78)
nearbyCB.text = nearbyCB:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
nearbyCB.text:SetPoint("LEFT", nearbyCB, "RIGHT", 6, 0)
nearbyCB.text:SetText("Nearby enemy frame")
nearbyCB:SetScript("OnShow", function(self) self:SetChecked(ns.SettingsUI and ns.SettingsUI.Get("nearby") ~= false) end)
nearbyCB:SetScript("OnClick", function(self)
  local on = self:GetChecked() == true
  if ns.SettingsUI then ns.SettingsUI.Set("nearby", on) end
  if ns.Nearby and ns.Nearby.SetEnabled then ns.Nearby.SetEnabled(on) end
end)

addToggle("Hide WantedDeadOrDead nearby window", "disableWantedNearby", 420, -110)

local dumpBtn = makeBtn(settingsCard, "Dump", 110, 28, function()
  if ns.Commands and ns.Commands.DumpText then M.ShowCopy(ns.Commands.DumpText()) end
end)
dumpBtn:SetPoint("TOPLEFT", 16, -152)

local checkBtn = makeBtn(settingsCard, "Client check", 120, 28, function()
  if ns.Commands and ns.Commands.Phase0Text then M.ShowCopy(ns.Commands.Phase0Text()) end
end)
checkBtn:SetPoint("LEFT", dumpBtn, "RIGHT", 8, 0)

local purgeLbBtn = makeBtn(settingsCard, "Purge leaderboard", 150, 28, function()
  StaticPopupDialogs.KENSHOKIN_PURGE = {
    text = "Delete saved leaderboard history on this account? Online peers can resend their saved totals.",
    button1 = YES,
    button2 = NO,
    OnAccept = function()
      if ns.Beri then ns.Beri.PurgeLeaderboard() end
      if ns.Transport then ns.Transport.Send("SCORE_QUERY", { ns.Util.Now() }) end
      M.RefreshLeaderboard()
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
  }
  local dialog = StaticPopup_Show("KENSHOKIN_PURGE")
  if dialog then
    dialog:SetFrameStrata("TOOLTIP")
    dialog:Raise()
  end
end)
purgeLbBtn:SetPoint("LEFT", checkBtn, "RIGHT", 8, 0)

local recSettingsBtn = makeBtn(settingsCard, "Set 3rd-party settings", 210, 28, function()
  if not ns.SettingsUI or not ns.SettingsUI.ApplyRecommendedAddonSettings then return end
  local ok, msg = ns.SettingsUI.ApplyRecommendedAddonSettings()
  syncSettingCBs()
  if msg then
    settingsStatus:SetText(msg)
    ns.Util.Print(msg)
  end
  if M.Refresh then M.Refresh() end
end)
recSettingsBtn:SetPoint("LEFT", purgeLbBtn, "RIGHT", 8, 0)
recSettingsBtn:SetScript("OnEnter", function(self)
  if not _G.GameTooltip then return end
  _G.GameTooltip:SetOwner(self, "ANCHOR_TOP")
  _G.GameTooltip:SetText("Recommended 3rd-party addon settings", 1, 0.82, 0.2)
  _G.GameTooltip:AddLine("Updates settings in third-party companion addons (WantedDeadOrDead and HeadHunter) to avoid duplicate alerts/popups.", 1, 1, 1, true)
  _G.GameTooltip:Show()
end)
recSettingsBtn:SetScript("OnLeave", function()
  if _G.GameTooltip then _G.GameTooltip:Hide() end
end)

local settingsStatus = settingsCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
settingsStatus:SetPoint("TOPLEFT", 16, -196)
settingsStatus:SetPoint("TOPRIGHT", -16, -196)
settingsStatus:SetJustifyH("LEFT")
settingsStatus:SetTextColor(C.muted[1], C.muted[2], C.muted[3])

local copyPanel = CreateFrame("Frame", nil, pages[4], "BackdropTemplate")
copyPanel:SetPoint("TOPLEFT", settingsCard, "BOTTOMLEFT", 0, -10)
copyPanel:SetPoint("BOTTOMRIGHT", 0, 0)
skin(copyPanel, { 0.03, 0.035, 0.05, 0.98 }, C.goldDim)

local copyTitle = copyPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
copyTitle:SetPoint("TOPLEFT", 12, -10)
copyTitle:SetText("OUTPUT / COPY BOX (Ctrl+C)")
copyTitle:SetTextColor(C.gold[1], C.gold[2], C.gold[3])

local copyBox = CreateFrame("EditBox", nil, copyPanel)
copyBox:SetMultiLine(true)
copyBox:SetAutoFocus(false)
copyBox:SetFontObject(GameFontHighlight)
copyBox:SetPoint("TOPLEFT", 12, -28)
copyBox:SetPoint("BOTTOMRIGHT", -12, 12)
copyBox:SetScript("OnEscapePressed", copyBox.ClearFocus)

function M.ShowCopy(text)
  M.ShowTab(4)
  copyBox:SetText(text or "")
  copyBox:SetFocus()
  copyBox:HighlightText()
end

-- TAB 5: Post
local postCard = CreateFrame("Frame", nil, pages[5], "BackdropTemplate")
postCard:SetPoint("TOPLEFT", 0, 0)
postCard:SetPoint("TOPRIGHT", 0, 0)
postCard:SetHeight(240)
skin(postCard, C.panel, C.border)

local function postLabel(txt, y)
  local fs = postCard:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  fs:SetPoint("TOPLEFT", 18, y)
  fs:SetText(txt)
  fs:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
end

postLabel("Target Character", -18)
local postNameBox, postName = makeInput(postCard, 260, 28)
postNameBox:SetPoint("TOPLEFT", 18, -38)

postLabel("Reward (Gold)", -78)
local postGoldBox, postGold = makeInput(postCard, 140, 28)
postGoldBox:SetPoint("TOPLEFT", 18, -98)

postLabel("Reason / Note", -138)
local postNoteBox, postNote = makeInput(postCard, 480, 28)
postNoteBox:SetPoint("TOPLEFT", 18, -158)

local postSubmit = makeBtn(postCard, "Post Bounty", 140, 30, function()
  local name = postName:GetText()
  if not name or name == "" then return end
  local g = tonumber(postGold:GetText()) or 0
  local reward = g > 0 and { kind = "gold", amount = math.floor(g * 10000) } or { kind = "none", amount = 0 }
  ns.Bounties.Post(name, reward, postNote:GetText(), "kenshokin")
  postName:SetText("")
  postGold:SetText("")
  postNote:SetText("")
  M.ShowTab(1)
end, true)
postSubmit:SetPoint("TOPLEFT", 18, -198)

-- Refresh functions
local function ageText(t)
  if type(t) ~= "number" or t <= 0 then return nil end
  local d = math.max(0, ns.Util.Now() - t)
  if d < 60 then return d .. "s ago" end
  if d < 3600 then return math.floor(d / 60) .. "m ago" end
  if d < 86400 then return math.floor(d / 3600) .. "h ago" end
  return math.floor(d / 86400) .. "d ago"
end

local function placeText(key)
  local target = ns.Targets and ns.Targets.Get and ns.Targets.Get(key)
  local s = target and target.lastSighting
  if type(s) ~= "table" then return "" end
  local z
  if tonumber(s.mapID) and tonumber(s.mapID) > 0 and C_Map and type(C_Map.GetMapInfo) == "function" then
    local ok, info = pcall(C_Map.GetMapInfo, tonumber(s.mapID))
    if ok and type(info) == "table" and type(info.name) == "string" and info.name ~= "" then z = info.name end
  end
  if not z or z == "" then z = s.zoneName or s.zone or target.zone end
  if not z or z == "" then return "" end
  local coords = (type(s.x) == "number" and type(s.y) == "number") and string.format(" (%.1f, %.1f)", s.x * 100, s.y * 100) or ""
  return z .. coords
end

local ORIGIN_LABELS = {
  wanted = "WantedDeadOrDead",
  headhunter = "HeadHunter",
  bankaihub = "BankaiHub",
  kenshokin = "Kenshokin",
}

local function originLabel(origin)
  if type(origin) ~= "string" or origin == "" then return "Kenshokin" end
  local low = origin:lower()
  if ORIGIN_LABELS[low] then return ORIGIN_LABELS[low] end
  return origin:sub(1, 1):upper() .. origin:sub(2)
end

function M.RefreshBounties()
  local rows, q = {}, (boardSearch:GetText() or ""):lower()
  local stillPresent = false
  for _, entry in ipairs(ns.BountyBoard.Rows(sortBy, { query = q })) do
    local r = entry.reports[1]
    if r then
      local isSel = selectedReport and selectedReport.id == r.id
      if isSel then stillPresent = true end
      local target = ns.Targets and ns.Targets.Get and ns.Targets.Get(entry.targetKey)
      local loc = placeText(entry.targetKey)
      local locPart = loc ~= "" and ("  ·  " .. loc) or ""
      local killed = r.state == "claimed" or (ns.Payments and ns.Payments.HasConfirmedKill and ns.Payments.HasConfirmedKill(r.targetKey))
      local killedTag = killed and "  [KILLED]" or ""
      local mailTag = r.mailPrepared and "  [Mail Prepared]" or ""
      rows[#rows + 1] = {
        record = r,
        class = target and target.class or nil,
        selected = isSel,
        left = string.format("%s  —  %s%s%s%s", r.target, r.poster or "Unknown", locPart, killedTag, mailTag),
        right = string.format("%d Beri  ·  %s", entry.beri or 0, ns.Theme.Reward(r)),
      }
    end
  end
  if selectedReport and not stillPresent then
    selectedReport = nil
    detailText:SetText("Select a bounty above to prepare claim mail (requires confirmed combat-log kill) or copy Discord announcement.")
  end
  paintRows(boardList, rows, function(item)
    selectedReport = item.record
    local r = selectedReport
    local loc = placeText(r.targetKey)
    local locPart = loc ~= "" and ("  ·  Seen: " .. loc) or ""
    local killed = r.state == "claimed" or (ns.Payments and ns.Payments.HasConfirmedKill and ns.Payments.HasConfirmedKill(r.targetKey))
    local status = killed and "KILLED" or r.state
    local mailPart = r.mailPrepared and "  ·  Mail prepared" or ""
    detailText:SetText(string.format("%s  ·  Poster: %s  ·  Source: %s  ·  %s  ·  %s%s%s", r.target, r.poster or "Unknown", originLabel(r.origin), status, ns.Theme.Reward(r), locPart, mailPart))
    M.RefreshBounties()
  end)
  updateBoardButtons()
end

function M.RefreshLeaderboard()
  for pName, b in pairs(periodBtns) do
    local on = pName == period
    b._active = on
    skin(b, on and { 0.24, 0.17, 0.06, 0.95 } or C.card, on and C.gold or C.border)
    b.label:SetTextColor(on and C.gold[1] or C.text[1], on and C.gold[2] or C.text[2], on and C.gold[3] or C.text[3])
  end
  local rows = {}
  for i, e in ipairs(ns.Beri.Leaderboard(period, false)) do
    rows[#rows + 1] = {
      left = string.format("#%d   %s", i, e.name),
      right = string.format("%d Beri", e.amount),
    }
  end
  paintRows(leaderList, rows)
end

function M.RefreshBlacklist()
  local rows = {}
  for key, ban in pairs(ns.BlacklistUI and ns.BlacklistUI.Rows() or {}) do
    if type(ban) == "table" then
      rows[#rows + 1] = {
        name = ban.name or key,
        left = string.format("%s  —  %s", ban.name or key, ban.reason or "No reason"),
        right = "Click to unban",
      }
    end
  end
  paintRows(banList, rows, function(item)
    if ns.BlacklistUI and ns.BlacklistUI.Remove(item.name) then
      M.RefreshBlacklist()
    end
  end)
end

function M.RefreshSettings()
  local label = ns.Layer and ns.Layer.Current and ns.Layer.Current() or "Layer unknown"
  if not tostring(label):find("^Layer") then label = "Layer " .. tostring(label) end
  headerMeta:SetText(label)
  nearbyCB:SetChecked(ns.SettingsUI and ns.SettingsUI.Get("nearby") ~= false)
  settingsStatus:SetText("Beri scores sync over KenshokinNet (hunters only, on confirmed combat-log kills). Purge clears local history; online peers can resend saved totals.")
end

function M.Refresh()
  M.RefreshSettings()
  M.RefreshBounties()
  M.RefreshLeaderboard()
  M.RefreshBlacklist()
end

function M.SetPeriod(p)
  period = (p == "day" or p == "week" or p == "month" or p == "all") and p or "all"
  M.RefreshLeaderboard()
end

if ns.Events and ns.Events.On then
  ns.Events.On("BOUNTY_SPOTTED", function()
    if frame:IsShown() then M.RefreshBounties() end
  end)
end

local layerElapsed = 0
frame:HookScript("OnUpdate", function(_, elapsed)
  layerElapsed = layerElapsed + elapsed
  if layerElapsed < 1 then return end
  layerElapsed = 0
  local label = ns.Layer and ns.Layer.Current and ns.Layer.Current() or "Layer unknown"
  if not tostring(label):find("^Layer") then label = "Layer " .. tostring(label) end
  if headerMeta:GetText() ~= label then headerMeta:SetText(label) end
end)

function M.ShowTab(n)
  activeTab = tonumber(n) or 1
  if activeTab < 1 or activeTab > #pages then activeTab = 1 end
  for i, p in ipairs(pages) do
    p:SetShown(i == activeTab)
    local b = tabButtons[i]
    local on = i == activeTab
    skin(b, on and C.card or C.panel, on and C.gold or C.border)
    b.text:SetTextColor(on and C.gold[1] or C.muted[1], on and C.gold[2] or C.muted[2], on and C.gold[3] or C.muted[3])
    b.bar:SetShown(on)
  end
  local label = ns.Layer and ns.Layer.Current and ns.Layer.Current() or "Layer unknown"
  if not tostring(label):find("^Layer") then label = "Layer " .. tostring(label) end
  headerMeta:SetText(label)
  frame:SetFrameStrata("FULLSCREEN_DIALOG")
  frame:SetToplevel(true)
  frame:Raise()
  if not frame:IsShown() then frame:Show() end
  M.Refresh()
end

function M.Toggle()
  if frame:IsShown() then frame:Hide() else M.ShowTab(activeTab or 1) end
end

function M.Prefill(name)
  postName:SetText(name or "")
end

ns.Events.On("BOUNTY_CHANGED", function()
  if frame:IsShown() then M.Refresh() end
end)
