-- Copyright (c) 2026 Vice Republic. MIT License: see LICENSE.
-- The editor's photo studio, as plain sums: the picture's settings, our seventeen filters, five lights, and what cars and people
-- show other than they were recorded. No part of the game is asked here. Settings go from -100 to 100 or from 0 to 100.
Studio = {}

-- 1 is none; the launcher knows the others by their number less one.
Studio.STYLES = {
	"None", "Silver", "Moonlight", "Low Key", "Ocean", "Golden Coast", "Euphoria", "Vinyl", "Pixel Art", "Washed Out", "Rewind",
	"Found Footage", "Nostalgia", "Next-Gen", "Cartoon", "Coral", "Harmony", "Night Vision",
}
Studio.PICTURE = { exposure = 0, contrast = 0, highlights = 0, shadows = 0, saturation = 0, warmth = 0, hue = 0, gamma = 0, sharp = 0, bloom = 0, flare = 0, fringe = 0 }
Studio.FILTER = { style = 1, style_power = 100, isolate = 0, iso_hue = 0, iso_width = 25 }
-- God rays (launcher 1.0.75): from the sun, from where the dot was (`ray_sky`: that way, however far), or from one of the five lights.
Studio.RAYS = { rays = 0, ray_from = 1, ray_long = 60, ray_x = 0, ray_y = 0, ray_z = 0, ray_sky = 0 }
Studio.LIGHTS = 5
Studio.TYPES = { "Spot", "Flood", "Softbox", "Beam" }
-- What can be other than recorded; 1 is as it was.
Studio.WEAR = {
	show = { "Everything", "Hide Person", "Hide Car", "Hide Both" },
	head = { "As Recorded", "Off", "On", "High Beams" },
	brake = { "As Recorded", "Off", "On" },
	fog = { "Off", "White", "Yellow" },
	doors = { "As Recorded", "All Closed", "Driver's Door", "Passenger's Door", "Both Front Doors", "All Four Doors", "Hood", "Boot", "Everything Open" },
	signal = { "As Recorded", "Off", "Left", "Right", "Hazard" },
	siren = { "As Recorded", "Off", "On" },
}
-- Which are open, a bit each: driver, behind them, passenger, behind them, hood, boot.
Studio.DOORS = { 0, 0, 1, 4, 5, 15, 16, 32, 63 }
local HUES = { { 0, "Red" }, { 28, "Orange" }, { 55, "Yellow" }, { 85, "Lime" }, { 120, "Green" }, { 172, "Turquoise" }, { 200, "Sky Blue" }, { 230, "Blue" }, { 270, "Purple" }, { 305, "Magenta" }, { 335, "Pink" }, { 360, "Red" } }

local clamp = Look.clamp

function Studio.fit(c) -- a clip of before
	for _, list in { Studio.PICTURE, Studio.FILTER, Studio.RAYS } do
		for id, v in list do
			if type(c.fx[id]) ~= "number" then
				c.fx[id] = v
			end
		end
	end
	if type(c.studio) ~= "table" then
		c.studio = {}
	end
	for i = 1, Studio.LIGHTS do
		if type(c.studio[i]) ~= "table" then
			c.studio[i] = { on = false, kind = 1, power = 40, size = 8, hue = 40, strength = 0, who = 1 }
		end
		local l = c.studio[i]
		l.width, l.glow = l.width or 30, l.glow or 40
	end
	if type(c.wear) ~= "table" then
		c.wear = {}
	end
	return c
end

function Studio.sun(hour: number): (number, number, number) -- which way it is: up in the east at six, highest a little to the south, down in the west
	local a = math.rad((hour - 6) * 15)
	local up = math.sin(a)
	return math.cos(a), -up * 0.42, up * 0.9
