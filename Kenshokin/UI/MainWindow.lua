local _, ns = ...

ns.MainWindow = {}
local M = ns.MainWindow
local function L(key)
  if ns.Locale then return ns.Locale(key) end
  return key
end
local frame = CreateFrame("Frame", "KenshokinMainWindow", UIParent, "BasicFrameTemplateWithInset")
frame:SetSize(860, 620)
frame:SetPoint("CENTER")
frame:SetMovable(true)
frame:EnableMouse(true)
frame:RegisterForDrag("LeftButton")
frame:SetScript("OnDragStart", frame.StartMoving)
frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
frame.TitleText:SetText(L("TITLE"))
frame:Hide()
M.frame = frame

local pages, tabs = {}, {}
local titles = { L("Board"), L("Targets"), L("Heat"), L("Leaders"), L("Bans"), L("Addons"), L("Settings") }
for index, title in ipairs(titles) do
  local tab = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
  tab:SetSize(112, 22)
  local row = index > 4 and 1 or 0
  local column = row == 1 and index - 5 or index - 1
  tab:SetPoint("TOPLEFT", 16 + column * 118, -28 - row * 24)
  tab:SetText(title)
  tab:SetScript("OnClick", function() M.ShowTab(index) end)
  tabs[index] = tab
  local page = CreateFrame("Frame", nil, frame)
  page:SetPoint("TOPLEFT", 12, -84)
  page:SetPoint("BOTTOMRIGHT", -12, 12)
  page:Hide()
  pages[index] = page
end

local function scroller(parent, top, bottom)
  local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 4, top or -36)
  scroll:SetPoint("BOTTOMRIGHT", -28, bottom or 4)
  local content = CreateFrame("Frame", nil, scroll)
  content:SetSize(780, 1)
  scroll:SetScrollChild(content)
  content.rows = {}
  return content
end

