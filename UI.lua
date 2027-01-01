local _, ns = ...
local L = ns.L

local ROW = 20
local main, alert
local hidden = {}

local function window(name, width, height)
	local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
	f:SetSize(width, height)
	f:SetPoint("CENTER")
	f:SetFrameStrata("HIGH")
	f:SetToplevel(true)
	f:SetClampedToScreen(true)
	f:SetBackdrop({
		bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 },
	})
	f:SetBackdropColor(0.05, 0.05, 0.07, 0.95)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(self) ns.HideOverlay() self:StartMoving() end)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	f:SetScript("OnMouseUp", function(self, button) if button == "RightButton" then self:Hide() end end)
	f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	f.title:SetPoint("TOPLEFT", 12, -10)
	local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -2, -2)
	f.close = close
	f:Hide()
	tinsert(UISpecialFrames, name)

	local scroll = CreateFrame("ScrollFrame", name .. "Scroll", f, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 10, -36)
	scroll:SetPoint("BOTTOMRIGHT", -30, 38)
	scroll:EnableMouse(true)
	scroll:SetScript("OnMouseUp", function(_, button) if button == "RightButton" then f:Hide() end end)
	local child = CreateFrame("Frame", nil, scroll)
	child:EnableMouse(true)
	child:SetScript("OnMouseUp", function(_, button) if button == "RightButton" then f:Hide() end end)
	child:SetSize(width - 42, 1)
	scroll:SetScrollChild(child)
	f.scroll, f.child, f.rows = scroll, child, {}
	f.minWidth = width
	scroll:HookScript("OnVerticalScroll", function() ns.HideOverlay() end)
	f:HookScript("OnHide", function() ns.HideOverlay() end)
	f.empty = child:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	f.empty:SetPoint("TOPLEFT", 4, -4)
	f.empty:SetJustifyH("LEFT")
	return f
end

local function colored(char)
	local color = char.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[char.class]
	if color and color.colorStr then return "|c" .. color.colorStr .. char.name .. "|r" end
	return char.name
end

local function rowTooltip(row)
	local e = row.entry
	if not e then return end
	GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
	GameTooltip:SetText(ns.CdName(e.key, e.cd))
	GameTooltip:AddLine(e.char.name .. " - " .. (e.char.realm or ""), 1, 1, 1)
	if e.key == "transmute" then
		GameTooltip:AddLine(L.known, 1, 0.82, 0)
		for id in pairs(e.cd.spells) do
			GameTooltip:AddLine("  " .. (C_Spell.GetSpellName(id) or id), 0.8, 0.8, 0.8)
		end
	end
	if e.char.updated and e.char.updated > 0 then
		GameTooltip:AddLine(L.updated:format(ns.FormatTime(math.max(ns.now() - e.char.updated, 60))), 0.6, 0.6, 0.6)
	end
	ns.ProfitTooltip(GameTooltip, e.cd)
	if e.charKey == ns.charKey then GameTooltip:AddLine(L.craftHint, 0.3, 1, 0.3) end
	GameTooltip:AddLine(L.removeHint, 0.6, 0.6, 0.6)
	GameTooltip:Show()
end

local overlay, logoutOverlay

function ns.HideOverlay()
	if InCombatLockdown() then return end
	if logoutOverlay then logoutOverlay:Hide() end
	if overlay then
		overlay:Hide()
		GameTooltip:Hide()
	end
end

-- Logout() is protected, so the click has to go through a secure button. As with the
-- craft button it only lies on top of the visible button and is not anchored to it.
local function placeLogout(anchor)
	if InCombatLockdown() then return end
	if not logoutOverlay then
		logoutOverlay = CreateFrame("Button", "MultiCraftCooldownsLogoutButton", UIParent, "SecureActionButtonTemplate")
		logoutOverlay:SetFrameStrata("DIALOG")
		logoutOverlay:RegisterForClicks("LeftButtonUp")
		logoutOverlay:SetAttribute("useOnKeyDown", false)
		logoutOverlay:SetAttribute("type1", "macro")
		logoutOverlay:SetAttribute("macrotext1", "/logout")
		logoutOverlay:SetHighlightTexture("Interface\\Buttons\\UI-Panel-Button-Highlight", "ADD")
		logoutOverlay:GetHighlightTexture():SetTexCoord(0, 0.625, 0, 0.6875)
		logoutOverlay:SetScript("OnLeave", function(self)
			if not InCombatLockdown() then self:Hide() end
		end)
	end
	local scale = anchor:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local left, bottom = anchor:GetLeft(), anchor:GetBottom()
	if not left or not bottom then return end
	logoutOverlay:ClearAllPoints()
	logoutOverlay:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * scale, bottom * scale)
	logoutOverlay:SetSize(anchor:GetWidth() * scale, anchor:GetHeight() * scale)
	logoutOverlay:Show()
