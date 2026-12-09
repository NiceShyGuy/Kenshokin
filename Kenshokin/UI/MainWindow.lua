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
frame:SetResizable(true)
if frame.SetResizeBounds then
  frame:SetResizeBounds(920, 560, 1400, 1000)
elseif frame.SetMinResize then
  frame:SetMinResize(920, 560)
  frame:SetMaxResize(1400, 1000)
end
frame:EnableMouse(true)
frame:RegisterForDrag("LeftButton")
frame:SetScript("OnDragStart", frame.StartMoving)
frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
skin(frame, C.bg, C.goldDim)
ns.Theme.ScaleFrame(frame, 920, 660)
frame:Hide()
M.frame = frame

if type(UISpecialFrames) == "table" then
  table.insert(UISpecialFrames, "KenshokinMainWindow")
end

local resizeBtn = CreateFrame("Button", nil, frame)
resizeBtn:SetSize(14, 14)
resizeBtn:SetPoint("BOTTOMRIGHT", -2, 2)
resizeBtn:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
resizeBtn:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
resizeBtn:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
resizeBtn:SetScript("OnMouseDown", function(_, button)
  if button == "LeftButton" and not (InCombatLockdown and InCombatLockdown()) then
    frame:StartSizing("BOTTOMRIGHT")
  end
end)
resizeBtn:SetScript("OnMouseUp", function()
  frame:StopMovingOrSizing()
end)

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

local title = ns.Theme.Font(header:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"), 16)
title:SetPoint("LEFT", emblem, "RIGHT", 10, 5)
title:SetText("KENSHOKIN")
title:SetTextColor(C.gold[1], C.gold[2], C.gold[3])

local subtitle = ns.Theme.Font(header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), 10)
subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -1)
subtitle:SetText("WORLD PVP BOUNTY BOARD")
subtitle:SetTextColor(C.muted[1], C.muted[2], C.muted[3])

local layerBtn = CreateFrame("Button", nil, header)
layerBtn:SetSize(280, 24)
layerBtn:SetPoint("RIGHT", -56, 0)

local headerMeta = ns.Theme.Font(layerBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), 10)
headerMeta:SetPoint("RIGHT", 0, 0)
headerMeta:SetJustifyH("RIGHT")
headerMeta:SetTextColor(C.muted[1], C.muted[2], C.muted[3])

local function makeBtn(parent, label, w, h, fn, accent)
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b:SetSize(w or 110, h or 26)
  b._accent = accent
  skin(b, accent and { 0.24, 0.17, 0.06, 0.95 } or C.card, accent and C.gold or C.border)
  b.label = ns.Theme.Font(b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), 10)
  b.label:SetPoint("CENTER")
  b.label:SetText(label)
  b.label:SetTextColor(accent and C.gold[1] or C.text[1], accent and C.gold[2] or C.text[2], accent and C.gold[3] or C.text[3])
  b:SetScript("OnMouseDown", function(self)
    if self._disabled then return end
    self:SetBackdropColor(0.32, 0.24, 0.10, 1)
    self.label:SetPoint("CENTER", 1, -1)
  end)
  b:SetScript("OnMouseUp", function(self)
    self.label:SetPoint("CENTER", 0, 0)
    local bg = self._accent and { 0.24, 0.17, 0.06, 0.95 } or C.card
    self:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])
  end)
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
  ns.Theme.Font(eb, 12)
  eb:SetAutoFocus(false)
  eb:SetScript("OnEscapePressed", eb.ClearFocus)
  box.eb = eb
  return box, eb
end

-- Tabs (5 tabs: Board, Leaders, Blacklist, Post, Settings)
local tabDefs = { "Board", "Leaders", "Blacklist", "Post", "Settings" }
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
  b.text = ns.Theme.Font(b:CreateFontString(nil, "OVERLAY", "GameFontHighlight"), 12)
  b.text:SetPoint("CENTER")
  b.text:SetText(name)
  b.bar = b:CreateTexture(nil, "OVERLAY")
  b.bar:SetHeight(2)
  b.bar:SetPoint("BOTTOMLEFT", 2, 1)
  b.bar:SetPoint("BOTTOMRIGHT", -2, 1)
  b.bar:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 1)
  b.bar:Hide()
  b:SetScript("OnClick", function()
    if ns.Transport and ns.Transport.queue and ns.Transport.queue[1] and ns.Transport.Flush then
      ns.Transport.Flush()
    end
    M.ShowTab(i)
  end)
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
  c.scrollFrame = sf
  return c, wrap
end

local SUB_BG = { 0.048, 0.055, 0.072, 0.94 }
local classSelColors = {}
local function getClassSel(classFile)
  if not classFile or not _G.RAID_CLASS_COLORS or not _G.RAID_CLASS_COLORS[classFile] then
    return C.rowSel, C.gold
  end
  local cached = classSelColors[classFile]
  if not cached then
    local cc = _G.RAID_CLASS_COLORS[classFile]
    cached = {
      bg = { (cc.r or 1) * 0.18, (cc.g or 0.8) * 0.18, (cc.b or 0.3) * 0.18, 0.92 },
      border = { cc.r or 1, cc.g or 0.8, cc.b or 0.3, 0.95 },
    }
    classSelColors[classFile] = cached
  end
  return cached.bg, cached.border
end

