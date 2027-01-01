-- Copyright (c) 2026 Vice Republic. MIT License: see LICENSE.
-- What lies on the timeline of a clip, as plain sums: the shots of the camera, the action (explosions, slow motion, shake, flash, light) and
-- the texts. Times are those of the recording, in milliseconds. No part of the game is asked here: `where(who, t)` says where somebody is.
-- clip.shots: {{t, angle, who, keys, still}}, in order, the first at 0; each lasts to the next. angle "own": its keyframes, or `still`.
-- clip.acts: {{t, len, kind, power, x, y, z, on, who, colour}}. clip.texts: {{t, len, text, style, place, colour}}. clip.voices: {{t, len, from,
-- ms, name, volume, who, face}}: `len` of the recording `name`, which is `ms` long, from its own moment `from`; if it has a face, target `who`
-- wears it, `face` percent strong. All in the order of time.
Layers = {}

local clamp = Look.clamp
local SHORT = 100 -- the shortest shot

Layers.ANGLES = {
	{ "own", "My Camera", "Your own camera, with its keyframes." }, { "seen", "As Recorded", "The camera as it was while you played." },
	{ "front", "Front", "In front of the target, looking at them." }, { "close", "Close-Up", "Right at the face, the street behind it blurred." },
	{ "behind", "Behind", "Goes along behind the target." }, { "shoulder", "Shoulder", "Over the right shoulder, looking where they look." },
	{ "side", "Side", "Goes along beside the target." }, { "low", "Low", "From the ground, looking up." }, { "above", "From Above", "Looks down from high up." },
	{ "orbit", "Orbit", "Goes half way round the target." }, { "drone", "Drone", "Starts close, flies up and away." },
	{ "pass", "Fly-By", "Stands still while the target goes by." }, { "zoom", "Zoom In", "Stands in front and zooms in slowly." },
}
Layers.KINDS = {
	{ "boom", "Explosion", "An explosion. It hurts nobody and only you see it.", power = 100 },
	{ "big", "Big Explosion", "A large explosion. It hurts nobody and only you see it.", power = 150 },
	{ "slow", "Slow Motion", "The clip runs slower for as long as this lasts.", len = 2000, power = 30 },
	{ "shake", "Camera Shake", "The camera shakes, and calms down again.", len = 1000, power = 60 },
	{ "flash", "Flash", "The picture lights up and fades back.", len = 500, power = 80 },
	{ "light", "Light", "A lamp of your own in the scene.", len = 3000, power = 50 },
	{ "smoke", "Smoke", "A cloud of smoke for as long as this lasts, then it blows away. Put one after an explosion.", len = 5000, power = 70 },
}
Layers.STYLES = { "Title", "Subtitle", "Script", "Typewriter" }
Layers.PLACES = { "Centre", "Bottom", "Top", "Lower Left" }
Layers.COLOURS = { "White", "Pink", "Yellow", "Red", "Blue", "Green", "Orange" }
Layers.RGB = { { 255, 255, 255 }, { 255, 63, 156 }, { 255, 214, 74 }, { 255, 48, 48 }, { 64, 128, 255 }, { 70, 230, 120 }, { 255, 140, 40 } }
Layers.PLAIN = { fov = 50, roll = 0, dof = false, focus = 10, on_target = false, aperture = 11.7, shutter = 1000, shake = 0 }
-- Those the Auto Edit takes turns with.
local TURNS = { "behind", "front", "side", "low", "orbit", "close", "pass", "drone", "shoulder", "zoom" }

function Layers.about(list, id: string) -- the row of ANGLES or KINDS, and which
	for i, x in list do
		if x[1] == id then
			return x, i
		end
	end
	return list[1], 1
end

function Layers.fit(c) -- a clip that has none yet
	if type(c.shots) ~= "table" or not c.shots[1] then
		c.shots = { { t = 0, angle = "seen", who = 1, keys = {} } }
	end
	c.shots[1].t = 0
	for _, s in c.shots do
		if type(s.keys) ~= "table" then
			s.keys = {}
		end
	end
	for _, id in { "acts", "texts", "voices" } do
		if type(c[id]) ~= "table" then
			c[id] = {}
		end
	end
	for _, x in c.voices do
		x.who, x.face = x.who or 1, x.face or 100
	end
	return c
end

local function deep(x)
	if type(x) ~= "table" then
		return x
	end
	local out = {}
	for k, v in x do
		out[k] = deep(v)
	end
	return out
end

-- The shot at `t`, which one it is, and where it ends.
function Layers.shot(c, t: number): (any, number, number)
	local n = 1
	for i, s in c.shots do
		if s.t <= t then
			n = i
		end
	end
	local after = c.shots[n + 1]
	return c.shots[n], n, if after then after.t else c.ms
end

-- Cut at `t`: both sides go on as they were. The new shot's number, or nil where there is no room.
function Layers.cut(c, t: number): number?
	t = math.floor(t + 0.5)
	local s, n, to = Layers.shot(c, t)
	if t - s.t < SHORT or to - t < SHORT then
		return nil
	end
	local new = deep(s)
	new.t = t
	table.insert(c.shots, n + 1, new)
	return n + 1