end

-- One secure button for all rows, placed over the hovered row. It is not anchored to the
-- window, so the windows stay unprotected and can still be handled in combat.
local function createOverlay()
	overlay = CreateFrame("Button", "MultiCraftCooldownsCraftButton", UIParent, "SecureActionButtonTemplate")
	overlay:SetFrameStrata("DIALOG")
	overlay:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	overlay:SetAttribute("useOnKeyDown", false)
	overlay:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	overlay:Hide()
	overlay:SetScript("OnLeave", function() ns.HideOverlay() end)
	overlay:SetScript("PreClick", function(self, which)
		if InCombatLockdown() then return end
		for _, key in ipairs({ "type1", "item1", "spell1", "clickbutton1" }) do
			self:SetAttribute(key, nil)
		end
		local e = self.row and self.row.entry
		if which ~= "LeftButton" or not e then return end
		local attributes, hint, select, direct = ns.ClickAction(e)
		for key, value in pairs(attributes or {}) do self:SetAttribute(key, value) end
		if direct then
			ns.directTried = GetTime()
			C_TradeSkillUI.CraftRecipe(direct, 1)
		end
		if select then C_TradeSkillUI.OpenRecipe(select) end
		if hint then ns.Print(hint) end
	end)
	overlay:SetScript("PostClick", function(self, which)
		local row = self.row
		local e = row and row.entry
		if which ~= "RightButton" or not row then return end
		ns.HideOverlay()
		if e and IsShiftKeyDown() then
			ns.Remove(e.charKey, e.key)
		elseif row.window then
			row.window:Hide()
		end
	end)
end

local function placeOverlay(row)
	if InCombatLockdown() or not row.entry then return end
	if not overlay then createOverlay() end
	local scale = row:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local left, bottom = row:GetLeft(), row:GetBottom()
	if not left or not bottom then return end
	overlay.row = row
	overlay.key = row.entry.charKey .. "/" .. row.entry.key
	overlay:ClearAllPoints()
	overlay:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * scale, bottom * scale)
	overlay:SetSize(row:GetWidth() * scale, row:GetHeight() * scale)
	overlay:Show()
end

local function createRow(f, i)
	local row = CreateFrame("Button", nil, f.child)
	row.window = f
	row:RegisterForClicks("RightButtonUp")
	row:SetScript("OnClick", function(self)
		if IsShiftKeyDown() and self.entry then ns.Remove(self.entry.charKey, self.entry.key) else f:Hide() end
	end)
	row:SetHeight(ROW)
	row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
	local bar = CreateFrame("StatusBar", nil, row)
	bar:SetPoint("TOPLEFT", 0, -1)
	bar:SetPoint("BOTTOMRIGHT", 0, 1)
	bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
	bar:SetMinMaxValues(0, 1)
	local back = bar:CreateTexture(nil, "BACKGROUND")
	back:SetAllPoints()
	back:SetColorTexture(1, 1, 1, 0.06)
	row.bar = bar
	-- icon and texts belong to the bar so they are drawn above it
	row.icon = bar:CreateTexture(nil, "OVERLAY")
	row.icon:SetSize(16, 16)
	row.icon:SetPoint("LEFT", row, "LEFT", 2, 0)
	row.char = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.char:SetPoint("LEFT", row, "LEFT", 22, 0)
	row.char:SetJustifyH("LEFT")
	row.char:SetWordWrap(false)
	row.name = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.time = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.time:SetPoint("RIGHT", row, "RIGHT", -4, 0)
	row.time:SetWidth(64)
	row.time:SetJustifyH("RIGHT")
	row.profit = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.profit:SetPoint("RIGHT", row.time, "LEFT", -8, 0)
	row.profit:SetJustifyH("RIGHT")
	row:SetScript("OnEnter", function(self)
		rowTooltip(self)
		placeOverlay(self)
	end)
	row:SetScript("OnLeave", function()
		if not (overlay and overlay:IsShown() and overlay:IsMouseOver()) then GameTooltip:Hide() end
	end)
	f.rows[i] = row
	return row
end

