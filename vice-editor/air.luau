-- Copyright (c) 2026 Vice Republic. MIT License: see LICENSE.
-- What hangs in the air of a clip, as plain sums: smoke of several kinds, fog, and the beams of lights. The page draws it (ui/air.js), at its
-- place in the world and as it is at that moment of the clip, so a film has it too. No part of the game is asked here.
-- A smoke: a thing of the scene (scene.luau) with kind = "air" and {air, amount, wide, high, hue, strength, bright, wind}.
Air = {}

local clamp = Look.clamp

-- low: it stays near the ground; life: seconds a puff lives; size: metres of a new puff; thin: how much one covers; glow: it shines by itself.
Air.KINDS = {
	{ id = "smoke", name = "Smoke", help = "Grey smoke that rises, as from a chimney or a fire that went out.", amount = 50, wide = 1.5, high = 7, bright = 55, wind = 20, life = 6, size = 0.7, thin = 0.34 },
	{ id = "black", name = "Black Smoke", help = "Thick and dark, as from a burning car.", amount = 75, wide = 2.5, high = 13, bright = 8, wind = 25, life = 7, size = 1.2, thin = 0.5 },
	{ id = "colour", name = "Colour Smoke", help = "A smoke bomb. Choose its colour below.", amount = 70, wide = 2.5, high = 4, bright = 85, wind = 30, hue = 330, strength = 85, life = 5, size = 0.7, thin = 0.5 },
	{ id = "stage", name = "Stage Smoke", help = "Rolls over the ground, as from a smoke machine.", amount = 60, wide = 5, high = 0.8, bright = 85, wind = 10, life = 8, size = 1.3, thin = 0.26, low = true },
	{ id = "ground", name = "Ground Fog", help = "A wide patch of fog that lies on the street.", amount = 60, wide = 16, high = 1.2, bright = 80, wind = 10, life = 16, size = 4.5, thin = 0.2, low = true },
	{ id = "steam", name = "Steam", help = "White and quick, as from a drain in the street.", amount = 45, wide = 0.8, high = 3, bright = 95, wind = 15, life = 2.6, size = 0.4, thin = 0.26 },
	{ id = "tyre", name = "Tyre Smoke", help = "Low and white. With Movement on With Target it trails behind a car.", amount = 70, wide = 2.2, high = 1.2, bright = 90, wind = 5, life = 3.2, size = 0.6, thin = 0.34, low = true },
	{ id = "dust", name = "Dust", help = "Brown dust that hangs over the ground.", amount = 45, wide = 5, high = 1.6, bright = 60, wind = 35, hue = 34, strength = 45, life = 7, size = 1.6, thin = 0.2, low = true },
}
Air.MOST = 12 -- in one clip
Air.PATH = 10 -- places of one that moves, back to where it was when its oldest puff was made
Air.PEOPLE = 10 -- who can stand in front of it
local FIELDS = { "amount", "wide", "high", "bright", "wind", "hue", "strength" }

function Air.about(x)
	return Air.KINDS[x.air] or Air.KINDS[1]
end
function Air.become(x, i: number) -- another kind, as that one usually is
	local k = Air.KINDS[i]
	x.air, x.name = i, k.name
	for _, id in FIELDS do
		x[id] = k[id] or 0
	end
	return x
end
function Air.fit(x) -- from the disk
	x.air = if type(x.air) == "number" and Air.KINDS[x.air] then x.air else 1
	for _, id in FIELDS do
		if type(x[id]) ~= "number" then
			x[id] = Air.about(x)[id] or 0
		end
	end
end

local function two(v: number): number
	return math.floor(v * 100 + 0.5) / 100
end
local function shade(hue: number, strength: number, bright: number) -- 0 to 1 each
	local c = Studio.rgb(hue, strength)
	return { two(c[1] / 255 * bright / 100), two(c[2] / 255 * bright / 100), two(c[3] / 255 * bright / 100) }
end

-- What the page is told of one: `place(t)` says where it is at `t`; `moves`: it isn't always there.
function Air.puffs(x, n: number, t: number, place, moves: boolean, from: number?, till: number?)
	local k = Air.about(x)
	local at = place(t)
	if not at then
		return nil
	end
	local path = { two(at.x), two(at.y), two(at.z) }
	if moves then
		for i = 1, Air.PATH - 1 do
			local p = place(math.max(0, t - k.life * 1000 * i / (Air.PATH - 1))) or at
			table.insert(path, two(p.x))
			table.insert(path, two(p.y))
			table.insert(path, two(p.z))
		end
	end
	local h = math.rad(x.rz or 0)
	return {
		n = n, at = path, amount = x.amount / 100, wide = x.wide, high = x.high, rgb = shade(x.hue, x.strength, x.bright), life = k.life, size = k.size, thin = k.thin, low = k.low == true,
		wx = two(-math.sin(h) * x.wind / 25), wy = two(math.cos(h) * x.wind / 25), from = from and from / 1000, till = till and till / 1000,
	}
end

-- The smoke of the timeline (Layers.KINDS "smoke") as one of the above. `a.power` is how much of it there is.
function Air.act(a)
	local x = Air.become({}, 1)
	local rgb = Layers.RGB[a.colour or 1]
	x.amount, x.wide, x.high = clamp(a.power, 5, 100), 1 + a.power / 40, 3 + a.power / 12
	return x, if (a.colour or 1) > 1 then { two(rgb[1] / 300), two(rgb[2] / 300), two(rgb[3] / 300) } else nil
end

---------------------------------------------------------------------------
-- Beams: a light that shines one way
---------------------------------------------------------------------------

