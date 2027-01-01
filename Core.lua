local ADDON, ns = ...
local L = ns.L

local MAX_CD = 14 * 86400
local frame = CreateFrame("Frame")
local events = {}
ns.frame, ns.events = frame, events
ns.notified = {}
local pending = {}

local defaults = {
	login = true, popup = true, chat = true, sound = true, noInstance = false, minimap = true,
	minimapAngle = 215, short = false, autoHide = 0, lang = "auto", sort = "char", sync = true, level = 2, profit = true,
	alpha = 0.95, scale = 1,
}

local function now() return GetServerTime() end
ns.now = now

local function secret(v) return issecretvalue ~= nil and issecretvalue(v) end
ns.secret = secret

function ns.Print(msg) print("|cff33ccffMultiCraft Cooldowns|r: " .. msg) end

function ns.InCombat()
	return InCombatLockdown() or UnitAffectingCombat("player")
end

function ns.FormatTime(s)
	if s <= 0 then return L.ready end
	local d, h, m = math.floor(s / 86400), math.floor(s % 86400 / 3600), math.floor(s % 3600 / 60)
	if d > 0 then return string.format("%dd %dh", d, h) end
	if h > 0 then return string.format("%dh %02dm", h, m) end
	return string.format("%dm", math.max(m, 1))
end

local function spellName(id)
	return C_Spell.GetSpellName(id)
end

-- WoW Forever: characters have a first name and a surname; UnitName returns the surname
-- as second value. Addon messages and whispers use "First Surname".
function ns.UnitFullName(unit)
	local first, second = UnitName(unit)
	if not first then return nil end
	if second and second ~= "" and second ~= GetNormalizedRealmName() then
		return first .. " " .. second, first
	end
	return first, first
end

local function charInfo()
	local name, first = ns.UnitFullName("player")
	local realm = GetNormalizedRealmName()
	local key = name .. "-" .. realm
	-- version 1.0 stored characters under the first name only
	local oldKey = first .. "-" .. realm
	local old = MultiCraftCooldownsDB.chars[oldKey]
	if oldKey ~= key and old and old.owner == MultiCraftCooldownsDB.accountID
		and old.class == select(2, UnitClass("player")) and not MultiCraftCooldownsDB.chars[key] then
		old.name = name
		MultiCraftCooldownsDB.chars[key], MultiCraftCooldownsDB.chars[oldKey] = old, nil
	end
	local c = MultiCraftCooldownsDB.chars[key]
	if not c then
		c = { name = name, realm = realm, cds = {}, removed = {}, updated = 0 }
		MultiCraftCooldownsDB.chars[key] = c
	end
	c.class = select(2, UnitClass("player"))
	c.faction = UnitFactionGroup("player")
	c.owner = MultiCraftCooldownsDB.accountID
	c.removed = c.removed or {}
	ns.charKey = key
	return c
end

local dirty = false
local function touch(c)
	c.updated = math.max(now(), (c.updated or 0) + 1)
	dirty = true
end

local function changed()
	if not dirty then return end
	dirty = false
	if ns.Refresh then ns.Refresh() end
	if ns.Push then ns.Push() end
end

-- Returns the entry for key (creating it), or nil if the user removed it.
local function entry(c, key, spellID)
	if c.removed[key] then return nil end
	local cd = c.cds[key]
	if not cd then
		cd = { readyAt = 0, duration = 0, spells = {} }
		c.cds[key] = cd
		touch(c)
	end
	if spellID and not cd.spells[spellID] then
		cd.spells[spellID] = true
		touch(c)
	end
	return cd
end

local function setRemaining(c, cd, remaining, duration)
	if remaining > MAX_CD then return end
	local readyAt = remaining > 0 and (now() + math.floor(remaining + 0.5)) or 0
	-- ignore jitter of a few seconds between two reads
	if math.abs(readyAt - cd.readyAt) > 5 then
		cd.readyAt = readyAt
		touch(c)
	end
	if duration and duration > cd.duration then
		cd.duration = math.floor(duration)
		touch(c)
	end
end