local function paintRows(content, rows, onClick, onDoubleClick)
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
      r.right = ns.Theme.Font(r:CreateFontString(nil, "OVERLAY", "GameFontNormal"), 12)
      r.right:SetPoint("RIGHT", -12, 0)
      r.right:SetJustifyH("RIGHT")
      r.left = ns.Theme.Font(r:CreateFontString(nil, "OVERLAY", "GameFontHighlight"), 12)
      r.left:SetPoint("LEFT", 14, 0)
      r.left:SetPoint("RIGHT", r.right, "LEFT", -12, 0)
      r.left:SetJustifyH("LEFT")
      r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
      r:SetScript("OnClick", function(self, btn)
        if self._onClick then self._onClick(self._item, btn, self._idx) end
      end)
      r:SetScript("OnDoubleClick", function(self, btn)
        if self._onDoubleClick then self._onDoubleClick(self._item, btn, self._idx) end
      end)
      content.rows[i] = r
    end
    local isSub = item.isSubRow == true
    if r._isSub ~= isSub then
      r._isSub = isSub
      r.mark:ClearAllPoints()
      r.mark:SetPoint("LEFT", isSub and 14 or 4, 0)
      r.left:ClearAllPoints()
      r.left:SetPoint("LEFT", isSub and 28 or 14, 0)
      r.left:SetPoint("RIGHT", r.right, "LEFT", -12, 0)
    end
    local selBg, selBorder = getClassSel(item.selected and item.class or nil)
    local markColor = item.selected and selBorder or C.gold
    local selKey = (item.selected and ("1:" .. tostring(item.class or "")) or ("0:" .. tostring(i % 2))) .. (isSub and ":sub" or "")
    if r._selKey ~= selKey then
      r._selKey = selKey
      local bg = item.selected and selBg or (isSub and SUB_BG or ((i % 2 == 1) and C.rowA or C.rowB))
      skin(r, bg, item.selected and selBorder or C.border)
      r.mark:SetColorTexture(markColor[1], markColor[2], markColor[3], 1)
      r.mark:SetShown(item.selected == true and not item.hideMark)
    end
    r._item = item
    r._idx = i
    r._onClick = onClick
    r._onDoubleClick = onDoubleClick
    r.tipTitle = item.tipTitle
    r.tipLines = item.tip
    if item.tip and not r._tipHooked then
      r._tipHooked = true
      r:SetScript("OnEnter", function(self)
        if not _G.GameTooltip or type(self.tipLines) ~= "table" then return end
        GameTooltip:SetOwner(self, "ANCHOR_NONE")
        GameTooltip:ClearAllPoints()
        GameTooltip:SetPoint("BOTTOMRIGHT", self, "TOPRIGHT", 0, 2)
        GameTooltip:SetText(self.tipTitle or "Actions", 1, 0.82, 0.2)
        for _, line in ipairs(self.tipLines) do GameTooltip:AddLine(line, 1, 1, 1, true) end
        GameTooltip:Show()
      end)
      r:SetScript("OnLeave", function()
        if _G.GameTooltip then GameTooltip:Hide() end
      end)
    end
    r.left:SetText(item.left or "")
    r.right:SetText(item.right or "")
    r.right:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
    r:Show()
  end
  for i = #rows + 1, #content.rows do content.rows[i]:Hide() end
  content:SetHeight(math.max(1, #rows * 38))
end

-- TAB 1: Board
local selectedReport, selectedEntry, selectedSingleReport, sortBy = nil, nil, false, "beri"
local expandedTargets = {}
local BOARD_ROW_TIP = {
  "Double-click a target: expand or collapse its poster bounties.",
  "Double-click your own poster: edit its reward and reason.",
  "Right-click: track target, set target, or open the map.",
}
local BOARD_SUB_TIP = {
  "Double-click your own poster: edit its reward and reason.",
  "Right-click: track target, set target, or open the map.",
}
local boardSearchBox, boardSearch = makeInput(pages[1], 240, 28)
boardSearchBox:SetPoint("TOPLEFT", 0, 0)
boardSearch:SetScript("OnTextChanged", function() M.RefreshBounties() end)

local SORT_ORDER = { "beri", "gold", "seen", "nearest", "difficulty", "guild" }
local SORT_LABELS = { beri = "Sort: Beri", gold = "Sort: Gold", seen = "Sort: Last Seen", nearest = "Sort: Nearest", difficulty = "Sort: Difficulty", guild = "Sort: Guild" }
local SORT_NAMES = { beri = "Beri", gold = "Gold", seen = "Last Seen", nearest = "Nearest", difficulty = "Difficulty", guild = "Guild" }

local sortMenu = CreateFrame("Frame", nil, pages[1], "BackdropTemplate")
sortMenu:SetFrameStrata("TOOLTIP")
sortMenu:SetClampedToScreen(true)
skin(sortMenu, { 0.05, 0.058, 0.080, 0.98 }, C.goldDim)
sortMenu:Hide()
sortMenu.rows = {}

local sortBtn
sortBtn = makeBtn(pages[1], "Sort: Beri", 130, 28, function()
  if sortMenu:IsShown() then sortMenu:Hide(); return end
  sortMenu:SetSize(150, 12 + #SORT_ORDER * 24)
  sortMenu:ClearAllPoints()
  sortMenu:SetPoint("TOPLEFT", sortBtn, "BOTTOMLEFT", 0, -4)
  for i, mode in ipairs(SORT_ORDER) do
    local b = sortMenu.rows[i]
    if not b then
      b = makeBtn(sortMenu, SORT_NAMES[mode] or mode, 134, 22, nil)
      b:SetPoint("TOPLEFT", 8, -(6 + (i - 1) * 24))
      sortMenu.rows[i] = b
    end
    b.label:SetText(SORT_NAMES[mode] or mode)
    if mode == sortBy then
      skin(b, { 0.16, 0.12, 0.03, 0.98 }, C.gold)
      b.label:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
    else
      skin(b, { 0.07, 0.08, 0.11, 0.98 }, C.border)
      b.label:SetTextColor(C.text[1], C.text[2], C.text[3])
    end
    b:SetScript("OnClick", function()
      sortMenu:Hide()
      sortBy = mode
      sortBtn.label:SetText(SORT_LABELS[mode] or "Sort: Beri")
      M.RefreshBounties()
    end)
    b:Show()
  end
  sortMenu:Show()
end)
sortBtn:SetPoint("LEFT", boardSearchBox, "RIGHT", 8, 0)

local quickPostBtn = makeBtn(pages[1], "+ Post Bounty", 120, 28, function() M.ShowTab(4) end, true)
quickPostBtn:SetPoint("TOPRIGHT", 0, 0)

local boardList = makeList(pages[1], -36, 92)

local detailCard = CreateFrame("Frame", nil, pages[1], "BackdropTemplate")
detailCard:SetHeight(84)
detailCard:SetPoint("BOTTOMLEFT", 0, 0)
detailCard:SetPoint("BOTTOMRIGHT", 0, 0)
skin(detailCard, C.card, C.goldDim)

local detailText = ns.Theme.Font(detailCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight"), 12)
detailText:SetPoint("TOPLEFT", 14, -12)
detailText:SetPoint("TOPRIGHT", -14, -12)
detailText:SetJustifyH("LEFT")
detailText:SetText("Select a bounty above to prepare claim mail (requires confirmed combat-log kill) or copy Discord announcement.")

local claimBtn = makeBtn(detailCard, "Claim", 110, 26, function()
  if not selectedReport or not ns.Payments or not ns.Payments.RequestClaimMail then return end
  local reports = (not selectedSingleReport and selectedEntry and selectedEntry.reports) or nil
  local ok, msg = ns.Payments.RequestClaimMail(selectedReport, reports)
  if msg then print("Kenshokin: " .. msg) end
  if ok then M.Refresh() end
end, true)
claimBtn:SetPoint("BOTTOMLEFT", 14, 10)

local closeClaimBtn = makeBtn(detailCard, "Reward Claimed", 120, 26, function()
  if not selectedReport or not ns.Payments or not ns.Payments.ConfirmReceived then return end
  if selectedSingleReport or not selectedEntry or not selectedEntry.reports or #selectedEntry.reports <= 1 then
    if ns.Payments.ConfirmReceived(selectedReport.id) then
      if ns.Transport and ns.Transport.Flush then ns.Transport.Flush() end
      print("Kenshokin: bounty closed out as reward claimed.")
      selectedReport = nil
      selectedEntry = nil
      selectedSingleReport = false
      M.Refresh()
    else
      print("Kenshokin: only the hunter with a confirmed kill on a killed bounty can close it out.")
    end
  else
    local closed = 0
    for _, rep in ipairs(selectedEntry.reports) do
      if ns.Payments.ConfirmReceived(rep.id) then closed = closed + 1 end
    end
    if closed > 0 then
      if ns.Transport and ns.Transport.Flush then ns.Transport.Flush() end
      print(string.format("Kenshokin: %d bounty post%s closed out as reward claimed.", closed, closed == 1 and "" or "s"))
      selectedReport = nil
      selectedEntry = nil
      selectedSingleReport = false
      M.Refresh()
    else
      print("Kenshokin: only the hunter with a confirmed kill on a killed bounty can close it out.")
    end
  end
end)
closeClaimBtn:SetPoint("LEFT", claimBtn, "RIGHT", 8, 0)

local function lastSightingLocation(key)
  local target = key and ns.Targets and ns.Targets.Get and ns.Targets.Get(key)
  if not target then return nil end
  local zoneLookup = ns.Util and ns.Util.ZoneNameToMapID
  if type(target.lastSighting) == "table" then
    local mid = tonumber(target.lastSighting.mapID) or (zoneLookup and zoneLookup(target.lastSighting.zoneName or target.lastSighting.zone))
    if mid then
      return mid, tonumber(target.lastSighting.x), tonumber(target.lastSighting.y)
    end
  end
  local list = target.sightings or {}
  for i = #list, 1, -1 do
    local s = list[i]
    if type(s) == "table" then
      local mid = tonumber(s.mapID) or (zoneLookup and zoneLookup(s.zoneName or s.zone))
      if mid then
        return mid, tonumber(s.x), tonumber(s.y)
      end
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
  if WorldMapFrame and WorldMapFrame.SetMapID then
    local same = false
    local ok, current = pcall(WorldMapFrame.GetMapID, WorldMapFrame)
    if ok and type(current) == "number" then
      local okCompare, equal = pcall(function() return current == mapID end)
      same = okCompare and equal == true
    end
    if not same then pcall(WorldMapFrame.SetMapID, WorldMapFrame, mapID) end
  end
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
  if WorldMapFrame and WorldMapFrame:IsShown() then
    if ns.MapOpen and ns.MapOpen.Redraw then ns.MapOpen.Redraw()
    elseif ns.MapBlizzard and ns.MapBlizzard.Refresh then ns.MapBlizzard.Refresh() end
  end
end

local discordBtn = makeBtn(detailCard, "Copy for Discord", 130, 26, function()
  if not selectedReport or not ns.Discord then return end
  if not (ns.Payments and ns.Payments.HasConfirmedKill and ns.Payments.HasConfirmedKill(selectedReport.targetKey)) then return end
  local reports = (not selectedSingleReport and selectedEntry and selectedEntry.reports) or nil
  M.ShowCopy(ns.Discord.ClaimText(selectedReport, reports))
end)
discordBtn:SetPoint("LEFT", closeClaimBtn, "RIGHT", 8, 0)

local mapCycleKey, mapCycleIdx = nil, 0
local mapBtn = makeBtn(detailCard, "Map", 90, 26, function()
  if not selectedReport then return end
  local key = selectedReport.targetKey
  if ns.Pins then ns.Pins.selectedTargetKey = key end
  local db = ns.DB and ns.DB.Get and ns.DB.Get()
  if db and db.settings and db.settings.heatMapAllPins == true and ns.Heat and ns.Heat.TargetPins then
    local pins = ns.Heat.TargetPins(key, db.settings.mapWindow)
    if #pins > 0 then
      mapCycleIdx = (mapCycleKey == key) and ((mapCycleIdx % #pins) + 1) or 1
      mapCycleKey = key
      local pin = pins[mapCycleIdx]
      if pin and pin.mapID then
        openMapTo(pin.mapID, pin.x, pin.y)
        return
      end
    end
  end
  mapCycleKey, mapCycleIdx = nil, 0
  local mapID, x, y = lastSightingLocation(key)
  if mapID then openMapTo(mapID, x, y) end
end)
mapBtn:SetPoint("LEFT", discordBtn, "RIGHT", 8, 0)

local function hasNonSelfReport(report, reports)
  local me = ns.Util and ns.Util.PlayerName and ns.Util.PlayerName()
  local list = (type(reports) == "table" and #reports > 0) and reports or (report and { report } or {})
  for _, rep in ipairs(list) do
    if type(rep) == "table" and not (me and ns.Util.SameCharacter(rep.poster, me)) then
      return true
    end
  end
  return false
end

local function updateBoardButtons()
  local hasSel = selectedReport ~= nil
  local reports = (not selectedSingleReport and selectedEntry and selectedEntry.reports) or nil
  local hasKill = hasSel and ns.Payments and ns.Payments.HasConfirmedKill and ns.Payments.HasConfirmedKill(selectedReport.targetKey, selectedReport) or false
  local canClaim = hasKill and hasNonSelfReport(selectedReport, reports)
  setBtnEnabled(claimBtn, canClaim)
  setBtnEnabled(closeClaimBtn, canClaim)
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

local expandedHunters = {}
local selectedLeaderKey = nil
local leaderSearchBox, leaderSearch = makeInput(leaderControls, 220, 26)
leaderSearchBox:SetPoint("LEFT", periodBtns.all, "RIGHT", 10, 0)
leaderSearchBox:SetPoint("RIGHT", leaderDiscordBtn, "LEFT", -10, 0)
local leaderSearchHint = ns.Theme.Font(leaderSearchBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"), 11)
leaderSearchHint:SetPoint("LEFT", 10, 0)
leaderSearchHint:SetText("Search hunter, target, poster...")
local function syncLeaderSearchHint()
  leaderSearchHint:SetShown(leaderSearch:GetText() == "" and not leaderSearch:HasFocus())
end
leaderSearch:SetScript("OnEditFocusGained", syncLeaderSearchHint)
leaderSearch:SetScript("OnEditFocusLost", syncLeaderSearchHint)
leaderSearch:SetScript("OnTextChanged", function()
  syncLeaderSearchHint()
  M.RefreshLeaderboard()
end)

local leaderList = makeList(pages[2], -36, 0)
local LEADER_ROW_TIP = {
  "Click: select this hunter and show class colors with each target's level.",
  "Double-click: show or hide this hunter's kill history.",
  "Each line lists a unique target with its total Beri, gold, and items,",
  "the bounty poster name(s), and when the kill was recorded.",
}
local LEADER_SUB_TIP = {
  "Click: select this hunter and show class colors with each target's level.",
  "Double-click: show or hide this hunter's kill history.",
}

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

-- TAB 5: Settings + Copy Panel
local settingsCard = CreateFrame("Frame", nil, pages[5], "BackdropTemplate")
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

local function attachTip(widget, title, desc)
  if not widget or not desc then return end
  widget:SetScript("OnEnter", function(self)
    if not _G.GameTooltip then return end
    _G.GameTooltip:SetOwner(self, "ANCHOR_TOP")
    _G.GameTooltip:SetText(title or "", 1, 0.82, 0.2)
    _G.GameTooltip:AddLine(desc, 1, 1, 1, true)
    _G.GameTooltip:Show()
  end)
  widget:SetScript("OnLeave", function()
    if _G.GameTooltip then _G.GameTooltip:Hide() end
  end)
end

local function addToggle(label, key, x, y, tip)
  local cb = CreateFrame("CheckButton", nil, settingsCard, "UICheckButtonTemplate")
  cb:SetPoint("TOPLEFT", x, y)
  cb.text = ns.Theme.Font(cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight"), 12)
  cb.text:SetPoint("LEFT", cb, "RIGHT", 6, 0)
  cb.text:SetText(label)
  cb:SetScript("OnShow", function(self) self:SetChecked(ns.SettingsUI and ns.SettingsUI.Get(key) == true) end)
  cb:SetScript("OnClick", function(self) if ns.SettingsUI then ns.SettingsUI.Set(key, self:GetChecked() == true) end end)
  attachTip(cb, label, tip)
  settingCBs[key] = cb
  return cb
end

addToggle("Popup alerts", "popup", 14, -14, "Show an on-screen banner when a bounty target is spotted nearby or targets you.")
addToggle("Popup flash", "popupFlash", 14, -46, "Briefly flash the screen edge when a bounty alert triggers.")
addToggle("Subtle sound", "sound", 14, -78, "Play an alert sound when a bounty target is spotted or targets you.")

local soundMenu = CreateFrame("Frame", nil, settingsCard, "BackdropTemplate")
soundMenu:SetFrameStrata("TOOLTIP")
soundMenu:SetClampedToScreen(true)
skin(soundMenu, { 0.05, 0.058, 0.080, 0.98 }, C.goldDim)
soundMenu:Hide()
soundMenu.rows = {}

local soundDropBtn
soundDropBtn = makeBtn(settingsCard, "Raid Warning", 140, 24, function()
  if soundMenu:IsShown() then soundMenu:Hide(); return end
  local list = (ns.SettingsUI and ns.SettingsUI.SOUNDS) or {}
  local curID = tonumber(ns.SettingsUI and ns.SettingsUI.Get("soundID")) or 8959
  soundMenu:SetSize(160, 12 + #list * 24)
  soundMenu:ClearAllPoints()
  soundMenu:SetPoint("TOPLEFT", soundDropBtn, "BOTTOMLEFT", 0, -4)
  for i, entry in ipairs(list) do
    local b = soundMenu.rows[i]
    if not b then
      b = makeBtn(soundMenu, entry.name, 144, 22, nil)
      b:SetPoint("TOPLEFT", 8, -(6 + (i - 1) * 24))
      soundMenu.rows[i] = b
    end
    b.label:SetText(entry.name)
    if entry.id == curID then
      skin(b, { 0.16, 0.12, 0.03, 0.98 }, C.gold)
      b.label:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
    else
      skin(b, { 0.07, 0.08, 0.11, 0.98 }, C.border)
      b.label:SetTextColor(C.text[1], C.text[2], C.text[3])
    end
    b:SetScript("OnClick", function()
      soundMenu:Hide()
      if ns.SettingsUI then ns.SettingsUI.Set("soundID", entry.id) end
      soundDropBtn.label:SetText(entry.name)
    end)
    b:Show()
  end
  soundMenu:Show()
end)
soundDropBtn:SetPoint("LEFT", settingCBs.sound.text, "RIGHT", 12, 0)
soundDropBtn:HookScript("OnShow", function(self)
  if ns.SettingsUI and ns.SettingsUI.SoundName then
    self.label:SetText(ns.SettingsUI.SoundName(ns.SettingsUI.Get("soundID")))
  end
end)
attachTip(soundDropBtn, "Alert Sound", "Choose which sound plays for bounty alerts when Subtle sound is enabled.")

local soundPlayBtn = makeBtn(settingsCard, "Play", 56, 24, function()
  if ns.SettingsUI and ns.SettingsUI.PlayAlertSound then
    ns.SettingsUI.PlayAlertSound()
  end
end)
soundPlayBtn:SetPoint("LEFT", soundDropBtn, "RIGHT", 6, 0)
attachTip(soundPlayBtn, "Preview Sound", "Play the currently selected alert sound.")
addToggle("Proof screenshot on bounty kill", "proofShots", 14, -110, "Automatically stamp a KENSHOKIN: KILL PROOF banner and take a screenshot on confirmed bounty kills.")
addToggle("World-map heat", "heatMap", 420, -14, "Draw class-colored sighting pins on the World Map and OpenMap for recent target sightings.")
addToggle("Peer sync", "sync", 420, -46, "Share bounties, sightings, layers, and leaderboard totals with other Kenshokin users over KenshokinNet.")

local nearbyCB = CreateFrame("CheckButton", nil, settingsCard, "UICheckButtonTemplate")
nearbyCB:SetPoint("TOPLEFT", 420, -78)
nearbyCB.text = ns.Theme.Font(nearbyCB:CreateFontString(nil, "OVERLAY", "GameFontHighlight"), 12)
nearbyCB.text:SetPoint("LEFT", nearbyCB, "RIGHT", 6, 0)
nearbyCB.text:SetText("Nearby enemy frame")
nearbyCB:SetScript("OnShow", function(self) self:SetChecked(ns.SettingsUI and ns.SettingsUI.Get("nearby") ~= false) end)
nearbyCB:SetScript("OnClick", function(self)
  local on = self:GetChecked() == true
  if ns.SettingsUI then ns.SettingsUI.Set("nearby", on) end
  if ns.Nearby and ns.Nearby.SetEnabled then ns.Nearby.SetEnabled(on) end
end)
attachTip(nearbyCB, "Nearby enemy frame", "Show the floating nearby enemy player tracker with class colors, levels, skull markers, and target warnings.")

local nearbyDelayLabel = ns.Theme.Font(settingsCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight"), 12)
nearbyDelayLabel:SetPoint("TOPLEFT", 424, -116)
nearbyDelayLabel:SetText("Nearby delay remove (s)")
local nearbyDelayBox, nearbyDelayEdit = makeInput(settingsCard, 34, 24)
nearbyDelayBox:SetPoint("LEFT", nearbyDelayLabel, "RIGHT", 6, 0)
nearbyDelayEdit:SetMaxLetters(2)
nearbyDelayEdit:SetScript("OnShow", function(self)
  local v = ns.SettingsUI and ns.SettingsUI.Get("nearbyRemoveDelay")
  self:SetText(tostring(tonumber(v) or 3))
end)
local function saveNearbyDelay(self)
  local n = tonumber(self:GetText())
  if not n then
    local v = ns.SettingsUI and ns.SettingsUI.Get("nearbyRemoveDelay")
    self:SetText(tostring(tonumber(v) or 3))
    return
  end
  if ns.SettingsUI then ns.SettingsUI.Set("nearbyRemoveDelay", n) end
  self:SetText(tostring(ns.SettingsUI and ns.SettingsUI.Get("nearbyRemoveDelay") or n))
end
nearbyDelayEdit:SetScript("OnEnterPressed", function(self)
  saveNearbyDelay(self)
  self:ClearFocus()
end)
nearbyDelayEdit:SetScript("OnEditFocusLost", saveNearbyDelay)
attachTip(nearbyDelayBox, "Nearby removal delay", "Seconds to keep an enemy in the Nearby frame after their nameplate leaves range (0 to 60, default 3).")

addToggle("Show tracking arrow", "targetArrow", 640, -14, "Show directional arrow pointing toward your current target or an enemy targeting you. This beta feature is off by default.")
addToggle("Max nameplate distance (60y)", "nameplateMaxDistance", 640, -46, "Applies nameplateMaxDistance 60 on login and world entry; 60y is the known Forever maximum.")
addToggle("All heatmap pins", "heatMapAllPins", 640, -78, "Show every historical sighting pin per bounty target instead only their last-seen location.")
addToggle("Auto leave layer swap", "autoLeaveLayerSwap", 14, -142, "Automatically leave the swap group after switching layers. Off by default; leaving immediately can return you to your original layer.")
addToggle("Hide Wanted nearby window", "disableWantedNearby", 420, -142, "Keep WantedDeadOrDead nearby window hidden so it does not overlap Kenshokin's Nearby frame.")-- Bankai Hub enemy-list toggle is applied by the 3rd-party settings button.

local dumpBtn = makeBtn(settingsCard, "Dump", 110, 28, function()
  if ns.Commands and ns.Commands.DumpText then M.ShowCopy(ns.Commands.DumpText()) end
end)
dumpBtn:SetPoint("TOPLEFT", 16, -174)
attachTip(dumpBtn, "Dump", "Print current Kenshokin state, bounties, sightings, and peer sync diagnostics into the copy box below.")

local checkBtn = makeBtn(settingsCard, "Client check", 120, 28, function()
  if ns.Commands and ns.Commands.Phase0Text then M.ShowCopy(ns.Commands.Phase0Text()) end
end)
checkBtn:SetPoint("LEFT", dumpBtn, "RIGHT", 8, 0)
attachTip(checkBtn, "Client check", "Inspect WoW Forever client APIs, loaded companion addons, and active channels in the copy box below.")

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
attachTip(purgeLbBtn, "Purge leaderboard", "Clear saved Beri leaderboard history on this account and query online peers to restore shared totals.")

local settingsStatus = ns.Theme.Font(settingsCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), 10)
settingsStatus:SetPoint("TOPLEFT", 16, -220)
settingsStatus:SetPoint("TOPRIGHT", -16, -220)
settingsStatus:SetJustifyH("LEFT")
settingsStatus:SetTextColor(C.muted[1], C.muted[2], C.muted[3])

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
  _G.GameTooltip:AddLine("Updates settings in WantedDeadOrDead, Bankai Hub, and HeadHunter to avoid duplicate alerts/popups and enemy lists.", 1, 1, 1, true)
  _G.GameTooltip:Show()
end)
recSettingsBtn:SetScript("OnLeave", function()
  if _G.GameTooltip then _G.GameTooltip:Hide() end
end)

local copyPanel = CreateFrame("Frame", nil, pages[5], "BackdropTemplate")
copyPanel:SetPoint("TOPLEFT", settingsCard, "BOTTOMLEFT", 0, -10)
copyPanel:SetPoint("BOTTOMRIGHT", 0, 0)
skin(copyPanel, { 0.03, 0.035, 0.05, 0.98 }, C.goldDim)

local copyTitle = ns.Theme.Font(copyPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"), 10)
copyTitle:SetPoint("TOPLEFT", 12, -10)
copyTitle:SetText("OUTPUT / COPY BOX (Ctrl+C)")
copyTitle:SetTextColor(C.gold[1], C.gold[2], C.gold[3])

local copyScroll = CreateFrame("ScrollFrame", nil, copyPanel, "UIPanelScrollFrameTemplate")
copyScroll:SetPoint("TOPLEFT", 8, -26)
copyScroll:SetPoint("BOTTOMRIGHT", -28, 8)
local copyBox = CreateFrame("EditBox", nil, copyScroll)
copyBox:SetMultiLine(true)
copyBox:SetAutoFocus(false)
ns.Theme.Font(copyBox, 12)
copyBox:SetWidth(600)
copyBox:SetHeight(300)
copyBox:SetJustifyH("LEFT")
copyBox:SetJustifyV("TOP")
if copyBox.SetIndentedWordWrap then copyBox:SetIndentedWordWrap(false) end
copyScroll:SetScrollChild(copyBox)
local function updateCopyBoxHeight()
  local strH = (copyBox.GetStringHeight and copyBox:GetStringHeight()) or 0
  copyBox:SetHeight(math.max(copyScroll:GetHeight() or 100, strH + 8))
end
copyScroll:HookScript("OnSizeChanged", function(self, width)
  if width and width > 28 then copyBox:SetWidth(width - 28) end
  updateCopyBoxHeight()
end)
copyBox:HookScript("OnTextChanged", updateCopyBoxHeight)
copyBox:SetScript("OnEscapePressed", copyBox.ClearFocus)

function M.ShowCopy(text)
  M.ShowTab(5)
  copyBox:SetText(text or "")
  updateCopyBoxHeight()
  copyScroll:SetVerticalScroll(0)
  copyBox:SetFocus()
  copyBox:HighlightText()
end

-- TAB 4: Post
local postCard = CreateFrame("Frame", nil, pages[4], "BackdropTemplate")
postCard:SetPoint("TOPLEFT", 0, 0)
postCard:SetPoint("TOPRIGHT", 0, 0)
postCard:SetHeight(240)
skin(postCard, C.panel, C.border)

local function postLabel(txt, y)
  local fs = ns.Theme.Font(postCard:CreateFontString(nil, "OVERLAY", "GameFontNormal"), 12)
  fs:SetPoint("TOPLEFT", 18, y)
  fs:SetText(txt)
  fs:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
end

postLabel("Target Character", -18)
local postNameBox, postName = makeInput(postCard, 260, 28)
postNameBox:SetPoint("TOPLEFT", 18, -38)

postLabel("Reward", -78)
local postGoldBox, postGold = makeInput(postCard, 80, 28)
postGoldBox:SetPoint("TOPLEFT", 18, -98)
postGold:SetNumeric(true)
postGold:SetMaxLetters(6)
local postGoldLbl = ns.Theme.Font(postCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight"), 12)
postGoldLbl:SetPoint("LEFT", postGoldBox, "RIGHT", 4, 0)
postGoldLbl:SetText("g")
postGoldLbl:SetTextColor(C.gold[1], C.gold[2], C.gold[3])

local postSilverBox, postSilver = makeInput(postCard, 56, 28)
postSilverBox:SetPoint("LEFT", postGoldLbl, "RIGHT", 10, 0)
postSilver:SetNumeric(true)
postSilver:SetMaxLetters(2)
local postSilverLbl = ns.Theme.Font(postCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight"), 12)
postSilverLbl:SetPoint("LEFT", postSilverBox, "RIGHT", 4, 0)
postSilverLbl:SetText("s")
postSilverLbl:SetTextColor(0.78, 0.80, 0.85)

local postCopperBox, postCopper = makeInput(postCard, 56, 28)
postCopperBox:SetPoint("LEFT", postSilverLbl, "RIGHT", 10, 0)
postCopper:SetNumeric(true)
postCopper:SetMaxLetters(2)
local postCopperLbl = ns.Theme.Font(postCard:CreateFontString(nil, "OVERLAY", "GameFontHighlight"), 12)
postCopperLbl:SetPoint("LEFT", postCopperBox, "RIGHT", 4, 0)
postCopperLbl:SetText("c")
postCopperLbl:SetTextColor(0.80, 0.50, 0.25)

postLabel("Reason / Note", -138)
local postNoteBox, postNote = makeInput(postCard, 480, 28)
postNoteBox:SetPoint("TOPLEFT", 18, -158)

local editingReport = nil
local postSubmit, postCancelEdit

postName:SetScript("OnTextChanged", function(self)
  if not postSubmit or not postSubmit.label then return end
  local key = ns.Util and ns.Util.NameKey and ns.Util.NameKey(self:GetText())
  local matches = editingReport and key and editingReport.targetKey == key
  postSubmit.label:SetText(matches and "Update Bounty" or "Post Bounty")
end)

local function resetPostForm()
  editingReport = nil
  postName:SetText("")
  postGold:SetText("")
  postSilver:SetText("")
  postCopper:SetText("")
  postNote:SetText("")
  if postSubmit and postSubmit.label then postSubmit.label:SetText("Post Bounty") end
  if postCancelEdit then postCancelEdit:Hide() end
end

postSubmit = makeBtn(postCard, "Post Bounty", 140, 30, function()
  local name = postName:GetText()
  if not name or name == "" then return end
  local g = math.max(0, math.floor(tonumber(postGold:GetText()) or 0))
  local s = math.max(0, math.floor(tonumber(postSilver:GetText()) or 0))
  local c = math.max(0, math.floor(tonumber(postCopper:GetText()) or 0))
  local amount = g * 10000 + s * 100 + c
  local reward = amount > 0 and { kind = "gold", amount = amount } or { kind = "none", amount = 0 }
  local saved, postErr
  local nameKey = ns.Util and ns.Util.NameKey and ns.Util.NameKey(name)
  if editingReport and nameKey and nameKey == editingReport.targetKey and ns.Bounties and ns.Bounties.Update then
    saved, postErr = ns.Bounties.Update(editingReport.id, reward, postNote:GetText())
  else
    saved, postErr = ns.Bounties.Post(name, reward, postNote:GetText(), "kenshokin")
  end
  if saved and ns.Transport then
    if ns.Transport.Flush then ns.Transport.Flush() end
    if ns.Transport.FlushDirect then ns.Transport.FlushDirect() end
  elseif not saved and postErr and ns.Util and ns.Util.Print then
    ns.Util.Print(postErr)
  end
  resetPostForm()
  M.ShowTab(1)
end, true)
postSubmit:SetPoint("TOPLEFT", 18, -198)

postCancelEdit = makeBtn(postCard, "Cancel Edit", 110, 30, function()
  resetPostForm()
  M.ShowTab(1)
end)
postCancelEdit:SetPoint("LEFT", postSubmit, "RIGHT", 8, 0)
postCancelEdit:Hide()

local function isOwnEditableReport(report)
  if type(report) ~= "table" or report.origin ~= "kenshokin" or report.state ~= "open" then return false end
  local meKey = ns.Util and ns.Util.PlayerKey and ns.Util.PlayerKey()
  if report.posterKey and meKey and report.posterKey == meKey then return true end
  return ns.Util and ns.Util.SameCharacter and ns.Util.SameCharacter(report.poster, ns.Util.PlayerName()) or false
end

local function findEditableReport(item)
  if type(item) ~= "table" then return nil end
  if item.isSubRow then
    return isOwnEditableReport(item.record) and item.record or nil
  end
  if isOwnEditableReport(item.record) then return item.record end
  for _, rep in ipairs(item.entry and item.entry.reports or {}) do
    if isOwnEditableReport(rep) then return rep end
  end
  return nil
end

local function editBoardReport(report)
  if not report then return end
  editingReport = report
  postName:SetText(report.target or "")
  local reward = report.reward or {}
  local copper = (reward.kind == "gold") and math.max(0, math.floor(tonumber(reward.amount) or 0)) or 0
  if copper > 0 then
    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    local c = copper % 100
    postGold:SetText(g > 0 and tostring(g) or "")
    postSilver:SetText(s > 0 and tostring(s) or "")
    postCopper:SetText(c > 0 and tostring(c) or "")
  else
    postGold:SetText("")
    postSilver:SetText("")
    postCopper:SetText("")
  end
  postNote:SetText(report.note or "")
  postSubmit.label:SetText("Update Bounty")
  postCancelEdit:Show()
  M.ShowTab(4)
end

-- Refresh functions
local function ageText(t)
  if type(t) ~= "number" or t <= 0 then return nil end
  local d = math.max(0, ns.Util.Now() - t)
  if d < 60 then return d .. "s ago" end
  if d < 3600 then return math.floor(d / 60) .. "m ago" end
  if d < 86400 then return math.floor(d / 3600) .. "h ago" end
  return math.floor(d / 86400) .. "d ago"
end

local function seenAgo(epoch)
  epoch = tonumber(epoch)
  if not epoch or epoch <= 0 then return nil end
  local d = math.max(0, (ns.Util and ns.Util.Now and ns.Util.Now() or time()) - epoch)
  if d < 60 then return d .. "s ago" end
  if d < 3600 then return math.floor(d / 60) .. "m ago" end
  if d < 86400 then return math.floor(d / 3600) .. "h ago" end
  return math.floor(d / 86400) .. "d ago"
end

local function placeText(key)
  local target = ns.Targets and ns.Targets.Get and ns.Targets.Get(key)
  local s = target and target.lastSighting
  if type(s) ~= "table" then return "" end
  local z = ns.Util and ns.Util.MapName and ns.Util.MapName(s.mapID)
  if not z or z == "" then z = s.zoneName or s.zone or target.zone end
  local coords = (type(s.x) == "number" and type(s.y) == "number") and string.format(" (%.1f, %.1f)", s.x * 100, s.y * 100) or ""
  local ago = seenAgo(s.t)
  if not z or z == "" then return ago or "" end
  return z .. coords .. (ago and (" - " .. ago) or "")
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

local layerMenu = CreateFrame("Frame", nil, frame, "BackdropTemplate")
layerMenu:SetFrameStrata("TOOLTIP")
layerMenu:SetClampedToScreen(true)
skin(layerMenu, { 0.05, 0.058, 0.080, 0.98 }, C.goldDim)
layerMenu:Hide()
layerMenu.rows = {}

local function showLayerMenu()
  if layerMenu:IsShown() then layerMenu:Hide(); return end
  local list = ns.Layer and ns.Layer.KnownLayers and ns.Layer.KnownLayers() or {}
  for _, btn in ipairs(layerMenu.rows) do btn:Hide() end
  local count = math.max(1, math.min(#list, 12))
  layerMenu:SetSize(290, 32 + count * 26)
  layerMenu:ClearAllPoints()
  layerMenu:SetPoint("TOPRIGHT", layerBtn, "BOTTOMRIGHT", 0, -4)
  if not layerMenu.title then
    layerMenu.title = ns.Theme.Font(layerMenu:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"), 10)
    layerMenu.title:SetPoint("TOPLEFT", 10, -8)
    layerMenu.title:SetText("Known Layers (click to request swap)")
    layerMenu.title:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
  end
  if #list == 0 then
    local b = layerMenu.rows[1]
    if not b then
      b = makeBtn(layerMenu, "No known layers yet", 270, 22, function() layerMenu:Hide() end)
      b:SetPoint("TOPLEFT", 10, -26)
      layerMenu.rows[1] = b
    end
    b.label:SetText("No known layers yet")
    setBtnEnabled(b, false)
    b:Show()
  else
    for i = 1, count do
      local entry = list[i]
      local b = layerMenu.rows[i]
      if not b then
        b = makeBtn(layerMenu, "", 270, 22, nil)
        b:SetPoint("TOPLEFT", 10, -(26 + (i - 1) * 26))
        layerMenu.rows[i] = b
      end
      local suffix = entry.isCurrent and " (Current)" or (entry.peerCount > 0 and string.format(" (%d peer%s)", entry.peerCount, entry.peerCount == 1 and "" or "s") or "")
      b.label:SetText(string.format("%s - %s%s", tostring(entry.id), tostring(entry.zone or "?"), suffix))
      setBtnEnabled(b, true)
      if entry.isCurrent then
        skin(b, { 0.16, 0.12, 0.03, 0.98 }, C.gold)
        b.label:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
      else
        skin(b, { 0.07, 0.08, 0.11, 0.98 }, C.border)
        b.label:SetTextColor(C.text[1], C.text[2], C.text[3])
      end
      b:SetScript("OnClick", function()
        layerMenu:Hide()
        if entry.isCurrent or not ns.Layer or not ns.Layer.RequestSwap then return end
        local ok, err = ns.Layer.RequestSwap(entry.id, entry.zone)
        if not ok and err and ns.Util and ns.Util.Print then ns.Util.Print(err) end
      end)
      b:Show()
    end
  end
  layerMenu:Show()
end

layerBtn:SetScript("OnEnter", function(self)
  headerMeta:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
  if _G.GameTooltip then
    _G.GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
    _G.GameTooltip:SetText("Current Layer", 1, 0.82, 0.2)
    _G.GameTooltip:AddLine("Click to pick a known layer and request a group invite from Kenshokin peers.", 1, 1, 1, true)
    _G.GameTooltip:Show()
  end
end)
layerBtn:SetScript("OnLeave", function()
  headerMeta:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
  if _G.GameTooltip then _G.GameTooltip:Hide() end
end)
layerBtn:SetScript("OnClick", showLayerMenu)

local trackMenu = CreateFrame("Frame", nil, frame, "BackdropTemplate")
trackMenu:SetSize(210, 62)
trackMenu:SetFrameStrata("TOOLTIP")
trackMenu:SetClampedToScreen(true)
skin(trackMenu, { 0.05, 0.058, 0.080, 0.98 }, C.goldDim)
trackMenu:Hide()
trackMenu.title = ns.Theme.Font(trackMenu:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"), 10)
trackMenu.title:SetPoint("TOPLEFT", 10, -8)
trackMenu.title:SetPoint("TOPRIGHT", -10, -8)
trackMenu.title:SetJustifyH("LEFT")
trackMenu.btn = makeBtn(trackMenu, "Track across layers", 190, 24, nil, true)
trackMenu.btn:SetPoint("BOTTOMLEFT", 10, 8)

local function showTrackMenu(record, classFile)
  if not record or not record.targetKey then return end
  local tracked = ns.Layer and ns.Layer.GetTrackedTarget and ns.Layer.GetTrackedTarget()
  local isTracked = tracked == record.targetKey
  local cc = classFile and _G.RAID_CLASS_COLORS and _G.RAID_CLASS_COLORS[classFile]
  trackMenu.title:SetText(record.target or record.targetKey)
  if cc then trackMenu.title:SetTextColor(cc.r or 1, cc.g or 1, cc.b or 1) else trackMenu.title:SetTextColor(C.gold[1], C.gold[2], C.gold[3]) end
  trackMenu.btn.label:SetText(isTracked and "Untrack target" or "Track across layers")
  trackMenu.btn:SetScript("OnClick", function()
    trackMenu:Hide()
    if ns.Layer and ns.Layer.SetTrackedTarget then
      local nowTracked = ns.Layer.SetTrackedTarget(record.targetKey)
      if ns.Util and ns.Util.Print then
        ns.Util.Print(nowTracked and ("Tracking " .. tostring(record.target) .. " across layers.") or ("Stopped tracking " .. tostring(record.target) .. "."))
      end
    end
    M.RefreshBounties()
  end)
  local scale = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
  local cx, cy = GetCursorPosition()
  trackMenu:ClearAllPoints()
  trackMenu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", cx / scale, cy / scale)
  trackMenu:Show()
end

local function updateDetailText()
  if not selectedReport then
    detailText:SetText("Select a bounty above to prepare claim mail (requires confirmed combat-log kill) or copy Discord announcement. Double-click a bounty to view all posters.")
    return
  end
  local r = selectedReport
  local loc = placeText(r.targetKey)
  local locPart = loc ~= "" and (" | Seen: " .. loc) or ""
  local target = ns.Targets and ns.Targets.Get and ns.Targets.Get(r.targetKey)
  local lvlTag = (ns.Theme and ns.Theme.LevelTag and target and ns.Theme.LevelTag(target.level)) or ""
  local guildPart = (target and target.guild and target.guild ~= "") and (" |cff4fd36b<" .. target.guild .. ">|r") or ""
  local s = target and target.lastSighting
  local layerValue = type(s) == "table" and s.layer or nil
  local layerPart = layerValue and layerValue ~= "" and (" | Layer " .. tostring(layerValue)) or ""
  local killed = r.state == "claimed" or (ns.Payments and ns.Payments.HasConfirmedKill and ns.Payments.HasConfirmedKill(r.targetKey, r))
  local status = killed and "KILLED" or r.state
  local posterPart, sourcePart, beriAmt, rewardText, mailPart
  if selectedSingleReport or not selectedEntry then
    posterPart = "Poster: " .. ((r.poster and r.poster ~= "") and r.poster or "Unknown")
    sourcePart = originLabel(r.origin)
    beriAmt = (ns.Beri and ns.Beri.ForReport and ns.Beri.ForReport(r)) or 0
    rewardText = (ns.Theme and ns.Theme.Reward and ns.Theme.Reward(r)) or "no reward"
    mailPart = r.mailPrepared and " | Mail prepared" or ""
  else
    local posters, seenPosters, sources, seenSources = {}, {}, {}, {}
    local anyPrepared = false
    for _, rep in ipairs(selectedEntry.reports or { r }) do
      local p = (rep.poster and rep.poster ~= "") and rep.poster or "Unknown"
      local pk = (ns.Util and ns.Util.NameKey and ns.Util.NameKey(p)) or p:lower()
      if not seenPosters[pk] then
        seenPosters[pk] = true
        posters[#posters + 1] = p
      end
      local src = originLabel(rep.origin)
      if not seenSources[src] then
        seenSources[src] = true
        sources[#sources + 1] = src
      end
      if rep.mailPrepared then anyPrepared = true end
    end
    if #posters > 4 then
      posterPart = string.format("Posters (%d): %s, %s, %s, +%d", #posters, posters[1], posters[2], posters[3], #posters - 3)
    elseif #posters > 1 then
      posterPart = string.format("Posters (%d): %s", #posters, table.concat(posters, ", "))
    else
      posterPart = "Poster: " .. (posters[1] or "Unknown")
    end
    sourcePart = table.concat(sources, ", ")
    beriAmt = selectedEntry.beri or 0
    rewardText = (selectedEntry.statedGold and selectedEntry.statedGold > 0 and ns.Util and ns.Util.CopperToGold and ns.Util.CopperToGold(selectedEntry.statedGold))
      or (ns.Theme and ns.Theme.Reward and ns.Theme.Reward(r))
      or "no reward"
    mailPart = anyPrepared and " | Mail prepared" or ""
  end
  detailText:SetText(string.format("%s%s%s | %s | Source: %s | %s | %d Beri | %s%s%s%s", lvlTag, r.target, guildPart, posterPart, sourcePart, status, beriAmt, rewardText, locPart, layerPart, mailPart))
end

local function scrollBoardToIndex(idx)
  local sf = boardList and boardList.scrollFrame
  if not sf or not idx or idx < 1 then return end
  local function apply()
    if sf.UpdateScrollChildRect then sf:UpdateScrollChildRect() end
    local viewH = sf.GetHeight and sf:GetHeight() or 0
    local contentH = boardList.GetHeight and boardList:GetHeight() or 0
    local rowTop = (idx - 1) * 38
    local targetY = math.max(0, rowTop - math.max(0, (viewH - 38) * 0.5))
    if viewH > 0 and contentH > viewH then
      targetY = math.min(targetY, contentH - viewH)
    elseif viewH > 0 then
      targetY = 0
    end
    if sf.SetVerticalScroll then sf:SetVerticalScroll(targetY) end
  end
  apply()
  if C_Timer and C_Timer.After and (sf.GetHeight and sf:GetHeight() or 0) <= 0 then
    C_Timer.After(0, apply)
  end
end

function M.SelectTarget(targetKey)
  if not targetKey then return false end
  if ns.Pins then ns.Pins.selectedTargetKey = targetKey end
  if not ns.BountyBoard or not ns.BountyBoard.Rows then return false end
  for idx, entry in ipairs(ns.BountyBoard.Rows(sortBy, { query = "", state = "board" })) do
    if entry.targetKey == targetKey and entry.reports and entry.reports[1] then
      selectedReport = entry.reports[1]
      selectedEntry = entry
      selectedSingleReport = false
      if boardSearch and boardSearch:GetText() ~= "" then
        boardSearch:SetText("")
      end
      if not frame:IsShown() or activeTab ~= 1 then
        M.ShowTab(1)
      else
        M.RefreshBounties()
      end
      scrollBoardToIndex(idx)
      return true
    end
  end
  return false
end

local boardRows = {}

local function isRowSelected(rowItem)
  if not selectedReport or not rowItem or not rowItem.record then return false end
  if selectedSingleReport then
    return rowItem.isSubRow == true and rowItem.record.id == selectedReport.id
  end
  return not rowItem.isSubRow and (rowItem.record.targetKey == selectedReport.targetKey or rowItem.record.id == selectedReport.id)
end

local function selectBoardItem(item, idx)
  if not item then return end
  trackMenu:Hide()
  selectedReport = item.record
  selectedEntry = item.entry
  if ns.Pins then ns.Pins.selectedTargetKey = selectedReport and selectedReport.targetKey or nil end
  if WorldMapFrame and WorldMapFrame:IsShown() then
    if not (ns.MapOpen and ns.MapOpen.Stitched and ns.MapOpen.Stitched()) and ns.MapBlizzard and ns.MapBlizzard.Refresh then
      ns.MapBlizzard.last = nil
      ns.MapBlizzard.Refresh()
    end
  end
  if idx then scrollBoardToIndex(idx) end
  for i, rowItem in ipairs(boardRows) do
    local isSel = (rowItem == item) or isRowSelected(rowItem)
    local wasSel = rowItem.selected == true
    if isSel ~= wasSel then
      rowItem.selected = isSel
      local r = boardList.rows[i]
      if r then
        local isSub = rowItem.isSubRow == true
        local selBg, selBorder = getClassSel(isSel and rowItem.class or nil)
        local markColor = isSel and selBorder or C.gold
        r._selKey = (isSel and ("1:" .. tostring(rowItem.class or "")) or ("0:" .. tostring(i % 2))) .. (isSub and ":sub" or "")
        local bg = isSel and selBg or (isSub and SUB_BG or ((i % 2 == 1) and C.rowA or C.rowB))
        skin(r, bg, isSel and selBorder or C.border)
        r.mark:SetColorTexture(markColor[1], markColor[2], markColor[3], 1)
        r.mark:SetShown(isSel)
      end
    end
  end
  updateDetailText()
  updateBoardButtons()
end

frame:EnableKeyboard(true)
frame:SetScript("OnKeyDown", function(self, key)
  local inCombat = InCombatLockdown and InCombatLockdown()
  local focus = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
  local editingOther = focus and focus ~= boardSearch
  if activeTab == 1 and (key == "UP" or key == "DOWN") and not editingOther and #boardRows > 0 then
    if not inCombat and self.SetPropagateKeyboardInput then self:SetPropagateKeyboardInput(false) end
    local curIdx = nil
    for i, item in ipairs(boardRows) do
      if item.selected or isRowSelected(item) then
        curIdx = i
        break
      end
    end
    local nextIdx
    if not curIdx then
      nextIdx = key == "DOWN" and 1 or #boardRows
    elseif key == "DOWN" then
      nextIdx = math.min(#boardRows, curIdx + 1)
    else
      nextIdx = math.max(1, curIdx - 1)
    end
    selectedSingleReport = boardRows[nextIdx] and boardRows[nextIdx].isSubRow == true
    selectBoardItem(boardRows[nextIdx], nextIdx)
  elseif not inCombat and self.SetPropagateKeyboardInput then
    self:SetPropagateKeyboardInput(true)
  end
end)

function M.RefreshBounties()
  local rows, q = {}, (boardSearch:GetText() or ""):lower()
  local stillPresent = false
  local trackedKey = ns.Layer and ns.Layer.GetTrackedTarget and ns.Layer.GetTrackedTarget()
  for _, entry in ipairs(ns.BountyBoard.Rows(sortBy, { query = q, state = "board" })) do
    local r = entry.reports[1]
    if r then
      local isSel = (not selectedSingleReport) and selectedReport and (selectedReport.targetKey == entry.targetKey or selectedReport.id == r.id)
      if isSel then
        stillPresent = true
        selectedReport = r
        selectedEntry = entry
      end
      local target = ns.Targets and ns.Targets.Get and ns.Targets.Get(entry.targetKey)
      local lvlTag = (ns.Theme and ns.Theme.LevelTag and target and ns.Theme.LevelTag(target.level)) or ""
      local guildPart = (target and target.guild and target.guild ~= "") and (" <" .. target.guild .. ">") or ""
      local loc = placeText(entry.targetKey)
      local locPart = loc ~= "" and (" | " .. loc) or ""
      local hasKill = ns.Payments and ns.Payments.HasConfirmedKill and ns.Payments.HasConfirmedKill(r.targetKey, r)
      local rewardUnclaimed = ns.Bounties and ns.Bounties.HasUnclaimedReward and ns.Bounties.HasUnclaimedReward(r)
      local killed = (r.state == "claimed" and rewardUnclaimed) or hasKill
      local killedTag = killed and " |cffff4040[KILLED]|r" or ""
      local anyMailPrepared = false
      for _, rep in ipairs(entry.reports) do
        if rep.mailPrepared then anyMailPrepared = true; break end
      end
      local mailTag = anyMailPrepared and "  [Mail Prepared]" or ""
      local trackedTag = (trackedKey and trackedKey == entry.targetKey) and "  |cff4fd36b[TRACKED]|r" or ""
      local expanded = expandedTargets[entry.targetKey] == true
      local extraPosts = #entry.reports - 1
      local postTag = (extraPosts > 0)
        and (expanded and "  |cffd4af37[-]|r"
          or string.format("  |cffd4af37[+%d %s]|r", extraPosts, extraPosts == 1 and "Poster" or "Posters"))
        or ""
      local totalReward = (entry.statedGold and entry.statedGold > 0 and ns.Util and ns.Util.CopperToGold and ns.Util.CopperToGold(entry.statedGold))
        or (ns.Theme and ns.Theme.Reward and ns.Theme.Reward(r))
        or "no reward"
      rows[#rows + 1] = {
        record = r,
        entry = entry,
        targetKey = entry.targetKey,
        class = target and target.class or nil,
        selected = isSel,
        tipTitle = "Bounty actions",
        tip = BOARD_ROW_TIP,
        left = string.format("%s%s|cff4fd36b%s|r - %s%s%s%s%s%s", lvlTag, r.target, guildPart, r.poster or "Unknown", postTag, locPart, killedTag, mailTag, trackedTag),
        right = string.format("%d Beri | %s", entry.beri or 0, totalReward),
      }
      if expanded then
        local seenSubPosters = {}
        for _, subReport in ipairs(entry.reports) do
          local isSubSel = selectedSingleReport and selectedReport and selectedReport.id == subReport.id
          if isSubSel then
            stillPresent = true
            selectedReport = subReport
            selectedEntry = entry
          end
          local subBeri = 0
          if ns.Beri and ns.Beri.Counts and ns.Beri.Counts(subReport) then
            local pk = ns.Beri.PosterKey(subReport)
            if pk and not seenSubPosters[pk] then
              seenSubPosters[pk] = true
              subBeri = 100
            end
          elseif not ns.Beri then
            subBeri = 100
          end
          local subHasKill = ns.Payments and ns.Payments.HasConfirmedKill and ns.Payments.HasConfirmedKill(subReport.targetKey, subReport)
          local subRewardUnclaimed = ns.Bounties and ns.Bounties.HasUnclaimedReward and ns.Bounties.HasUnclaimedReward(subReport)
          local subKilledTag = ((subReport.state == "claimed" and subRewardUnclaimed) or subHasKill) and " |cffff4040[KILLED]|r" or ""
          local subMailTag = subReport.mailPrepared and "  [Mail Prepared]" or ""
          rows[#rows + 1] = {
            isSubRow = true,
            record = subReport,
            entry = entry,
            targetKey = entry.targetKey,
            class = target and target.class or nil,
            selected = isSubSel,
            tipTitle = "Bounty actions",
            tip = BOARD_SUB_TIP,
            left = string.format("|cffd4af37>|r %s (%s)%s%s", subReport.poster or "Unknown", originLabel(subReport.origin), subKilledTag, subMailTag),
            right = string.format("%d Beri | %s", subBeri, ns.Theme.Reward(subReport)),
          }
        end
      end
    end
  end
  boardRows = rows
  if selectedReport and not stillPresent then
    selectedReport = nil
    selectedEntry = nil
    selectedSingleReport = false
  end
  updateDetailText()
  paintRows(boardList, rows, function(item, btn, idx)
    if btn == "RightButton" then
      showTrackMenu(item.record, item.class)
      return
    end
    selectedSingleReport = item.isSubRow == true
    selectBoardItem(item, idx)
  end, function(item, btn)
    if btn ~= "LeftButton" then return end
    if (IsControlKeyDown and IsControlKeyDown()) or (IsAltKeyDown and IsAltKeyDown()) or (IsShiftKeyDown and IsShiftKeyDown()) then return end
    if item.isSubRow then
      local editable = findEditableReport(item)
      if editable then editBoardReport(editable) end
      return
    end
    local editable = findEditableReport(item)
    local postCount = (item.entry and item.entry.reports and #item.entry.reports) or 0
    if postCount <= 1 and editable then
      editBoardReport(editable)
      return
    end
    if postCount > 1 and item.targetKey then
      expandedTargets[item.targetKey] = not expandedTargets[item.targetKey]
      selectedSingleReport = false
      selectedEntry = item.entry
      selectedReport = (item.entry and item.entry.reports and item.entry.reports[1]) or item.record
      if ns.Pins then ns.Pins.selectedTargetKey = item.targetKey end
      M.RefreshBounties()
    end
  end)
  updateBoardButtons()
end

local function formatItemsSummary(items)
  if type(items) ~= "table" then return "" end
  local ids = {}
  for k, v in pairs(items) do
    local id, c = tonumber(k), tonumber(v) or 0
    if id and id > 0 and c > 0 then ids[#ids + 1] = id end
  end
  if #ids == 0 then return "" end
  table.sort(ids)
  local parts = {}
  for _, id in ipairs(ids) do
    local c = math.floor(items[tostring(id)])
    local itemName = GetItemInfo and GetItemInfo(id)
    if type(itemName) == "string" and itemName ~= "" then
      parts[#parts + 1] = string.format("%dx [%s]", c, itemName)
    else
      parts[#parts + 1] = string.format("%dx item %d", c, id)
    end
  end
  return table.concat(parts, ", ")
end

local function properCaseName(name)
  local text = tostring(name or "")
  if text == "" then return text end
  return (text:gsub("(%a)([%w']*)", function(first, rest) return first:upper() .. rest end))
end

local function formatLeaderReward(beri, gold, items)
  local parts = {}
  if (tonumber(beri) or 0) > 0 then
    parts[#parts + 1] = string.format("%d Beri", tonumber(beri))
  end
  if (tonumber(gold) or 0) > 0 and ns.Util and ns.Util.CopperToGold then
    local g = ns.Util.CopperToGold(gold)
    if g and g ~= "" then parts[#parts + 1] = g end
  end
  local itemsText = formatItemsSummary(items)
  if itemsText ~= "" then parts[#parts + 1] = itemsText end
  if #parts == 0 then parts[1] = "0 Beri" end
  return table.concat(parts, " | ")
end

function M.RefreshLeaderboard()
  for pName, b in pairs(periodBtns) do
    local on = pName == period
    b._active = on
    skin(b, on and { 0.24, 0.17, 0.06, 0.95 } or C.card, on and C.gold or C.border)
    b.label:SetTextColor(on and C.gold[1] or C.text[1], on and C.gold[2] or C.text[2], on and C.gold[3] or C.text[3])
  end
  local query = leaderSearch and leaderSearch:GetText() or ""
  local list = (ns.LeaderboardUI and ns.LeaderboardUI.Rows and ns.LeaderboardUI.Rows(period, query))
    or ns.Beri.Leaderboard(period, false, query)
  local rows = {}
  for i, e in ipairs(list) do
    local allKills = e.kills or {}
    local shownKills = e.matchedKills or allKills
    local killCount = e.totalKills or #allKills
    local hasDetails = #allKills > 0
    local expanded = hasDetails and (expandedHunters[e.key] == true or e.autoExpand == true)
    local killTag = ""
    if hasDetails then
      killTag = expanded and "  |cffd4af37[-]|r"
        or string.format("  |cffd4af37[+%d %s]|r", killCount, killCount == 1 and "Kill" or "Kills")
    end
    local hunterProfile = ns.Targets and ns.Targets.Get and ns.Targets.Get(e.key)
    local hunterClass = e.class or (hunterProfile and hunterProfile.class)
    local hunterLevel = e.level or (hunterProfile and hunterProfile.level)
    local lvlTag = (ns.Theme and ns.Theme.LevelTag and ns.Theme.LevelTag(hunterLevel)) or ""
    rows[#rows + 1] = {
      hunterKey = e.key,
      killCount = #allKills,
      class = hunterClass,
      selected = selectedLeaderKey == e.key,
      tipTitle = "Hunter actions",
      tip = LEADER_ROW_TIP,
      left = string.format("#%d   %s%s%s", e.rank or i, lvlTag, e.name, killTag),
      right = formatLeaderReward(e.amount, e.gold, e.items),
    }
    if expanded then
      local subSource = (expandedHunters[e.key] == true) and allKills or shownKills
      for _, kill in ipairs(subSource) do
        local posterNames = {}
        for _, name in ipairs(type(kill.posters) == "table" and kill.posters or {}) do
          posterNames[#posterNames + 1] = properCaseName(name)
        end
        local posters = (#posterNames > 0) and table.concat(posterNames, ", ") or "Unknown"
        local posterLabel = (#posterNames > 1) and "Posters" or "Poster"
        local whenText = kill.t and type(date) == "function" and date("%m/%d %H:%M", kill.t) or ""
        local targetText = tostring(kill.target or kill.targetKey or "Unknown")
        if (kill.count or 1) > 1 then targetText = string.format("%s x%d", targetText, kill.count) end
        local rewardText = formatLeaderReward(kill.amount, kill.gold, kill.items)
        local killProfile = ns.Targets and ns.Targets.Get and ns.Targets.Get(kill.targetKey)
        local targetClass = kill.class or (killProfile and killProfile.class)
        local targetLevel = kill.level or (killProfile and killProfile.level)
        local targetLvlTag = (ns.Theme and ns.Theme.LevelTag and ns.Theme.LevelTag(targetLevel)) or ""
        rows[#rows + 1] = {
          isSubRow = true,
          hideMark = true,
          hunterKey = e.key,
          killCount = #allKills,
          class = targetClass,
          selected = selectedLeaderKey == e.key,
          tipTitle = "Hunter actions",
          tip = LEADER_SUB_TIP,
          left = string.format("|cffd4af37>|r %s%s  |cff9aa3b2(%s: %s)|r", targetLvlTag, targetText, posterLabel, posters),
          right = whenText ~= "" and (rewardText .. " | " .. whenText) or rewardText,
        }
      end
    end
  end
  paintRows(leaderList, rows, function(item)
    if not item then return end
    selectedLeaderKey = item.hunterKey
    M.RefreshLeaderboard()
  end, function(item, btn)
    if btn == "LeftButton" and item and item.hunterKey and (item.killCount or 0) > 0 then
      selectedLeaderKey = item.hunterKey
      expandedHunters[item.hunterKey] = not expandedHunters[item.hunterKey]
      M.RefreshLeaderboard()
    end
  end)
end

function M.RefreshBlacklist()
  local rows = {}
  for key, ban in pairs(ns.BlacklistUI and ns.BlacklistUI.Rows() or {}) do
    if type(ban) == "table" then
      rows[#rows + 1] = {
        name = ban.name or key,
        left = string.format("%s - %s", ban.name or key, ban.reason or "No reason"),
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

local lastAdapterSync = 0
local boardDirty = true
function M.Refresh()
  if activeTab == 1 then
    local now = ns.Util and ns.Util.Now and ns.Util.Now() or 0
    if now - lastAdapterSync >= 120 then
      lastAdapterSync = now
      local added = false
      if ns.BankaiHubAdapter and ns.BankaiHubAdapter.ImportSavedVariables and (ns.BankaiHubAdapter.ImportSavedVariables() or 0) > 0 then added = true end
      if ns.HeadHunterAdapter and ns.HeadHunterAdapter.Init and ns.HeadHunterAdapter.Init() then added = true end
      if ns.WantedAdapter and ns.WantedAdapter.Init and ns.WantedAdapter.Init() then added = true end
      if added then boardDirty = true end
    end
    if boardDirty or #boardRows == 0 then
      boardDirty = false
      M.RefreshBounties()
    end
  elseif activeTab == 2 then
    M.RefreshLeaderboard()
  elseif activeTab == 3 then
    M.RefreshBlacklist()
  elseif activeTab == 5 then
    M.RefreshSettings()
  end
  local label = ns.Layer and ns.Layer.Current and ns.Layer.Current() or "Layer unknown"
  if not tostring(label):find("^Layer") then label = "Layer " .. tostring(label) end
  headerMeta:SetText(label)
end

function M.SetPeriod(p)
  period = (p == "day" or p == "week" or p == "month" or p == "all") and p or "all"
  M.RefreshLeaderboard()
end

if ns.Events and ns.Events.On then
  ns.Events.On("BOUNTY_SPOTTED", function()
    boardDirty = true
    if frame:IsShown() and activeTab == 1 then M.RefreshBounties() end
  end)
  ns.Events.On("CLAIM_CHANGED", function()
    boardDirty = true
    if frame:IsShown() and activeTab == 2 then M.RefreshLeaderboard() end
  end)
  ns.Events.On("SCORE_CHANGED", function()
    if frame:IsShown() and activeTab == 2 then M.RefreshLeaderboard() end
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
  if activeTab ~= 4 and editingReport then resetPostForm() end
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
  resetPostForm()
  postName:SetText(name or "")
end

local refreshQueued = false
local function queueMainRefresh()
  boardDirty = true
  if not frame:IsShown() then return end
  if not (C_Timer and C_Timer.After) then M.Refresh(); return end
  if refreshQueued then return end
  refreshQueued = true
  C_Timer.After(0.25, function()
    refreshQueued = false
    if frame:IsShown() then M.Refresh() end
  end)
end

ns.Events.On("BOUNTY_CHANGED", queueMainRefresh)
ns.Events.On("CLAIM_CHANGED", function()
  if frame:IsShown() then M.Refresh() end
end)