-- Fills the rows and fits the window to its content.
local function fill(f, list)
	local charWidth, nameWidth, profitWidth = 60, 80, 0
	for i, e in ipairs(list) do
		local row = f.rows[i] or createRow(f, i)
		row.entry = e.charKey and e or nil
		row.icon:SetTexture(ns.CdIcon(e.key, e.cd))
		row.char:SetWidth(0)
		row.char:SetText(colored(e.char) .. (e.partner and (" |cff888888" .. L.partnerTag .. "|r") or ""))
		row.name:SetWidth(0)
		row.name:SetText(ns.CdName(e.key, e.cd))
		row.profit:SetWidth(0)
		row.profit:SetText(ns.ProfitText(e.cd))
		profitWidth = math.max(profitWidth, math.ceil(row.profit:GetStringWidth()))
		charWidth = math.max(charWidth, math.ceil(row.char:GetStringWidth()))
		nameWidth = math.max(nameWidth, math.ceil(row.name:GetStringWidth()))
		if e.remaining <= 0 then
			row.time:SetText("|cff33ff33" .. L.ready .. "|r")
			row.bar:SetStatusBarColor(0.1, 0.6, 0.15, 0.7)
			row.bar:SetValue(1)
		else
			row.time:SetText(ns.FormatTime(e.remaining))
			row.bar:SetStatusBarColor(0.15, 0.35, 0.7, 0.7)
			row.bar:SetValue(1 - e.remaining / ns.Total(e.cd, e.remaining))
		end
		row:Show()
	end
	for i = #list + 1, #f.rows do f.rows[i]:Hide() end

	local width = math.max(f.minWidth, 22 + charWidth + 10 + nameWidth + (profitWidth > 0 and profitWidth + 8 or 0) + 70 + 42)
	if #list == 0 then width = math.max(width, math.ceil(f.empty:GetStringWidth()) + 60) end
	-- the title must not run into the logout button
	if f.logoutButton then width = math.max(width, math.ceil(f.title:GetStringWidth()) + 140) end
	local content = math.max(#list * ROW, #list == 0 and 40 or 1)
	local maxHeight = math.floor(UIParent:GetHeight() * 0.75)
	local height = math.min(content + 78, maxHeight)
	f:SetSize(width, height)
	f.child:SetSize(width - 42, content)
	for i = 1, #list do
		local row = f.rows[i]
		row:SetWidth(width - 42)
		row.char:SetWidth(charWidth)
		row.name:ClearAllPoints()
		row.name:SetPoint("LEFT", row, "LEFT", 22 + charWidth + 10, 0)
		row.name:SetWidth(nameWidth)
	end
	if f.scroll.ScrollBar then f.scroll.ScrollBar:SetShown(content + 78 > maxHeight) end
	f.empty:SetText(#list == 0 and L.empty or "")

	-- the list may have been re-sorted under the mouse
	if overlay and overlay:IsShown() then
		local e = overlay.row.entry
		if not e or e.charKey .. "/" .. e.key ~= overlay.key or not overlay.row:IsShown() then ns.HideOverlay() end
	end
end

local function button(parent, width, text, onClick)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(width, 22)
	b:SetText(text)
	b:SetScript("OnClick", onClick)
	return b
end

local function buildMain()
	main = window("MultiCraftCooldownsFrame", 380, 120)
	main.sortButton = button(main, 160, "", function()
		local opt = MultiCraftCooldownsDB.opt
		opt.sort = opt.sort == "char" and "time" or "char"
		ns.Refresh()
	end)
	main.sortButton:SetPoint("BOTTOMLEFT", 10, 10)
	local o = button(main, 100, L.options, function() ns.OpenOptions() end)
	o:SetPoint("BOTTOMRIGHT", -10, 10)
	main.logoutButton = button(main, 90, L.logout)
	main.logoutButton:SetPoint("RIGHT", main.close, "LEFT", -2, 0)
	main.logoutButton:SetScript("OnEnter", placeLogout)
end

local function summary()
	local ready, nextIn = 0, nil
	for _, e in ipairs(ns.List()) do
		if e.remaining == 0 then
			ready = ready + 1
		elseif not nextIn or e.remaining < nextIn then
			nextIn = e.remaining
		end
	end
	return ready, nextIn
end

local minimapButton

function ns.Refresh()
	if not ns.loaded then return end
	if main and main:IsShown() then
		-- the login window is always sorted by time
		local saved = MultiCraftCooldownsDB.opt.sort
		if main.loginMode then MultiCraftCooldownsDB.opt.sort = "time" end
		local list = ns.List()
		MultiCraftCooldownsDB.opt.sort = saved
		local ready = summary()
		local value = ns.ReadyValue()
		main.title:SetText((main.loginMode and L.login or L.title) .. "  |cff33ff33" .. L.nReady:format(ready)
			.. (value and (" (~" .. ns.Money(value, true) .. ")") or "") .. "|r")
		main.sortButton:SetText(saved == "char" and L.byChar or L.byTime)
		main.sortButton:SetShown(not main.loginMode)
		fill(main, list)
	end
	if minimapButton then
		local ready = summary()
		minimapButton.count:SetText(ready > 0 and ready or "")
	end
end

local function showMain(loginMode)
	if not main then buildMain() end
	main.loginMode = loginMode
	main:Show()
	ns.Refresh()
end

function ns.ShowLogin() showMain(true) end

function ns.ToggleMain()
	if main and main:IsShown() then main:Hide() else showMain(false) end
end

function ns.ShowAlert(list)
	if not alert then
		alert = window("MultiCraftCooldownsAlert", 320, 100)
		alert:ClearAllPoints()
		alert:SetPoint("TOP", 0, -140)
		alert.list = {}
		local b = button(alert, 100, L.open, function() alert:Hide() showMain(false) end)
		b:SetPoint("BOTTOMRIGHT", -10, 10)
		alert:HookScript("OnHide", function()
			if not ns.hidingForCombat then wipe(alert.list) end
		end)
	end
	for _, e in ipairs(list) do alert.list[#alert.list + 1] = e end
	alert.title:SetText(L.alert)
	fill(alert, alert.list)
	alert:Show()
	alert.token = (alert.token or 0) + 1
	local token, delay = alert.token, MultiCraftCooldownsDB.opt.autoHide
	if delay > 0 then
		C_Timer.After(delay, function()
			if alert.token == token and not ns.InCombat() then alert:Hide() end
		end)
	end
end

function ns.HideForCombat()
	-- still allowed here: the lockdown starts after this event
	if overlay then overlay:Hide() end
	if logoutOverlay then logoutOverlay:Hide() end
	ns.hidingForCombat = true
	-- only windows the addon opened on its own; a manually opened overview stays
	if alert and alert:IsShown() then hidden[alert] = true alert:Hide() end
	if main and main:IsShown() and main.loginMode then hidden[main] = true main:Hide() end
	ns.hidingForCombat = false
end

function ns.RestoreAfterCombat()
	for f in pairs(hidden) do f:Show() end
	wipe(hidden)
	ns.Refresh()
end

local function placeMinimap()
	local a = math.rad(MultiCraftCooldownsDB.opt.minimapAngle)
	local radius = Minimap:GetWidth() / 2 + 8
	minimapButton:ClearAllPoints()
	minimapButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * radius, math.sin(a) * radius)
end

function ns.InitMinimap()
	local b = CreateFrame("Button", "MultiCraftCooldownsMinimapButton", Minimap)
	minimapButton = b
	b:SetSize(31, 31)
	b:SetFrameStrata("MEDIUM")
	b:SetFrameLevel(8)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:RegisterForDrag("LeftButton")
	local icon = b:CreateTexture(nil, "BACKGROUND")
	icon:SetTexture("Interface\\Icons\\INV_Misc_PocketWatch_01")
	icon:SetSize(19, 19)
	icon:SetPoint("CENTER", 0, 1)
	local border = b:CreateTexture(nil, "OVERLAY")
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	border:SetSize(53, 53)
	border:SetPoint("TOPLEFT")
	b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
	b.count:SetPoint("BOTTOMRIGHT", -2, 2)
	b.count:SetTextColor(0.2, 1, 0.2)
	b:SetScript("OnClick", function(_, which)
		if which == "RightButton" then ns.OpenOptions() else ns.ToggleMain() end
	end)
	b:SetScript("OnDragStart", function(self)
		self:SetScript("OnUpdate", function()
			local mx, my = Minimap:GetCenter()
			local x, y = GetCursorPosition()
			local scale = Minimap:GetEffectiveScale()
			MultiCraftCooldownsDB.opt.minimapAngle = math.deg(math.atan2(y / scale - my, x / scale - mx))
			placeMinimap()
		end)
	end)
	b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
	b:SetScript("OnEnter", function(self)
		local ready, nextIn = summary()
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetText(L.title)
		local value = ns.ReadyValue()
		GameTooltip:AddLine(L.nReady:format(ready) .. (value and (" (~" .. ns.Money(value, true) .. ")") or ""), 0.2, 1, 0.2)
		if nextIn then GameTooltip:AddLine(L.next:format(ns.FormatTime(nextIn)), 1, 1, 1) end
		GameTooltip:AddLine(L.left, 0.7, 0.7, 0.7)
		GameTooltip:AddLine(L.right, 0.7, 0.7, 0.7)
		GameTooltip:AddLine(L.drag, 0.7, 0.7, 0.7)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	placeMinimap()
	b:SetShown(MultiCraftCooldownsDB.opt.minimap)
	ns.Refresh()
end

function ns.UpdateMinimap()
	if minimapButton then minimapButton:SetShown(MultiCraftCooldownsDB.opt.minimap) end
end
