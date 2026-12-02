local _, ns = ...
ns.MainWindow = {}
local M = ns.MainWindow
local frame = CreateFrame("Frame", "KenshokinMainWindow", UIParent, "BasicFrameTemplateWithInset")
frame:SetSize(920, 680); frame:SetPoint("CENTER"); frame:SetFrameStrata("TOOLTIP"); frame:SetToplevel(true); frame:SetClampedToScreen(true); frame:EnableMouse(true); frame:Hide(); M.frame = frame
frame:SetBackdrop({bgFile="Interface/Tooltips/UI-Tooltip-Background",edgeFile="Interface/Tooltips/UI-Tooltip-Border",tile=true,tileSize=16,edgeSize=14,insets={left=4,right=4,top=4,bottom=4}})
frame:SetBackdropColor(0.025,0.035,0.055,0.98)
frame:SetBackdropBorderColor(0.72,0.50,0.20,1)
frame.TitleText:SetText("Kenshokin — Bounty Board")
local tabs = { "Board", "Leaders", "Settings" }
local pages, selected, activeTab = {}, nil, 1
for i,title in ipairs(tabs) do
  local b=CreateFrame("Button",nil,frame,"UIPanelButtonTemplate"); b:SetSize(130,26); b:SetPoint("TOPLEFT",16+(i-1)*136,-32); b:SetText(title)
  local p=CreateFrame("Frame",nil,frame); p:SetPoint("TOPLEFT",14,-70); p:SetPoint("BOTTOMRIGHT",-14,14); p:Hide(); pages[i]=p
  b:SetScript("OnClick",function() M.ShowTab(i) end)
end
local function makeButton(parent,label,x,y,w,fn)
 local b=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate"); b:SetSize(w or 110,26); b:SetPoint("TOPLEFT",x,y); b:SetText(label); b:SetScript("OnClick",fn); return b
end
local function list(parent,y)
 local sf=CreateFrame("ScrollFrame",nil,parent,"UIPanelScrollFrameTemplate"); sf:SetPoint("TOPLEFT",8,y); sf:SetPoint("BOTTOMRIGHT",-28,42)
 local c=CreateFrame("Frame",nil,sf); c:SetSize(780,1); sf:SetScrollChild(c); c.rows={}; return c