end
-- One source of god rays for the launcher: how strong and how long (0 to 1) and where on the picture; nil when it is behind the camera. `lamp`: so many
-- metres around it shine too, as in fog.
function Studio.ray_from(much: number, long: number, cam, wide: number, x: number, y: number, z: number, sky: boolean, lamp: number?)
	if sky then
		x, y, z = cam.x + x * 1000, cam.y + y * 1000, cam.z + z * 1000
	end
	local u, v, far = Air.seen(cam, x, y, z, wide)
	if not u or far <= 0 then
		return nil
	end
	if (cam.roll or 0) ~= 0 then -- a camera held askew
		local r, a, b = math.rad(cam.roll), (u - 0.5) * wide, 0.5 - v
		u, v = 0.5 + (a * math.cos(r) - b * math.sin(r)) / wide, 0.5 - (b * math.cos(r) + a * math.sin(r))
	end
	local out_ = math.max(0, math.abs(u - 0.5) - 0.5, math.abs(v - 0.5) - 0.5) -- so far outside the picture
	much *= clamp(1 - out_ / (if lamp then 0.5 else 1.2), 0, 1)
	if much < 0.004 then
		return nil
	end
	return { much = much, long = long, x = u, y = v, size = if lamp then clamp(lamp / (math.max(far, 0.5) * math.tan(math.rad(cam.fov / 2))) / 2, 0.03, 0.5) else nil, low = if lamp then 1 else nil }
end

function Studio.look(f, all: boolean?) -- what the launcher is told; nil when nothing is set
	local out, any = {}, false
	for id in Studio.PICTURE do
		local v = f[id] or 0
		any = any or v ~= 0
		out[if id == "hue" then "tint" else id] = v / (if id == "exposure" then 50 else 100)
	end
	out.isolate, out.hue, out.width = f.isolate / 100, f.iso_hue, f.iso_width
	out.filter, out.power = f.style - 1, f.style_power / 100
	return if any or f.isolate > 0 or f.style > 1 and f.style_power > 0 or all then out else nil
end

function Studio.hue_name(h: number): string
	local best, off = "Red", 999
	for _, x in HUES do
		local d = math.abs(x[1] - h % 360)
		if d < off then
			best, off = x[2], d
		end
	end
	return best
end
function Studio.rgb(h: number, strength: number) -- strength 0 is white
	local function part(n: number): number
		local k = (n + h / 60) % 6
		return math.floor(255 * (1 - strength / 100 * clamp(math.min(k, 4 - k), 0, 1)) + 0.5)
	end
	return { part(5), part(3), part(1) }
end

-- Where a light that was never put anywhere goes: around the target as the camera sees it, the first two in front of it.
local AROUND = { -40, 50, 180, 115, -115 }
function Studio.first(i: number, at, cam)
	local a = math.atan2(cam.y - at.y, cam.x - at.x) + math.rad(AROUND[i] or 0)
	return { x = at.x + math.cos(a) * 2.2, y = at.y + math.sin(a) * 2.2, z = at.z + 1.1 }
end
function Studio.at(l, t: number, where)
	if not l.x then
		return nil
	elseif not l.follow then
		return { x = l.x, y = l.y, z = l.z }
	end
	local p = where(l.who or 1, t)
	return if p then { x = p.x + l.x, y = p.y + l.y, z = p.z + l.z } else nil
end
function Studio.put(l, at, t: number, where) -- it stands at `at` now, whether it follows or not
	local p = if l.follow then where(l.who or 1, t) else nil
	l.x, l.y, l.z = at.x - (if p then p.x else 0), at.y - (if p then p.y else 0), at.z - (if p then p.z else 0)
end
-- The points of light the game draws for it: {id, x, y, z, range, intensity, colour}.
function Studio.power(percent: number): number -- fine at the low end
	return 2000 * (percent / 100) ^ 2.5
end
local SOFT = { { 0, 0, 0 }, { 0.5, 0, 0 }, { -0.5, 0, 0 }, { 0, 0.5, 0 }, { 0, -0.5, 0 }, { 0, 0, 0.5 } }
-- Where a beam shines: {x, y, z}, the place it was pointed at or the target it is for.
function Studio.aim(l, t: number, where)
	return l.aim or where(l.who or 1, t)
