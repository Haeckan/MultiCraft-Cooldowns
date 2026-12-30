local _, ns = ...
local L = ns.L

local CUT = 0.05 -- auction house cut
local cache, cacheAt = {}, 0

-- Price of one item in copper from Auctionator (its latest scan data), nil if unknown.
function ns.Price(itemID)
	local api = Auctionator and Auctionator.API and Auctionator.API.v1
	if not (api and api.GetAuctionPriceByItemID) then return nil end
	if GetTime() - cacheAt > 20 then wipe(cache) cacheAt = GetTime() end
	local p = cache[itemID]
	if p == nil then
		local ok, v = pcall(api.GetAuctionPriceByItemID, "MultiCraftCooldowns", itemID)
		p = (ok and type(v) == "number" and v > 0) and v or false
		cache[itemID] = p
	end
	return p or nil
end

function ns.HasAuctionator()
	return Auctionator ~= nil and Auctionator.API ~= nil and Auctionator.API.v1 ~= nil
end

-- Profit of one craft after the auction cut and the reagents, all in copper.
-- Returns nil and the item ID of the first missing price.
function ns.RecipeProfit(recipe)
	local out = ns.Price(recipe.out)
	if not out then return nil, recipe.out end
	local sell = math.floor(out * (recipe.count or 1) * (1 - CUT))
	local cost = 0
	for _, r in ipairs(recipe.reagents) do
		local p = ns.Price(r[1])
		if not p then return nil, r[1] end
		cost = cost + p * r[2]
	end
	return sell - cost, sell, cost
end

-- Best recipe of an entry by profit per hour of its cooldown (the shared transmute timer
-- is blocked for the length of the recipe that was cast).
function ns.EntryProfit(cd)
	local best, missing
	local function try(id, recipe, dur)
		local profit, sell, cost = ns.RecipeProfit(recipe)
		if not profit then
			missing = missing or sell
			return
		end
		local hours = dur / 3600
		local per = profit / hours
		if not best or per > best.perHour then
			best = { id = id, profit = profit, sell = sell, cost = cost, hours = hours, perHour = per, recipe = recipe }
		end
	end
	if cd.item and ns.ITEMS[cd.item] and ns.ITEMS[cd.item].recipe then
		try(nil, ns.ITEMS[cd.item].recipe, ns.ITEMS[cd.item].dur)
	end
	for id in pairs(cd.spells) do
		local info = ns.SPELLS[id]
		if info and info.recipe then try(id, info.recipe, info.dur) end
	end
	return best, missing
end

-- Value of everything that is ready now (best recipe each, losses count as zero).
function ns.ReadyValue()
	if not MultiCraftCooldownsDB.opt.profit then return nil end
	local sum, any = 0, false
	for _, e in ipairs(ns.List()) do
		if e.remaining == 0 then
			local best = ns.EntryProfit(e.cd)
			if best then
				any = true
				sum = sum + math.max(best.profit, 0)
			end
		end
	end
	return any and sum or nil
end

function ns.Money(copper, plain)
	local g = copper / 10000
	local text = math.abs(g) >= 100 and string.format("%.0fg", g) or string.format("%.1fg", g)
	if plain then return text end
	if copper < 0 then return "|cffff5555" .. text .. "|r" end
	return "|cff55ff55+" .. text .. "|r"
end

function ns.PerHour(copper, plain)
	local g = copper / 10000
	local text = string.format("%.2fg/h", g)
	if plain then return text end
	if copper < 0 then return "|cffff5555" .. text .. "|r" end
	return "|cffaaffaa" .. text .. "|r"
end

-- Short text for a list row.
function ns.ProfitText(cd)
	if not MultiCraftCooldownsDB.opt.profit then return "" end
	local best = ns.EntryProfit(cd)
	if not best then return "|cff888888-|r" end
	return ns.Money(best.profit) .. " |cff999999(|r" .. ns.PerHour(best.perHour) .. "|cff999999)|r"
end

function ns.ProfitTooltip(tip, cd)
	if not MultiCraftCooldownsDB.opt.profit then return end
	if not ns.HasAuctionator() then
		tip:AddLine(L.noAuctionator, 0.8, 0.5, 0.2)
		return
	end
	local best, missing = ns.EntryProfit(cd)
	if not best then
		tip:AddLine(L.noPrice:format(missing and (C_Item.GetItemNameByID(missing) or missing) or "?"), 0.8, 0.5, 0.2)
		return
	end
	tip:AddLine(" ")
	if best.id then tip:AddLine(C_Spell.GetSpellName(best.id) or "", 1, 0.82, 0) end
	tip:AddLine(L.pSell .. ": " .. ns.Money(best.sell, true), 1, 1, 1)
	tip:AddLine(L.pCost .. ": " .. ns.Money(best.cost, true), 1, 1, 1)
	tip:AddLine(L.pNet .. ": " .. ns.Money(best.profit), 1, 1, 1)
	tip:AddLine(L.pPerHour .. ": " .. ns.PerHour(best.perHour) .. string.format("  (%.0f h)", best.hours), 1, 1, 1)
end

function ns.PriceReport()
	if not ns.HasAuctionator() then
		ns.Print(L.noAuctionator)
		return
	end
	local list = {}
	local function add(name, recipe, dur)
		local profit, sell = ns.RecipeProfit(recipe)
		list[#list + 1] = { name = name, profit = profit, per = profit and profit / (dur / 3600), missing = sell }
	end
	for id, info in pairs(ns.SPELLS) do
		if info.recipe then add(C_Spell.GetSpellName(id) or id, info.recipe, info.dur) end
	end
	for itemID, item in pairs(ns.ITEMS) do
		if item.recipe then add(C_Item.GetItemNameByID(itemID) or itemID, item.recipe, item.dur) end
	end
	table.sort(list, function(a, b) return (a.per or -1e12) > (b.per or -1e12) end)
	for _, r in ipairs(list) do
		ns.Print(tostring(r.name) .. ": " .. (r.profit and (ns.Money(r.profit, true) .. "  " .. ns.PerHour(r.per, true))
			or L.noPrice:format(r.missing and (C_Item.GetItemNameByID(r.missing) or r.missing) or "?")))
	end
end