local function remainingFrom(start, duration)
	if not start or secret(start) or secret(duration) then return nil end
	if duration <= 2 or start <= 0 then return 0 end -- global cooldown or none
	local t = GetTime()
	if start > t + 1 then start = start - 4294967.296 end -- 32 bit wrap after a reboot
	return math.max(start + duration - t, 0), duration
end

local function spellKnown(id)
	if C_SpellBook and C_SpellBook.IsSpellKnown and C_SpellBook.IsSpellKnown(id) then return true end
	if C_SpellBook and C_SpellBook.IsSpellInSpellBook and C_SpellBook.IsSpellInSpellBook(id) then return true end
	return IsPlayerSpell ~= nil and IsPlayerSpell(id) or false
end

local function keyFor(spellID)
	local info = ns.SPELLS[spellID]
	return info and info.group or ("s" .. spellID)
end

local function itemCooldown(itemID)
	if C_Item.GetItemCooldown then return C_Item.GetItemCooldown(itemID) end
	return C_Container.GetItemCooldown(itemID)
end

-- Scan without any open window: known spells and items.
-- A positive cooldown always counts. "No cooldown" never overwrites a running timer,
-- only the profession window may do that.
function ns.Scan()
	if not ns.loaded or ns.InCombat() then return end
	local c = charInfo()
	local ids = {}
	for id in pairs(ns.SPELLS) do ids[id] = true end
	for id in pairs(MultiCraftCooldownsDB.custom) do ids[id] = true end
	for _, cd in pairs(c.cds) do
		for id in pairs(cd.spells) do ids[id] = true end
	end
	for id in pairs(ids) do
		local key = keyFor(id)
		local cd = c.cds[key]
		if (cd and cd.spells[id]) or spellKnown(id) then
			cd = entry(c, key, id)
			if cd then
				local info = C_Spell.GetSpellCooldown(id)
				if info then
					local rem, dur = remainingFrom(info.startTime, info.duration)
					if rem and rem > 0 then setRemaining(c, cd, rem, dur) end
				end
			end
		end
	end
	for itemID, item in pairs(ns.ITEMS) do
		local have = (C_Item.GetItemCount(itemID, true) or 0) > 0
		if have then
			local cd = entry(c, item.key)
			if cd then
				cd.item = itemID
				local start, dur = itemCooldown(itemID)
				local rem, d = remainingFrom(start, dur)
				if rem and rem > 0 then setRemaining(c, cd, rem, d) end
			end
		end
	end
	changed()
end

-- Scan the open profession window: authoritative, also finds unknown cooldown recipes.
function ns.ScanTradeSkill()
	local T = C_TradeSkillUI
	if not ns.loaded or ns.InCombat() or not T or not T.GetAllRecipeIDs then return end
	if (T.IsTradeSkillLinked and T.IsTradeSkillLinked()) or (T.IsTradeSkillGuild and T.IsTradeSkillGuild())
		or (T.IsNPCCrafting and T.IsNPCCrafting()) then return end
	local c = charInfo()
	local running = {} -- key -> longest remaining of all recipes sharing it
	for _, id in ipairs(T.GetAllRecipeIDs() or {}) do
		local info = T.GetRecipeInfo(id)
		if info and info.learned then
			local rem = T.GetRecipeCooldown(id)
			if rem and secret(rem) then rem = nil end
			local key = keyFor(id)
			if ns.SPELLS[id] or MultiCraftCooldownsDB.custom[id] or c.cds[key] or (rem and rem > 60) then
				if entry(c, key, id) then
					running[key] = math.max(running[key] or 0, rem or 0)
				end
			end
		end
	end
	local base = T.GetBaseProfessionInfo and T.GetBaseProfessionInfo()
	for key, rem in pairs(running) do
		local cd = c.cds[key]
		if base and base.professionID and base.professionID > 0 then cd.prof = base.professionID end
		setRemaining(c, cd, rem)
	end
	changed()
end