-- The game only has lights that shine all around. One of those a little in front of a surface lights a round spot on it: as far off as makes
-- the spot as wide as the beam is there. `far`: how far away that surface is; the answer: how far along the beam it goes, its reach, its power.
function Air.pool(far: number, width: number, power: number): (number, number, number)
	local r = math.max(0.25, far * math.tan(math.rad(clamp(width, 2, 120) / 2)))
	local off = clamp(r * 0.6, 0.3, far * 0.7)
	return far - off, clamp(math.sqrt(r * r + off * off), 0.4, 50), power * clamp(off * off, 0.15, 6)
end

-- From `a` through `b`: the way, and how far.
function Air.way(a, b): (number, number, number, number)
	local x, y, z = b.x - a.x, b.y - a.y, b.z - a.z
	local far = math.sqrt(x * x + y * y + z * z)
	if far < 0.05 then
		return 0, 0, -1, 0
	end
	return x / far, y / far, z / far, far
end

-- A car's fog lights: {id, x, y, z, range, intensity, colour}. `p`: its driver or its middle, `kind` 2 white, 3 yellow.
Air.FOG_LIGHTS = { "Off", "White", "Yellow" }
Air.LAMPS = { { 255, 250, 235 }, { 255, 196, 60 } }
function Air.car(id: string, p, kind: number)
	local h = math.rad(p.heading or 0)
	local ax, ay, out = -math.sin(h), math.cos(h), {}
	local function put(n: number, ahead: number, side: number, up: number, range: number, power: number)
		table.insert(out, { id = `{id}_{n}`, x = p.x + ax * ahead + ay * side, y = p.y + ay * ahead - ax * side, z = p.z + up, colour = Air.LAMPS[kind - 1], range = range, intensity = power })
	end
	put(1, 2.55, 0.68, -0.25, 1.2, 60)
	put(2, 2.55, -0.68, -0.25, 1.2, 60)
	put(3, 4.6, 0.9, 0.1, 4.2, 130)
	put(4, 4.6, -0.9, 0.1, 4.2, 130)
	put(5, 8.2, 0, 0.5, 6.5, 160)
	return out
end

---------------------------------------------------------------------------
-- What is in front of it: how far one sees at places all over the picture
---------------------------------------------------------------------------

-- Places are asked a few a frame, spread over the picture first. `box`: {u1, v1, u2, v2}, the part of the picture with smoke in it.
function Air.order(cols: number, rows: number)
	local out, all = {}, cols * rows
	local step = 0
	for s = math.floor(all * 0.381), all do -- a step without a common part, so that every place has its turn
		local a, b = s, all
		while b > 0 do
			a, b = b, a % b
		end
		if a == 1 then
			step = s
			break
		end
	end
	for i = 0, all - 1 do
		out[i + 1] = i * step % all
	end
	return out
end
function Air.inside(n: number, cols: number, rows: number, box): boolean
	local u, v = (n % cols + 0.5) / cols, (n // cols + 0.5) / rows
	return u >= box[1] - 1 / cols and u <= box[3] + 1 / cols and v >= box[2] - 1 / rows and v <= box[4] + 1 / rows
end

-- Where a place is in the picture of `cam`: across, down (0 to 1) and how far ahead.
function Air.seen(cam, x: number, y: number, z: number, wide: number): (number, number, number)
	local ax, ay, az = Look.ahead(cam.pitch, cam.heading)
	local h, half = math.rad(cam.heading), math.tan(math.rad(cam.fov / 2))
	local rx, ry = math.cos(h), math.sin(h)
	local ux, uy, uz = ry * az, -rx * az, rx * ay - ry * ax
	local dx, dy, dz = x - cam.x, y - cam.y, z - cam.z
	local far = dx * ax + dy * ay + dz * az
	local d = math.max(far, 0.05) * half
	return 0.5 + (dx * rx + dy * ry) / (d * wide) / 2, 0.5 - (dx * ux + dy * uy + dz * uz) / d / 2, far
end
-- The part of the picture a smoke can be in; nil when it is behind the camera.
function Air.box(cam, p, wide: number)
	local r = p.wide + p.size * 2 + math.sqrt(p.wx * p.wx + p.wy * p.wy) * p.life
	local u1, v1, u2, v2, any = 9, 9, -9, -9, false
	for i = 1, #p.at, 3 do
		local x, y, z = p.at[i], p.at[i + 1], p.at[i + 2]
		local dx, dy, dz = x - cam.x, y - cam.y, z - cam.z
		if dx * dx + dy * dy + dz * dz < (r + p.high) ^ 2 then
			return { 0, 0, 1, 1 } -- the camera is in it, or nearly
		end
		for _, up in { -p.size, p.high + p.size } do
			local u, v, far = Air.seen(cam, x, y, z + up, wide)
			if far > 0.3 then
				local s = r / (far * math.tan(math.rad(cam.fov / 2))) / 2
				u1, v1, u2, v2, any = math.min(u1, u - s / wide), math.min(v1, v - s), math.max(u2, u + s / wide), math.max(v2, v + s), true
			end
		end
	end
	if not any or u2 < 0 or v2 < 0 or u1 > 1 or v1 > 1 then
		return nil
	end
	return { math.max(0, u1), math.max(0, v1), math.min(1, u2), math.min(1, v2) }
end
function Air.join(a, b)
	if not (a and b) then
		return a or b
	end
	return { math.min(a[1], b[1]), math.min(a[2], b[2]), math.max(a[3], b[3]), math.max(a[4], b[4]) }
end