end
function Layers.uncut(c, n: number) -- the one before it goes on instead
	if #c.shots > 1 then
		table.remove(c.shots, n)
		c.shots[1].t = 0
	else
		c.shots = { { t = 0, angle = "seen", who = 1, keys = {} } }
	end
end
function Layers.move_cut(c, n: number, t: number)
	if n > 1 and c.shots[n] then
		local after = c.shots[n + 1]
		c.shots[n].t = math.floor(clamp(t, c.shots[n - 1].t + SHORT, (if after then after.t else c.ms) - SHORT) + 0.5)
	end
end

-- Cuts the clip by itself: another angle about every three seconds.
function Layers.auto(c, who: number, start: number?)
	local len = c.to - c.from
	local n = clamp(math.floor(Layers.length(c, c.from, c.to) / 3000 + 0.5), 1, 30)
	c.shots = {}
	for i = 1, n do
		c.shots[i] = { t = if i == 1 then 0 else math.floor(c.from + len * (i - 1) / n), angle = TURNS[(i - 2 + (start or 1)) % #TURNS + 1], who = who, keys = {} }
	end
end

-- Puts an item where it belongs in time; answers which it is now.
function Layers.sort(list, item): number
	table.sort(list, function(a, b) return a.t < b.t end)
	return table.find(list, item) or 1
end

---------------------------------------------------------------------------
-- The ready-made angles
---------------------------------------------------------------------------

local function facing(who: number, t: number, where): number? -- which way they look, without the small turns
	local x, y = 0, 0
	for _, off in { -600, -300, 0, 300, 600 } do
		local at = where(who, t + off)
		if at then
			local h = math.rad(at.heading or 0)
			x -= math.sin(h)
			y += math.cos(h)
		end
	end
	if x * x + y * y < 0.01 then
		local at = where(who, t)
		return at and at.heading
	end
	return math.deg(math.atan2(-x, y)) % 360
end

-- The camera of angle `id` at `t`, in a shot from `from` to `to`; nil when the target is not there.
function Layers.look(id: string, who: number, t: number, from: number, to: number, where)
	local stand = if id == "pass" then (from + to) / 2 elseif id == "zoom" then from else t
	local at, base = where(who, t), where(who, stand)
	if not (at and base) then
		return nil
	end
	local h = facing(who, stand, where) or 0
	local u = clamp((t - from) / math.max(1, to - from), 0, 1)
	local soft = u * u * (3 - 2 * u)
	local k = if base.vehicle then 2.2 else 1
	local s = deep(Layers.PLAIN)
	local function off(turned: number, far: number, up: number)
		local a = math.rad(h + turned)
		s.x, s.y, s.z = base.x - math.sin(a) * far * k, base.y + math.cos(a) * far * k, base.z + up * (if k > 1 and up > 0 then 1.4 else 1)
	end
	if id == "front" then
		off(12, 3.2, 0.7)
		s.fov = 45
	elseif id == "close" then
		off(25, 1.5, 0.65)
		s.fov, s.dof, s.on_target = 35, true, true
	elseif id == "behind" then
		off(180, 3.6, 1.1)
	elseif id == "shoulder" then
		off(205, 1.5, 0.8)
	elseif id == "side" then
		off(-90, 3.4, 0.5)
	elseif id == "low" then
		off(-25, 2.4, -0.7)
		s.fov = 62
	elseif id == "above" then
		off(180, 4, 10)
	elseif id == "orbit" then
		off(-30 + 180 * u, 3.6, 0.7)
	elseif id == "drone" then
		off(180, 3 + 16 * soft, 1.2 + 13 * soft)
	elseif id == "pass" then
		off(-50, 3.4, 0.3)
	else -- "zoom"
		off(5, 8, 0.7)
		s.fov = 48 - 30 * soft
	end
	if id == "shoulder" then
		s.pitch, s.heading = -4, h
	else
		s.pitch, s.heading = Look.aim(s.x, s.y, s.z, at)
		s.pitch = clamp(s.pitch, -89, 89)
	end
	return s
end

---------------------------------------------------------------------------
-- The action and the texts
---------------------------------------------------------------------------

function Layers.rate(c, t: number): number -- how fast the clip runs there, 1 is as recorded
	local slow = 100
	for _, a in c.acts do
		if a.kind == "slow" and t >= a.t and t < a.t + a.len then
			slow = math.min(slow, a.power)
		end
	end
	return clamp(c.rate * slow / 10000, 0.05, 4)
end

-- How long the stretch from `a` to `b` takes to play, in milliseconds.
function Layers.length(c, a: number, b: number): number
	if b <= a then
		return 0
	end
	local edges = { a, b }
	for _, x in c.acts or {} do
		if x.kind == "slow" then
			for _, e in { x.t, x.t + x.len } do
				if e > a and e < b then
					table.insert(edges, e)
				end
			end
		end
	end
	if #edges == 2 and not (c.acts and c.acts[1]) then
		return (b - a) / c.rate * 100
	end
	table.sort(edges)
	local all = 0
	for i = 2, #edges do
		all += (edges[i] - edges[i - 1]) / Layers.rate(c, edges[i - 1])
	end
	return all
end

local function spot(a, t: number, where) -- where an explosion or a lamp is
	local at = if a.on then where(a.who or 1, t) else nil
	if at then
		return { x = at.x, y = at.y, z = at.z + (if a.kind == "light" then 1.6 else -0.6) }
	end
	return if a.x then { x = a.x, y = a.y, z = a.z } else nil
end
Layers.spot = spot

-- What the camera and the picture get at `t`, seen from `cam`: how much shake (0 to 200), how bright a flash and of which colour.
function Layers.over(c, t: number, cam, where): (number, number, number)
	local shake, flash, colour = 0, 0, 1
	for _, a in c.acts do
		local gone = t - a.t
		if gone < 0 then
			continue
		end
		if (a.kind == "boom" or a.kind == "big") and gone < 1200 then
			local at = spot(a, a.t, where)
			local far = if at and cam then math.sqrt((at.x - cam.x) ^ 2 + (at.y - cam.y) ^ 2 + (at.z - cam.z) ^ 2) else 0
			shake += a.power * clamp(1 - far / (if a.kind == "big" then 90 else 55), 0, 1) * (1 - gone / 1200) ^ 2
		elseif a.kind == "shake" and gone < a.len then
			local left = 1 - gone / a.len
			shake += a.power * math.min(1, left * 2)
		elseif a.kind == "flash" and gone < a.len then
			local bright = a.power / 100 * (1 - gone / a.len) ^ 1.5
			if bright > flash then
				flash, colour = bright, a.colour or 1
			end
		end
	end
	return math.min(shake, 200), flash, colour
end

function Layers.due(c, after: number, till: number) -- the explosions of that stretch
	local out = {}
	for _, a in c.acts do
		if (a.kind == "boom" or a.kind == "big") and a.t > after and a.t <= till then
			table.insert(out, a)
		end
	end
	return out
end
function Layers.lamps(c, t: number)
	local out = {}
	for i, a in c.acts do
		if a.kind == "light" and t >= a.t and t < a.t + a.len then
			table.insert(out, { i, a })
		end
	end
	return out
end

-- The texts at `t`: {text, style, place, colour, seen (0 to 1), n (letters of a typewriter)}.
function Layers.words(c, t: number)
	local out = {}
	for _, x in c.texts do
		local gone, left = t - x.t, x.t + x.len - t
		if gone < 0 or left <= 0 then
			continue
		end
		local soft = math.min(400, x.len / 3)
		local typing = x.style == 4
		local seen = math.min(1, if typing then 1 else (gone + 20) / soft, left / soft)
		local all = utf8.len(x.text) or #x.text
		table.insert(out, {
			text = x.text, style = Layers.STYLES[x.style], place = Layers.PLACES[x.place], colour = Layers.COLOURS[x.colour], seen = math.floor(seen * 20 + 0.5) / 20,
			n = if typing then math.min(all, math.floor(gone / math.min(90, x.len * 0.6 / math.max(1, all))) + 1) else nil,
		})
	end
	return out
end

-- What the page draws of the three rows: {t, len, name, kind}.
function Layers.blocks(c)
	local shots, acts, texts = {}, {}, {}
	for i, s in c.shots do
		local after = c.shots[i + 1]
		shots[i] = { t = s.t, len = (if after then after.t else c.ms) - s.t, name = Layers.about(Layers.ANGLES, s.angle)[2], kind = s.angle }
	end
	for i, a in c.acts do
		acts[i] = { t = a.t, len = a.len or 0, name = Layers.about(Layers.KINDS, a.kind)[2], kind = a.kind }
	end
	for i, x in c.texts do
		texts[i] = { t = x.t, len = x.len, name = x.text, kind = "text" }
	end
	return shots, acts, texts
end

-- A voice in two at `t`; the second part, or nil where there is no room.
function Layers.split(c, x, t: number)
	local d = math.floor(t + 0.5) - x.t
	if d < SHORT or x.len - d < SHORT then
		return nil
	end
	local new = deep(x)
	new.t, new.from, new.len = x.t + d, x.from + d, x.len - d
	x.len = d
	table.insert(c.voices, new)
	Layers.sort(c.voices, new)
	return new
end
-- `known` (by name): {peaks, sound, face}, how loud each part of a recording is and what it has.
function Layers.voice_name(x, i: number, known): string
	local k = known[x.name]
	return if not k then "Recording deleted" elseif not k.face then `Voice {i}` elseif k.sound then `Voice + Face {i}` else `Face {i}`
end
-- What the page draws of the voices.
function Layers.voice_blocks(c, known)
	local out = {}
	for i, x in c.voices do
		local k, bars = known[x.name], {}
		local all = k and k.peaks
		if all and #all > 0 then
			for b = 1, 40 do
				bars[b] = all[clamp(math.ceil((x.from + x.len * (b - 0.5) / 40) / x.ms * #all), 1, #all)]
			end
		end
		out[i] = { t = x.t, len = x.len, name = Layers.voice_name(x, i, known), kind = if not k then "gone" elseif k.sound then "voice" else "face", peaks = bars }
	end
	return out
end
