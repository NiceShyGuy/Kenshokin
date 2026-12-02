local _, ns = ...

ns.MinimapButton = {}
local M = ns.MinimapButton

local function onClick(_, mouse)
  if mouse == "RightButton" and ns.MainWindow.ShowTab then ns.MainWindow.ShowTab(7)
  else ns.MainWindow.Toggle() end
end

local function onTooltip(tip)
  tip:AddLine("Kenshōkin")
  tip:AddLine("Left click opens the board. Right click opens settings.", 1, 1, 1)
end

local function nativeButton()
  if M.button or not Minimap then return end
  local button = CreateFrame("Button", "KenshokinMinimapButton", Minimap)
  button:SetSize(31, 31)
  button:SetFrameStrata("MEDIUM")
  button:SetPoint("TOPLEFT", Minimap, "TOPLEFT", -12, -40)
  button:SetNormalTexture("Interface\\Icons\\INV_Misc_Coin_01")
  button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:SetScript("OnClick", onClick)
  button:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    onTooltip(GameTooltip)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  M.button = button
end

function M.Init()
  local db = ns.DB.Get()
  if not db or not Minimap then return end
  if type(db.minimap) ~= "table" then db.minimap = { hide = false } end
  local stub = LibStub
  local broker = stub and stub("LibDataBroker-1.1", true)
  local icon = stub and stub("LibDBIcon-1.0", true)
  if broker and icon then
    if not M.data then
      M.data = broker:NewDataObject("Kenshōkin", {
        type = "launcher",
        icon = "Interface\\Icons\\INV_Misc_Coin_01",
        OnClick = onClick,
        OnTooltipShow = onTooltip,
      })
    end
    if not icon:IsRegistered("Kenshōkin") then
      local ok = pcall(icon.Register, icon, "Kenshōkin", M.data, db.minimap)
      if ok then
        M.lib = true
        return
      end
    else
      M.lib = true
      return
    end
  end
  nativeButton()
end