local function paint(content, rows, onClick)
  for index, text in ipairs(rows) do
    local row = content.rows[index]
    if not row then
      row = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
      row:SetSize(760, 22)
      row:SetPoint("TOPLEFT", 4, -((index - 1) * 24))
      row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
      content.rows[index] = row
    end
    local line = text
    row:SetText(line.label)
    row:SetScript("OnClick", function(_, button) if onClick then onClick(line, button) end end)
    row:Show()
  end
  for index = #rows + 1, #content.rows do content.rows[index]:Hide() end
  content:SetHeight(math.max(1, #rows * 24))
end

local boardQuery = CreateFrame("EditBox", nil, pages[1], "InputBoxTemplate")
boardQuery:SetSize(180, 22)
boardQuery:SetPoint("TOPLEFT", 8, -8)
boardQuery:SetAutoFocus(false)
local sortKey, period, selected = "beri", "week", nil
local expanded = {}
local boardFilters = { faction = "any", origin = "any", state = "any", reward = "any", trust = "any", minBeri = 0, minGold = 0 }
local sortButton = CreateFrame("Button", nil, pages[1], "UIPanelButtonTemplate")
sortButton:SetSize(110, 22)
sortButton:SetPoint("LEFT", boardQuery, "RIGHT", 8, 0)
sortButton:SetText("Sort: Beri")
local claimButton = CreateFrame("Button", nil, pages[1], "UIPanelButtonTemplate")
claimButton:SetSize(90, 22)
claimButton:SetPoint("LEFT", sortButton, "RIGHT", 8, 0)
claimButton:SetText("Claim")
local copyButton = CreateFrame("Button", nil, pages[1], "UIPanelButtonTemplate")
copyButton:SetSize(90, 22)
copyButton:SetPoint("LEFT", claimButton, "RIGHT", 8, 0)
copyButton:SetText("Discord")
local disputeButton = CreateFrame("Button", nil, pages[1], "UIPanelButtonTemplate")
disputeButton:SetSize(90, 22)
disputeButton:SetPoint("LEFT", copyButton, "RIGHT", 8, 0)
disputeButton:SetText("Dispute")
local paidButton = CreateFrame("Button", nil, pages[1], "UIPanelButtonTemplate")
paidButton:SetSize(90, 22)
paidButton:SetPoint("LEFT", disputeButton, "RIGHT", 8, 0)
paidButton:SetText("Paid")
local detail = pages[1]:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
detail:SetPoint("BOTTOMRIGHT", -8, 8)
detail:SetWidth(760)
detail:SetJustifyH("LEFT")
local function cycleButton(parent, width, x, y, label, values, textOf, apply)
  local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  button:SetSize(width, 22)
  button:SetPoint("TOPLEFT", x, y)
  local index = 1
  local function show() button:SetText(label .. ": " .. textOf(values[index])) end
  show()
  button:SetScript("OnClick", function()
    index = index % #values + 1
    show()
    apply(values[index])
    M.RefreshBounties()
  end)
  return button
end
cycleButton(pages[1], 140, 8, -34, "Faction", { "any", "A", "H" }, function(value)
  return value == "A" and "Alliance" or value == "H" and "Horde" or "any"
end, function(value) boardFilters.faction = value end)
cycleButton(pages[1], 150, 152, -34, "Source", { "any", "kenshokin", "headhunter", "bankaihub", "deathnote", "hitlist", "wanted", "spy" }, function(value)
  return value
end, function(value) boardFilters.origin = value end)
cycleButton(pages[1], 120, 306, -34, "State", { "any", "open", "claimed" }, function(value) return value end, function(value)
  boardFilters.state = value
end)
cycleButton(pages[1], 120, 430, -34, "Reward", { "any", "gold", "item", "none" }, function(value) return value end, function(value)
  boardFilters.reward = value
end)
cycleButton(pages[1], 110, 554, -34, "Min", { 0, 100, 200, 500 }, function(value)
  return value == 0 and "any" or tostring(value)
end, function(value) boardFilters.minBeri = value end)
cycleButton(pages[1], 170, 8, -60, "Trust", { "any", "verified", "unverified" }, function(value)
  return value
end, function(value) boardFilters.trust = value end)
cycleButton(pages[1], 150, 182, -60, "Pay min", { 0, 10000, 50000, 100000, 500000 }, function(value)
  return value == 0 and "any" or ns.Util.CopperToGold(value)
end, function(value) boardFilters.minGold = value end)
local boardList = scroller(pages[1], -86, 36)

local targetQuery = CreateFrame("EditBox", nil, pages[2], "InputBoxTemplate")
targetQuery:SetSize(220, 22)
targetQuery:SetPoint("TOPLEFT", 8, -8)
targetQuery:SetAutoFocus(false)
local targetList = scroller(pages[2])
local heatList = scroller(pages[3], -148, 4)
local heatPreview = CreateFrame("Frame", nil, pages[3])
heatPreview:SetSize(780, 100)
heatPreview:SetPoint("TOPLEFT", 4, -36)
heatPreview.cells = {}
local heatEmpty = heatPreview:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
heatEmpty:SetPoint("TOPLEFT", 8, -8)
heatEmpty:SetText("No map points in this window.")
local heatButton = CreateFrame("Button", nil, pages[3], "UIPanelButtonTemplate")
heatButton:SetSize(140, 22)
heatButton:SetPoint("TOPLEFT", 8, -8)
heatButton:SetText("Window: 30d")
local leaderList = scroller(pages[4])
local periodButton = CreateFrame("Button", nil, pages[4], "UIPanelButtonTemplate")
periodButton:SetSize(160, 22)
periodButton:SetPoint("TOPLEFT", 8, -8)
periodButton:SetText("Period: week")
local guildOnly = false
local guildButton = CreateFrame("Button", nil, pages[4], "UIPanelButtonTemplate")
guildButton:SetSize(140, 22)
guildButton:SetPoint("LEFT", periodButton, "RIGHT", 8, 0)
guildButton:SetText("Guild: off")
local leaderCopy = CreateFrame("Button", nil, pages[4], "UIPanelButtonTemplate")
leaderCopy:SetSize(120, 22)
leaderCopy:SetPoint("LEFT", guildButton, "RIGHT", 8, 0)
leaderCopy:SetText("Copy Discord")
local leaderAllTime = false
local function setLeaderPeriod(value)
  period = value
  periodButton:SetText("Period: " .. (value == "all" and "all time" or value))
  M.RefreshLeaderboard()
end
local leaderAllButton = CreateFrame("Button", nil, pages[4], "UIPanelButtonTemplate")
leaderAllButton:SetSize(100, 22)
leaderAllButton:SetPoint("LEFT", leaderCopy, "RIGHT", 8, 0)
leaderAllButton:SetText("All time")
local banList = scroller(pages[5])
local banName = CreateFrame("EditBox", nil, pages[5], "InputBoxTemplate")
banName:SetSize(180, 22)
banName:SetPoint("TOPLEFT", 8, -8)
banName:SetAutoFocus(false)
local banClear = CreateFrame("Button", nil, pages[5], "UIPanelButtonTemplate")
banClear:SetSize(100, 22)
banClear:SetPoint("LEFT", banName, "RIGHT", 8, 0)
banClear:SetText("Clear ban")
local addonList = scroller(pages[6])
local guildName = CreateFrame("EditBox", nil, pages[6], "InputBoxTemplate")
guildName:SetSize(180, 22)
guildName:SetPoint("TOPLEFT", 8, -8)
guildName:SetAutoFocus(false)
local guildAdd = CreateFrame("Button", nil, pages[6], "UIPanelButtonTemplate")
guildAdd:SetSize(120, 22)
guildAdd:SetPoint("LEFT", guildName, "RIGHT", 8, 0)
guildAdd:SetText("Add guild")
local guildFlagNames = { "WantedDeadOrDead", "DeathNote", "Hitlist", "GankYouVeryMuch" }
local guildFlagShort = { WantedDeadOrDead = "Wanted", DeathNote = "DeathNote", Hitlist = "Hitlist", GankYouVeryMuch = "Gank" }
local guildFlagIndex = 1
local flagButton = CreateFrame("Button", nil, pages[6], "UIPanelButtonTemplate")
flagButton:SetSize(150, 22)
flagButton:SetPoint("LEFT", guildAdd, "RIGHT", 8, 0)
flagButton:SetText("Flag: Wanted")
local settingsNote = pages[7]:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
settingsNote:SetPoint("BOTTOMLEFT", 12, 12)
settingsNote:SetWidth(760)
settingsNote:SetJustifyH("LEFT")
settingsNote:SetText("Posts go out as chat lines on KenshokinNet when you click or use a slash command. Kenshokin does not send whispers, guild chat, party chat, or raid chat. Unverified gold is shown with ~ and is not a payout. Mail is filled only while a mailbox is open. Kenshokin never sends mail for you.")

local postName = CreateFrame("EditBox", nil, pages[7], "InputBoxTemplate")
postName:SetSize(140, 22)
postName:SetPoint("TOPLEFT", 16, -268)
postName:SetAutoFocus(false)
local postKind = "gold"
local kindButton = CreateFrame("Button", nil, pages[7], "UIPanelButtonTemplate")
kindButton:SetSize(70, 22)
kindButton:SetPoint("LEFT", postName, "RIGHT", 6, 0)
kindButton:SetText("Gold")
local postGold = CreateFrame("EditBox", nil, pages[7], "InputBoxTemplate")
postGold:SetSize(48, 22)
postGold:SetPoint("LEFT", kindButton, "RIGHT", 6, 0)
postGold:SetAutoFocus(false)
postGold:SetText("0")
local postItem = CreateFrame("EditBox", nil, pages[7], "InputBoxTemplate")
postItem:SetSize(70, 22)
postItem:SetPoint("LEFT", postGold, "RIGHT", 6, 0)
postItem:SetAutoFocus(false)
local postCount = CreateFrame("EditBox", nil, pages[7], "InputBoxTemplate")
postCount:SetSize(36, 22)
postCount:SetPoint("LEFT", postItem, "RIGHT", 6, 0)
postCount:SetAutoFocus(false)
postCount:SetText("1")
local postNote = CreateFrame("EditBox", nil, pages[7], "InputBoxTemplate")
postNote:SetSize(280, 22)
postNote:SetPoint("TOPLEFT", 16, -294)
postNote:SetAutoFocus(false)
local postDays = 30
local dayButton = CreateFrame("Button", nil, pages[7], "UIPanelButtonTemplate")
dayButton:SetSize(70, 22)
dayButton:SetPoint("LEFT", postNote, "RIGHT", 6, 0)
dayButton:SetText("30d")
local postButton = CreateFrame("Button", nil, pages[7], "UIPanelButtonTemplate")
postButton:SetSize(70, 22)
postButton:SetPoint("LEFT", dayButton, "RIGHT", 6, 0)
postButton:SetText("Post")
local unverifiedButton = CreateFrame("Button", nil, pages[7], "UIPanelButtonTemplate")
unverifiedButton:SetSize(160, 22)
unverifiedButton:SetPoint("TOPLEFT", 300, -8)
unverifiedButton:SetText("Unverified: grey")

local function checkbox(label, key, y)
  local box = CreateFrame("CheckButton", nil, pages[7], "UICheckButtonTemplate")
  box:SetPoint("TOPLEFT", 8, y)
  box.text:SetText(label)
  box:SetScript("OnClick", function(self) ns.SettingsUI.Set(key, self:GetChecked() and true or false) end)
  box.key = key
  return box
end
local checks = {
  checkbox("Show bounty warnings", "popup", -8),
  checkbox("Subtle sound", "sound", -32),
  checkbox("Flash the popup", "flash", -56),
  checkbox("Mirror posts to Spy", "spyBridge", -80),
  checkbox("Show heat on the world map", "heatMap", -104),
}
local statusLine = pages[7]:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
statusLine:SetPoint("TOPLEFT", 16, -232)
statusLine:SetWidth(780)
statusLine:SetJustifyH("LEFT")
local function actionButton(label, x, handler)
  local button = CreateFrame("Button", nil, pages[7], "UIPanelButtonTemplate")
  button:SetSize(110, 22)
  button:SetPoint("TOPLEFT", x, -326)
  button:SetText(label)
  button:SetScript("OnClick", handler)
  return button
end
actionButton("Sync now", 16, function() ns.Commands.Run("sync") end)
actionButton("Export", 132, function() ns.Commands.Run("export") end)
actionButton("Dump", 248, function()
  local text = ns.Commands.DumpText()
  ns.Discord.Copy(text)
  print(text)
end)
actionButton("Client check", 364, function()
  local text = ns.Commands.Phase0Text()
  statusLine:SetText(text)
  print("Kenshokin phase0:\n" .. text)
end)
local importBox = CreateFrame("EditBox", nil, pages[7], "InputBoxTemplate")
importBox:SetSize(360, 22)
importBox:SetPoint("TOPLEFT", 24, -356)
importBox:SetAutoFocus(false)
local importButton = CreateFrame("Button", nil, pages[7], "UIPanelButtonTemplate")
importButton:SetSize(90, 22)
importButton:SetPoint("LEFT", importBox, "RIGHT", 8, 0)
importButton:SetText("Import")
importButton:SetScript("OnClick", function()
  local text = importBox:GetText() or ""
  if text == "" then print("Kenshokin: paste an export string first."); return end
  print(ns.DB.Import(text) and "Kenshokin: data imported." or "Kenshokin: invalid export string.")
  importBox:SetText("")
  M.Refresh()
end)

function M.Prefill(name) postName:SetText(name or "") end
function M.SetPeriod(value) setLeaderPeriod(value or "week"); M.ShowTab(4) end

local function selectReport(report)
  selected = report
  if not report then return end
  local share = ns.Beri and ns.Beri.ForReport(report) or 0
  detail:SetText(string.format("%s by %s · %s · %s · +%d Beri · %s", report.target, report.poster or "?", ns.Theme.Reward(report), report.state, share, report.note or ""))
end

function M.RefreshBounties()
  boardFilters.query = boardQuery:GetText()
  local lines = ns.BountyBoard.Lines(sortKey, boardFilters, expanded)
  paint(boardList, lines, function(line)
    if line.kind == "target" then
      expanded[line.record.targetKey] = not expanded[line.record.targetKey]
      selectReport(line.record.reports[1])
      M.RefreshBounties()
      return
    end
    selectReport(line.record)
  end)
end

function M.RefreshLeaderboard()
  local rows = {}
  for index, row in ipairs(ns.Beri.Leaderboard(period, guildOnly)) do
    rows[#rows + 1] = { label = string.format("%d. %s — %d Beri", index, row.name or row.key, row.amount), record = row }
  end
  paint(leaderList, rows)
end

local function sparkline(target)
  local counts = {}
  for _, bucket in pairs(target.heat or {}) do
    local count = tonumber(bucket.n) or 0
    if count > 0 then counts[#counts + 1] = count end
  end
  table.sort(counts, function(a, b) return a > b end)
  if #counts == 0 then return "" end
  local peak = counts[1]
  local parts = {}
  for index = 1, math.min(8, #counts) do
    parts[index] = string.rep("|", math.max(1, math.floor(counts[index] / peak * 4 + 0.5)))
  end
  return table.concat(parts, " ")
end

function M.RefreshTargets()
  local rows = {}
  for _, target in ipairs(ns.TargetUI.Rows(targetQuery:GetText())) do
    local kos = ns.Spy and ns.Spy.IsListed and ns.Spy.IsListed(target.name) and " KOS" or ""
    local zone = target.zone or (target.lastSighting and target.lastSighting.zoneName) or ""
    local bars = sparkline(target)
    rows[#rows + 1] = {
      label = string.format("%s — %d Beri — %d/%d%s — %s %s", target.name, target.beri or 0, target.kills or 0, target.deaths or 0, kos, bars, zone),
      record = target,
    }
  end
  paint(targetList, rows, function(line, button)
    if button == "RightButton" then
      if not ns.Spy or not ns.Spy.Toggle then
        print("Kenshokin: Spy toggle is unavailable.")
        return
      end
      local ok, state = ns.Spy.Toggle(line.record.name)
      if ok and state == "on" then
        print("Kenshokin: Spy KOS added for " .. line.record.name .. ".")
      elseif ok and state == "off" then
        print("Kenshokin: Spy KOS removed for " .. line.record.name .. ".")
      elseif state == "player" then
        print("Kenshokin: that Spy entry was added outside Kenshokin, so it stays.")
      elseif state == "removed" then
        print("Kenshokin: Spy already dropped that entry, so it stays off.")
      elseif state == "absent" then
        print("Kenshokin: Spy is not loaded.")
      elseif state == "excluded" then
        print("Kenshokin: friends, guildmates, and ignored names stay off the KOS list.")
      elseif state == "bridge" then
        print("Kenshokin: turn the Spy bridge on in Settings first.")
      else
        print("Kenshokin: Spy KOS was not changed.")
      end
      M.RefreshTargets()
      return
    end
    M.Prefill(line.record.name)
    M.ShowTab(7)
  end)
end

function M.RefreshHeat()
  local window = ns.SettingsUI.Get("mapWindow") or "30d"
  local cells = ns.Heat.Stitched and ns.Heat.Stitched(window) or {}
  local shown = math.min(12, #cells)
  heatEmpty:SetShown(shown == 0)
  for index = 1, 12 do
    local texture = heatPreview.cells[index]
    if not texture then
      texture = heatPreview:CreateTexture(nil, "ARTWORK")
      texture:SetSize(48, 48)
      texture:SetPoint("TOPLEFT", 8 + ((index - 1) % 12) * 56, -28)
      heatPreview.cells[index] = texture
    end
    local cell = cells[index]
    if cell and index <= shown then
      local intensity = tonumber(cell.intensity) or 0
      texture:SetColorTexture(1, 0.25 * (1 - intensity), 0.08, 0.35 + 0.65 * intensity)
      texture:Show()
    else
      texture:Hide()
    end
  end
  local rows = {}
  for _, zone in ipairs(ns.Heat.Zones(window)) do
    rows[#rows + 1] = { label = string.format("Map %s — %d sightings", tostring(zone.mapID), zone.n), record = zone }
  end
  paint(heatList, rows)
end

function M.RefreshBans()
  local rows = {}
  for key, ban in pairs(ns.BlacklistUI.Rows()) do
    if type(ban) == "table" then
      rows[#rows + 1] = { label = string.format("%s — %s — %s", ban.name or key, ban.reason or "", ns.Util.CopperToGold(ban.amount or 0)), record = ban }
    end
  end
  paint(banList, rows)
end

local function guildLabel(guild)
  local names = {}
  local addons = type(guild.addons) == "table" and guild.addons or {}
  for _, name in ipairs(guildFlagNames) do
    names[#names + 1] = (addons[name] and "" or "no ") .. (guildFlagShort[name] or name)
  end
  local confirmed = "never"
  if type(guild.confirmed) == "number" and guild.confirmed > 0 and type(date) == "function" then
    confirmed = date("%m-%d %H:%M", guild.confirmed)
  end
  return string.format("Known guild: %s · %s · confirmed %s", guild.name or "?", table.concat(names, ", "), confirmed)
end

function M.RefreshAddons()
  ns.Adapter.Init()
  local rows = {}
  for _, line in ipairs(ns.Adapter.Lines()) do rows[#rows + 1] = { label = line } end
  local db = ns.DB.Get()
  for _, guild in pairs(db and db.knownGuilds or {}) do
    if type(guild) == "table" then rows[#rows + 1] = { label = guildLabel(guild), record = guild, kind = "guild" } end
  end
  paint(addonList, rows, function(line)
    if line.kind ~= "guild" or type(line.record) ~= "table" then return end
    ns.SettingsUI.ToggleGuildAddon(line.record.name, guildFlagNames[guildFlagIndex])
    M.RefreshAddons()
  end)
end

function M.RefreshSettings()
  for _, box in ipairs(checks) do
    local value = ns.SettingsUI.Get(box.key)
    box:SetChecked(value == true)
  end
  local label, source = "Layer unknown", "unread"
  if ns.Layer and ns.Layer.Current then label, source = ns.Layer.Current() end
  local spyLoaded = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("Spy")
  local mode = ns.SettingsUI.Get("unverified") or "grey"
  unverifiedButton:SetText("Unverified: " .. tostring(mode))
  statusLine:SetText(string.format("Layer: %s (%s). Spy loaded: %s. Bridge: %s. Heat map: %s.", tostring(label), tostring(source or "unread"), tostring(spyLoaded == true), tostring(ns.SettingsUI.Get("spyBridge") == true), tostring(ns.SettingsUI.Get("heatMap") ~= false)))
end

function M.Refresh()
  if not ns.DB.Get() then return end
  M.RefreshBounties()
  M.RefreshLeaderboard()
  M.RefreshTargets()
  M.RefreshHeat()
  M.RefreshBans()
  M.RefreshAddons()
  M.RefreshSettings()
  local db = ns.DB.Get()
  frame.TitleText:SetText(L("TITLE") .. " — " .. (ns.Adapter.header or "") .. (ns.DB.Persisted() and "" or " · restore from vault if this save is empty"))
  if db and not db.settings.sawIntro then
    db.settings.sawIntro = true
    print("Kenshokin: sources that are not installed still show an install line. Unverified reports do not create a gold debt.")
  end
end

function M.ShowTab(index)
  for i, page in ipairs(pages) do page:SetShown(i == index) end
  if not frame:IsShown() then frame:Show() end
  if ns.Transport and ns.Transport.Flush then ns.Transport.Flush() end
  M.Refresh()
end

function M.Toggle()
  if frame:IsShown() then frame:Hide() else M.ShowTab(1) end
end

sortButton:SetScript("OnClick", function()
  sortKey = sortKey == "beri" and "gold" or "beri"
  sortButton:SetText(sortKey == "gold" and "Sort: gold" or "Sort: Beri")
  M.RefreshBounties()
end)
boardQuery:SetScript("OnTextChanged", function() M.RefreshBounties() end)
targetQuery:SetScript("OnTextChanged", function() M.RefreshTargets() end)
claimButton:SetScript("OnClick", function()
  if not selected then return end
  local report, err = ns.Payments.Claim(selected.id)
  if not report then print("Kenshokin: " .. tostring(err)); return end
  if report == true then
    print("Kenshokin: Beri collected and the score is now 0. That post had no reward, so it was removed.")
  else
    ns.Discord.Copy(ns.Payments.Instructions(report))
    print("Kenshokin: Beri collected and the score is now 0. Reward posts stay until the reward is confirmed.")
  end
  if ns.Transport and ns.Transport.Flush then ns.Transport.Flush() end
  M.Refresh()
end)
copyButton:SetScript("OnClick", function()
  if selected then ns.Discord.Copy(ns.Discord.ClaimText(selected)) end
end)
disputeButton:SetScript("OnClick", function()
  if not selected or not ns.Payments or not ns.Payments.Dispute then return end
  print(ns.Payments.Dispute(selected.id) and "Kenshokin: dispute opened for 7 days." or "Kenshokin: that bounty cannot be disputed.")
  M.Refresh()
end)
paidButton:SetScript("OnClick", function()
  if not selected or not ns.Payments or not ns.Payments.ConfirmReceived then return end
  print(ns.Payments.ConfirmReceived(selected.id) and "Kenshokin: reward confirmed. The post was removed." or "Kenshokin: that reward cannot be confirmed.")
  selected = nil
  M.Refresh()
end)
periodButton:SetScript("OnClick", function()
  setLeaderPeriod(period == "day" and "week" or period == "week" and "month" or period == "month" and "week" or "day")
end)
leaderAllButton:SetScript("OnClick", function()
  leaderAllTime = not leaderAllTime
  setLeaderPeriod(leaderAllTime and "all" or "week")
  leaderAllButton:SetText(leaderAllTime and "Recent" or "All time")
end)
guildButton:SetScript("OnClick", function()
  guildOnly = not guildOnly
  guildButton:SetText(guildOnly and "Guild: on" or "Guild: off")
  M.RefreshLeaderboard()
end)
heatButton:SetScript("OnClick", function()
  local order = { ["30d"] = "7d", ["7d"] = "session", session = "all", all = "30d" }
  local nextWindow = order[ns.SettingsUI.Get("mapWindow") or "30d"] or "30d"
  ns.SettingsUI.Set("mapWindow", nextWindow)
  heatButton:SetText("Window: " .. nextWindow)
  M.RefreshHeat()
end)
banClear:SetScript("OnClick", function()
  ns.BlacklistUI.Remove(banName:GetText())
  banName:SetText("")
  M.RefreshBans()
end)
guildAdd:SetScript("OnClick", function()
  ns.SettingsUI.AddGuild(guildName:GetText())
  guildName:SetText("")
  M.RefreshAddons()
end)
dayButton:SetScript("OnClick", function()
  postDays = postDays == 30 and 7 or postDays == 7 and 14 or 30
  dayButton:SetText(postDays .. "d")
end)
kindButton:SetScript("OnClick", function()
  postKind = postKind == "gold" and "item" or postKind == "item" and "none" or "gold"
  kindButton:SetText(postKind == "gold" and "Gold" or postKind == "item" and "Item" or "None")
end)
unverifiedButton:SetScript("OnClick", function()
  local order = { grey = "show", show = "hide", hide = "grey" }
  local nextMode = order[ns.SettingsUI.Get("unverified") or "grey"] or "grey"
  ns.SettingsUI.Set("unverified", nextMode)
end)
leaderCopy:SetScript("OnClick", function()
  local text = ns.Discord.LeaderboardText(period, ns.Beri.Leaderboard(period, guildOnly))
  ns.Discord.Copy(text)
  print("Kenshokin: leaderboard placed in chat for copying.")
end)
flagButton:SetScript("OnClick", function()
  guildFlagIndex = guildFlagIndex % #guildFlagNames + 1
  flagButton:SetText("Flag: " .. guildFlagShort[guildFlagNames[guildFlagIndex]])
end)
postButton:SetScript("OnClick", function()
  local reward
  if postKind == "item" then
    reward = { kind = "item", itemID = tonumber(postItem:GetText()), count = tonumber(postCount:GetText()) or 1, amount = 0 }
  elseif postKind == "gold" then
    local gold = tonumber(postGold:GetText()) or 0
    reward = { kind = "gold", amount = math.floor(gold * 10000) }
  else
    reward = { kind = "none", amount = 0 }
  end
  local report, err = ns.Bounties.Post(postName:GetText(), reward, postNote:GetText(), "kenshokin", nil, true, postDays)
  if not report then print("Kenshokin: " .. tostring(err)); return end
  postName:SetText("")
  print("Kenshokin: report posted for " .. report.target)
  M.ShowTab(1)
end)
for _, event in ipairs({ "BOUNTY_CHANGED", "CLAIM_CHANGED", "BOUNTY_SPOTTED" }) do
  ns.Events.On(event, function() if frame:IsShown() then M.Refresh() end end)
end