end
-- `strong`: with launchers from 1.0.74 on. `reach(i, a, b)`: how far it is from a along the way through b to what is behind it, or nil.
function Studio.points(c, t: number, where, strong: boolean?, reach)
	local out, beams = {}, {}
	for i, l in c.studio or {} do
		local at = if l.on then Studio.at(l, t, where) else nil
		if at and l.kind == 4 then
			local to = Studio.aim(l, t, where)
			local x, y, z, far = Air.way(at, to or { x = at.x, y = at.y, z = at.z - 5 })
			local colour = Studio.rgb(l.hue, l.strength)
			local behind = reach and reach(i, at, { x = at.x + x, y = at.y + y, z = at.z + z })
			local function pool(n: number, away: number)
				local d, range, power = Air.pool(away, l.width, if strong then Studio.power(l.power) else l.power / 5)
				table.insert(out, { id = `studio{i}_{n}`, x = at.x + x * d, y = at.y + y * d, z = at.z + z * d, colour = colour, range = range, intensity = clamp(power, 0.1, if strong then 5000 else 20) })
			end
			if behind == nil or far < behind - 0.6 then
				pool(1, math.max(far, 0.5)) -- who it is on
			end
			if behind then
				pool(2, math.max(behind, 0.5)) -- and the wall or the street behind them
			end
			table.insert(beams, { at.x, at.y, at.z, x, y, z, behind or far + 25, l.width, colour[1] / 255, colour[2] / 255, colour[3] / 255, l.glow / 100 * (0.35 + 0.65 * l.power / 100) })
		elseif at then
			local colour, power = Studio.rgb(l.hue, l.strength), if strong then Studio.power(l.power) else l.power / 5
			local list = if l.kind == 3 then SOFT else { SOFT[1] }
			for n, o in list do
				table.insert(out, {
					id = `studio{i}_{n}`, x = at.x + o[1], y = at.y + o[2], z = at.z + o[3], colour = colour,
					range = clamp(if l.kind == 2 then l.size * 2.2 else l.size, 1, 50),
					intensity = clamp(power * (if l.kind == 2 then 0.6 elseif l.kind == 3 then 0.28 else 1), 0.1, if strong then 5000 else 20),
				})
			end
		end
	end
	return out, beams
end

function Studio.wear(c, who: number, make: boolean?) -- what is said of that one, or nil
	for _, w in c.wear do
		if w.who == who then
			return w
		end
	end
	if not make then
		return nil
	end
	local w = { who = who, show = 1, head = 1, brake = 1, fog = 1, signal = 1, siren = 1, doors = 1 }
	table.insert(c.wear, w)
	return w
end
function Studio.dress(c, most: number) -- for the launcher
	local out = {}
	for _, w in c.wear do
		if w.who <= most then
			table.insert(out, {
				who = w.who, no_person = w.show == 2 or w.show == 4, no_car = w.show == 3 or w.show == 4,
				headlights = if w.head > 1 then w.head - 2 else nil, brake = if w.brake > 1 then w.brake == 3 else nil,
				signal = if w.signal > 1 then w.signal - 2 else nil, siren = if w.siren > 1 then w.siren == 3 else nil,
				doors = if (w.doors or 1) > 1 then Studio.DOORS[w.doors] else nil, doors_from = if (w.doors or 1) > 1 then w.doors_at or 0 else nil,
			})
		end
	end
	return out
end

-- The focus guide: places over the picture, and which are sharp. `cam` as the camera is, `wide` the picture's width by its height.
Studio.COLS, Studio.ROWS = 9, 5
function Studio.ray(cam, n: number, wide: number) -- the n-th place (from 0): how far across and down (0 to 1), and which way it looks
	local u, v = (n % Studio.COLS + 0.5) / Studio.COLS, (n // Studio.COLS + 0.5) / Studio.ROWS
	return u, v, Studio.through(cam, u, v, wide)
end
function Studio.through(cam, u: number, v: number, wide: number): (number, number, number) -- which way a place of the picture looks
	local x, y, z = Look.ahead(cam.pitch, cam.heading)
	local h, half = math.rad(cam.heading), math.tan(math.rad(cam.fov / 2))
	local rx, ry = math.cos(h), math.sin(h)
	local ux, uy, uz = ry * z, -rx * z, rx * y - ry * x -- to the right crossed with ahead
	local a, b = (u * 2 - 1) * half * wide, (1 - v * 2) * half
	local dx, dy, dz = x + rx * a + ux * b, y + ry * a + uy * b, z + uz * b
	return dx, dy, dz -- as long along the view as 1: its length times a distance ahead is where it gets to
end
function Studio.sharp(away: number, focus: number, aperture: number): boolean
	local q = clamp(aperture / 11.7 * 0.22, 0.06, 0.6)
	return away >= focus * (1 - q) and away <= focus * (1 + q * 2)
end
