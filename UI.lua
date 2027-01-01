local _, ns = ...
local L = ns.L

local ROW, GAP, SECTION = 32, 3, 16
local WHITE = "Interface\\Buttons\\WHITE8X8"
local FLAT = { bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 }
local main, alert
local hidden = {}

-- Only the backgrounds get transparent; texts, icons and progress stay fully visible.
local function alpha() return MultiCraftCooldownsDB.opt.alpha end

local function paintRow(row) row:SetBackdropColor(0.10, 0.11, 0.14, alpha()) end

function ns.ApplyScale()
	ns.HideOverlay()
	local windows = {}
	windows[#windows + 1] = main
	windows[#windows + 1] = alert
	for _, f in ipairs(windows) do f:SetScale(MultiCraftCooldownsDB.opt.scale) end
	-- the maximum height depends on the scale
	ns.Refresh()
end

function ns.ApplyAlpha()
	local windows = {}
	windows[#windows + 1] = main
	windows[#windows + 1] = alert
	for _, f in ipairs(windows) do
		f:SetBackdropColor(0.07, 0.08, 0.10, alpha())
		for _, row in ipairs(f.rows) do paintRow(row) end
	end
end

local function button(parent, width, text, onClick)
	local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
	b:SetSize(width, 24)
	b:SetBackdrop(FLAT)
	b:SetBackdropColor(0.11, 0.12, 0.16, 1)
	b:SetBackdropBorderColor(0.23, 0.25, 0.31, 1)
	b:SetHighlightTexture(WHITE, "ADD")
	b:GetHighlightTexture():SetAlpha(0.08)
	b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.label:SetPoint("CENTER")
	b.label:SetText(text or "")
	b:SetScript("OnClick", onClick)
	return b
end

local function line(f, point, y)
	local t = f:CreateTexture(nil, "ARTWORK")
	t:SetColorTexture(0.15, 0.17, 0.21, 1)
	t:SetHeight(1)
	t:SetPoint(point .. "LEFT", 1, y)
	t:SetPoint(point .. "RIGHT", -1, y)
end

local function window(name, width, height)
	local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
	f:SetSize(width, height)
	f:SetPoint("CENTER")
	f:SetScale(MultiCraftCooldownsDB.opt.scale)
	f:SetFrameStrata("HIGH")
	f:SetToplevel(true)
	f:SetClampedToScreen(true)
	f:SetBackdrop(FLAT)
	f:SetBackdropColor(0.07, 0.08, 0.10, alpha())
	f:SetBackdropBorderColor(0.17, 0.19, 0.24, 1)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(self) ns.HideOverlay() self:StartMoving() end)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	f:SetScript("OnMouseUp", function(self, button) if button == "RightButton" then self:Hide() end end)
	f.title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	f.title:SetPoint("TOPLEFT", 14, -13)
	f.pill = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	f.pill:SetPoint("LEFT", f.title, "RIGHT", 16, 0)
	f.pillBack = f:CreateTexture(nil, "ARTWORK")
	f.pillBack:SetColorTexture(0.08, 0.21, 0.12, 1)
	f.pillBack:SetPoint("TOPLEFT", f.pill, "TOPLEFT", -6, 4)
	f.pillBack:SetPoint("BOTTOMRIGHT", f.pill, "BOTTOMRIGHT", 6, -4)
	f.pillBack:Hide()
	f.close = button(f, 24, "X", function() f:Hide() end)
	f.close:SetPoint("TOPRIGHT", -8, -8)
	line(f, "TOP", -40)
	line(f, "BOTTOM", 42)
	f:Hide()
	tinsert(UISpecialFrames, name)

	local scroll = CreateFrame("ScrollFrame", name .. "Scroll", f, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 12, -48)
	scroll:SetPoint("BOTTOMRIGHT", -12, 50)
	scroll:EnableMouse(true)
	scroll:SetScript("OnMouseUp", function(_, button) if button == "RightButton" then f:Hide() end end)
	local child = CreateFrame("Frame", nil, scroll)
	child:EnableMouse(true)
	child:SetScript("OnMouseUp", function(_, button) if button == "RightButton" then f:Hide() end end)
	child:SetSize(width - 24, 1)
	scroll:SetScrollChild(child)
	f.scroll, f.child, f.rows, f.sections = scroll, child, {}, {}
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
		logoutOverlay:SetHighlightTexture(WHITE, "ADD")
		logoutOverlay:GetHighlightTexture():SetAlpha(0.08)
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
	local row = CreateFrame("Button", nil, f.child, "BackdropTemplate")
	row.window = f
	row:RegisterForClicks("RightButtonUp")
	row:SetScript("OnClick", function(self)
		if IsShiftKeyDown() and self.entry then ns.Remove(self.entry.charKey, self.entry.key) else f:Hide() end
	end)
	row:SetHeight(ROW)
	row:SetBackdrop(FLAT)
	paintRow(row)
	local bar = CreateFrame("StatusBar", nil, row)
	bar:SetPoint("TOPLEFT", 1, -1)
	bar:SetPoint("BOTTOMRIGHT", -1, 1)
	bar:SetStatusBarTexture(WHITE)
	bar:SetMinMaxValues(0, 1)
	row.bar = bar
	-- icon and texts belong to the bar so they are drawn above it
	row.icon = bar:CreateTexture(nil, "OVERLAY")
	row.icon:SetSize(22, 22)
	row.icon:SetPoint("LEFT", row, "LEFT", 6, 0)
	row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	row.name = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 36, -4)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.char = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.char:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 36, 4)
	row.char:SetJustifyH("LEFT")
	row.char:SetWordWrap(false)
	-- marks characters of the second account
	row.badge = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	row.badge:SetPoint("LEFT", row.char, "RIGHT", 12, 0)
	row.badge:SetTextColor(0.14, 0.09, 0)
	row.badge:SetShadowOffset(0, 0)
	row.badgeBack = bar:CreateTexture(nil, "ARTWORK")
	row.badgeBack:SetColorTexture(0.94, 0.71, 0.30, 1)
	row.badgeBack:SetPoint("TOPLEFT", row.badge, "TOPLEFT", -4, 1)
	row.badgeBack:SetPoint("BOTTOMRIGHT", row.badge, "BOTTOMRIGHT", 4, -1)
	row.time = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	row.time:SetPoint("RIGHT", row, "RIGHT", -10, 0)
	row.time:SetWidth(76)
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

-- ready on the logged in character: gold, ready elsewhere: green, running: blue
local function colorRow(row, e)
	if e.remaining > 0 then
		row.time:SetText("|cffb7d2ff" .. ns.FormatTime(e.remaining) .. "|r")
		row.bar:SetStatusBarColor(0.29, 0.53, 0.91, 0.34)
		row.bar:SetValue(1 - e.remaining / ns.Total(e.cd, e.remaining))
		row:SetBackdropBorderColor(0.15, 0.17, 0.21, 1)
		return
	end
	row.bar:SetValue(1)
	if e.charKey == ns.charKey then
		row.time:SetText("|cffffe08a" .. L.ready .. "|r")
		row.bar:SetStatusBarColor(0.84, 0.63, 0.12, 0.50)
		row:SetBackdropBorderColor(1, 0.82, 0.34, 1)
	else
		row.time:SetText("|cff7ff0a8" .. L.ready .. "|r")
		row.bar:SetStatusBarColor(0.18, 0.63, 0.35, 0.38)
		row:SetBackdropBorderColor(0.16, 0.35, 0.23, 1)
	end
end

local function section(f, i, text, y, r, g, b)
	local fs = f.sections[i]
	if not fs then
		fs = f.child:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		f.sections[i] = fs
	end
	fs:ClearAllPoints()
	fs:SetPoint("TOPLEFT", 4, -y - 3)
	fs:SetTextColor(r, g, b)
	fs:SetText(text)
	fs:Show()
end

-- Fills the rows and fits the window to its content.
local function fill(f, list, grouped)
	-- the list starts with the ready cooldowns of this character, see ns.List
	local own = 0
	if grouped then
		for _, e in ipairs(list) do
			if e.charKey ~= ns.charKey or e.remaining > 0 then break end
			own = own + 1
		end
	end
	local textWidth, profitWidth, y, sections = 120, 0, 0, 0
	for i, e in ipairs(list) do
		if own > 0 and (i == 1 or i == own + 1) then
			if i > 1 then y = y + 6 end
			sections = sections + 1
			if i == 1 then
				section(f, sections, L.secOwn, y, 1, 0.82, 0.34)
			else
				section(f, sections, L.secOther, y, 0.63, 0.65, 0.72)
			end
			y = y + SECTION
		end
		local row = f.rows[i] or createRow(f, i)
		row.entry = e.charKey and e or nil
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 0, -y)
		y = y + ROW + GAP
		paintRow(row)
		row.icon:SetTexture(ns.CdIcon(e.key, e.cd))
		row.char:SetWidth(0)
		row.char:SetText(colored(e.char))
		row.badge:SetText(e.partner and L.partnerTag or "")
		row.badgeBack:SetShown(e.partner)
		row.name:SetWidth(0)
		row.name:SetText(ns.CdName(e.key, e.cd))
		row.profit:SetWidth(0)
		row.profit:SetText(ns.ProfitText(e.cd))
		profitWidth = math.max(profitWidth, math.ceil(row.profit:GetStringWidth()))
		local charWidth = math.ceil(row.char:GetStringWidth())
		if e.partner then charWidth = charWidth + 16 + math.ceil(row.badge:GetStringWidth()) end
		textWidth = math.max(textWidth, charWidth, math.ceil(row.name:GetStringWidth()))
		colorRow(row, e)
		row:Show()
	end
	for i = #list + 1, #f.rows do f.rows[i]:Hide() end
	for i = sections + 1, #f.sections do f.sections[i]:Hide() end

	local opt = MultiCraftCooldownsDB.opt
	local content = #list > 0 and y - GAP or 40
	local maxHeight = math.floor(UIParent:GetHeight() * 0.75 / opt.scale)
	-- never higher than the content, so no empty space appears when entries go away
	local natural = math.min(content + 98, maxHeight)
	local minHeight = math.min(98 + ROW, natural)
	local height = natural
	if f.resizable and opt.height then height = math.max(minHeight, math.min(opt.height, natural)) end
	if f.sizing then height = f:GetHeight() end
	local scrolling = content + 98 > height
	local right = scrolling and 32 or 12

	local width = math.max(f.minWidth, 36 + textWidth + (profitWidth > 0 and profitWidth + 16 or 0) + 86 + 12 + right)
	if #list == 0 then width = math.max(width, math.ceil(f.empty:GetStringWidth()) + 60) end
	-- title and counter must not run into the buttons at the top right
	local header = math.ceil(f.title:GetStringWidth()) + 14 + (f.logoutButton and 140 or 48)
	if f.pillBack:IsShown() then header = header + math.ceil(f.pill:GetStringWidth()) + 22 end
	width = math.max(width, header)

	if f.resizable then
		if f.SetResizeBounds then
			f:SetResizeBounds(width, minHeight, math.max(width, UIParent:GetWidth()), natural)
		end
		width = math.max(width, opt.width or 0)
	end
	if f.sizing then
		width = f:GetWidth()
	else
		f:SetSize(width, height)
	end
	f.child:SetSize(width - 12 - right, content)
	f.scroll:SetPoint("BOTTOMRIGHT", -right, 50)
	for i = 1, #list do f.rows[i]:SetWidth(width - 12 - right) end
	if f.scroll.ScrollBar then f.scroll.ScrollBar:SetShown(scrolling) end
	f.empty:SetText(#list == 0 and L.empty or "")

	-- the list may have been re-sorted under the mouse
	if overlay and overlay:IsShown() then
		local e = overlay.row.entry
		if not e or e.charKey .. "/" .. e.key ~= overlay.key or not overlay.row:IsShown() then ns.HideOverlay() end
	end
end

local function startSizing(f, point)
	ns.HideOverlay()
	f.sizing = point
	f:StartSizing(point)
end

local function stopSizing(f)
	local point = f.sizing
	if not point then return end
	f:StopMovingOrSizing()
	f.sizing = nil
	local opt = MultiCraftCooldownsDB.opt
	-- the bottom edge only changes the height
	if point == "BOTTOMRIGHT" then opt.width = math.floor(f:GetWidth() + 0.5) end
	opt.height = math.floor(f:GetHeight() + 0.5)
	ns.Refresh()
end

-- Drag the corner (width and height) or the bottom edge (height); double click: automatic size.
local function makeResizable(f)
	f.resizable = true
	f:SetResizable(true)
	local function handle(point)
		local h = CreateFrame("Button", nil, f)
		h:SetScript("OnMouseDown", function(_, which) if which == "LeftButton" then startSizing(f, point) end end)
		h:SetScript("OnMouseUp", function() stopSizing(f) end)
		h:SetScript("OnDoubleClick", function()
			local opt = MultiCraftCooldownsDB.opt
			opt.width, opt.height = nil, nil
			ns.Refresh()
		end)
		return h
	end
	local edge = handle("BOTTOM")
	edge:SetPoint("BOTTOMLEFT", 0, 0)
	edge:SetPoint("BOTTOMRIGHT", -16, 0)
	edge:SetHeight(7)
	local grip = handle("BOTTOMRIGHT")
	grip:SetSize(16, 16)
	grip:SetPoint("BOTTOMRIGHT", -1, 1)
	grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
	f.edge, f.grip = edge, grip
	f:HookScript("OnSizeChanged", function() if f.sizing then ns.Refresh() end end)
	-- closed with Escape while dragging
	f:HookScript("OnHide", function() stopSizing(f) end)
end

local function setSort(mode)
	MultiCraftCooldownsDB.opt.sort = mode
	ns.Refresh()
end

local function buildMain()
	main = window("MultiCraftCooldownsFrame", 400, 140)
	makeResizable(main)
	main.sortLabel = main:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	main.sortLabel:SetPoint("BOTTOMLEFT", 14, 16)
	main.sortLabel:SetText(L.sortBy)
	main.sortChar = button(main, 80, L.sortChar, function() setSort("char") end)
	main.sortChar:SetPoint("LEFT", main.sortLabel, "RIGHT", 10, 0)
	main.sortTime = button(main, 60, L.sortTime, function() setSort("time") end)
	main.sortTime:SetPoint("LEFT", main.sortChar, "RIGHT", -1, 0)
	local o = button(main, 90, L.options, function() ns.OpenOptions() end)
	o:SetPoint("BOTTOMRIGHT", -18, 9)
	main.logoutButton = button(main, 86, L.logout)
	main.logoutButton:SetPoint("RIGHT", main.close, "LEFT", -6, 0)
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
		main.title:SetText(main.loginMode and L.login or L.title)
		main.pill:SetText("|cff6ee79a" .. L.nReady:format(ready)
			.. (value and (" (~" .. ns.Money(value, true) .. ")") or "") .. "|r")
		main.pillBack:Show()
		main.sortLabel:SetShown(not main.loginMode)
		for mode, b in pairs({ char = main.sortChar, time = main.sortTime }) do
			b:SetShown(not main.loginMode)
			if saved == mode then
				b:SetBackdropColor(0.20, 0.23, 0.30, 1)
			else
				b:SetBackdropColor(0.11, 0.12, 0.16, 1)
			end
		end
		fill(main, list, true)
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
		alert = window("MultiCraftCooldownsAlert", 320, 140)
		alert:ClearAllPoints()
		alert:SetPoint("TOP", 0, -140)
		alert.list = {}
		local b = button(alert, 100, L.open, function() alert:Hide() showMain(false) end)
		b:SetPoint("BOTTOMRIGHT", -10, 9)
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
