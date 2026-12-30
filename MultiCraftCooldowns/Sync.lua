local _, ns = ...
local L = ns.L

local PREFIX = "MultiCraft1"
local CHUNK = 180
local RS, FS, US = "\1", "\2", "\3"

local queue, sending = {}, false
local online = {}    -- partnerID -> character currently online
local incoming = {}  -- sender/sequence -> chunks
local requests = {}  -- secret -> target of an outgoing link request
local probing = {}   -- name (lower) -> time of a probe, to hide "player not found"
local synced = {}    -- partnerID -> true once reported this session
local pushQueued, seq = false, 0

local echoName -- own name exactly as the server sends it, learned from guild messages

-- "First Surname", a realm suffix of the own realm removed.
local function bare(name)
	name = strtrim(name)
	local suffix = "-" .. GetNormalizedRealmName()
	if name:sub(-#suffix) == suffix then name = name:sub(1, -#suffix - 1) end
	return name
end

-- Comparable form of a name, independent of separator and realm suffix.
local function canon(name)
	return (bare(name):lower():gsub("%-", " "))
end

local function me() return echoName or (ns.UnitFullName("player")) end

local stats = { received = 0, rejected = 0, lastFrom = "-" }

local function say(level, msg)
	if MultiCraftCooldownsDB.opt.level >= level then ns.Print(msg) end
end

-- Small string hash. The token binds the shared secret to the sending character,
-- whose name the server guarantees.
local function hash(s)
	local a, b = 5381, 52711
	for i = 1, #s do
		local c = s:byte(i)
		a = (a * 33 + c) % 4294967291
		b = (b * 131 + c) % 4294967279
	end
	return string.format("%08x%08x", a, b)
end

local function token(secretKey, sender) return hash(secretKey .. "|" .. canon(sender) .. "|" .. secretKey) end

local function pump()
	local msg = queue[1]
	if not msg then
		sending = false
		return
	end
	sending = true
	local delay = 0.25
	if C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
		delay = 5
	else
		local result = C_ChatInfo.SendAddonMessage(PREFIX, msg.text, msg.channel, msg.target)
		local R = Enum.SendAddonMessageResult
		if result == R.AddonMessageThrottle or result == R.ChannelThrottle then
			delay = 1.5
		elseif result == R.AddOnMessageLockdown then
			delay = 5
		else
			if result ~= nil and result ~= true and result ~= R.Success and msg.channel == "WHISPER" then
				stats.sendError = tostring(result) .. " -> " .. tostring(msg.target)
				say(3, L.sendFailed:format(stats.sendError))
			end
			table.remove(queue, 1)
		end
	end
	C_Timer.After(delay, pump)
end

local function send(text, channel, target)
	queue[#queue + 1] = { text = text, channel = channel, target = target }
	if not sending then pump() end
end

local function whisper(kind, id, target, rest)
	local partner = MultiCraftCooldownsDB.partners[id]
	if not partner then return end
	send(table.concat({ kind, MultiCraftCooldownsDB.accountID, token(partner.secret, me()), rest or "" }, "|"), "WHISPER", target)
end

local function serialize(key, c)
	local parts = { table.concat({ key, c.name, c.realm, c.class or "", c.faction or "", c.updated }, FS) }
	for cdKey, cd in pairs(c.cds) do
		local spells = {}
		for id in pairs(cd.spells) do spells[#spells + 1] = id end
		parts[#parts + 1] = table.concat({ cdKey, cd.readyAt, cd.duration, cd.item or "", table.concat(spells, US) }, FS)
	end
	return table.concat(parts, RS)
end

local function split(s, sep)
	local out = {}
	for part in (s .. sep):gmatch("([^" .. sep .. "]*)" .. sep) do out[#out + 1] = part end
	return out
end

local function apply(data, id)
	local records = split(data, RS)
	local head = split(records[1], FS)
	local key, name, realm, class, faction, updated = unpack(head)
	updated = tonumber(updated)
	if not key or not name or not updated then return end
	local old = MultiCraftCooldownsDB.chars[key]
	if old and (old.owner == MultiCraftCooldownsDB.accountID or (old.updated or 0) >= updated) then return false, name end
	local c = { name = name, realm = realm, class = class ~= "" and class or nil,
		faction = faction ~= "" and faction or nil, updated = updated, owner = id, cds = {} }
	for i = 2, #records do
		local cdKey, readyAt, duration, item, spells = unpack(split(records[i], FS))
		if cdKey and tonumber(readyAt) then
			local cd = { readyAt = tonumber(readyAt), duration = tonumber(duration) or 0, item = tonumber(item), spells = {} }
			for _, s in ipairs(split(spells or "", US)) do
				if tonumber(s) then cd.spells[tonumber(s)] = true end
			end
			c.cds[cdKey] = cd
		end
	end
	MultiCraftCooldownsDB.chars[key] = c
	MultiCraftCooldownsDB.partners[id].chars[name] = true
	return true, name
end

local function sendChar(id, target, key, c)
	local data = serialize(key, c)
	seq = seq + 1
	local total = math.ceil(#data / CHUNK)
	for i = 1, total do
		whisper("D", id, target, seq .. "|" .. i .. "|" .. total .. "|" .. data:sub((i - 1) * CHUNK + 1, i * CHUNK))
	end
end

local function sendAll(id, target)
	for key, c in pairs(MultiCraftCooldownsDB.chars) do
		if c.owner == MultiCraftCooldownsDB.accountID then sendChar(id, target, key, c) end
	end
	whisper("E", id, target)
end

function ns.Push()
	if pushQueued or not ns.syncReady or not MultiCraftCooldownsDB.opt.sync then return end
	pushQueued = true
	C_Timer.After(2, function()
		pushQueued = false
		local c = MultiCraftCooldownsDB.chars[ns.charKey]
		for id, target in pairs(online) do
			sendChar(id, target, ns.charKey, c)
		end
	end)
end

local function probe(name)
	probing[canon(name)] = GetTime()
end

-- Find the linked account: ask the guild, optionally whisper its known characters.
local function discover(whisperKnown)
	if not MultiCraftCooldownsDB.opt.sync or not next(MultiCraftCooldownsDB.partners) then return end
	if IsInGuild() then send("W|" .. MultiCraftCooldownsDB.accountID, "GUILD") end
	if not whisperKnown then return end
	for id, partner in pairs(MultiCraftCooldownsDB.partners) do
		local names = {}
		if partner.lastChar then names[partner.lastChar] = true end
		for name in pairs(partner.chars) do names[name] = true end
		local myFaction = UnitFactionGroup("player")
		for name in pairs(names) do
			local c = MultiCraftCooldownsDB.chars[bare(name) .. "-" .. GetNormalizedRealmName()]
			local reachable = not c or (c.faction == myFaction)
			if reachable and canon(name) ~= canon(me()) then
				probe(name)
				whisper("H", id, name)
			end
		end
	end
end

function ns.SyncNow()
	if not MultiCraftCooldownsDB.opt.sync then return end
	for id, target in pairs(online) do
		probe(target)
		whisper("H", id, target)
	end
	discover(true)
end

-- name empty = use the current target
function ns.Pair(name)
	if not MultiCraftCooldownsDB.opt.sync then return end
	local target = name and bare(name) or ""
	if target == "" and UnitIsPlayer("target") then target = ns.UnitFullName("target") or "" end
	if target == "" then
		ns.Print(L.noTarget)
		return
	end
	if canon(target) == canon(me()) then return end
	if RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled() and not target:find("[ %-]") then
		ns.Print(L.needSurname)
		return
	end
	local secretKey = hash(MultiCraftCooldownsDB.accountID .. GetTime() .. math.random()) .. hash(target .. time() .. math.random())
	requests[secretKey] = target
	send("PR|" .. MultiCraftCooldownsDB.accountID .. "|" .. secretKey, "WHISPER", target)
	ns.Print(L.pairSent:format(target))
	C_Timer.After(70, function()
		if requests[secretKey] then
			requests[secretKey] = nil
			ns.Print(L.noAnswer:format(target))
		end
	end)
end

function ns.Status()
	ns.Print(L.stMe:format(me()))
	for _, partner in pairs(MultiCraftCooldownsDB.partners) do
		ns.Print(L.stPartner:format(partner.lastChar or "?"))
	end
	for _, target in pairs(online) do ns.Print(L.online:format(target)) end
	ns.Print(L.stCount:format(stats.received, stats.rejected, stats.lastFrom))
	if stats.sendError then ns.Print(L.sendFailed:format(stats.sendError)) end
end

function ns.OnlinePartner(id) return online[id] end

local function changedOnline()
	if ns.RefreshOptions then ns.RefreshOptions() end
end

function ns.Forget(id)
	online[id] = nil
	for key, c in pairs(MultiCraftCooldownsDB.chars) do
		if c.owner == id then MultiCraftCooldownsDB.chars[key] = nil end
	end
	ns.Refresh()
end

local function link(id, secretKey, sender)
	local old = MultiCraftCooldownsDB.partners[id]
	MultiCraftCooldownsDB.partners[id] = { secret = secretKey, chars = old and old.chars or {}, lastChar = sender }
	sender = bare(sender)
	MultiCraftCooldownsDB.partners[id].lastChar = sender
	MultiCraftCooldownsDB.partners[id].chars[sender] = true
	online[id] = sender
	ns.Print(L.paired:format(sender))
	if ns.RefreshOptions then ns.RefreshOptions() end
end

StaticPopupDialogs.MULTICRAFT_PAIR = {
	text = "%s",
	button1 = ACCEPT or "Accept",
	button2 = DECLINE or "Decline",
	OnAccept = function(_, data)
		link(data.id, data.secret, data.sender)
		send("PA|" .. MultiCraftCooldownsDB.accountID .. "|" .. data.secret, "WHISPER", data.sender)
		sendAll(data.id, data.sender)
	end,
	timeout = 60, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

local function onMessage(text, channel, sender)
	if not MultiCraftCooldownsDB.opt.sync then return end
	local kind, id, rest = text:match("^(%u+)|([^|]+)|?(.*)$")
	if not kind then return end
	if id == MultiCraftCooldownsDB.accountID then
		if channel == "GUILD" and kind == "W" then echoName = bare(sender) end
		return
	end
	stats.received, stats.lastFrom = stats.received + 1, sender

	if channel == "GUILD" then
		if kind == "W" and MultiCraftCooldownsDB.partners[id] then whisper("H", id, sender) end
		return
	end
	if channel ~= "WHISPER" then return end

	if kind == "PR" then
		if rest == "" or ns.InCombat() then return end
		StaticPopup_Show("MULTICRAFT_PAIR", L.pairAsk:format(sender), nil, { id = id, secret = rest, sender = sender })
		return
	elseif kind == "PA" then
		-- matched by the secret, not by how the name was typed
		if requests[rest] then
			requests[rest] = nil
			link(id, rest, sender)
			sendAll(id, sender)
		end
		return
	end

	local partner = MultiCraftCooldownsDB.partners[id]
	local auth, body = rest:match("^([^|]*)|?(.*)$")
	if not partner or auth ~= token(partner.secret, sender) then
		stats.rejected = stats.rejected + 1
		return
	end

	local wasOnline = online[id] == sender
	sender = bare(sender)
	wasOnline = wasOnline or online[id] == sender
	online[id] = sender
	if not wasOnline then changedOnline() end
	partner.lastChar = sender
	partner.chars[sender] = true
	probing[canon(sender)] = nil

	if kind == "H" then -- hello: answer and send our data
		whisper("A", id, sender)
		sendAll(id, sender)
		if not wasOnline then say(3, L.online:format(sender)) end
	elseif kind == "A" then -- answer to our hello
		sendAll(id, sender)
		if not wasOnline then say(3, L.online:format(sender)) end
	elseif kind == "D" then
		local n, i, total, chunk = body:match("^(%d+)|(%d+)|(%d+)|(.*)$")
		i, total = tonumber(i), tonumber(total)
		if not i or total > 100 then return end
		local k = sender .. "/" .. n
		incoming[k] = incoming[k] or {}
		incoming[k][i] = chunk
		for j = 1, total do
			if not incoming[k][j] then return end
		end
		local data = table.concat(incoming[k])
		incoming[k] = nil
		local updated, name = apply(data, id)
		if updated then
			say(3, L.gotChar:format(name))
			ns.Refresh()
			ns.Check()
		end
	elseif kind == "E" then -- end of a full transfer
		partner.lastSync = ns.now()
		say(synced[id] and 3 or 2, L.synced:format(sender))
		synced[id] = true
		if ns.RefreshOptions then ns.RefreshOptions() end
	elseif kind == "B" then
		online[id] = nil
		changedOnline()
	end
end

local notFound
local function hideNotFound(_, _, msg)
	if ns.secret(msg) then return false end
	if not notFound then
		notFound = "^" .. ERR_CHAT_PLAYER_NOT_FOUND_S:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0"):gsub("%%s", "(.+)") .. "$"
	end
	local name = msg:match(notFound)
	if not name then return false end
	name = canon(name)
	for id, target in pairs(online) do
		if canon(target) == name then online[id] = nil changedOnline() end
	end
	local t = probing[name]
	return t ~= nil and GetTime() - t < 15
end

function ns.InitSync()
	C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
	ns.frame:RegisterEvent("CHAT_MSG_ADDON")
	ns.frame:RegisterEvent("PLAYER_LOGOUT")
	local addFilter = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
	if addFilter then addFilter("CHAT_MSG_SYSTEM", hideNotFound) end

	C_Timer.After(8, function()
		ns.syncReady = true
		discover(true)
		C_Timer.After(15, function()
			if MultiCraftCooldownsDB.opt.sync and next(MultiCraftCooldownsDB.partners) then
				local id, target = next(online)
				say(1, id and L.online:format(target) or L.noneOnline)
			end
		end)
	end)
	C_Timer.NewTicker(120, function()
		if not next(online) then discover(false) end
	end)
end

function ns.events.CHAT_MSG_ADDON(prefix, text, channel, sender)
	if ns.secret(prefix) or prefix ~= PREFIX or ns.secret(text) or ns.secret(sender) then return end
	onMessage(text, channel, sender)
end

function ns.events.PLAYER_LOGOUT()
	if not MultiCraftCooldownsDB.opt.sync then return end
	for id, target in pairs(online) do
		local partner = MultiCraftCooldownsDB.partners[id]
		if partner then
			C_ChatInfo.SendAddonMessage(PREFIX, "B|" .. MultiCraftCooldownsDB.accountID .. "|" .. token(partner.secret, me()) .. "|", "WHISPER", target)
		end
	end
end