-- A tracked craft was just used: read the game, fall back to the known duration.
local function onCraft(spellID)
	local c = charInfo()
	local key, dur = nil, nil
	if ns.SPELLS[spellID] then
		key, dur = keyFor(spellID), ns.SPELLS[spellID].dur
	elseif c.cds["s" .. spellID] then
		key = "s" .. spellID
	else
		for itemID, item in pairs(ns.ITEMS) do
			local _, useSpell = C_Item.GetItemSpell(itemID)
			if useSpell == spellID then key, dur = item.key, item.dur end
		end
	end
	if not key then return end
	local cd = entry(c, key, ns.SPELLS[spellID] and spellID or nil)
	if not cd then return end
	local before = cd.readyAt
	if ns.SPELLS[spellID] then cd.last = spellID end
	if dur and cd.duration ~= dur then
		cd.duration = dur
		touch(c)
	end
	C_Timer.After(1, function()
		ns.Scan()
		ns.ScanTradeSkill()
		if cd.readyAt <= now() and cd.readyAt == before and dur then
			setRemaining(c, cd, dur, dur)
			changed()
		end
	end)
end

function ns.CdName(key, cd)
	if key == "transmute" then return L.transmute end
	if cd.item then
		return C_Item.GetItemNameByID(cd.item) or L.salt
	end
	local id = next(cd.spells)
	return (id and spellName(id)) or cd.name or key
end

function ns.CdIcon(key, cd)
	local icon
	if cd.item then
		icon = C_Item.GetItemIconByID(cd.item)
	else
		local id = key == "transmute" and (cd.spells[17187] and 17187) or next(cd.spells)
		icon = id and C_Spell.GetSpellTexture(id)
	end
	return icon or "Interface\\Icons\\INV_Misc_PocketWatch_01"
end

-- Full length of the running cooldown, for the progress bar.
function ns.Total(cd, remaining)
	local total = cd.duration or 0
	if total < remaining or total <= 0 then
		total = 0
		for id in pairs(cd.spells) do
			if ns.SPELLS[id] then total = math.max(total, ns.SPELLS[id].dur) end
		end
		if cd.item and ns.ITEMS[cd.item] then total = ns.ITEMS[cd.item].dur end
	end
	return math.max(total, remaining, 1)
end

local function professionSpell(skillLine)
	if not GetProfessions then return nil end
	local indexes = { GetProfessions() }
	for i = 1, 6 do
		local index = indexes[i]
		if index then
			local name, _, _, _, _, offset, line = GetProfessionInfo(index)
			if line == skillLine then
				local spell = offset and C_SpellBook.GetSpellBookItemName
					and C_SpellBook.GetSpellBookItemName(offset + 1, Enum.SpellBookSpellBank.Player)
				return spell or name
			end
		end
	end
end

local function pickRecipe(cd)
	if cd.last and cd.spells[cd.last] then return cd.last end
	if cd.spells[17187] then return 17187 end
	local best
	for id in pairs(cd.spells) do
		if not best or id < best then best = id end
	end
	return best
end

-- The window may report a recipe ID that differs from the spell ID we know: compare names too.
function ns.RecipeMatches(cd, selected)
	if not selected or not selected.name then return false end
	for id in pairs(cd.spells) do
		if spellName(id) == selected.name then return true end
	end
	return false
end

-- Prints what a click on this character's entries would do, step by step.
function ns.CraftDebug()
	local T = C_TradeSkillUI
	local w = ProfessionsFrame
	ns.Print("ProfessionsFrame: " .. tostring(w ~= nil) .. " shown=" .. tostring(w and w:IsShown()))
	local page = w and w.CraftingPage
	local form = page and page.SchematicForm
	local sel = form and form:GetRecipeInfo()
	ns.Print("selected recipe: " .. tostring(sel and sel.recipeID) .. " / " .. tostring(sel and sel.name))
	local create = page and page.CreateButton
	ns.Print("Create button: " .. tostring(create ~= nil) .. " shown=" .. tostring(create and create:IsShown()) .. " enabled=" .. tostring(create and create:IsEnabled()))
	local base = T.GetBaseProfessionInfo and T.GetBaseProfessionInfo()
	ns.Print("open profession ID: " .. tostring(base and base.professionID))
	for _, e in ipairs(ns.List()) do
		if e.charKey == ns.charKey then
			local a, hint, recipe = ns.ClickAction(e)
			ns.Print(e.key .. ": type=" .. tostring(a and a.type1) .. " spell=" .. tostring(a and a.spell1)
				.. " hint=" .. tostring(hint) .. " select=" .. tostring(recipe))
		end
	end
