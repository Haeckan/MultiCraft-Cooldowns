-- Two simulated clients (accounts) running the addon against a stubbed WoW API.
local DIR = os.getenv("CWDIR") or "./"
local clock, timers = 1000000, {}
local clients = {}
local fails = 0
local function check(c, m) if not c then fails = fails + 1 end print((c and "PASS " or "FAIL ") .. m) end

local function after(d, f) timers[#timers + 1] = { at = clock + d, f = f } end
local function advance(s)
	local stop = clock + s
	while true do
		local best
		for i, t in ipairs(timers) do if t.at <= stop and (not best or t.at < timers[best].at) then best = i end end
		if not best then break end
		local t = table.remove(timers, best)
		clock = math.max(clock, t.at)
		t.f()
		if t.every then t.at = clock + t.every timers[#timers + 1] = t end
	end
	clock = stop
end

local function widget()
	local w = { shown = true, scripts = {}, text = "" }
	local m = {
		Show = function(s) s.shown = true end, Hide = function(s) local was = s.shown s.shown = false if was and s.scripts.OnHide then s.scripts.OnHide(s) end end,
		SetShown = function(s, v) s.shown = v and true or false end, IsShown = function(s) return s.shown end,
		SetScript = function(s, n, f) s.scripts[n] = f end, HookScript = function(s, n, f) local old = s.scripts[n] s.scripts[n] = old and function(...) old(...) f(...) end or f end, IsMouseOver = function() return false end, SetText = function(s, t) s.text = t end, GetText = function(s) return s.text end,
		GetWidth = function() return 140 end, GetHeight = function() return 800 end, GetStringWidth = function() return 90 end, GetStringHeight = function() return 40 end, GetEffectiveScale = function() return 1 end,
		GetLeft = function() return 10 end, GetBottom = function() return 10 end, IsEnabled = function() return true end, SetAttribute = function(s, k, v) s.attr = s.attr or {} s.attr[k] = v end, GetCenter = function() return 0, 0 end, GetID = function() return 1 end,
		CreateFontString = function() return widget() end, CreateTexture = function() return widget() end, GetHighlightTexture = function() return widget() end,
	}
	return setmetatable(w, { __index = function(_, k) if m[k] then return m[k] end if type(k) == "string" and k:match("^%u") then return function() end end end })
end

local function newClient(name, guild)
	local c = { name = name, surname = name .. "son", full = name .. " " .. name .. "son", known = {}, cds = {}, items = {}, combat = false, log = {}, frames = {}, events = {}, guild = guild, popups = {} }
	local env = setmetatable({}, { __index = _G })
	c.env = env
	env._G = env
	env.CreateFrame = function(_, n) local w = widget() w.ScrollBar = widget() if n then c.frames[n] = w end
		w.RegisterEvent = function(_, e) c.events[e] = w end
		w.RegisterUnitEvent = w.RegisterEvent
		return w end
	env.UIParent, env.Minimap, env.GameTooltip = widget(), widget(), widget()
	env.UISpecialFrames, env.SlashCmdList, env.StaticPopupDialogs = {}, {}, {}
	env.tinsert, env.wipe = table.insert, function(t) for k in pairs(t) do t[k] = nil end return t end
	env.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
	env.GetServerTime = function() return math.floor(clock) end
	env.GetTime = function() return clock - 999000 end
	env.time = os.time
	env.GetLocale = function() return "deDE" end
	env.UnitName = function(u) if u == "target" then if c.target then return c.target.name, c.target.surname end return end return c.name, c.surname end
	env.UnitIsPlayer = function(u) return c.target ~= nil end
	env.RegionalUniqueNamesEnabled = function() return true end
	env.GetNormalizedRealmName = function() return "PvE" end
	env.UnitClass = function() return "Druide", "DRUID" end
	env.UnitFactionGroup = function() return "Alliance" end
	env.InCombatLockdown = function() return c.combat end
	env.UnitAffectingCombat = function() return c.combat end
	env.IsInInstance = function() return false end
	env.IsInGuild = function() return c.guild end
	env.IsShiftKeyDown = function() return false end
	env.PlaySound = function() end
	env.print = function(m) c.log[#c.log + 1] = m end
	env.C_Timer = { After = after, NewTicker = function(d, f) timers[#timers + 1] = { at = clock + d, f = f, every = d } end }
	env.C_Spell = {
		GetSpellName = function(id) return "Spell" .. id end, GetSpellTexture = function() return "x" end,
		GetSpellCooldown = function(id) local e = c.cds[id]
			if e and e > clock then return { startTime = env.GetTime(), duration = e - clock } end
			return { startTime = 0, duration = 0 } end,
	}
	env.C_SpellBook = { IsSpellKnown = function(id) return c.known[id] or false end }
	env.C_Item = {
		GetItemCount = function(id) return c.items[id] or 0 end, GetItemCooldown = function() return 0, 0, 1 end,
		GetItemSpell = function() return "Salt", 19566 end, GetItemNameByID = function() return "Salzstreuer" end,
		GetItemIconByID = function() return "x" end,
	}
	env.C_TradeSkillUI = {
		GetAllRecipeIDs = function() return c.recipes or {} end,
		GetRecipeInfo = function() return { learned = true } end,
		GetRecipeCooldown = function(id) local e = c.cds[id] if e and e > clock then return e - clock end end,
	}
	env.Enum = { SendAddonMessageResult = { Success = 0, AddonMessageThrottle = 3, ChannelThrottle = 8, AddOnMessageLockdown = 11 } }
	env.ERR_CHAT_PLAYER_NOT_FOUND_S = "No player named '%s' is currently playing."
	env.C_ChatInfo = {
		RegisterAddonMessagePrefix = function() end,
		SendAddonMessage = function(prefix, text, channel, target)
			assert(#text <= 255, "message too long: " .. #text)
			after(0.1, function()
				for _, o in ipairs(clients) do
					local hit = o.online and o ~= c and ((channel == "GUILD" and o.guild and c.guild) or (channel == "WHISPER" and o.full and target == o.full))
					if hit then o.fire("CHAT_MSG_ADDON", prefix, text, channel, c.full) end
				end
			end)
			return 0
		end,
	}
	env.StaticPopup_Show = function(which, _, _, data) c.popups[#c.popups + 1] = { which = which, data = data } end
	env.Settings = {
		RegisterCanvasLayoutCategory = function() return widget() end, RegisterCanvasLayoutSubcategory = function() return widget() end,
		RegisterAddOnCategory = function() end, OpenToCategory = function() c.optionsOpened = true end,
	}
	c.fire = function(e, ...) local f = c.events[e] if f then f.scripts.OnEvent(f, e, ...) end end
	local ns = {}
	c.ns = ns
	function c.load(saved)
		env.MultiCraftCooldownsDB = saved
		for _, file in ipairs({ "Locale", "Data", "Profit", "Core", "UI", "Options", "Sync" }) do
			local chunk = assert(loadfile(DIR .. file .. ".lua"))
			setfenv(chunk, env)
			chunk("MultiCraftCooldowns", ns)
		end
		c.online = true
		c.fire("ADDON_LOADED", "MultiCraftCooldowns")
		c.fire("PLAYER_LOGIN")
		c.fire("PLAYER_ENTERING_WORLD", true, false)
	end
	clients[#clients + 1] = c
	return c
end

local function cds(c, who) local ch = c.env.MultiCraftCooldownsDB.chars[who .. "-PvE"] return ch and ch.cds end
local function alert(c) local f = c.frames.MultiCraftCooldownsAlert return f and f.shown end

local a, b = newClient("Alpha", true), newClient("Beta", true)
a.known = { [17187] = true, [1317279] = true, [11479] = true }
a.cds = { [17187] = clock + 100, [1317279] = clock + 100 }
b.known = { [18560] = true }
b.items = { [15846] = 1 }
a.load() b.load()
advance(40)
check(cds(a, "Alpha Alphason").transmute and cds(a, "Alpha Alphason").transmute.spells[1317279], "shared transmute merged into one entry")
check(cds(a, "Alpha Alphason").s11479 ~= nil, "iron to gold separate")
check(cds(b, "Beta Betason").s18560 and cds(b, "Beta Betason").salt, "mooncloth and salt shaker detected")
check(a.frames.MultiCraftCooldownsFrame and a.frames.MultiCraftCooldownsFrame.shown, "login window shown")

a.env.SlashCmdList.MULTICRAFT("link Beta Betason")
advance(2)
check(#b.popups == 1, "link request popup on partner")
b.env.StaticPopupDialogs.MULTICRAFT_PAIR.OnAccept(nil, b.popups[1].data)
advance(20)
check(cds(a, "Beta Betason") and cds(a, "Beta Betason").salt and cds(a, "Beta Betason").s18560, "A received B data")
check(cds(b, "Alpha Alphason") and cds(b, "Alpha Alphason").transmute and cds(b, "Alpha Alphason").transmute.spells[17187], "B received A data")

a.combat = true
a.fire("PLAYER_REGEN_DISABLED")
advance(80)
check(not alert(a), "no alert during combat")
a.combat = false
a.fire("PLAYER_REGEN_ENABLED")
advance(3)
check(alert(a), "alert after combat")
check(alert(b), "partner account alerted too")

-- craft on B is pushed to A
b.cds[18560] = clock + 95 * 3600
b.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 18560)
advance(15)
check(cds(a, "Beta Betason").s18560.readyAt > clock + 90 * 3600, "craft pushed live to other account")
-- salt shaker without readable cooldown falls back to duration
b.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 19566)
advance(15)
check(cds(b, "Beta Betason").salt.readyAt > clock + 70 * 3600, "salt fallback duration")
-- spell API returning nothing must not wipe a timer
local before = cds(b, "Beta Betason").s18560.readyAt
b.cds = {}
b.ns.Scan()
check(cds(b, "Beta Betason").s18560.readyAt == before, "empty spell read keeps timer")
-- profession window is authoritative and finds unknown recipes
b.recipes = { 18560, 99999 }
b.cds = { [99999] = clock + 5000 }
b.fire("TRADE_SKILL_SHOW") advance(2)
check(cds(b, "Beta Betason").s18560.readyAt == 0 and cds(b, "Beta Betason").s99999, "window scan resets and auto-detects")

-- spoofed data without the secret is rejected
local id = b.env.MultiCraftCooldownsDB.accountID
a.fire("CHAT_MSG_ADDON", "MultiCraft1", "D|" .. id .. "|bad|1|1|1|Evil-PvE\002Evil\002PvE\002\002\002999999999", "WHISPER", "Evil-PvE")
check(cds(a, "Evil") == nil, "unauthenticated data rejected")

-- removal propagates
b.ns.Remove("Beta Betason-PvE", "s99999") advance(10)
check(cds(a, "Beta Betason").s99999 == nil, "removal propagates")

-- relog of account B on a new character: found through the guild
b.online = false
local b2 = newClient("Gamma", true)
b2.known = { [11480] = true }
b2.load(b.env.MultiCraftCooldownsDB)
advance(60)
check(cds(a, "Gamma Gammason") and cds(a, "Gamma Gammason").s11480, "new partner char found and synced")
check(cds(b2, "Alpha Alphason") ~= nil, "new partner char has A data")

a.env.SlashCmdList.MULTICRAFT("") a.env.SlashCmdList.MULTICRAFT("")
a.env.SlashCmdList.MULTICRAFT("options")
check(a.optionsOpened, "options open")
a.env.SlashCmdList.MULTICRAFT("add 12345") a.env.SlashCmdList.MULTICRAFT("test") a.env.SlashCmdList.MULTICRAFT("debug")
a.env.SlashCmdList.MULTICRAFT("scan")
advance(5)
a.frames.MultiCraftCooldownsAlert:Hide()
a.env.MultiCraftCooldownsDB.chars["Alpha Alphason-PvE"].cds.s11479.readyAt = math.floor(clock) + 10
advance(30)
check(not alert(a), "one hour cooldown does not alert by default")
check(cds(a, "Alpha Alphason").s12345 ~= nil, "manual add")
a.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 1225469) advance(5)
check(cds(a, "Alpha Alphason").s1225469 and cds(a, "Alpha Alphason").s1225469.readyAt > clock + 22 * 3600, "dedicated study tracked on cast")
a.known[1225469] = true a.ns.Remove("Alpha Alphason-PvE", "s1225469") a.env.SlashCmdList.MULTICRAFT("reset")
check(cds(a, "Alpha Alphason").s1225469 ~= nil, "dedicated study detected when known")
-- link by target, wrong first-name-only input, click actions
local x, y = newClient("Delta", false), newClient("Echo", false)
x.known = { [1225469] = true } y.known = { [18560] = true }
x.load() y.load() advance(30)
x.env.SlashCmdList.MULTICRAFT("link Echo") advance(3)
check(#y.popups == 0, "first name only is refused with a hint")
x.target = y x.env.SlashCmdList.MULTICRAFT("link") advance(3)
check(#y.popups == 1, "link via target works without guild")
y.env.StaticPopupDialogs.MULTICRAFT_PAIR.OnAccept(nil, y.popups[1].data) advance(20)
check(cds(x, "Echo Echoson") and cds(y, "Delta Deltason"), "data in both directions without guild")
x.env.SlashCmdList.MULTICRAFT("status")
local function entryOf(c, charKey, key) for _, e in ipairs(c.ns.List()) do if e.charKey == charKey and e.key == key then return e end end end
local own = entryOf(y, "Echo Echoson-PvE", "s18560")
y.env.GetProfessions = function() return 1 end
y.env.GetProfessionInfo = function() return "Schneiderei", 0, 300, 300, 1, 5, 197 end
y.env.C_SpellBook.GetSpellBookItemName = function() return "Schneiderei" end
y.env.Enum.SpellBookSpellBank = { Player = 0 }
local a1 = y.ns.ClickAction(own)
check(a1 and a1.type1 == "spell" and a1.spell1 == "Schneiderei", "first click opens profession")
local selected = 1
y.ns.directBlocked = true
local create = { IsShown = function() return true end, IsEnabled = function() return true end }
y.env.ProfessionsFrame = { IsShown = function() return true end, CraftingPage = { CreateButton = create,
	SchematicForm = { GetRecipeInfo = function() return { recipeID = selected } end } } }
y.env.C_TradeSkillUI.GetBaseProfessionInfo = function() return { professionID = 197 } end
local a2, _, sel = y.ns.ClickAction(own)
check(a2 == nil and sel == 18560, "wrong recipe selected: select first")
selected = 18560
local a3 = y.ns.ClickAction(own)
check(a3 and a3.type1 == "click" and a3.clickbutton1 == create, "then pass click to Create button")
y.ns.directBlocked = false
local crafted
y.env.C_TradeSkillUI.CraftRecipe = function(id, n) crafted = id end
local d1, _, _, direct = y.ns.ClickAction(own)
check(d1 == nil and direct == 18560, "right profession open: direct craft, no selection needed")
y.env.ADDON_ACTION_BLOCKED = nil
y.ns.events.ADDON_ACTION_BLOCKED("MultiCraftCooldowns", "CraftRecipe")
local d2 = y.ns.ClickAction(own)
check(d2 and d2.type1 == "click", "blocked: falls back to Create button")
check(x.ns.ClickAction(entryOf(x, "Echo Echoson-PvE", "s18560")) == nil, "other character cannot be crafted")
local study = x.ns.ClickAction(entryOf(x, "Delta Deltason-PvE", "s1225469"))
check(study and study.type1 == "spell", "dedicated study casts directly")
x.env.SlashCmdList.MULTICRAFT("")
local f = x.frames.MultiCraftCooldownsFrame
local row = nil
f.shown = true x.ns.Refresh()
local hovered = 0
for _, r in ipairs(f.rows) do
	if r.shown and r.entry then
		r.scripts.OnEnter(r)
		local o = x.frames.MultiCraftCooldownsCraftButton
		o.scripts.PreClick(o, "LeftButton")
		o.scripts.PostClick(o, "LeftButton")
		o.scripts.OnLeave(o)
		hovered = hovered + 1
	end
end
check(hovered >= 2, "hover and click on rows run without errors")
local lines = {}
for _, f in pairs(a.frames) do end
a.ns.RefreshOptions()
check(a.ns.OnlinePartner(next(a.env.MultiCraftCooldownsDB.partners)) ~= nil, "partner online state available for options")
-- profit with a stubbed Auctionator
local prices = { [14342] = 614700, [14256] = 10000, [12360] = 351500, [12359] = 60000, [12363] = 63000,
	[251290] = 379800, [251291] = 70000, [248819] = 65000, [15409] = 428500, [8150] = 276 }
a.env.Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(_, id) return prices[id] end } } }
local function near(x, y) return math.abs(x - y) < 1 end
local moon = a.ns.RecipeProfit(a.env.MultiCraftCooldownsDB and a.ns.SPELLS[18560].recipe)
check(near(moon, math.floor(614700 * 0.95) - 20000), "mooncloth profit after cut and reagents")
local best = a.ns.EntryProfit({ spells = { [17187] = true, [1317279] = true } })
check(best and best.id == 1317279 or best.id == 17187, "best transmute chosen")
local arc = a.ns.RecipeProfit(a.ns.SPELLS[17187].recipe)
local leg = a.ns.RecipeProfit(a.ns.SPELLS[1317279].recipe)
check((leg > arc) == (best.id == 1317279), "transmute picked by profit per hour")
local salt = a.ns.EntryProfit({ item = 15846, spells = {} })
check(salt and near(salt.perHour, (math.floor(428500 * 0.95) - 276) / 71), "salt shaker per hour")
check(a.ns.EntryProfit({ spells = { [1225469] = true } }) == nil, "dedicated study has no profit")
prices[14256] = nil advance(25)
local none, miss = a.ns.EntryProfit({ spells = { [18560] = true } })
check(none == nil and miss == 14256, "missing price reported")
a.env.Auctionator = nil
check(a.ns.EntryProfit({ spells = { [18560] = true } }) == nil and not a.ns.HasAuctionator(), "no Auctionator handled")
a.env.Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(_, id) return prices[id] end } } }
prices[14256] = 10000 advance(25)
a.env.SlashCmdList.MULTICRAFT("price")
a.env.SlashCmdList.MULTICRAFT("") a.env.SlashCmdList.MULTICRAFT("")
a.frames.MultiCraftCooldownsFrame.shown = true a.ns.Refresh()
check(a.ns.ReadyValue() ~= nil, "ready value for header")
-- right click closes the window
local fm = x.frames.MultiCraftCooldownsFrame
fm:Show() x.ns.Refresh()
local rr
for _, r in ipairs(fm.rows) do if r.shown and r.entry then rr = r break end end
rr.scripts.OnEnter(rr)
local ov = x.frames.MultiCraftCooldownsCraftButton
ov.scripts.PostClick(ov, "RightButton")
check(not fm.shown, "right click on an entry closes the window")
fm:Show() fm.scripts.OnMouseUp(fm, "RightButton")
check(not fm.shown, "right click on the window closes it")
fm:Show() rr.scripts.OnClick(rr, "RightButton")
check(not fm.shown, "right click on a row closes the window")
fm:Show() fm.scripts.OnMouseUp(fm, "LeftButton")
check(fm.shown, "left click does not close")
-- own ready cooldowns come first in both sort modes
local db = x.env.MultiCraftCooldownsDB
-- a char of the same account that sorts before the own one by name and by key
db.chars["Aaa-PvE"] = { name = "Aaa", realm = "PvE", owner = db.accountID, removed = {}, updated = 1,
	cds = { s1 = { readyAt = 0, duration = 0, spells = { [1] = true } } } }
for _, mode in ipairs({ "char", "time" }) do
	db.opt.sort = mode
	for _, cd in pairs(db.chars[x.ns.charKey].cds) do cd.readyAt = 0 end
	check(x.ns.List()[1].charKey == x.ns.charKey, "own ready cooldown first, sorted by " .. mode)
	for _, cd in pairs(db.chars[x.ns.charKey].cds) do cd.readyAt = math.floor(clock) + 5000 end
	check(x.ns.List()[1].charKey == "Aaa-PvE", "own running cooldown not pinned, sorted by " .. mode)
end
-- log out button
x.ns.ShowLogin()
local lb = x.frames.MultiCraftCooldownsFrame.logoutButton
lb.scripts.OnEnter(lb)
local lo = x.frames.MultiCraftCooldownsLogoutButton
check(lo and lo.shown and lo.attr.type1 == "macro" and lo.attr.macrotext1 == "/logout", "log out button uses a secure /logout")
x.frames.MultiCraftCooldownsFrame:Hide()
check(not lo.shown, "log out button hidden with the window")
-- window opacity
a.ns.InitOptions()
local slider = a.ns.generalOptions.alphaSlider
slider.scripts.OnValueChanged(slider, 52)
check(a.env.MultiCraftCooldownsDB.opt.alpha == 0.5, "opacity slider saves in steps of 5")
local scale = a.ns.generalOptions.scaleSlider
scale.scripts.OnValueChanged(scale, 123)
check(a.env.MultiCraftCooldownsDB.opt.scale == 1.25, "scale slider saves in steps of 5")
-- resizing the overview
a.ns.ShowLogin()
local win = a.frames.MultiCraftCooldownsFrame
local w, h = 600, 150
win.SetSize = function(_, nw, nh) w, h = nw, nh end
win.GetWidth, win.GetHeight = function() return w end, function() return h end
win.StartSizing, win.StopMovingOrSizing = function() end, function() end
win.grip.scripts.OnMouseDown(win.grip, "LeftButton")
w, h = 600, 150
a.ns.Refresh()
win.grip.scripts.OnMouseUp(win.grip)
local opt = a.env.MultiCraftCooldownsDB.opt
check(opt.width == 600 and opt.height == 150 and w == 600 and h == 150, "dragged size is kept")
win.grip.scripts.OnDoubleClick(win.grip)
check(opt.width == nil and opt.height == nil and h > 150, "double click restores automatic size")
print("failures: " .. fails)
