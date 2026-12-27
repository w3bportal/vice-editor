-- Copyright (c) 2026 Vice Republic. MIT License: see LICENSE.
-- While somebody is in the editor their character stands where it was, and nothing can hit it. So nobody gets in to get out of something:
-- not in a fight or just after one, not with stars, not down, not in cuffs, not in a car.
local CALM = 30 -- seconds since the last hit, given or taken

local fought, editing = {}, {}

on("impact", function(from, hit)
	local t = now()
	local other = type(hit) == "table" and type(hit.target) == "table" and hit.target.player
	if other and editing[other] then
		return false -- nothing hits them; their launcher sees to it too
	elseif other then
		fought[from], fought[other] = t, t
	end
end)

local function why_not(id: number): string?
	local p = player(id)
	if not p then
		return "You are not in the city yet."
	elseif type(p.car) == "table" then
		return "Get out of the car first."
	elseif type(is_down) == "function" and is_down(id) then
		return "Not while you are down."
	elseif type(wanted) == "table" and (wanted.get(id) or 0) > 0 then
		return "Not while the police want you."
	elseif fought[id] and now() - fought[id] < CALM then
		return "Not in a fight. Try again in a moment."
	end
	local ok, held = pcall(call, "xel_core", "held", id)
	if ok and type(held) == "string" then
		return if held == "cuffed" then "Not in handcuffs." elseif held == "down" then "Not while you are down." else "Not in a fight. Try again in a moment."
	end
	local there, x, why = pcall(call, "xel_core", "getPlayer", id)
	if there and x == nil and why == "xel_core is not running" then
		return nil -- a server without XEL: `player` above is all there is to ask
	elseif not (there and type(x) == "table") then
		return "You are not in the city yet."
	end
	return nil
end

net.limit("vice-editor:open", 5, 5000)
net.on("vice-editor:open", function(id)
	local why = why_not(id)
	-- Only the newer servers have this one: others don't see them stand there then.
	if not why and type(set_spectator) == "function" and set_spectator(id, true) ~= true then
		why = "Not while somebody watches you play."
	end
	editing[id] = why == nil or nil
	net.emit(id, "vice-editor:may", why == nil, why)
end)
net.limit("vice-editor:close", 5, 5000)
local function out(id: number)
	if editing[id] then
		editing[id] = nil
		if type(set_spectator) == "function" then
			set_spectator(id, false)
		end
	end
end
net.on("vice-editor:close", out)
on("player_left", function(p)
	editing[p.id], fought[p.id] = nil, nil
end)
provide("is_editing", function(id)
	return editing[id] == true
end)
