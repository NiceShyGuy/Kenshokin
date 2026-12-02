local _, ns = ...
ns.MinimapButton = {}
local M = ns.MinimapButton
local function click(_, button)
  if button == "RightButton" and ns.MainWindow then ns.MainWindow.ShowTab(3) elseif ns.MainWindow then ns.MainWindow.Toggle() end
end
local function tooltip(tip) tip:AddLine("Kenshokin"); tip:AddLine("Left-click: bounty board",1,1,1); tip:AddLine("Right-click: settings",1,1,1) end
local function makeNative()
  if M.button or not Minimap then return end
  local b=CreateFrame("Button","KenshokinMinimapButton",Minimap)
  b:SetSize(34,34); b:SetFrameStrata("MEDIUM"); b:SetFrameLevel(Minimap:GetFrameLevel()+8); b:SetPoint("TOPLEFT",Minimap,"TOPLEFT",-12,-40)
  b:SetNormalTexture("Interface\\Icons\\INV_Misc_Coin_01"); b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  b:RegisterForClicks("LeftButtonUp","RightButtonUp"); b:SetScript("OnClick",click)
  b:SetScript("OnEnter",function(self) if GameTooltip then GameTooltip:SetOwner(self,"ANCHOR_LEFT"); tooltip(GameTooltip); GameTooltip:Show() end end)
  b:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
  M.button=b
end
function M.Init()
  local db=ns.DB.Get(); if not db then return false end
  db.minimap=type(db.minimap)=="table" and db.minimap or {hide=false}
  local stub=LibStub
  local broker=stub and stub("LibDataBroker-1.1",true); local icon=stub and stub("LibDBIcon-1.0",true)
  if broker and icon then
    M.data=M.data or broker:NewDataObject("Kenshokin",{type="launcher",icon="Interface\\Icons\\INV_Misc_Coin_01",OnClick=click,OnTooltipShow=tooltip})
    if not icon:IsRegistered("Kenshokin") then pcall(icon.Register,icon,"Kenshokin",M.data,db.minimap) end
    if icon:IsRegistered("Kenshokin") then M.lib=true; return true end
  end
  makeNative(); if M.button then M.button:Show(); return true end
  return false
end
