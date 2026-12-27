-- Copyright (c) 2026 Vice Republic. MIT License: see LICENSE.
-- What people of a scene have on. Someone made here, `x.sex` and `x.wears` ({part = hash}, as xel_character keeps a look), is dressed
-- piece by piece from the lists in looks.luau. The game's own people have whole outfits instead (scene.luau).
Wear = {}

Wear.PARTS = {
	{ "top", "Top" }, { "jacket", "Jacket" }, { "dress", "One-Piece" }, { "legs", "Pants" }, { "shoes", "Shoes" }, { "gloves", "Gloves" }, { "hat", "Hat" },
	{ "glasses", "Glasses" }, { "mask", "Mask" }, { "neck", "Necklace" }, { "piercing", "Piercing" }, { "watch", "Watch" }, { "bracelet", "Bracelet" }, { "ring", "Ring" },
	{ "nails", "Nails" }, { "face", "Face" }, { "skin", "Skin" }, { "hair", "Hair" }, { "haircolor", "Hair Colour" }, { "brows", "Eyebrows" }, { "browscolor", "Eyebrow Colour" },
	{ "beard", "Beard" }, { "beardcolor", "Beard Colour" }, { "lips", "Lipstick" }, { "liner", "Eyeliner" }, { "shadow", "Eye Shadow" }, { "blush", "Blush" },
	{ "weight", "Weight" }, { "muscle", "Muscles" }, { "tattooneck", "Neck Tattoo" }, { "tattoochest", "Chest Tattoo" }, { "tattooback", "Back Tattoo" },
	{ "tattooleft", "Left Arm Tattoo" }, { "tattooright", "Right Arm Tattoo" }, { "tattoohandl", "Left Hand Tattoo" }, { "tattoohandr", "Right Hand Tattoo" },
	{ "tattoolegl", "Left Leg Tattoo" }, { "tattoolegr", "Right Leg Tattoo" },
}

-- sex -> part -> the styles, each the hashes of its colours; and hash -> part, for what somebody already has on.
local styles, part_of = {}, {}
for sex, one in Looks do
	styles[sex], part_of[sex] = { face = {} }, {}
	for _, f in one.faces do
		table.insert(styles[sex].face, { f[1] })
		part_of[sex][f[1]] = "face"
	end
	for part, options in one.parts do
		local all = {}
		for _, option in options do
			local colours = {}
			for hash in (type(option) == "table" and option[1] or option):gmatch("%x+") do
				table.insert(colours, hash)
				part_of[sex][hash] = part_of[sex][hash] or part
			end
			table.insert(all, colours)
		end
		styles[sex][part] = all
	end
end

local function without(part: string): boolean -- it can be left out
	return Pieces.strip[part] == true or Pieces.optional(part)
end
local function at(x, part: string): (number, number) -- which style and which of its colours; 0: none
	local hash = x.wears[part]
	for i, colours in styles[x.sex][part] or {} do
		local c = hash and table.find(colours, hash)
		if c then
			return i, c
		end
	end
	return 0, 1
end
local function set(x, part: string, hash: string?)
	local look = table.clone(x.wears)
	look[part] = hash or if Pieces.strip[part] then Pieces.BARE else nil
	if part == "face" then
		look.skin = nil -- the one that goes with it
	elseif part == "top" or part == "legs" then
		look.dress = nil -- it would hide them
	end
	x.wears = Pieces.checked(x.sex, look, nil, part)
end

function Wear.has(sex: string, part: string): boolean
	return styles[sex][part] ~= nil and #styles[sex][part] > 0
end
function Wear.show(x, part: string): string
	local i = at(x, part)
	return if i == 0 then "None" else `{i} of {#styles[x.sex][part]}`
end
function Wear.step(x, part: string, way: number)
	local all, i = styles[x.sex][part], (at(x, part))
	local low = if without(part) then 0 else 1
	i += way
	i = if i > #all then low elseif i < low then #all else i
	set(x, part, if i > 0 then all[i][1] else nil)
end
function Wear.colours(x, part: string): (number, number) -- which, of how many
	local i, c = at(x, part)
	return c, if i > 0 then #styles[x.sex][part][i] else 1
end
function Wear.colour(x, part: string, way: number)
	local i, c = at(x, part)
	if i > 0 then
		local all = styles[x.sex][part][i]
		set(x, part, all[(c - 1 + way) % #all + 1])
	end
end

local function any(sex: string, part: string): string?
	local all = styles[sex][part]
	if not all or #all == 0 then
		return nil
	end
	local colours = all[math.random(#all)]
	return colours[math.random(#colours)]
end
function Wear.random(x, whole: boolean) -- `whole`: another person; else only other clothes
	local look = if whole then { face = any(x.sex, "face"), hair = any(x.sex, "hair"), haircolor = any(x.sex, "haircolor") } else table.clone(x.wears)
	for part, often in { top = 1, legs = 1, shoes = 1, jacket = 0.3, dress = if x.sex == "f" then 0.25 else 0, hat = 0.25, glasses = 0.3, watch = 0.4, neck = 0.25, gloves = 0, mask = 0 } do
		look[part] = if math.random() < often then any(x.sex, part) else nil
	end
	if whole and math.random() < 0.45 then
		look.beard = any(x.sex, "beard")
	end
	x.wears = Pieces.checked(x.sex, look)
end

-- The look of somebody made of `pieces`, as xel_character's `standing` gives them: the sex and the look, or nil for a body that isn't one of these.
function Wear.read(model, pieces): (string?, any)
	if type(model) ~= "string" or type(pieces) ~= "table" then
		return nil
	end
	for sex, one in Looks do
		if one.model:lower() == model:lower() then
			local look = {}
			for _, piece in pieces do
				local part = type(piece) == "string" and part_of[sex][piece:sub(1, 8)]
				if part and not look[part] then
					look[part] = piece:sub(1, 8)
				end
			end
			if not look.face then
				return nil
			end
			for part in Pieces.strip do
				look[part] = look[part] or Pieces.BARE
			end
			return sex, Pieces.checked(sex, look)
		end
	end
	return nil
end
function Wear.model(sex: string): string
	return Pieces.model(sex)
end
function Wear.pieces(x): { string }
	return Pieces.list(x.sex, x.wears)
end
function Wear.fit(x) -- from the disk
	if x.sex ~= nil then
		x.sex = if x.sex == "f" then "f" else "m"
		x.model, x.wears = Pieces.model(x.sex), Pieces.checked(x.sex, x.wears)
	end
end