end

-- Decides what the next click on an entry does. Returns attributes for the secure button
-- (or nil), a hint for the chat and a recipe to select. CraftRecipe is blocked for addons,
-- so recipes are crafted by passing the click on to Blizzard's own Create button.
function ns.ClickAction(e)
	if e.charKey ~= ns.charKey then return nil, L.otherChar:format(e.char.name) end
	local cd = e.cd
	if cd.readyAt > now() then return nil, L.notReady:format(ns.FormatTime(cd.readyAt - now())) end
	if cd.item then
		if (C_Item.GetItemCount(cd.item) or 0) == 0 then return nil, L.noItem end
		return { type1 = "item", item1 = "item:" .. cd.item }
	end
	local recipe = pickRecipe(cd)
	if not recipe then return nil, L.noRecipe end
	local info = ns.SPELLS[recipe]
	if info and info.cast then
		return { type1 = "spell", spell1 = spellName(recipe) }
	end
	local skillLine = (info and info.prof) or cd.prof
	local T = C_TradeSkillUI
	local window = ProfessionsFrame
	if window and window:IsShown() and not (T.IsTradeSkillLinked and T.IsTradeSkillLinked()) then
		-- right profession open: craft the recipe directly, no selection needed
		local open = T.GetBaseProfessionInfo and T.GetBaseProfessionInfo()
		if not ns.directBlocked and skillLine and open and open.professionID == skillLine then
			return nil, nil, nil, recipe
		end
		local page = window.CraftingPage
		local selected = page and page.SchematicForm and page.SchematicForm:GetRecipeInfo()
		local match = selected and (cd.spells[selected.recipeID] or ns.RecipeMatches(cd, selected))
		if match then
			local create = page.CreateButton
			if create and create:IsShown() then
				-- the click is passed on in any case; Blizzard ignores it while Create is disabled
				return { type1 = "click", clickbutton1 = create }, (not create:IsEnabled()) and L.cannotCraft or nil
			end
			return nil, L.cannotCraft
		end
		local base = T.GetBaseProfessionInfo and T.GetBaseProfessionInfo()
		if base and base.professionID == skillLine then
			return nil, L.selectRecipe:format(spellName(recipe) or recipe), recipe
		end
	end
	local spell = skillLine and professionSpell(skillLine)
	if not spell then return nil, L.noRecipe end
	return { type1 = "spell", spell1 = spell }, L.opened
end

-- All tracked cooldowns of all characters as a flat list.
function ns.List()
	local list, t = {}, now()
	for charKey, c in pairs(MultiCraftCooldownsDB.chars) do
		for key, cd in pairs(c.cds) do
			list[#list + 1] = {
				charKey = charKey, char = c, key = key, cd = cd,
				remaining = math.max(cd.readyAt - t, 0),
				partner = c.owner ~= MultiCraftCooldownsDB.accountID,
			}
		end
	end
	table.sort(list, function(a, b)
		-- ready cooldowns of the logged in character always come first
		local aOwn = a.charKey == ns.charKey and a.remaining <= 0
		local bOwn = b.charKey == ns.charKey and b.remaining <= 0
		if aOwn ~= bOwn then return aOwn end
		if MultiCraftCooldownsDB.opt.sort == "char" and a.charKey ~= b.charKey then
			if a.partner ~= b.partner then return b.partner end
			return a.charKey < b.charKey
		end
		if a.remaining ~= b.remaining then return a.remaining < b.remaining end
		if a.charKey ~= b.charKey then return a.charKey < b.charKey end
		return a.key < b.key
	end)
	return list
end

function ns.Remove(charKey, key)
	local c = MultiCraftCooldownsDB.chars[charKey]
	if not c then return end
	c.cds[key] = nil
	if c.owner == MultiCraftCooldownsDB.accountID then
		c.removed = c.removed or {}
		c.removed[key] = true
		touch(c)
		changed()
	elseif ns.Refresh then
		ns.Refresh()
	end
