local _, ns = ...
local L = ns.L

local category, syncCategory
local refreshers = {}

local function refresh()
	for _, f in ipairs(refreshers) do f() end
end
ns.RefreshOptions = refresh

local function header(parent, text)
	local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	fs:SetPoint("TOPLEFT", 16, -16)
	fs:SetText(text)
end

local function check(parent, y, key, label, onChange)
	local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
	cb:SetPoint("TOPLEFT", 16, y)
	local fs = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	fs:SetPoint("LEFT", cb, "RIGHT", 4, 0)
	cb:SetScript("OnClick", function(self)
		MultiCraftCooldownsDB.opt[key] = self:GetChecked() and true or false
		if onChange then onChange() end
	end)
	refreshers[#refreshers + 1] = function()
		fs:SetText(L[label])
		cb:SetChecked(MultiCraftCooldownsDB.opt[key])
	end
end

local function button(parent, width, onClick)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(width, 24)
	b:SetScript("OnClick", onClick)
	return b
end

-- Button that cycles through a list of values.
local function cycle(parent, y, key, values, label)
	local b = button(parent, 320, function()
		local opt = MultiCraftCooldownsDB.opt
		local index = 1
		for i, v in ipairs(values) do
			if v == opt[key] then index = i % #values + 1 end
		end
		opt[key] = values[index]
		refresh()
	end)
	b:SetPoint("TOPLEFT", 18, y)
	refreshers[#refreshers + 1] = function() b:SetText(label(MultiCraftCooldownsDB.opt[key])) end
end

-- Built from plain textures, so it does not depend on a slider template of the client.
-- The option is stored as a factor, the slider works in percent.
local function percentSlider(parent, y, key, min, max, label, apply)
	local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	fs:SetPoint("TOPLEFT", 20, y)
	local s = CreateFrame("Slider", nil, parent, "BackdropTemplate")
	s:SetOrientation("HORIZONTAL")
	s:SetSize(300, 17)
	s:SetPoint("TOPLEFT", 20, y - 18)
	s:SetBackdrop({
		bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
		edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
		tile = true, tileSize = 8, edgeSize = 8, insets = { left = 3, right = 3, top = 6, bottom = 6 },
	})
	s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
	s:SetMinMaxValues(min, max)
	s:SetValueStep(5)
	s:SetObeyStepOnDrag(true)
	s:SetScript("OnValueChanged", function(_, value)
		value = math.floor(value / 5 + 0.5) * 5
		MultiCraftCooldownsDB.opt[key] = value / 100
		fs:SetText(L[label]:format(value))
		apply()
	end)
	refreshers[#refreshers + 1] = function()
		local value = math.floor(MultiCraftCooldownsDB.opt[key] * 100 + 0.5)
		fs:SetText(L[label]:format(value))
		s:SetValue(value)
	end
	return s
end

local function buildGeneral()
	local p = CreateFrame("Frame")
	header(p, "MultiCraft Cooldowns")
	check(p, -48, "login", "oLogin")
	check(p, -78, "popup", "oPopup")
	check(p, -108, "chat", "oChat")
	check(p, -138, "sound", "oSound")
	check(p, -168, "noInstance", "oInstance")
	check(p, -198, "short", "oShort")
	check(p, -228, "minimap", "oMinimap", function() ns.UpdateMinimap() end)
	check(p, -258, "profit", "oProfit", function() ns.Refresh() end)
	cycle(p, -296, "autoHide", { 0, 10, 30, 60 }, function(v)
		return L.oAutoHide:format(v == 0 and L.never or L.afterSec:format(v))
	end)
	cycle(p, -326, "lang", { "auto", "de", "en" }, function(v) return L.oLang:format(v) end)
	p.alphaSlider = percentSlider(p, -364, "alpha", 20, 100, "oAlpha", function() ns.ApplyAlpha() end)
	p.scaleSlider = percentSlider(p, -410, "scale", 60, 150, "oScale", function() ns.ApplyScale() end)
	ns.generalOptions = p
	p:SetScript("OnShow", refresh)
	return p
end

local function buildSync()
	local p = CreateFrame("Frame")
	header(p, L.sync)
	local help = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	help:SetPoint("TOPLEFT", 16, -44)
	help:SetWidth(560)
	help:SetJustifyH("LEFT")
	help:SetText(L.syncHelp)

	check(p, -88, "sync", "syncOn")

	local edit = CreateFrame("EditBox", nil, p, "InputBoxTemplate")
	edit:SetSize(180, 24)
	edit:SetPoint("TOPLEFT", 24, -126)
	edit:SetAutoFocus(false)
	local function pair()
		local name = strtrim(edit:GetText())
		if name ~= "" then ns.Pair(name) end
		edit:ClearFocus()
	end
	edit:SetScript("OnEnterPressed", pair)
	local pb = button(p, 110, pair)
	pb:SetPoint("LEFT", edit, "RIGHT", 8, 0)
	local sb = button(p, 140, function() ns.SyncNow() end)
	sb:SetPoint("LEFT", pb, "RIGHT", 8, 0)

	local tb = button(p, 150, function() ns.Pair("") end)
	tb:SetPoint("TOPLEFT", 460, -126)
	refreshers[#refreshers + 1] = function() tb:SetText(L.pairTarget) end

	cycle(p, -164, "level", { 1, 2, 3 }, function(v) return L.level:format(L["lvl" .. v]) end)

	local rows = {}
	local none = p:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	none:SetPoint("TOPLEFT", 20, -206)

	local function classColor(c)
		local color = c.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.class]
		return color and color.colorStr and ("|c" .. color.colorStr .. c.name .. "|r") or c.name
	end

	refreshers[#refreshers + 1] = function()
		pb:SetText(L.pair)
		sb:SetText(L.syncNow)
		local ids = {}
		for id in pairs(MultiCraftCooldownsDB.partners) do ids[#ids + 1] = id end
		table.sort(ids)
		none:SetText(#ids == 0 and L.noPartner or "")
		local y = -206
		for i, id in ipairs(ids) do
			local row = rows[i]
			if not row then
				row = { text = p:CreateFontString(nil, "OVERLAY", "GameFontHighlight") }
				row.text:SetJustifyH("LEFT")
				row.text:SetWidth(430)
				row.button = button(p, 90, function(self)
					MultiCraftCooldownsDB.partners[self.id] = nil
					if ns.Forget then ns.Forget(self.id) end
					refresh()
				end)
				rows[i] = row
			end
			local partner = MultiCraftCooldownsDB.partners[id]
			local last = partner.lastSync and L.ago:format(ns.FormatTime(math.max(ns.now() - partner.lastSync, 60))) or L.neverSync
			local current = ns.OnlinePartner and ns.OnlinePartner(id)
			local lines = {
				current and ("|cff33ff33" .. L.connectedNow:format(current) .. "|r")
					or ("|cffff6666" .. L.notConnected:format(partner.lastChar or "?") .. "|r"),
				L.lastSync:format(last),
			}
			local chars = {}
			for _, c in pairs(MultiCraftCooldownsDB.chars) do
				if c.owner == id then chars[#chars + 1] = c end
			end
			table.sort(chars, function(a, b) return a.name < b.name end)
			local names = {}
			for _, c in ipairs(chars) do names[#names + 1] = classColor(c) end
			lines[#lines + 1] = L.partnerChars:format(#names > 0 and table.concat(names, ", ") or "-")
			row.text:SetText(table.concat(lines, "\n"))
			row.text:ClearAllPoints()
			row.text:SetPoint("TOPLEFT", 20, y)
			row.button:ClearAllPoints()
			row.button:SetPoint("TOPLEFT", 470, y + 6)
			row.button.id = id
			row.button:SetText(L.unlink)
			row.text:Show()
			row.button:Show()
			y = y - (row.text:GetStringHeight() + 18)
		end
		for i = #ids + 1, #rows do
			rows[i].text:Hide()
			rows[i].button:Hide()
		end
	end
	p:SetScript("OnShow", refresh)
	return p
end

function ns.InitOptions()
	local general, sync = buildGeneral(), buildSync()
	category = Settings.RegisterCanvasLayoutCategory(general, "MultiCraft Cooldowns")
	syncCategory = Settings.RegisterCanvasLayoutSubcategory(category, sync, L.sync)
	Settings.RegisterAddOnCategory(category)
	refresh()
end

function ns.OpenOptions()
	if ns.InCombat() then
		ns.Print(L.inCombat)
		return
	end
	refresh()
	Settings.OpenToCategory(category:GetID())
end
