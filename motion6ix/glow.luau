-- Copyright (c) 2026 Vice Republic. MIT License: see LICENSE.
-- Lights that stand in the scene as things: LED and neon tubes, poles, rings, bulbs, and the game's own lamps and signs. The game gets round
-- lights along them (they light the street, people and cars); the page draws the glowing tube itself (ui/air.js). Plain sums only.
-- A tube: a thing of the scene (scene.luau) with kind = "lamp" and {lamp, long, hue, strength, power, blink}. Any prop shines with `power` above 0.
Glow = {}

local clamp = Look.clamp

-- shape: "line" lies along its own right side, "pole" stands up, "ring" stands up too, "bulb" is a dot, "none" is not seen; model: a prop of the
-- game with a light at `up` (0 its foot, 1 its top) of it. rad: how thick the tube is.
Glow.KINDS = {
	{ name = "LED Tube", help = "A straight glowing tube, in any colour and length.", shape = "line", long = 1.5, hue = 200, strength = 75, power = 45, rad = 0.022 },
	{ name = "Neon Tube", help = "Thin and pink, for walls, bars and shop fronts.", shape = "line", long = 2, hue = 325, strength = 90, power = 40, rad = 0.012 },
	{ name = "LED Pole", help = "A tall glowing pole that stands on the ground.", shape = "pole", long = 2.5, hue = 265, strength = 85, power = 50, rad = 0.03 },
	{ name = "Neon Ring", help = "A glowing circle, good behind somebody.", shape = "ring", long = 2, hue = 325, strength = 90, power = 50, rad = 0.018 },
	{ name = "LED Strip", help = "Long and thin, for a kerb, a roof edge or under a car.", shape = "line", long = 5, hue = 120, strength = 90, power = 40, rad = 0.01 },
	{ name = "Light Bulb", help = "A small glowing ball that lights all around it.", shape = "bulb", long = 1, hue = 38, strength = 45, power = 45, rad = 0.05 },
	{ name = "Hidden Light", help = "Only its light is seen. Put it inside a car or a room.", shape = "none", long = 1, hue = 38, strength = 30, power = 45, rad = 0.05 },
	{ name = "LED Panel", help = "The game's own LED panel, as on a film set.", model = "60787f27208dde8f", up = 0.75, hue = 210, strength = 10, power = 55 },
	{ name = "LED Work Light", help = "The game's own LED work light.", model = "c841039b83474b85", up = 0.7, hue = 210, strength = 5, power = 50 },
	{ name = "Floodlight", help = "The game's own floodlight.", model = "bedf9ea39684da72", up = 0.9, hue = 45, strength = 15, power = 65 },
	{ name = "Street Light", help = "One of the game's street lights. For another one press Thing: group Lights.", model = "6ef495cae5017fd8", up = 0.93, hue = 35, strength = 45, power = 65 },
	{ name = "Floor Lamp", help = "The game's own floor lamp.", model = "f5da1b2eefb04c09", up = 0.85, hue = 35, strength = 45, power = 40 },
	{ name = "Neon Sign", help = "The game's OPEN sign. For another one press Thing.", model = "ad9c165073e31ee8", up = 0.5, hue = 350, strength = 85, power = 35 },
}
Glow.BLINKS = { "Steady", "Pulse", "Flicker", "Strobe", "Rainbow" }
Glow.MOST = 24 -- in one clip
Glow.POINTS = 72 -- round lights the game gets for all of them
Glow.BOX = { -0.05, -0.05, -0.05, 0.05, 0.05, 0.05 }
local FIELDS = { long = 1, hue = 0, strength = 0, power = 0, blink = 1 }

function Glow.about(x)
	return Glow.KINDS[x.lamp] or Glow.KINDS[1]
end
function Glow.become(x, i: number)
	local k = Glow.KINDS[i]
	x.name = k.name
	if k.model then
		x.up = k.up
	else
		x.lamp, x.model = i, ""
	end
	for id, v in FIELDS do
		x[id] = k[id] or v
	end
	return x
end
function Glow.fit(x) -- from the disk
	if x.kind == "lamp" and not (type(x.lamp) == "number" and Glow.KINDS[x.lamp] and not Glow.KINDS[x.lamp].model) then
		x.lamp = 1
	end
	for id, v in FIELDS do
		if type(x[id]) ~= "number" then
			x[id] = if x.kind == "lamp" then Glow.about(x)[id] or v else v
		end
	end
	x.up = if type(x.up) == "number" then x.up else 0.85
end

local function rnd(n: number): number
	return math.sin(n * 12.9898 + 4.1414) * 43758.5453 % 1