end

-- Short = only known recipes with a cooldown of one hour or less. Judged by the recipe,
-- not by a measured value (a scan may see just the last minutes of a long timer).
local function alertable(e)
	if MultiCraftCooldownsDB.opt.short or e.cd.item then return true end
	local short = false
	for id in pairs(e.cd.spells) do
		local info = ns.SPELLS[id]
		if not info or info.dur > 3600 then return true end
		short = true
	end
	return not short
end

-- Detect newly ready cooldowns and show them as soon as we are out of combat.
function ns.Check()
	if not ns.started then return end
	local t = now()
	for _, e in ipairs(ns.List()) do
		local id = e.charKey .. "/" .. e.key
		if e.remaining > 0 then
			pending[id] = nil
		elseif ns.notified[id] ~= e.cd.readyAt then
			ns.notified[id] = e.cd.readyAt
			-- readyAt 0 = freshly detected recipe, nothing "became" ready
			if e.cd.readyAt > 0 and e.cd.readyAt <= t and alertable(e) then pending[id] = e end
		end
	end
	if not next(pending) or ns.InCombat() then return end
	local opt = MultiCraftCooldownsDB.opt
	if opt.noInstance and IsInInstance() then return end
	local list = {}
	for _, e in pairs(pending) do list[#list + 1] = e end
	wipe(pending)
	if opt.chat then
		for _, e in ipairs(list) do
			ns.Print(L.alert .. ": " .. ns.CdName(e.key, e.cd) .. " - " .. e.char.name)
		end
	end
	if opt.sound then PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959, "Master") end
	if opt.popup then ns.ShowAlert(list) end
end

local function start()
	if ns.started then return end
	if ns.InCombat() then
		ns.startAfterCombat = true
		return
	end
	ns.Scan()
	ns.started = true
	-- what is already ready now is part of the login overview, not a new alert
	for _, e in ipairs(ns.List()) do
		if e.remaining == 0 then ns.notified[e.charKey .. "/" .. e.key] = e.cd.readyAt end
	end
	if MultiCraftCooldownsDB.opt.login and ns.isLogin and #ns.List() > 0 then ns.ShowLogin() end
end

function events.ADDON_LOADED(name)
	if name ~= ADDON then return end
	if not MultiCraftCooldownsDB and CraftWatchDB then -- data of the old name CraftWatch
		MultiCraftCooldownsDB, CraftWatchDB = CraftWatchDB, nil
	end
	MultiCraftCooldownsDB = MultiCraftCooldownsDB or {}
	local db = MultiCraftCooldownsDB
	db.chars = db.chars or {}
	db.custom = db.custom or {}
	db.partners = db.partners or {}
	db.opt = db.opt or {}
	-- links made with 1.0 stored wrong names: drop them once, the user links again
	if db.version ~= 2 then
		if next(db.partners) then
			ns.relink = true
			wipe(db.partners)
			for key, c in pairs(db.chars) do
				if c.owner ~= db.accountID then db.chars[key] = nil end
			end
		end
		db.version = 2
	end
	for k, v in pairs(defaults) do
		if db.opt[k] == nil then db.opt[k] = v end
	end
	if not db.accountID then
		db.accountID = string.format("%x%06x%06x", time(), math.random(0, 0xffffff), math.random(0, 0xffffff))
	end
	ns.loaded = true
	if ns.InitOptions then ns.InitOptions() end
end

function events.PLAYER_LOGIN()
	charInfo()
	if ns.relink then ns.Print(L.relink) end
	ns.InitMinimap()
	if ns.InitSync then ns.InitSync() end
	C_Timer.NewTicker(5, function()
		ns.Check()
		if ns.Refresh then ns.Refresh() end
	end)
end

function events.PLAYER_ENTERING_WORLD(isInitialLogin)
	if isInitialLogin then ns.isLogin = true end
	if not ns.started then
		C_Timer.After(6, start)
	end
end

function events.PLAYER_REGEN_DISABLED()
	if ns.HideForCombat then ns.HideForCombat() end
end

