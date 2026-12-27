-- Copyright (c) 2026 Vice Republic. MIT License: see LICENSE.
-- The player's language for this resource (the words are vice-lang's and the page's own words/). Made by tools/lang/build.py, the same
-- in every resource: change it there. The scripts stay in English; what the game itself shows (map, notices) is put across here.
local function code(): string
	local ok, own = pcall(call, "vice-lang", "code")
	if ok and type(own) == "string" then
		return own
	end
	local there, now_ = pcall(function()
		return locale.get()
	end)
	local short = if there and type(now_) == "string" then now_:lower():match("^%a%a") else nil
	return if short == "es" or short == "fr" or short == "pt" then short else "en"
end
local function say(text)
	if type(text) ~= "string" then
		return text
	end
	local ok, own = pcall(call, "vice-lang", "say", text)
	return if ok and type(own) == "string" then own else text
end

local function pads(): string -- whose buttons the pages draw for a controller
	local ok, own = pcall(call, "vice-lang", "pads")
	return if ok and own == "playstation" then own else "xbox"
end

local shown = nil -- "keys" or "pad": what they chose in Settings > Show, else what they use; nil: nobody knows
do
	local ok, own = pcall(call, "vice-lang", "show")
	shown = if ok and (own == "keys" or own == "pad") then own else nil
end
-- Are a controller's buttons shown, not the keys? `used`: a controller was used last.
function VWPad(used): boolean
	return if shown then shown == "pad" else used == true
end

local asked = false
if type(RegisterNUICallback) == "function" then
	RegisterNUICallback("vw_lang", function(_, cb)
		asked = true
		cb({ code = code(), pads = pads(), show = shown })
	end)
end
local again = {} -- what is on the map, to be put there again in another language
provide("vw_lang", function(new, kind, show)
	shown = if show == "keys" or show == "pad" then show else nil
	if asked then
		SendNUIMessage({ vw_lang = new, vw_pads = kind, vw_show = shown })
	end
	for _, fn in again do
		fn()
	end
end)

if type(ui) == "table" and type(ui.notify) == "function" then
	local real = ui
	local own = {
		notify = function(text, ...)
			return real.notify(say(text), ...)
		end,
	}
	-- The game's own notices and prompt, where the launcher has them.
	if type(real.game_notice) == "function" then
		own.game_notice = function(kind, title, text, seconds, ...)
			if (kind == "toast" or kind == "card") and title ~= "" then
				pcall(call, "vice-tasks", "notice", seconds) -- the task list makes room for it
			end
			return real.game_notice(kind, say(title), say(text), seconds, ...)
		end
	end
	if type(real.game_row) == "function" then
		own.game_row = function(text, seconds, ...)
			pcall(call, "vice-tasks", "notice", seconds)
			return real.game_row(say(text), seconds, ...)
		end
	end
	if type(real.game_prompt) == "function" then
		own.game_prompt = function(text, ...)
			return real.game_prompt(say(text), ...)
		end
	end
	ui = setmetatable(own, { __index = real })
end
if type(bins) == "table" and type(bins.prompt) == "function" then
	local real = bins
	bins = setmetatable({
		prompt = function(look, ...)
			if type(look) == "table" and type(look.words) == "string" then
				look = table.clone(look)
				look.words = say(look.words)
			end
			return real.prompt(look, ...)
		end,
	}, { __index = real })
end
if type(world) == "table" and type(world.prompt) == "function" then
	local real = world
	world = setmetatable({
		prompt = function(name, look, ...)
			if type(look) == "table" and type(look.words) == "string" then
				look = table.clone(look)
				look.words = say(look.words)
				local stop = utf8.offset(look.words, 41) -- the game takes 60 bytes
				look.words = if stop then look.words:sub(1, stop - 1) else look.words
			end
			return real.prompt(name, look, ...)
		end,
	}, { __index = real })
end
if type(map) == "table" and type(map.marks) == "function" then
	local real = map
	local last = nil
	local function short(text) -- the map takes 32 letters
		local stop = if type(text) == "string" then utf8.offset(text, 33) else nil
		return if stop then text:sub(1, stop - 1) else text
	end
	local function put(list)
		local out = {}
		for i, mark in list do
			out[i] = mark
			if type(mark) == "table" and (mark.name or mark.label) then
				out[i] = table.clone(mark)
				out[i].name, out[i].label = short(say(mark.name)), short(say(mark.label))
			end
		end
		return real.marks(out)
	end
	map = setmetatable({
		marks = function(list, ...)
			if type(list) ~= "table" then
				last = nil
				return real.marks(list, ...)
			end
			local got = table.pack(put(list))
			last = list
			return table.unpack(got, 1, got.n)
		end,
	}, { __index = real })
	table.insert(again, function()
		if last then
			pcall(put, last)
		end
	end)
end