end
-- How bright it is (0 to 1) and its hue, `s` seconds in: the same moment always gives the same.
function Glow.now(x, s: number): (number, number)
	local n = x.n
	if type(n) ~= "number" then
		n = 1
	end
	if x.blink == 2 then
		return 0.6 + 0.4 * math.sin(s * 2.6 + n), x.hue
	elseif x.blink == 3 then -- a tube that is going: mostly on, with short gaps
		local slot = math.floor(s * 14)
		local calm = rnd(math.floor(s * 0.8) + n * 31) < 0.45
		return if calm then 1 elseif rnd(slot + n * 57) < 0.4 then 0.12 else 0.9, x.hue
	elseif x.blink == 4 then
		return if s * 6 % 1 < 0.35 then 1 else 0, x.hue
	elseif x.blink == 5 then
		return 1, (x.hue + s * 70 + n * 40) % 360
	end
	return 1, x.hue
end

-- Its own right, ahead and up, as the game turns a thing: lean, tilt, turn.
function Glow.axes(rx: number, ry: number, rz: number)
	local a, b, c = math.rad(rx), math.rad(ry), math.rad(rz)
	local sa, ca, sb, cb, sc, cc = math.sin(a), math.cos(a), math.sin(b), math.cos(b), math.sin(c), math.cos(c)
	local function turn(x, y, z)
		return { x * cc - y * sc, x * sc + y * cc, z }
	end
	return turn(cb, sa * sb, -ca * sb), turn(0, ca, sa), turn(sb, -sa * cb, ca * cb)
end

local function two(v: number): number
	return math.floor(v * 1000 + 0.5) / 1000
end
-- What the game and the page get of one at (px, py, pz): `points` {id, x, y, z, colour, range, intensity} and `bars` are added to. `size`: a prop's own size
-- {left, back, bottom, right, front, top}.
function Glow.put(x, px: number, py: number, pz: number, rx: number, ry: number, rz: number, s: number, size, points, bars)
	local much, hue = Glow.now(x, s)
	if (x.power or 0) <= 0 or much <= 0 then
		return
	end
	local rgb = Studio.rgb(hue, x.strength)
	local right, out_, up = Glow.axes(rx, ry, rz)
	local power = Studio.power(x.power) * much
	local function point(n: number, all: number, a: number, b: number, c: number) -- so far to its right, ahead and up
		if #points < Glow.POINTS then
			table.insert(points, {
				id = `glow{x.n}_{n}`, x = px + right[1] * a + out_[1] * b + up[1] * c, y = py + right[2] * a + out_[2] * b + up[2] * c, z = pz + right[3] * a + out_[3] * b + up[3] * c,
				colour = rgb, range = clamp(3 + x.power * 0.12, 1, 50), intensity = clamp(power / math.sqrt(all), 0.1, 5000), scene = true,
			})
		end
	end
	if x.kind ~= "lamp" then
		size = size or { 0, 0, 0, 0, 0, 1 }
		return point(1, 1, (size[1] + size[4]) / 2, size[5] + 0.15, size[3] + (size[6] - size[3]) * (x.up or 0.85))
	end
	local k, long = Glow.about(x), x.long
	local function bar(list)
		for i, v in list do
			list[i] = two(v)
		end
		for _, v in { k.rad, rgb[1] / 255, rgb[2] / 255, rgb[3] / 255, two(much * (0.45 + 0.55 * x.power / 100)) } do
			table.insert(list, two(v))
		end
		table.insert(bars, list)
	end
	if k.shape == "line" or k.shape == "pole" then
		local way, from = if k.shape == "pole" then up else right, if k.shape == "pole" then 0 else -long / 2
		bar({ px + way[1] * from, py + way[2] * from, pz + way[3] * from, px + way[1] * (from + long), py + way[2] * (from + long), pz + way[3] * (from + long) })
		local n = math.clamp(math.ceil(long / 1.5), 1, 5)
		for i = 1, n do
			local at = from + long * (i - 0.5) / n
			point(i, n, if k.shape == "pole" then 0 else at, 0.08, if k.shape == "pole" then at else 0.08)
		end
	elseif k.shape == "ring" then
		local r = long / 2
		bar({ px + up[1] * r, py + up[2] * r, pz + up[3] * r, right[1] * r, right[2] * r, right[3] * r, up[1] * r, up[2] * r, up[3] * r }) -- its middle, and two ways to its edge
		point(1, 1, 0, 0.25, r)
	else
		if k.shape == "bulb" then
			bar({ px, py, pz, px, py, pz + 0.001 })
		end
		point(1, 1, 0, 0, 0)
	end
end
-- For Air.box: where on the picture it can be.
function Glow.hull(b)
	local at = if #b == 14 then { b[1] - b[4] - b[7], b[2] - b[5] - b[8], b[3] - b[6] - b[9], b[1] + b[4] + b[7], b[2] + b[5] + b[8], b[3] + b[6] + b[9] } else table.move(b, 1, 6, 1, {})
	return { at = at, wide = 0.6, high = 0.6, size = 0.3, wx = 0, wy = 0, life = 0 }
end