function events.PLAYER_REGEN_ENABLED()
	C_Timer.After(1, function()
		if ns.InCombat() then return end
		if ns.startAfterCombat then
			ns.startAfterCombat = nil
			start()
		end
		if ns.RestoreAfterCombat then ns.RestoreAfterCombat() end
		ns.Scan()
		ns.Check()
	end)
end

local tradeQueued = false
local function queueTradeScan()
	if tradeQueued then return end
	tradeQueued = true
	C_Timer.After(0.5, function()
		tradeQueued = false
		ns.ScanTradeSkill()
	end)
end
events.TRADE_SKILL_SHOW = queueTradeScan
events.TRADE_SKILL_LIST_UPDATE = queueTradeScan

function events.NEW_RECIPE_LEARNED() ns.Scan() end

-- If Blizzard blocks the direct craft, fall back to passing the click to the Create button.
function events.ADDON_ACTION_BLOCKED(addon, func)
	if addon == ADDON and tostring(func):find("CraftRecipe", 1, true) then
		ns.directBlocked = true
		ns.Print(L.directBlocked)
	end
end

function events.UNIT_SPELLCAST_SUCCEEDED(unit, _, spellID)
	if unit == "player" and spellID and not secret(spellID) then onCraft(spellID) end
end

frame:SetScript("OnEvent", function(_, event, ...)
	if events[event] then events[event](...) end
end)
for _, e in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED",
	"PLAYER_REGEN_ENABLED", "ADDON_ACTION_BLOCKED", "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "NEW_RECIPE_LEARNED" }) do
	frame:RegisterEvent(e)
end
frame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")

local function debugDump()
	local ids = {}
	for id in pairs(ns.SPELLS) do ids[#ids + 1] = id end
	table.sort(ids)
	for _, id in ipairs(ids) do
		local info = C_Spell.GetSpellCooldown(id)
		ns.Print(string.format("%d %s known=%s cd=%s", id, tostring(spellName(id)), tostring(spellKnown(id)),
			info and not secret(info.duration) and tostring(info.duration) or "?"))
	end
end

SLASH_MULTICRAFT1, SLASH_MULTICRAFT2 = "/mcc", "/multicraft"
SlashCmdList.MULTICRAFT = function(msg)
	local cmd, arg = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
	cmd = cmd:lower()
	local id = tonumber(arg)
	if cmd == "" then
		ns.ToggleMain()
	elseif cmd == "options" or cmd == "config" then
		ns.OpenOptions()
	elseif cmd == "scan" then
		ns.Scan()
		ns.ScanTradeSkill()
		local n = 0
		for _ in pairs(charInfo().cds) do n = n + 1 end
		ns.Print(L.scanned:format(n))
	elseif cmd == "add" then
		if id and spellName(id) then
			MultiCraftCooldownsDB.custom[id] = true
			charInfo().removed["s" .. id] = nil
			if entry(charInfo(), keyFor(id), id) then ns.Scan() changed() end
			ns.Print(L.added:format(id))
		else
			ns.Print(L.badSpell)
		end
	elseif cmd == "remove" and id then
		MultiCraftCooldownsDB.custom[id] = nil
		ns.Remove(ns.charKey, "s" .. id)
		ns.Print(L.removed:format(id))
	elseif cmd == "reset" then
		wipe(charInfo().removed)
		ns.Scan()
		ns.Print(L.resetDone)
	elseif cmd == "link" then
		ns.Pair(arg)
	elseif cmd == "price" then
		ns.PriceReport()
	elseif cmd == "craftdebug" then
		ns.CraftDebug()
	elseif cmd == "status" then
		ns.Status()
	elseif cmd == "sync" then
		ns.SyncNow()
	elseif cmd == "test" then
		C_Timer.After(0.1, function()
			ns.ShowAlert({ { char = { name = UnitName("player") }, key = "transmute", cd = { spells = { [17187] = true } }, remaining = 0 } })
		end)
	elseif cmd == "debug" then
		debugDump()
	else
		ns.Print(L.help)
	end
end

function MultiCraftCooldowns_OnCompartmentClick(_, button)
	if button == "RightButton" then ns.OpenOptions() else ns.ToggleMain() end
end
