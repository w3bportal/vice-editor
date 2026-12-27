-- Copyright (c) 2026 Vice Republic. MIT License: see LICENSE.
-- A scene of one's own in a clip: props, people with poses and cars put where one points, moved with arrows and rings in the picture, some of
-- them on the move while the clip plays; things of the city taken away; a time and a weather of its own. Nobody else sees any of it.
-- clip.scene: {n, list = {thing}, gone = {{n, model, x, y, z, entity}}, sky = {time, run, weather, fog, fog_from, fog_hue, fog_strength}}. A thing:
-- {n, kind = "prop" | "person" | "car" | "air" (smoke, see air.luau) | "lamp" (see glow.luau), model, name, x, y, z, rx, ry, rz, snap, solid, alpha, tint, move, speed, size, pose, pose_name, who, dx, dy, dz, dh}. x, y, z is where
-- the game has it: a person's middle, a prop's own origin. Sums first; `Scene.make` is what the game is asked. The lists: things.luau.
Scene = {}

local clamp = Look.clamp
local FEET = 1.0 -- a person's middle above the ground
Scene.MOST, Scene.PEOPLE, Scene.CARS = 150, 40, 30
Scene.MOVES = { "Stand Still", "Spin", "Float", "Circle", "Go Ahead", "Rise", "With Target" }
Scene.MOVE_HELP = {
	"Stays where it is.", "Turns on the spot while the clip plays.", "Goes gently up and down.", "Goes round in a circle.",
	"Goes the way it faces: a car drives, a person walks, or runs from 50% speed.", "Goes straight up.", "Goes along with a target, such as a sign on a car.",
}
Scene.WEATHERS = { "As in the City", "Sunny", "Clear", "Clouds", "Overcast", "Fog", "Drizzle", "Rain", "Thunder", "Hurricane" }
Scene.PATTERNS = { "Row", "Circle", "Grid", "Stack" }
-- {name, minute of the day, weather, filter, how much of it, the picture's settings, fog}
Scene.MOODS = {
	{ "Golden Hour", 1140, 2, 6, 60, { warmth = 25, bloom = 20 } },
	{ "Neon Night", 1410, 8, 7, 70, { saturation = 30, bloom = 45, contrast = 15 } },
	{ "Storm", 1080, 9, 4, 50, { contrast = 25, saturation = -20 } },
	{ "Horror", 150, 6, 3, 70, { exposure = -15, saturation = -35, contrast = 30 }, 45 },
	{ "Postcard", 720, 2, 16, 50, { saturation = 30, exposure = 5 } },
	{ "Film Noir", 1320, 8, 2, 100, { contrast = 35, shadows = -20 } },
	{ "Sunrise", 390, 3, 17, 40, { warmth = 15, bloom = 25 }, 20 },
	{ "Thick Fog", 480, 6, 1, 100, { saturation = -20 }, 75 },
	{ "Hurricane", 960, 10, 5, 50, { exposure = -10, contrast = 20 } },
	{ "Eighties Tape", 1200, 3, 11, 90, { saturation = 15 } },
}

function Scene.fit(c) -- a clip of before
	local s = if type(c.scene) == "table" then c.scene else {}
	c.scene = s
	s.n = s.n or 0
	s.list = if type(s.list) == "table" then s.list else {}
	for _, x in s.list do
		if x.kind == "air" then
			Air.fit(x)
		elseif x.kind == "lamp" or x.kind == "prop" then
			Glow.fit(x)
		end
		Wear.fit(x)
	end
	for _, w in if type(c.wear) == "table" then c.wear else {} do -- what the recorded ones have on instead
		Wear.fit(w)
	end
	s.gone = if type(s.gone) == "table" then s.gone else {}
	s.sky = if type(s.sky) == "table" then s.sky else {}
	s.sky.weather, s.sky.run = s.sky.weather or 1, s.sky.run or 0
	s.sky.fog, s.sky.fog_from, s.sky.fog_hue, s.sky.fog_strength = s.sky.fog or 0, s.sky.fog_from or 4, s.sky.fog_hue or 210, s.sky.fog_strength or 0
	s.street = if type(s.street) == "table" then s.street else {}
	return c
end

local function ahead(h: number): (number, number)
	local r = math.rad(h)
	return -math.sin(r), math.cos(r)
end

-- The three axes of a thing, as the rings and arrows show them: to its right, ahead, up. Turned by its heading alone.
function Scene.axis(id: string, rz: number): (number, number, number)
	local x, y = ahead(rz)
	if id == "x" then
		return y, -x, 0
	elseif id == "y" then
		return x, y, 0
	end
	return 0, 0, 1
end

-- Lies flat on a surface with normal (nx, ny, nz) while it faces `rz`: its two tilts.
function Scene.tilt(nx: number, ny: number, nz: number, rz: number): (number, number)
	local h = math.rad(rz)
	local x, y = nx * math.cos(h) + ny * math.sin(h), -nx * math.sin(h) + ny * math.cos(h)
	return math.deg(math.atan2(-y, nz)), math.deg(math.asin(clamp(x, -1, 1)))
end

-- On the surface at `hit`: on a floor or a slope, against a wall with its back, or hung from a ceiling. `box`: its size around its origin,
-- {left, back, bottom, right, front, top}.
function Scene.seat(x, hit, box)
	box = box or { 0, 0, 0, 0, 0, 0 }
	local nx, ny, nz = hit.nx or 0, hit.ny or 0, hit.nz or 1
	if nx * nx + ny * ny + nz * nz < 0.5 then
		nx, ny, nz = 0, 0, 1
	end
	if x.kind == "person" then
		x.x, x.y, x.z = hit.x, hit.y, hit.z + FEET
		return
	elseif math.abs(nz) <= 0.5 and (x.kind == "prop" or x.kind == "lamp") then
		local flat = math.sqrt(nx * nx + ny * ny)
		nx, ny = nx / flat, ny / flat
		x.rx, x.ry, x.rz = 0, 0, math.deg(math.atan2(-nx, ny)) % 360
		x.x, x.y, x.z = hit.x - nx * box[2], hit.y - ny * box[2], hit.z - (box[3] + box[6]) / 2
	elseif nz < -0.5 then
		x.rx, x.ry = 0, 0
		x.x, x.y, x.z = hit.x, hit.y, hit.z - box[6]
	else
		if nz <= 0.5 or nz > 0.9995 then
			nx, ny, nz = 0, 0, 1
		end
		x.rx, x.ry = Scene.tilt(nx, ny, nz, x.rz)
		x.x, x.y, x.z = hit.x - nx * box[3], hit.y - ny * box[3], hit.z - nz * box[3]
	end
end

-- Where a thing is `s` seconds into the clip: x, y, z, rx, ry, rz.
function Scene.at(x, s: number, t: number, where)
	local px, py, pz, rx, ry, rz = x.x, x.y, x.z, x.rx, x.ry, x.rz
	local v, size, move = x.speed / 100, x.size, x.move
	if move == 2 then
		rz += s * v * 360
	elseif move == 3 then
		pz += (1 - math.cos(s * (0.5 + v * 4))) * size / 2
	elseif move == 4 then
		local a = s * v * 20 / math.max(size, 0.5) -- radians: at 100% it goes 20 m a second
		local ax, ay = ahead(rz)
		local cx, cy = px - ay * size, py + ax * size -- the middle is to its left
		local rx0, ry0 = px - cx, py - cy
		px, py = cx + rx0 * math.cos(a) - ry0 * math.sin(a), cy + rx0 * math.sin(a) + ry0 * math.cos(a)
		rz += math.deg(a)
	elseif move == 5 then
		local ax, ay = ahead(rz)
		local far = if x.kind == "person" then math.min(95, s * Scene.pace(x)) else s * v * 50
		px, py = px + ax * far, py + ay * far
	elseif move == 6 then
		pz += s * v * 10
	elseif move == 7 and x.dx then
		local p = where(x.who or 1, t)
		if p then
			local turned = (p.heading or 0) - x.dh
			local h = math.rad(turned)
			px, py, pz = p.x + x.dx * math.cos(h) - x.dy * math.sin(h), p.y + x.dx * math.sin(h) + x.dy * math.cos(h), p.z + x.dz
			rz += turned
		end
	end
	return px, py, pz, rx, ry, rz % 360
end
function Scene.pace(x): number -- metres a second a person goes ahead
	return if x.speed < 50 then 1.4 else 3.6
end
function Scene.hold(x, t: number, where) -- it goes with its target from where it stands now
	local p = where(x.who or 1, t)
	if p then
		x.dx, x.dy, x.dz, x.dh = x.x - p.x, x.y - p.y, x.z - p.z, p.heading or 0
	end
end

-- `count` more of a thing: where each is, off the first one: {x, y, z, turned}, in metres to its right, ahead and up.
function Scene.copies(pattern: number, count: number, gap: number)
	local out = {}
	for i = 1, count do
		if pattern == 1 then
			out[i] = { i * gap, 0, 0, 0 }
		elseif pattern == 2 then
			local r = math.max(gap, gap * (count + 1) / (2 * math.pi))
			local a = i / (count + 1) * 2 * math.pi
			out[i] = { r * math.sin(a), r * (1 - math.cos(a)), 0, math.deg(a) }
		elseif pattern == 3 then
			local wide = math.ceil(math.sqrt(count + 1))
			out[i] = { i % wide * gap, i // wide * gap, 0, 0 }
		else
			out[i] = { 0, 0, i * gap, 0 }
		end
	end
	return out
end

-- The clock of the scene `s` seconds into the clip: hour and minute, or nothing for the city's own.
function Scene.clock(sky, s: number): (number?, number?)
	if not sky.time then
		return nil, nil
	end
	local m = math.floor(sky.time + sky.run * s) % 1440
	return m // 60, m % 60
end

---------------------------------------------------------------------------
-- The lists: read when they are first looked at
---------------------------------------------------------------------------

local read = {}
function Scene.group(kind: string, n: number)
	local g = Things[kind][n]
	local key = kind .. n
	if not read[key] then
		local out = {}
		local hex = if kind == "pose" then 8 else 16
		for line in g[2]:gmatch("[^\n]+") do
			table.insert(out, { line:sub(1, hex), line:sub(hex + 1) })
		end
		read[key] = out
	end
	return read[key]
end
function Scene.find(kind: string, words: string) -- all of the words, in any group
	local out, want = {}, {}
	for w in words:lower():gmatch("%S+") do
		table.insert(want, w)
	end
	for n in Things[kind] do
		for _, r in Scene.group(kind, n) do
			local name, all = r[2]:lower(), true
			for _, w in want do
				all = all and name:find(w, 1, true) ~= nil
			end
			if all then
				table.insert(out, r)
			end
		end
	end
	return out
end

---------------------------------------------------------------------------
-- In the game. S: {here, where, cam, ratio, at, from, playing, say, remember, changed, write, open_dot}
---------------------------------------------------------------------------

function Scene.make(S)
	local T = { chosen = nil, pick = nil, mode = "move", carry = false, pattern = 1, count = 5, gap = 2, mood = 1, act = 1, does = 2, drag = nil, dress = false, outfits = {} }
	local live, gone, boxes, seats = {}, {}, {}, {} -- what is in the game, by the thing's number; sizes, by model; still to be put on a surface
	local crew = { sent = nil, asked = 0, moved = {}, base = {}, here = {}, kit = {} }
	local sky_sent = ""

	local function scene()
		return S.here().scene
	end
	local function list()
		return scene().list
	end
	local function one()
		for i, x in list() do
			if x.n == T.chosen then
				return x, i
			end
		end
		return nil, nil
	end
	T.one = one
	local function count(kind: string): number
		local n = 0
		for _, x in list() do
			n += if x.kind == kind then 1 else 0
		end
		return n
	end

	local function box(model: string)
		if model ~= "" and not boxes[model] then
			local ok, a, b, c, d, e, f = pcall(props.dimensions, model)
			if ok and type(f) == "number" and d - a > 0.001 then
				boxes[model] = { a, b, c, d, e, f }
			end
		end
		return boxes[model]
	end

	-- The first thing on a line that isn't thing `but`: where, and how the surface lies.
	local function ray(x1, y1, z1, x2, y2, z2, but)
		for _ = 1, 4 do
			local ok, hit = pcall(props.ray, x1, y1, z1, x2, y2, z2)
			if not (ok and type(hit) == "table" and type(hit.x) == "number") then
				return nil
			end
			local mine = but and but.kind == "person" and (hit.x - but.x) ^ 2 + (hit.y - but.y) ^ 2 < 0.5 and math.abs(hit.z - but.z) < 1.05 and hit.z > but.z - 0.9
			if not mine then
				return hit
			end
			local dx, dy, dz = x2 - x1, y2 - y1, z2 - z1
			local long = math.sqrt(dx * dx + dy * dy + dz * dz)
			if long < 1.3 then
				return nil
			end
			x1, y1, z1 = hit.x + dx / long * 1.2, hit.y + dy / long * 1.2, hit.z + dz / long * 1.2
		end
		return nil
	end
	local function under(x, up: number) -- the floor below a thing
		return ray(x.x, x.y, x.z + up, x.x, x.y, x.z - 60, x)
	end
	-- What the picture shows at a place of it (0 to 1 from the left and the top), or some way ahead of the camera.
	local function pointed(u: number, v: number, but, far: number?)
		local cam = S.cam()
		local x, y, z = Studio.through(cam, u, v, S.ratio())
		local long = math.sqrt(x * x + y * y + z * z)
		x, y, z = x / long, y / long, z / long
		local hit = ray(cam.x + x * 0.3, cam.y + y * 0.3, cam.z + z * 0.3, cam.x + x * 200, cam.y + y * 200, cam.z + z * 200, but)
		if hit then
			return hit, true
		end
		local d = far or 8
		local floor = ray(cam.x + x * d, cam.y + y * d, cam.z + z * d + 0.5, cam.x + x * d, cam.y + y * d, cam.z + z * d - 60, but) -- the sky: the street below it
		if floor then
			return floor, true
		end
		return { x = cam.x + x * d, y = cam.y + y * d, z = cam.z + z * d, nx = 0, ny = 0, nz = 1 }, false
	end

	local function loose(x, on_: boolean) -- while it is dragged, nothing hits it: the ray sees what is behind
		local l = live[x.n]
		if l and l.loose ~= on_ then
			l.loose = on_
			pcall(props.update, l.id, { collision = not on_ and x.solid })
			l.sent.collision = not on_ and x.solid
		end
	end
	local function put(x, hit) -- on the surface; once more when its size is known
		Scene.seat(x, hit, if x.kind == "lamp" then Glow.BOX else box(x.model))
		seats[x.n] = if x.kind ~= "person" and x.model ~= "" and not boxes[x.model] then hit else nil
		if x.move == 7 then
			Scene.hold(x, S.at(), S.where)
		end
	end
	local function drop(x) -- down on what is below it
		if x.snap then
			local h = under(x, 0.6)
			if h and (h.nz or 1) > 0.5 then
				put(x, h)
			end
		end
	end

	---------------------------------------------------------------- the game's side, every frame

	local FIELDS = { "x", "y", "z", "rx", "ry", "rz", "alpha", "tint", "collision" }
	local function show_prop(x, s: number)
		local l = live[x.n]
		if l and l.model ~= x.model then
			pcall(props.remove, l.id)
			live[x.n], l = nil, nil
		end
		if seats[x.n] and box(x.model) then
			put(x, seats[x.n])
		end
		local px, py, pz, rx, ry, rz = Scene.at(x, s, S.at(), S.where)
		local want = { x = px, y = py, z = pz, rx = rx, ry = ry, rz = rz, alpha = math.floor(x.alpha * 2.55 + 0.5), tint = if x.kind == "prop" and x.tint > 0 then x.tint else nil, collision = x.solid and not (l and l.loose) }
		if not l then
			local spec = table.clone(want)
			spec.model, spec.kind, spec.frozen = x.model, if x.kind == "car" then "vehicle" else "object", true
			local ok, id, why = pcall(props.create, spec)
			if ok and id then
				live[x.n] = { id = id, model = x.model, sent = want, since = now() }
			elseif not T.told then
				T.told = true
				print("a prop could not be made: " .. tostring(if ok then why else id))
			end
			return
		end
		local change = nil
		for _, id in FIELDS do
			local a, b = want[id], l.sent[id]
			if a ~= b and (type(a) ~= "number" or type(b) ~= "number" or math.abs(a - b) > 0.0004) then
				change = change or {}
				change[id] = if a == nil then 0 else a
			end
		end
		if change then
			pcall(props.update, l.id, change)
			l.sent = want
		end
	end

	local function show_people(people, s: number, t: number)
		local out, key = {}, ""
		for _, x in people do
			local b = crew.base[x.n]
			if not b or b.model ~= x.model or b.roll ~= x.roll or (b.x - x.x) ^ 2 + (b.y - x.y) ^ 2 + (b.z - x.z) ^ 2 > 80 * 80 then
				-- `roll`: made once more, so that the game picks another outfit; a hair to the side, or it would be the same one.
				b = { x = x.x + (x.roll or 0) % 2 * 0.02, y = x.y, z = x.z, heading = x.rz % 360, model = x.model, roll = x.roll, asked = x.preset }
				crew.base[x.n] = b
			end
			-- Which outfit the game picked is known once they are there (learn). Asking for that one then would make them anew.
			if x.preset ~= b.learned and x.preset ~= b.asked then
				b.asked, b.learned = x.preset, nil
			end
			local kit = nil
			if x.sex then
				kit = crew.kit[x.n]
				if not kit or kit.of ~= x.wears then
					local pieces = Wear.pieces(x)
					kit = { of = x.wears, pieces = pieces, text = table.concat(pieces, ",") }
					crew.kit[x.n] = kit
				end
			end
			local walk = nil
			if x.move == 5 and S.playing() then
				local ax, ay = ahead(x.rz)
				local far = math.min(95, math.sqrt(math.max(0, 95 ^ 2 - (b.x - x.x) ^ 2 - (b.y - x.y) ^ 2)))
				walk = { x = x.x + ax * far * 0.95, y = x.y + ay * far * 0.95, z = x.z, speed = if x.speed < 50 then 1 else 2.5 }
				local floor = under({ x = walk.x, y = walk.y, z = x.z }, 3)
				walk.z = if floor then floor.z + FEET else x.z
				if crew.walk and crew.walk[x.n] then
					walk = crew.walk[x.n] -- the same all the while
				end
			end
			crew.walk = crew.walk or {}
			crew.walk[x.n] = walk
			table.insert(out, { x = b.x, y = b.y, z = b.z, heading = b.heading, model = x.model, preset = if kit then nil else b.asked, pieces = kit and kit.pieces, scenario = if walk then nil else x.pose, walk = walk })
			key ..= `{x.n}:{x.model}:{b.x},{b.y},{b.z}:{if kit then kit.text else b.asked or ""}:{if walk then "walk" else x.pose or ""};`
		end
		if key ~= crew.sent and t - crew.asked > 0.15 then
			crew.asked = t
			local ok, went = pcall(if #out > 0 then peds.place else peds.clear, out)
			if ok and went ~= false then
				crew.sent = key
				if type(skin) == "table" and type(skin.ink) == "function" then -- one's own tattoos from the studios, on oneself
					for i, x in people do
						local own, st = false, nil
						if x.me then
							own, st = pcall(call, "xel_character", "standing")
						end
						pcall(skin.ink, { ped = i }, own and type(st) == "table" and type(st.ink) == "table" and st.ink or {})
						if type(ped) == "table" and type(ped.sculpt) == "function" then -- and the shape of one's own face
							local head = own and type(st) == "table" and type(st.head) == "table" and st.head or {}
							pcall(ped.sculpt, head.bones or {}, { ped = i })
							pcall(ped.shape, head.game or {}, { ped = i })
						end
					end
				end
			elseif not ok and crew.why ~= went then
				crew.why = went
				print("people could not be placed: " .. tostring(went))
			end
		end
		if #people == 0 or crew.sent ~= key then
			return
		end
		local ok, states = pcall(peds.states)
		for i, x in people do
			local is_here = ok and type(states) == "table" and states[i] == "here"
			local h = crew.here[x.n]
			if not is_here then
				crew.here[x.n] = nil
				continue
			elseif not h then
				h = { since = t, moved = "" }
				crew.here[x.n] = h
			end
			if not x.sex and t - (h.looked or 0) > 0.5 then
				h.looked = t
				T.learn(x, i)
			end
			if not h.held and t - h.since > 2 then -- the game has put them down: where they belong, once more
				h.held, h.moved = true, ""
			end
			if crew.walk[x.n] then
				h.moved = ""
				continue
			end
			local px, py, pz, _, _, rz = Scene.at(x, s, S.at(), S.where)
			local place = string.format("%.3f,%.3f,%.3f,%.1f", px, py, pz, rz)
			if place ~= h.moved then
				h.moved = place
				local fine = pcall(peds.move, i, { x = px, y = py, z = pz, heading = rz })
				if not fine then
					crew.base[x.n] = nil -- too far from where they were made
				end
			end
		end
	end

	local function show_gone(all)
		local want = {}
		for _, g in all do
			want[g.n] = true
			if not gone[g.n] then
				gone[g.n] = true
				pcall(props.world_hide, g.n, g.model, { g.x, g.y, g.z }, g.entity)
			end
		end
		for n in gone do
			if not want[n] then
				gone[n] = nil
				pcall(props.world_hide, n)
			end
		end
	end
	local function show_sky(sky, s: number)
		local h, m = Scene.clock(sky, s)
		local w = if sky.weather > 1 then Scene.WEATHERS[sky.weather]:lower() else nil
		local key = `{h or ""}:{m or ""}:{w or ""}`
		if key ~= sky_sent then
			sky_sent = key
			local ok, why = pcall(clips.sky, if h or w then { hour = h, minute = m, weather = w } else nil)
			if not ok then
				print("the sky stays as it is: " .. tostring(why))
			end
		end
	end

	function T.learn(x, i: number) -- which outfit they have
		local b = crew.base[x.n]
		if not b or b.learned then
			return
		end
		local ok, keys = pcall(peds.presets)
		local key = ok and type(keys) == "table" and keys[i]
		if type(key) ~= "string" then
			return
		end
		local known = T.outfits[x.model] or {}
		T.outfits[x.model] = known
		local seen = table.find(known, key) ~= nil
		if not seen then
			table.insert(known, key)
		end
		b.learned, x.preset = key, key
		if T.rolls and T.rolls[x.n] then
			local left = T.rolls[x.n] - 1
			T.rolls[x.n] = nil
			if seen and left > 0 then -- one it had before: once more
				T.rolls[x.n] = left
				x.roll, x.preset = (x.roll or 0) + 1, nil
			elseif seen and x.n == T.chosen then
				S.say("The game keeps giving the same ones: that may be all of them.")
			end
		end
		if T.scouting and x == T.scouting.x and not (T.rolls and T.rolls[x.n]) then
			local done = T.scouting.done
			T.scouting = nil
			return done(key, not seen)
		end
		S.fresh()
	end
	-- Which outfits a recorded person could have on is not written anywhere: somebody of that model is made behind the camera, for a moment, and
	-- the game picks one. `done(outfit, new)`.
	function T.scout(model: string, done)
		local cam = S.cam()
		local ax, ay = ahead(cam.heading)
		local x = { n = "scout", kind = "person", model = model, x = cam.x - ax * 14, y = cam.y - ay * 14, z = cam.z, rx = 0, ry = 0, rz = 0, move = 1, speed = 30, size = 2, roll = math.random(1, 9999) }
		local floor = under(x, 1)
		x.z = if floor then floor.z + FEET else x.z
		T.rolls = T.rolls or {}
		T.rolls.scout = 4
		T.scouting = { x = x, done = done, since = now() }
	end
	function T.sync(t: number)
		local sc = scene()
		local s = math.max(0, S.at() - S.from()) / 1000
		local there, people = {}, {}
		for _, x in sc.list do
			there[x.n] = true
			if x.kind == "person" then
				table.insert(people, x)
			elseif x.model ~= "" then
				show_prop(x, s)
			end
		end
		if T.scouting then
			if t - T.scouting.since > 12 or #people >= Scene.PEOPLE then
				T.scouting = nil
				S.say("No other outfit came. Try again.")
			else
				there.scout = true
				table.insert(people, T.scouting.x)
			end
		end
		for n, l in live do
			if not there[n] then
				pcall(props.remove, l.id)
				live[n], seats[n] = nil, nil
			end
		end
		for n in crew.base do
			if not there[n] then
				crew.base[n], crew.here[n], crew.kit[n] = nil, nil, nil
			end
		end
		show_people(people, s, t)
		show_gone(sc.gone)
		show_sky(sc.sky, s)
	end
	function T.clear() -- the clip is put away
		if next(live) or next(gone) then
			pcall(props.clear)
			for n in gone do
				pcall(props.world_hide, n)
			end
		end
		if crew.sent and crew.sent ~= "" then
			pcall(peds.clear)
		end
		if sky_sent ~= "" and sky_sent ~= "::" then
			pcall(clips.sky, nil)
		end
		live, gone, seats, sky_sent = {}, {}, {}, ""
		crew = { sent = nil, asked = 0, moved = {}, base = {}, here = {}, kit = {} }
		T.chosen, T.pick, T.drag, T.carry, T.dress, T.rolls, T.scouting = nil, nil, nil, false, false, {}, nil
	end
	function T.ready(): boolean -- all of it is there, or can't be
		for _, l in live do
			local ok, state = pcall(props.state, l.id)
			if ok and state ~= "ready" and state ~= "failed" then
				return false
			end
		end
		local ok, states = pcall(peds.states)
		if ok and type(states) == "table" then
			for _, s in states do
				if s == "waiting" then
					return false
				end
			end
		end
		return crew.sent ~= nil
	end
	function T.failed(x): boolean
		local l = live[x.n]
		if not l then
			return false
		end
		local ok, state = pcall(props.state, l.id)
		return ok and state == "failed"
	end

	---------------------------------------------------------------- putting things there

	local function new(kind: string, model: string, name: string)
		local sc = scene()
		sc.n += 1
		return {
			power = 0, blink = 1, hue = 0, strength = 0, long = 1, up = 0.85, -- the light of a prop (glow.luau)
			n = sc.n, kind = kind, model = model, name = name, x = 0, y = 0, z = 0, rx = 0, ry = 0, rz = (S.cam().heading + 180) % 360,
			snap = true, solid = true, alpha = 100, tint = 0, move = 1, speed = 30, size = 2,
		}
	end
	local function room(kind: string, more: number?): boolean
		if #list() + (more or 1) > Scene.MOST then
			S.say(`A scene holds up to {Scene.MOST} things.`)
		elseif kind == "person" and count("person") + (more or 1) > Scene.PEOPLE then
			S.say(`A scene holds up to {Scene.PEOPLE} people.`)
		elseif kind == "car" and count("car") + (more or 1) > Scene.CARS then
			S.say(`A scene holds up to {Scene.CARS} cars.`)
		elseif kind == "air" and count("air") + (more or 1) > Air.MOST then
			S.say(`A scene holds up to {Air.MOST} smokes.`)
		elseif kind == "lamp" and count("lamp") + (more or 1) > Glow.MOST then
			S.say(`A scene holds up to {Glow.MOST} tubes and bulbs.`)
		else
			return true
		end
		return false
	end
	local function choose(x)
		T.chosen, T.carry, T.dress, T.steer = x and x.n, false, false, nil
	end
	T.choose = choose

	local function names()
		local p = T.pick
		if not p.list then
			p.list = if p.words ~= "" then Scene.find(p.kind, p.words) else Scene.group(p.kind, p.group)
		end
		return p.list
	end
	local function start_pick(kind: string, x) -- `x`: the one that gets another look; none: a new one
		local p = { kind = kind, group = 1, words = "", fresh = x == nil, x = x, row = 3 }
		T.last = T.last or {}
		p.group = T.last[kind] or 1
		if x then
			p.was = { x.model, x.name, x.pose, x.pose_name, x.preset, x.sex, x.wears }
		end
		T.pick = p
		S.row(3)
		return p
	end
	function T.add(kind: string)
		if not room(kind) then
			return
		end
		S.remember("")
		local p = start_pick(kind, nil)
		local r = names()[1]
		local x = new(kind, r[1], r[2])
		put(x, (pointed(0.5, 0.5, nil)))
		table.insert(list(), x)
		choose(x)
		p.x = x
		S.changed()
	end
	function T.add_air(kind: number) -- smoke where the dot is
		if not room("air") then
			return
		end
		S.remember("")
		local x = Air.become(new("air", "", ""), kind)
		x.rz = (S.cam().heading + 270) % 360 -- the wind goes across the picture
		put(x, (pointed(0.5, 0.5, nil)))
		table.insert(list(), x)
		choose(x)
		S.row(1)
		S.say(`{x.name}: drag the arrows to move it.`)
		S.changed()
	end
	function T.add_lamp(i: number) -- a light that stands there: a tube of ours, or one of the game's own lamps
		local model = Glow.KINDS[i].model
		local kind = if model then "prop" else "lamp"
		if not room(kind) then
			return
		end
		S.remember("")
		local x = Glow.become(new(kind, model or "", ""), i)
		put(x, (pointed(0.5, 0.5, nil)))
		table.insert(list(), x)
		choose(x)
		S.row(1)
		S.say(`{x.name}: drag the arrows to move it, R to turn it.`)
		S.changed()
	end
	function T.lamps(t: number, more: number) -- the round lights the game gets for them, and the tubes the page draws; `more`: seconds the clip has stood
		local points, bars = {}, {}
		for _, x in list() do
			if x.kind == "lamp" or x.kind == "prop" and (x.power or 0) > 0 then
				local px, py, pz, rx, ry, rz = Scene.at(x, math.max(0, t - S.from()) / 1000, t, S.where)
				Glow.put(x, px, py, pz, rx, ry, rz, t / 1000 + more, if x.kind == "prop" then box(x.model) else nil, points, bars)
			end
		end
		return points, bars
	end
	function T.air(t: number) -- what the page draws of it
		local out, from = {}, S.from()
		for _, x in list() do
			if x.kind == "air" then
				table.insert(out, Air.puffs(x, x.n, t, function(when)
					local px, py, pz = Scene.at(x, math.max(0, when - from) / 1000, when, S.where)
					return { x = px, y = py, z = pz }
				end, x.move > 2))
			end
		end
		return out
	end
	function T.folk(t: number) -- where the people of the scene are
		local out = {}
		for _, x in list() do
			if x.kind == "person" then
				local px, py, pz = Scene.at(x, math.max(0, t - S.from()) / 1000, t, S.where)
				table.insert(out, { x = px, y = py, z = pz })
			end
		end
		return out
	end
	-- The row the arrows are on: shown in the picture at once.
	function T.look(row: number)
		local p = T.pick
		local r = p and names()[row - 2]
		if not r or not p.x then
			return
		end
		if p.kind == "pose" then
			p.x.pose, p.x.pose_name = r[1], r[2]
		elseif p.x.model ~= r[1] then
			p.x.model, p.x.name, p.x.preset, p.x.sex, p.x.wears = r[1], r[2], nil, nil, nil
			local h = under(p.x, 1.2)
			if h and p.x.snap then
				put(p.x, h)
			end
		end
		S.changed()
	end
	function T.keep()
		local p = T.pick
		T.pick = nil
		T.last[p.kind] = p.group
		S.row(1)
		S.say(if p.kind == "pose" then "Pose chosen." else `{p.x.name}: drag the arrows to move it.`)
		S.changed()
	end
	function T.back(): boolean -- out of the list, or the thing is let go; false: nothing to go back from
		local p = T.pick
		if p then
			T.pick = nil
			if p.fresh then
				local _, i = one()
				if i then
					table.remove(list(), i)
				end
				choose(nil)
			elseif p.was then
				p.x.model, p.x.name, p.x.pose, p.x.pose_name, p.x.preset, p.x.sex, p.x.wears = p.was[1], p.was[2], p.was[3], p.was[4], p.was[5], p.was[6], p.was[7]
			end
			S.row(1)
			S.changed()
			return true
		elseif T.dress then
			T.dress = false
			S.row(1)
			return true
		elseif T.carry then
			T.carry = false
			return true
		elseif one() then
			choose(nil)
			S.row(1)
			return true
		end
		return false
	end
	function T.group_step(way: number)
		local p = T.pick
		if p.words ~= "" then
			p.words = ""
		else
			p.group = (p.group - 1 + way) % #Things[p.kind] + 1
		end
		p.list = nil
		S.row(2)
		T.look(3)
	end
	function T.search()
		local p = T.pick
		S.write("Search", "Part of a name, such as car, table or neon.", p.words, function(words)
			p.words, p.list = words, nil
			if #names() == 0 then
				S.say(`Nothing is called "{words}".`)
				p.words, p.list = "", nil
			end
			S.row(3)
			T.look(3)
		end)
	end

	function T.remove()
		local x, i = one()
		if x then
			S.remember("")
			table.remove(list(), i)
			choose(nil)
			S.row(1)
			S.say(`{x.name} removed.`)
			S.changed()
		end
	end
	local function twin(x)
		local sc, y = scene(), table.clone(x)
		sc.n += 1
		y.n, y.me = sc.n, nil
		table.insert(sc.list, y)
		return y
	end
	function T.copy()
		local x = one()
		if x and room(x.kind) then
			S.remember("")
			local y = twin(x)
			local b = box(x.model)
			local ax, ay = Scene.axis("x", x.rz)
			local d = if b then b[4] - b[1] + 0.2 elseif x.kind == "lamp" and Glow.about(x).shape == "line" then x.long + 0.2 else 1
			y.x += ax * d
			y.y += ay * d
			drop(y)
			choose(y)
			S.changed()
		end
	end
	function T.copies()
		local x = one()
		if not x or not room(x.kind, T.count) then
			return
		end
		S.remember("")
		local b = box(x.model)
		local rx, ry = Scene.axis("x", x.rz)
		local ax, ay = Scene.axis("y", x.rz)
		local gap = if T.pattern == 4 and b then math.max(0.05, b[6] - b[3]) else T.gap
		for _, o in Scene.copies(T.pattern, T.count, gap) do
			local y = twin(x)
			y.x += rx * o[1] + ax * o[2]
			y.y += ry * o[1] + ay * o[2]
			y.z += o[3]
			y.rz = (y.rz + o[4]) % 360
			if T.pattern ~= 4 then
				drop(y)
			else
				y.snap = false
			end
		end
		S.say(`{T.count} copies made.`)
		S.changed()
	end
	function T.crowd()
		if not room("person", 8) then
			return
		end
		S.remember("")
		local mid = pointed(0.5, 0.5, nil)
		local stand = {}
		for n, g in Things.pose do
			if g[1] == "Stand" or g[1] == "Phone & Camera" then
				for _, r in Scene.group("pose", n) do
					if g[1] == "Stand" or r[2]:find("^Stand") then
						table.insert(stand, r)
					end
				end
			end
		end
		for i = 1, 8 do
			local people = Scene.group("person", math.random(1, 2))
			local r, p = people[math.random(1, #people)], stand[math.random(1, #stand)]
			local x = new("person", r[1], r[2])
			local a = (i + math.random() * 0.6) / 8 * 2 * math.pi
			local d = 1.6 + math.random() * 1.6
			x.x, x.y, x.z = mid.x + math.cos(a) * d, mid.y + math.sin(a) * d, mid.z + FEET
			x.rz = (math.deg(a) + 90 + math.random() * 60 - 30) % 360 -- to the middle
			x.pose, x.pose_name = p[1], p[2]
			drop(x)
			table.insert(list(), x)
		end
		S.say("Eight people added. Point at one and click to change them.")
		S.changed()
	end

	-- A whole scenario around the dot, as the camera looks.
	function T.act_set()
		local set = Acts.SETS[T.act]
		local people, cars = Acts.count(set, "person"), Acts.count(set, "car")
		if not room("prop", #set[3]) or people > 0 and not room("person", people) or cars > 0 and not room("car", cars) then
			return
		end
		S.remember("")
		local mid, h = pointed(0.5, 0.5, nil), S.cam().heading
		local ax, ay = ahead(h)
		for _, p in set[3] do
			local r = if p[1] == "person" then Acts.someone(p[2]) else Acts.find(p[1], p[2])
			if r then
				local x = new(p[1], r[1], r[2])
				x.x, x.y, x.z = mid.x + ay * p[3] + ax * p[4], mid.y - ax * p[3] + ay * p[4], mid.z + (if p[1] == "person" then FEET else 0)
				x.rz = (h + p[5]) % 360
				local pose = Acts.pose(p[6])
				if pose then
					x.pose, x.pose_name = pose[1], pose[2]
				end
				drop(x)
				table.insert(list(), x)
			end
		end
		S.say(`{set[1]} is set up. Click on anything to change it.`)
		S.changed()
	end
	function T.does_set() -- everybody of the scene
		local d, n = Acts.DOES[T.does], 0
		S.remember("")
		for _, x in list() do
			if x.kind == "person" then
				local pose = Acts.pose("@" .. d[1])
				x.pose, x.pose_name = pose[1], pose[2]
				n += 1
			end
		end
		S.say(if n > 0 then `{d[1]}: {n} people.` else "There are no people in your scene yet.")
		S.changed()
	end
	function T.face_all()
		S.remember("")
		local mid, n = pointed(0.5, 0.5, nil), 0
		for _, x in list() do
			if x.kind == "person" then
				x.rz = math.deg(math.atan2(-(mid.x - x.x), mid.y - x.y)) % 360
				n += 1
			end
		end
		S.say(if n > 0 then "Everybody looks at the dot." else "There are no people in your scene yet.")
		S.changed()
	end
	-- Somebody of the recording becomes one of the scene, where they are now: from then on they do as told. `x`: the target, `at`: where.
	function T.adopt(x, at): any
		if type(x.model) ~= "string" then
			return nil
		end
		local y = new("person", x.model, if x.name and x.name ~= "" then x.name else "From the Clip")
		y.x, y.y, y.z, y.rz, y.preset = at.x, at.y, at.z, (at.heading or 0) % 360, x.preset
		table.insert(list(), y)
		return y
	end
	T.room = room

	---------------------------------------------------------------- what they have on

	function T.outfit_step(x, way: number) -- of the game's own people: the ones seen so far, then one the game picks
		local known = T.outfits[x.model] or {}
		local i = x.preset and table.find(known, x.preset) or #known
		S.remember("thing outfit")
		if way < 0 or i < #known then
			x.preset = known[math.clamp(i + way, 1, math.max(1, #known))] or x.preset
		else
			T.rolls = T.rolls or {}
			T.rolls[x.n] = 4
			x.roll, x.preset = (x.roll or 0) + 1, nil
		end
		S.changed()
	end
	function T.change_all()
		S.remember("")
		T.rolls = T.rolls or {}
		for _, x in list() do
			if x.kind == "person" and x.sex then
				Wear.random(x, false)
			elseif x.kind == "person" then
				T.rolls[x.n] = 3
				x.roll, x.preset = (x.roll or 0) + 1, nil
			end
		end
		S.say("Everybody gets other clothes.")
		S.changed()
	end
	function T.custom(x, i: number) -- 1: one of the game's own again, 2: a man, 3: a woman of one's own
		S.remember("")
		if i == 1 then
			local was = x.was or { Scene.group("person", 1)[1][1], Scene.group("person", 1)[1][2] }
			x.model, x.name, x.preset, x.sex, x.wears, x.was, x.me = was[1], was[2], was[3], nil, nil, nil, nil
		else
			if not x.sex then
				x.was = { x.model, x.name, x.preset }
			end
			x.sex, x.preset, x.me = if i == 3 then "f" else "m", nil, nil
			x.model, x.name = Wear.model(x.sex), if i == 3 then "Custom Woman" else "Custom Man"
			Wear.random(x, true)
		end
		S.changed()
	end
	function T.me() -- oneself, in one's own clothes, to change them
		for _, x in list() do
			if x.me then
				choose(x)
				T.dress = true
				return S.row(1)
			end
		end
		local ok, st = pcall(call, "xel_character", "standing")
		local sex, wears = Wear.read(ok and type(st) == "table" and st.model, ok and type(st) == "table" and st.pieces)
		if not sex then
			return S.say("Only a character with a face of its own can change clothes here.")
		elseif not room("person") then
			return
		end
		S.remember("")
		local x = new("person", Wear.model(sex), "Me")
		x.me, x.sex, x.wears = true, sex, wears
		local there = S.take_me() -- where the recorded one stands, who is gone then
		if there then
			x.x, x.y, x.z, x.rz = there.x, there.y, there.z, (there.heading or 0) % 360
		else
			put(x, (pointed(0.5, 0.5, nil)))
		end
		table.insert(list(), x)
		choose(x)
		T.dress = true
		S.row(1)
		S.say("Left and right change each piece. You stand still now: choose a pose for yourself after.")
		S.changed()
	end
	-- A colour row above can come or go with a step (a dress goes off for a top): the one that was changed stays chosen.
	local function stay(x, label: string, to)
		local i = 2
		for _, p in Wear.PARTS do
			if Wear.has(x.sex, p[1]) then
				i += 1
				if label == p[2] then
					break
				end
				local _, many = Wear.colours(x, p[1])
				i += if many > 1 then 1 else 0
			end
		end
		(to or S.stay)(i)
	end
	-- `done` and `to` (the row to stay on): for one who isn't of the scene.
	local function dress_rows(x, K, done, to)
		local out = {
			K.action("Done", "Back to the rest: pose, place, movement.", done or function() T.dress = false S.row(1) end),
			K.action("Random Clothes", "Something else from head to toe.", function() S.remember("") Wear.random(x, false) S.changed() end),
		}
		for _, p in Wear.PARTS do
			local part, label = p[1], p[2]
			if Wear.has(x.sex, part) then
				table.insert(out, { label = label, help = "Left and right: another one.", kind = "choice", show = function() return Wear.show(x, part) end, go = function(way)
					S.remember("wear " .. part)
					Wear.step(x, part, way)
					stay(x, label, to)
					S.changed()
				end })
				local _, many = Wear.colours(x, part)
				if many > 1 then
					table.insert(out, { label = `{label}: Colour`, help = "The same one in another colour.", kind = "choice", show = function() local c, n = Wear.colours(x, part) return `{c} of {n}` end, go = function(way)
						S.remember("colour " .. part)
						Wear.colour(x, part, way)
						S.changed()
					end })
				end
			end
		end
		return out
	end

	T.dress_rows = dress_rows

	local WHY = { miss = "There is nothing at the dot.", ambiguous = "Several of these stand together: one alone can't be told apart.", unsupported = "This can't be taken away.", protected = "Parked cars go in the Street tab: Parked Cars." }
	local function street() -- the city's thing at the dot in the middle
		local ok, part, why = pcall(props.world_part, 150)
		if not ok or type(part) ~= "table" or type(part.hide) ~= "table" then
			S.say(WHY[ok and why or ""] or "That is part of the city itself. Try a loose thing.")
			return nil
		end
		return part
	end
	function T.take() -- one like that, of one's own
		local part = room("prop") and street()
		if not part then
			return
		end
		local name = "From the Street"
		for n in Things.prop do
			for _, r in Scene.group("prop", n) do
				if r[1] == part.model then
					name = r[2]
				end
			end
		end
		S.remember("")
		local x = new("prop", part.model, name)
		local cam = S.cam()
		local ax, ay = ahead(cam.heading)
		x.x, x.y, x.z = part.pos[1] - ax * 1.5, part.pos[2] - ay * 1.5, part.pos[3]
		if type(part.rot) == "table" then
			x.rx, x.ry, x.rz = part.rot[1], part.rot[2], part.rot[3] % 360
		end
		table.insert(list(), x)
		choose(x)
		S.row(1)
		S.say(`{name} copied. Drag the arrows to move it.`)
		S.changed()
	end
	function T.vanish()
		local part = street()
		if part then
			S.remember("")
			local sc = scene()
			sc.n += 1
			table.insert(sc.gone, { n = sc.n, model = part.model, x = part.hide[1], y = part.hide[2], z = part.hide[3], entity = part.entity == true })
			S.say("Deleted from this clip. Undo brings it back.")
			S.changed()
		end
	end
	function T.unvanish()
		S.remember("")
		scene().gone = {}
		S.changed()
	end
	function T.empty()
		S.remember("")
		scene().list = {}
		choose(nil)
		S.changed()
	end

	function T.set(id: string, v)
		local x = one()
		if x then
			S.remember("thing" .. id)
			x[id] = v
			if id == "move" or id == "who" then
				if x.move == 7 then
					Scene.hold(x, S.at(), S.where)
				end
			elseif id == "snap" and v or id == "rz" and x.snap and (x.rx ~= 0 or x.ry ~= 0) then
				drop(x)
			end
			S.changed()
		end
	end
	function T.shift(away: number, right: number, up: number) -- as the camera sees it
		local x = one()
		if x then
			S.remember("thing move")
			local ax, ay = ahead(S.cam().heading)
			x.x += ax * away + ay * right
			x.y += ay * away - ax * right
			x.z += up
			if up ~= 0 then
				x.snap = false
			else
				drop(x)
			end
			if x.move == 7 then
				Scene.hold(x, S.at(), S.where)
			end
			S.changed()
		end
	end
	-- Moved with the keys or the sticks, a frame at a time: ahead, side, up and turn are -1 to 1, as the camera sees it.
	function T.steer_on()
		local x = one()
		if x and not T.pick then
			S.remember("")
			T.steer, T.dress, T.carry = { n = x.n, was = table.clone(x) }, false, false
			S.changed()
		end
	end
	function T.steer_off(back: boolean?)
		local x, was = one(), T.steer
		T.steer = nil
		if back and was and x and x.n == was.n then
			for _, id in { "x", "y", "z", "rx", "ry", "rz", "snap" } do
				x[id] = was.was[id]
			end
			if x.move == 7 then
				Scene.hold(x, S.at(), S.where)
			end
		end
		S.changed()
	end
	function T.steer_by(away: number, right: number, up: number, turn: number, slow: boolean, dt: number)
		local x = one()
		if not T.steer or not x or x.n ~= T.steer.n then
			T.steer = nil
			return
		elseif away == 0 and right == 0 and up == 0 and turn == 0 then
			return
		end
		local quick = (if slow then 0.3 elseif x.kind == "car" then 3 else 1.6) * dt
		local ax, ay = ahead(S.cam().heading)
		x.x += (ax * away + ay * right) * quick
		x.y += (ay * away - ax * right) * quick
		x.z += up * quick * 0.5
		if turn ~= 0 then
			x.rz = (x.rz + turn * (if slow then 25 else 110) * dt) % 360
		end
		if up ~= 0 then
			x.snap = false
		elseif away ~= 0 or right ~= 0 then
			drop(x)
		end
		if x.move == 7 then
			Scene.hold(x, S.at(), S.where)
		end
		S.changed()
	end
	function T.here(quiet: boolean?)
		local x = one()
		if x then
			S.remember(if quiet then "carry" else "")
			loose(x, true)
			put(x, (pointed(0.5, 0.5, x)))
			loose(x, false)
			S.changed()
		end
	end
	function T.step(way: number)
		local all = list()
		if #all > 0 then
			local _, i = one()
			choose(all[((i or (if way > 0 then 0 else 1)) - 1 + way) % #all + 1])
		end
	end
	function T.mood_set()
		local m, c = Scene.MOODS[T.mood], S.here()
		S.remember("")
		c.scene.sky.time, c.scene.sky.weather, c.scene.sky.fog = m[2], m[3], m[7] or 0
		c.fx.style, c.fx.style_power = m[4], m[5]
		for id, v in Studio.PICTURE do
			c.fx[id] = m[6][id] or v
		end
		S.say(`{m[1]}. Fine-tune it in Sky, Effects and Filters.`)
		S.changed()
	end

	---------------------------------------------------------------- the arrows and rings in the picture

	local function project(flat)
		local ok, out = pcall(world.project, flat)
		return if ok and type(out) == "table" then out else {}
	end
	local IDS = { "x", "y", "z" }
	local TURNS = { x = "rx", y = "ry", z = "rz" }
	local RING = 28
	local function long(x): number -- of an arrow: as large on the screen wherever it is
		local cam = S.cam()
		local d = math.sqrt((x.x - cam.x) ^ 2 + (x.y - cam.y) ^ 2 + (x.z - cam.z) ^ 2)
		return math.max(0.05, d * math.tan(math.rad(cam.fov / 2)) * 0.26)
	end
	-- What the page draws: {mode, at = {u, v}, lines = {{id, u, v, ...}}}.
	function T.gizmo()
		local x = one()
		if not x or T.pick and T.pick.kind == "pose" then
			return nil
		end
		local px, py, pz = Scene.at(x, math.max(0, S.at() - S.from()) / 1000, S.at(), S.where)
		local at = { x = px, y = py, z = pz }
		local l = long(at)
		local flat, lines = { px, py, pz }, {}
		local ids = if x.kind == "person" and T.mode == "turn" then { "z" } else IDS
		for _, id in ids do
			local ax, ay, az = Scene.axis(id, x.rz)
			if T.mode == "move" then
				table.insert(flat, px + ax * l)
				table.insert(flat, py + ay * l)
				table.insert(flat, pz + az * l)
			else
				local bx, by, bz = Scene.axis(if id == "x" then "y" else "x", x.rz)
				local cx, cy, cz = Scene.axis(if id == "z" then "y" else "z", x.rz)
				for i = 0, RING do
					local a = i / RING * 2 * math.pi
					local c, s = math.cos(a) * l, math.sin(a) * l
					table.insert(flat, px + bx * c + cx * s)
					table.insert(flat, py + by * c + cy * s)
					table.insert(flat, pz + bz * c + cz * s)
				end
			end
		end
		local seen = project(flat)
		if not seen[2] or seen[1] < 0 and seen[2] < 0 then
			return nil
		end
		local n, each = 3, (if T.mode == "move" then 1 else RING + 1) * 2
		for i, id in ids do
			local line = { id }
			for j = n, n + each - 1 do
				table.insert(line, math.floor((seen[j] or -1) * 10000 + 0.5) / 10000)
			end
			n += each
			lines[i] = line
		end
		return { mode = T.mode, at = { math.floor(seen[1] * 10000 + 0.5) / 10000, math.floor(seen[2] * 10000 + 0.5) / 10000 }, lines = lines, held = T.drag and T.drag.id }
	end
	function T.grab(id: string, u: number, v: number)
		local x = one()
		if not x then
			return
		end
		S.remember("")
		local d = { id = id, u = u, v = v, was = table.clone(x), l = long(x) }
		if id ~= "c" then
			local ax, ay, az = Scene.axis(id, x.rz)
			local p = project({ x.x, x.y, x.z, x.x + ax * d.l, x.y + ay * d.l, x.z + az * d.l })
			local wide, cam = S.ratio(), S.cam()
			d.cu, d.cv = (p[1] or 0.5) * wide, p[2] or 0.5
			d.su, d.sv = ((p[3] or 0.5) - (p[1] or 0.5)) * wide, (p[4] or 0.5) - (p[2] or 0.5)
			d.away = if (x.x - cam.x) * ax + (x.y - cam.y) * ay + (x.z - cam.z) * az > 0 then -1 else 1
		else
			loose(x, true)
		end
		T.drag = d
	end
	function T.pull(u: number, v: number, step: boolean)
		local x, d = one(), T.drag
		if not x or not d or x.n ~= d.was.n then
			return
		end
		local wide = S.ratio()
		if d.id == "c" then
			put(x, (pointed(u, v, x)))
			if not x.snap then
				x.rx, x.ry, x.rz = d.was.rx, d.was.ry, d.was.rz
			end
		elseif T.mode == "move" then
			local q = d.su * d.su + d.sv * d.sv
			if q < 1e-6 then
				return -- it points straight at the camera
			end
			local far = clamp(((u - d.u) * wide * d.su + (v - d.v) * d.sv) / q * d.l, -300, 300)
			if step then
				far = math.floor(far * 2 + 0.5) / 2
			end
			local ax, ay, az = Scene.axis(d.id, d.was.rz)
			x.x, x.y, x.z = d.was.x + ax * far, d.was.y + ay * far, d.was.z + az * far
			if d.id == "z" then
				x.snap = false
			else
				loose(x, true)
				drop(x)
			end
		else
			local a = math.atan2(-(v - d.cv), u * wide - d.cu) - math.atan2(-(d.v - d.cv), d.u * wide - d.cu)
			local turned = math.deg(a) * d.away
			if step then
				turned = math.floor(turned / 15 + 0.5) * 15
			end
			local id = TURNS[d.id]
			local to = d.was[id] + turned
			x[id] = if id == "rz" then to % 360 else (to + 180) % 360 - 180
			if id ~= "rz" then
				x.snap = false
			end
		end
		if x.move == 7 then
			Scene.hold(x, S.at(), S.where)
		end
		S.changed()
	end
	function T.let_go()
		local x = one()
		if x then
			loose(x, false)
			if T.drag and T.drag.id == "z" and T.mode == "move" then
				S.say("Lifted: Snap on Surface is off for it now.")
			end
		end
		T.drag = nil
		S.changed()
	end
	local function nearest(u: number, v: number, off: number) -- of what was put here, the one at that place of the picture
		local all, flat = list(), {}
		for _, x in all do
			local px, py, pz = Scene.at(x, math.max(0, S.at() - S.from()) / 1000, S.at(), S.where)
			local b = boxes[x.model]
			table.insert(flat, px)
			table.insert(flat, py)
			table.insert(flat, pz + (if b then (b[3] + b[6]) / 2 else 0))
		end
		local best, wide = nil, S.ratio()
		for from = 1, #all, 20 do -- a few at a time
			local part = table.move(flat, from * 3 - 2, math.min(#all, from + 19) * 3, 1, {})
			local seen = project(part)
			for i = 1, #part / 3 do
				local d = math.sqrt((((seen[i * 2 - 1] or -9) - u) * wide) ^ 2 + ((seen[i * 2] or -9) - v) ^ 2)
				if d < off then
					best, off = all[from + i - 1], d
				end
			end
		end
		return best
	end
	-- Whatever is at the dot is gone: what was put here, who was recorded, or a loose thing of the city.
	function T.erase()
		local x = nearest(0.5, 0.5, 0.04)
		if x then
			S.remember("")
			table.remove(list(), table.find(list(), x) or 0)
			S.say(`{x.name} removed.`)
			return S.changed()
		end
		local cam, hit, sure = S.cam(), pointed(0.5, 0.5, nil)
		local far = if sure then math.sqrt((hit.x - cam.x) ^ 2 + (hit.y - cam.y) ^ 2 + (hit.z - cam.z) ^ 2) else 80
		if not S.hide_recorded(far) then
			T.vanish()
		end
	end
	function T.click(u: number, v: number): boolean -- on something in the picture: that one is chosen
		local best = nearest(u, v, 0.07)
		if best then
			choose(best)
			S.row(1)
		end
		return best ~= nil
	end

	---------------------------------------------------------------- the rows

	function T.rows(K) -- K: the kinds of rows of rows.luau
		local p = T.pick
		if p then
			local all = names()
			local out = {
				{ label = "Group", kind = "choice", show = function() return if p.words ~= "" then `"{p.words}"` else Things[p.kind][p.group][1] end, go = T.group_step, help = "Left and right: another group." },
				K.action("Search", "Find one by its name.", T.search, function() return `{#all} here` end),
			}
			local help = if p.kind == "pose" then "Up and down shows each pose. Enter keeps it. Not every pose suits everybody." else "Up and down shows each one in the picture. Enter keeps it."
			for i, r in all do
				out[i + 2] = { label = r[2], kind = "model", show = function() return if p.x and (if p.kind == "pose" then p.x.pose else p.x.model) == r[1] then "\u{2022}" else "" end, press = T.keep, help = help }
			end
			return out
		end
		local x = one()
		local WHAT = { prop = "prop", person = "person", car = "car", air = "smoke", lamp = "light" }
		local all = list()
		if not x then
			local out = {
				K.action("Add Prop", "4,700 things: furniture, lights, signs, food, barriers. It is put where the dot is.", function() T.add("prop") end),
				K.action("Add Person", "Anybody of the city, or an animal, with a pose of your choice.", function() T.add("person") end),
				K.action("Add Car", "Any car, bike, boat, plane or helicopter.", function() T.add("car") end),
				{ label = "Add Smoke", help = "Left and right: which kind. Press: it is put where the dot is.", kind = "choice", show = function() return Air.KINDS[T.smoke or 1].name end, go = function(way) T.smoke = ((T.smoke or 1) - 1 + way) % #Air.KINDS + 1 end, press = function() T.add_air(T.smoke or 1) end },
				{ label = "Add Light", help = "Left and right: LED and neon tubes, poles, rings, lamps, signs. Press: it is put where the dot is.", kind = "choice", show = function() return Glow.KINDS[T.lamp or 1].name end, go = function(way) T.lamp = ((T.lamp or 1) - 1 + way) % #Glow.KINDS + 1 end, press = function() T.add_lamp(T.lamp or 1) end },
				K.action("Add a Crowd", "Eight different people around the dot, each doing something.", T.crowd),
				K.action("Change My Clothes", "You, in what you have on now: change every piece, your hair and your face. Only in this clip.", T.me),
				{ label = "Scenario", help = Acts.SETS[T.act][2] .. " Press to set it up at the dot.", kind = "choice", show = function() return Acts.SETS[T.act][1] end, go = function(way) T.act = (T.act - 1 + way) % #Acts.SETS + 1 end, press = T.act_set },
				K.action("Copy From the Street", "Aim the dot at a thing of the city: you get one like it, to put anywhere.", T.take),
				K.action("Delete From the World", "Aim the dot at a person, a car or a loose thing of the city: it is gone in this clip. Also with Del, while you fly too.", T.erase),
			}
			if #scene().gone > 0 then
				table.insert(out, K.action("Bring It All Back", "The things of the city that you deleted are there again.", T.unvanish, function() return tostring(#scene().gone) end))
			end
			if #all > 0 then
				table.insert(out, { label = "Change One", help = "Goes through all you put here. Or click on one in the picture.", kind = "choice", show = function() return `{#all} here` end, go = T.step, press = function() T.step(1) end })
				if count("person") > 0 then
					table.insert(out, { label = "Everybody Does", help = "Press: all people of your scene do that.", kind = "choice", show = function() return Acts.DOES[T.does][1] end, go = function(way) T.does = (T.does - 1 + way) % #Acts.DOES + 1 end, press = T.does_set })
					table.insert(out, K.action("Everybody Looks Here", "All people of your scene turn to the dot.", T.face_all))
					table.insert(out, K.action("Everybody Changes Clothes", "All people of your scene get something else to wear.", T.change_all))
				end
				table.insert(out, K.action("Scene in Every Clip", "The same scene and sky in all clips of this project.", S.everywhere))
				table.insert(out, K.action("Clear the Scene", "Takes all of it away. (Undo brings it back)", T.empty))
			end
			return out
		end
		if T.dress and x.sex then
			return dress_rows(x, K)
		end
		local function get(id)
			return function() return x[id] end, function(v) T.set(id, v) end
		end
		local function mover(label, help, away, right, up, show)
			return { label = label, help = help, kind = "choice", show = show or function() return "" end, go = function(way) T.shift(away * way, right * way, up * way) end }
		end
		local function degrees(v): string
			return `{math.floor(v + 0.5)}\u{b0}`
		end
		local snap_get, snap_set = get("snap")
		local out = {
			{ label = "Thing", help = if x.model == "" then "Left and right: the next one of your scene." else "Left and right: the next one of your scene. Press: another model for this one.", kind = "choice", show = function() return x.name end, go = T.step, press = function()
				if x.model == "" then
					return T.step(1)
				end
				S.remember("")
				start_pick(x.kind, x)
			end },
			K.choice("Arrows", "Drag the arrows, or the middle to slide it over things. Turn: drag the rings. (R)", { "Move", "Turn" }, function() return if T.mode == "move" then 1 else 2 end, function(i) T.mode = if i == 1 then "move" else "turn" end),
			K.action("Move With Keys", "WASD moves it, Q and E lower and raise it, R and F turn it, Shift slowly. (G)", T.steer_on),
			K.switch("Snap on Surface", "It lies on what is under it: floor, table, roof, slope. On a wall, a prop hangs.", snap_get, snap_set),
			K.switch("Carry With Camera", "Fly the camera: it goes wherever the dot points. Off: it stays there.", function() return T.carry end, function(v)
				T.carry = v
				if v then
					S.edit(true)
				end
			end),
		}
		if x.kind == "person" then
			table.insert(out, K.action("Pose", "Sitting, leaning, dancing, smoking, on the phone, working out: 700 of them.", function() S.remember("") start_pick("pose", x) end, function() return x.pose_name or "Standing" end))
			table.insert(out, K.choice("Custom Person", "Man or Woman: becomes somebody whose face and every piece of clothing you choose.", { "Off", "Man", "Woman" }, function() return if not x.sex then 1 elseif x.sex == "m" then 2 else 3 end, function(i) T.custom(x, i) end))
			if x.sex then
				table.insert(out, K.action("Clothes and Face", "Every piece: top, pants, shoes, hat, glasses, hair, tattoos and more.", function() T.dress = true S.row(1) end))
				table.insert(out, K.action("Random Clothes", "Something else from head to toe.", function() S.remember("") Wear.random(x, false) S.changed() end))
			else
				table.insert(out, { label = "Outfit", help = "Left and right: other clothes. The city's people wear whole outfits, and some come with another face.", kind = "choice", show = function()
					local i = x.preset and table.find(T.outfits[x.model] or {}, x.preset)
					return if i then tostring(i) else "..."
				end, go = function(way) T.outfit_step(x, way) end })
			end
			if x.pose then
				table.insert(out, K.action("No Pose", "Just stands there.", function() S.remember("") x.pose, x.pose_name = nil, nil S.changed() end))
			end
		end
		if x.kind == "air" then
			local names = {}
			for i, k in Air.KINDS do
				names[i] = k.name
			end
			local function metres(v): string
				return string.format("%.1f m", v)
			end
			local function row(id: string, label: string, help: string, low: number, high: number, step: number, show)
				local got, put_ = get(id)
				table.insert(out, K.slider(label, help, low, high, step, got, put_, show or K.percent))
			end
			table.insert(out, 2, K.choice("Kind", Air.about(x).help, names, function() return x.air end, function(i)
				S.remember("")
				Air.become(x, i)
				S.changed()
			end))
			row("amount", "Amount", "How thick it is.", 5, 100, 5)
			row("wide", "Width", "How far it spreads.", 0.2, 40, 0.2, metres)
			row("high", "Height", "How high it rises.", 0.2, 40, 0.2, metres)
			row("hue", "Colour", "Its colour. Turn up Colour Strength to see it.", 0, 355, 5, function(v) return if x.strength == 0 then "Grey" else Studio.hue_name(v) end)
			row("strength", "Colour Strength", "0% is plain grey or white.", 0, 100, 5)
			row("bright", "Brightness", "0% is black, 100% is white.", 0, 100, 5)
			row("wind", "Wind", "How fast it drifts away. Turn says which way.", 0, 100, 5)
		end
		if x.kind == "lamp" or x.kind == "prop" then
			local power_get, power_set = get("power")
			local hue_get, hue_set = get("hue")
			local strong_get, strong_set = get("strength")
			local blink_get, blink_set = get("blink")
			local ours, at = x.kind == "lamp", 2
			local function row(r)
				if ours then
					table.insert(out, at, r)
					at += 1
				else
					table.insert(out, r)
				end
			end
			if ours then
				local names, ids = {}, {}
				for i, k in Glow.KINDS do
					if not k.model then
						table.insert(names, k.name)
						table.insert(ids, i)
					end
				end
				row(K.choice("Kind", Glow.about(x).help, names, function() return table.find(ids, x.lamp) or 1 end, function(i)
					S.remember("")
					Glow.become(x, ids[i])
					S.changed()
				end))
				local shape = Glow.about(x).shape
				if shape ~= "bulb" and shape ~= "none" then
					local long_get, long_set = get("long")
					row(K.slider(if shape == "ring" then "Width" elseif shape == "pole" then "Height" else "Length", "How large it is.", 0.2, 15, 0.1, long_get, long_set, function(v) return string.format("%.1f m", v) end))
				end
			end
			row(K.slider(if ours then "Brightness" else "Shines", if ours then "How bright it is." else "Lets this thing shine: a lamp, a sign, a screen, anything.", 0, 100, 5, power_get, power_set, function(v) return if v == 0 then "Off" else K.percent(v) end))
			if ours or x.power > 0 then
				row(K.slider("Light Colour", "Its colour. Turn up Colour Strength to see it.", 0, 355, 5, hue_get, hue_set, function(v) return if x.blink == 5 then "Rainbow" elseif x.strength == 0 then "White" else Studio.hue_name(v) end))
				row(K.slider("Colour Strength", "0% is white.", 0, 100, 5, strong_get, strong_set, K.percent))
				row(K.choice("Shines Like", "Steady, or it pulses, flickers like a broken tube, flashes, or goes through all colours.", Glow.BLINKS, blink_get, blink_set))
			end
			if not ours and x.power > 0 then
				table.insert(out, K.slider("Lamp Height", "Where on it the light is: 0% at its foot, 100% at its top.", 0, 120, 5, function() return x.up * 100 end, function(v) T.set("up", v / 100) end, K.percent))
			end
		end
		local move_get, move_set = get("move")
		local speed_get, speed_set = get("speed")
		local size_get, size_set = get("size")
		table.insert(out, K.choice("Movement", Scene.MOVE_HELP[x.move], Scene.MOVES, move_get, move_set))
		if x.move == 7 then
			table.insert(out, { label = "Target", help = "Who or what it goes with.", kind = "choice", show = function() return S.target_name(x.who or 1) end, go = function(way) T.set("who", S.target_step(x.who or 1, way)) end })
		elseif x.move > 1 then
			table.insert(out, K.slider("Movement Speed", "How fast it goes.", 5, 100, 5, speed_get, speed_set, K.percent))
		end
		if x.move == 3 or x.move == 4 then
			table.insert(out, K.slider(if x.move == 3 then "How High" else "How Wide", "The size of its way.", 0.5, 30, 0.5, size_get, size_set, function(v) return string.format("%.1f m", v) end))
		end
		local rz_get, rz_set = get("rz")
		table.insert(out, mover("Further / Closer", "Away from the camera or towards it.", 0.25, 0, 0))
		table.insert(out, mover("Left / Right", "To the side, as you see it.", 0, 0.25, 0))
		table.insert(out, mover("Up / Down", "Higher or lower. It no longer snaps then.", 0, 0, 0.05))
		table.insert(out, K.slider("Turn", "Which way it faces.", 0, 359, 5, rz_get, rz_set, degrees))
		if x.kind ~= "person" and x.kind ~= "air" then
			local rx_get, rx_set = get("rx")
			local ry_get, ry_set = get("ry")
			table.insert(out, K.slider("Tilt", "Forwards or backwards.", -180, 180, 5, rx_get, rx_set, degrees))
			table.insert(out, K.slider("Lean", "To the side.", -180, 180, 5, ry_get, ry_set, degrees))
		end
		if x.kind == "prop" or x.kind == "car" then
			local alpha_get, alpha_set = get("alpha")
			local solid_get, solid_set = get("solid")
			if x.kind == "prop" then
				local tint_get, tint_set = get("tint")
				table.insert(out, K.slider("Colour Variant", "Some props come in several colours.", 0, 15, 1, tint_get, tint_set, function(v) return if v == 0 then "Its own" else tostring(math.floor(v)) end))
			end
			table.insert(out, K.slider("Visible", "Lower is see-through, like a ghost.", 10, 100, 5, alpha_get, alpha_set, K.percent))
			table.insert(out, K.switch("Solid", "On: other things can stand on it.", solid_get, solid_set))
		end
		table.insert(out, K.action("Put It Here", "Goes to where the dot is.", function() T.here() end))
		table.insert(out, K.action("Duplicate", "Another one beside it. (Ctrl D)", T.copy))
		table.insert(out, K.choice("Copies", "How the copies are laid out.", Scene.PATTERNS, function() return T.pattern end, function(i) T.pattern = i end))
		table.insert(out, K.slider("How Many", "Copies made at once.", 1, 30, 1, function() return T.count end, function(v) T.count = v end, function(v) return tostring(math.floor(v)) end))
		if T.pattern < 4 then
			table.insert(out, K.slider("Distance", "From one to the next.", 0.25, 20, 0.25, function() return T.gap end, function(v) T.gap = v end, function(v) return string.format("%.2f m", v) end))
		end
		table.insert(out, K.action("Make Copies", "A whole row, circle, grid or stack of them.", T.copies))
		table.insert(out, K.action("Remove", `Takes this {WHAT[x.kind]} out of the scene. (Del)`, T.remove))
		table.insert(out, K.action("Done", "Lets go of it, to add the next one. (Esc)", function() T.back() end))
		return out
	end
	function T.sky_rows(K)
		local sky = scene().sky
		local function set(id, v)
			S.remember("sky" .. id)
			sky[id] = v
			S.changed()
		end
		local out = {
			{ label = "Mood", help = "Press: the time, the weather and the look of the picture at once.", kind = "choice", show = function() return Scene.MOODS[T.mood][1] end, go = function(way) T.mood = (T.mood - 1 + way) % #Scene.MOODS + 1 T.mood_set() end, press = T.mood_set },
			K.switch("Own Time", "On: a time of day only for this clip. Off: as in the city now.", function() return sky.time ~= nil end, function(v) set("time", if v then 1140 else nil) end),
		}
		if sky.time then
			table.insert(out, K.slider("Time of Day", "When it is in the clip.", 0, 1435, 15, function() return sky.time end, function(v) set("time", v) end, function(v) return string.format("%02d:%02d", v // 60, v % 60) end))
			table.insert(out, K.slider("Time-Lapse", "Hours fly by while the clip plays.", 0, 120, 5, function() return sky.run end, function(v) set("run", v) end, function(v) return if v == 0 then "Off" else string.format("%.1f h a second", v / 60) end))
		end
		table.insert(out, K.choice("Weather", "Only in this clip. The clouds take a moment to change.", Scene.WEATHERS, function() return sky.weather end, function(i) set("weather", i) end))
		table.insert(out, K.slider("Fog", "Fog over the whole picture, thicker the further away. With Weather on Fog too, it is thickest.", 0, 100, 5, function() return sky.fog end, function(v) set("fog", v) end, function(v) return if v == 0 then "Off" else K.percent(v) end))
		if sky.fog > 0 then
			table.insert(out, K.slider("Fog Starts At", "How far from the camera the air is still clear.", 0, 80, 1, function() return sky.fog_from end, function(v) set("fog_from", v) end, function(v) return `{math.floor(v + 0.5)} m` end))
			table.insert(out, K.slider("Fog Colour", "Its colour. Turn up Fog Colour Strength to see it.", 0, 355, 5, function() return sky.fog_hue end, function(v) set("fog_hue", v) end, function(v) return if sky.fog_strength == 0 then "Grey" else Studio.hue_name(v) end))
			table.insert(out, K.slider("Fog Colour Strength", "0% is plain grey.", 0, 100, 5, function() return sky.fog_strength end, function(v) set("fog_strength", v) end, K.percent))
		end
		table.insert(out, K.action("As in the City", "The city's own time and weather again.", function()
			S.remember("")
			sky.time, sky.run, sky.weather, sky.fog = nil, 0, 1, 0
			S.changed()
		end))
		return out
	end
	return T
end