end
local function paint(content,rows,click)
 for i,line in ipairs(rows) do
  local b=content.rows[i]
  if not b then b=CreateFrame("Button",nil,content); b:SetSize(760,30); b:SetPoint("TOPLEFT",4,-((i-1)*34)); b:CreateTexture(nil,"BACKGROUND"); content.rows[i]=b end
  local bg=b:GetRegions(); if bg and bg.SetColorTexture then bg:SetColorTexture(0.08,0.10,0.14,0.85) end
  if not b.text then b.text=b:CreateFontString(nil,"OVERLAY","GameFontHighlight"); b.text:SetPoint("LEFT",12,0); b.text:SetWidth(730); b.text:SetJustifyH("LEFT") end
  b.text:SetText(line.label); b:SetAlpha(line.selected and 1 or .83)
  if not b.mark then b.mark=b:CreateTexture(nil,"OVERLAY"); b.mark:SetColorTexture(.98,.68,.18,1); b.mark:SetPoint("LEFT",0,0); b.mark:SetSize(4,22) end
  b.mark:SetShown(line.selected==true); b:SetScript("OnClick",function() click(line) end); b:Show()
 end
 for i=#rows+1,#content.rows do content.rows[i]:Hide() end
 content:SetHeight(math.max(1,#rows*34))
end
local query=CreateFrame("EditBox",nil,pages[1],"InputBoxTemplate"); query:SetSize(200,24); query:SetPoint("TOPLEFT",12,-10); query:SetAutoFocus(false)
local board=list(pages[1],-44); local detail=pages[1]:CreateFontString(nil,"OVERLAY","GameFontHighlight"); detail:SetPoint("BOTTOMLEFT",14,8); detail:SetWidth(780); detail:SetJustifyH("LEFT")
local leader=list(pages[2],-14); local period="all"
makeButton(pages[2],"Share / refresh",8,-4,140,function() ns.Transport.Send("SCORE_QUERY",{ns.Util.Now()}); ns.Transport.Flush(); M.RefreshLeaderboard() end)
local settings=pages[3]
local copyPanel=CreateFrame("Frame",nil,settings,"BackdropTemplate"); copyPanel:SetSize(790,130); copyPanel:SetPoint("BOTTOMLEFT",8,8); copyPanel:SetBackdrop({bgFile="Interface/Tooltips/UI-Tooltip-Background",edgeFile="Interface/Tooltips/UI-Tooltip-Border",tile=true,tileSize=16,edgeSize=10,insets={left=4,right=4,top=4,bottom=4}}); copyPanel:SetBackdropColor(.035,.045,.065,.96)
local copyBox=CreateFrame("EditBox",nil,copyPanel,"InputBoxTemplate"); copyBox:SetMultiLine(true); copyBox:SetAutoFocus(false); copyBox:SetSize(760,106); copyBox:SetPoint("TOPLEFT",12,-12); copyBox:SetTextInsets(8,8,6,6)
function M.ShowCopy(text) M.ShowTab(3); copyBox:SetText(text or ""); copyBox:SetFocus(); copyBox:HighlightText() end
makeButton(settings,"Purge leaderboard",12,-16,150,function() StaticPopupDialogs.KENSHOKIN_PURGE={text="Delete saved leaderboard history on this account? Other players must be online to resend their saved totals.",button1=YES,button2=NO,OnAccept=function() ns.Beri.PurgeLeaderboard(); ns.Transport.Send("SCORE_QUERY",{ns.Util.Now()}); M.RefreshLeaderboard() end,timeout=0,whileDead=true,hideOnEscape=true}; StaticPopup_Show("KENSHOKIN_PURGE") end)
makeButton(settings,"Purge Spy posts",174,-16,140,function() StaticPopupDialogs.KENSHOKIN_PURGE_SPY={text="Remove all Spy-origin bounty posts?",button1=YES,button2=NO,OnAccept=function() ns.Bounties.PurgeOrigin("spy"); M.Refresh() end,timeout=0,whileDead=true,hideOnEscape=true}; StaticPopup_Show("KENSHOKIN_PURGE_SPY") end)
local status=settings:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall"); status:SetPoint("TOPLEFT",14,-56); status:SetWidth(760); status:SetJustifyH("LEFT")
function M.RefreshBounties()
 local lines={}; for _,r in ipairs(ns.Bounties.List()) do if r.origin~="spy" and (query:GetText()=="" or r.target:lower():find(query:GetText():lower(),1,true)) then lines[#lines+1]={record=r,label=string.format("%s   %s   ·   %s   ·   %s",r.target,r.poster or r.owner or "Unknown poster",r.origin or "unknown source",ns.Theme.Reward(r)),selected=r==selected} end end
 paint(board,lines,function(line) selected=line.record; local r=selected; detail:SetText(string.format("SELECTED  %s   ·   Poster: %s   ·   Source: %s   ·   %s   ·   %s",r.target,r.poster or "Unknown poster",r.origin or "unknown source",r.state,ns.Theme.Reward(r))); M.RefreshBounties() end)
end
function M.RefreshLeaderboard()
 local rows={}; for _,e in ipairs(ns.Beri.Leaderboard(period,false)) do rows[#rows+1]={label=string.format("#%d   %s   ·   %d Beri",#rows+1,e.name,e.amount)} end; paint(leader,rows,function() end)
end
function M.RefreshSettings() status:SetText("Beri scores synchronize with peers over KenshokinNet. Purge clears local history; online peers can resend their saved claim totals.") end
function M.Refresh() M.RefreshBounties(); M.RefreshLeaderboard(); M.RefreshSettings() end
function M.ShowTab(n) activeTab=n; for i,p in ipairs(pages) do p:SetShown(i==n) end; frame:SetFrameStrata("TOOLTIP"); frame:SetToplevel(true); frame:Raise(); if not frame:IsShown() then frame:Show() end; M.Refresh() end
function M.Toggle() if frame:IsShown() then frame:Hide() else M.ShowTab(1) end end
function M.Prefill(name) query:SetText(name or ""); M.ShowTab(1) end
ns.Events.On("BOUNTY_CHANGED",function() M.Refresh() end)
