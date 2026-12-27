-- Copyright (c) 2026 Vice Republic. MIT License: see LICENSE.
-- The Vice Editor. Records what happens around the player (/record), and films it again with cameras of their own. The launcher (1.0.69)
-- does the recording, puts a clip back on the street and writes the video (`clips`, `camera.place`); what is asked of it, and every
-- menu, is here. The page only draws what `draw` sends it and says what was clicked. Sums of the camera: look.luau. The timeline's: layers.luau.
-- Rows: rows.luau. The picture, the lights and the cars: studio.luau.
-- Projects are kept on the player's own computer, as the clips are: nobody else sees them.

if type(clips) ~= "table" or type(clips.record) ~= "function" or type(camera) ~= "table" or type(camera.place) ~= "function" then
	provide("is_open", function() return false end)
	provide("can", function() return false end)
	return -- an older launcher
end

local clamp = Look.clamp

local open, loaded, from_menu = false, false, false
local page = "menu" -- "menu", "name", "pick", "projects", "manage", "ask", "load", "edit", "run"
local asked_at, opened_at, lost_at = nil, 0, nil
local pad = false -- the last thing used was a controller
local stale, stale_list = false, false
local toast, toast_till = nil, 0
local due, was = {}, {} -- keys held down; the buttons of the controller a tick ago
local menu_at = 1
local ps = false -- PlayStation buttons (Settings)

local projects = store.get("projects")
if type(projects) ~= "table" then
	projects = {}
end
local save_at = nil

local function list_of(x) -- an empty table comes as {} from anywhere
	return if type(x) == "table" then x else {}
end
local function copy(x)
	if type(x) ~= "table" then
		return x
	end
	local out = {}
	for k, v in x do
		out[k] = copy(v)
	end
	return out
end
local tell_after = nil -- to be said once the editor is up again
local function say(text: string, seconds: number?)
	toast, toast_till, stale = text, now() + (seconds or 3.5), true
end
local function time(ms: number): string
	local all = math.floor(ms / 10 + 0.5)
	return string.format("%02d:%02d.%02d", all // 6000, all // 100 % 60, all % 100)
end
local function save(soon: boolean?)
	save_at = now() + (if soon then 0 else 1)
end
local function save_now()
	save_at = nil
	local ok, why = pcall(store.set, "projects", projects)
	if not ok then
		print("the projects were not kept: " .. tostring(why))
		say("Your projects could not be saved.")
	end
end

---------------------------------------------------------------------------
-- The clip on the street, and the camera at it
---------------------------------------------------------------------------

local project, at_clip = nil, 1
local E = nil -- the clip that is open: {n, ms, from, to, at, shown, playing, targets, held, edit, undo, ...}
local shown_view = nil -- the camera of this frame
local tab, row_at = 1, { 1, 1, 1, 1, 1, 1, 1, 1, 1, 1 }
local hidden = false
local speed, aspect, grid = store.get("speed") or Config.speed, 1, false
local set = { mode = "free", who = 1, ease = "smooth" } -- what a new camera starts with
local rows
local LANES = 2 -- the tab with the timeline
local lane, inside = 1, false -- its row (1 camera, 2 action, 3 text, 4 voice); the panel beside it has the arrows
local item = { nil, nil, nil, nil } -- the one chosen in the rows of action, text and voice
-- The voices and faces (a later launcher than 1.0.72). list: the recordings; known: by name; at: the one shown in My Recordings; who: gets the
-- next face; take: the one being made. face: whether faces can be shown; camera: whether one can be recorded on this computer.
local V = { can = type(clips.voices) == "function", face = type(clips.faces) == "function", camera = false, list = {}, known = {}, at = 1, who = 1, take = nil }

-- The photo studio (a later launcher than 1.0.73): the picture's settings and filters, five lights, cars and people, photos.
-- light, who: the ones shown; guide: the dots of what is sharp; ratio: the picture's width by its height; soon: a photo asked for with
-- /photo {since, name}; name: that clip, to be opened; shot: the photo being saved {since, asked}.
local P = { can = type(clips.grade) == "function", light = 1, who = 1, guide = false, ratio = 16 / 9, graded = "", dots = {}, n = 0 }
-- The scene of one's own (scene.luau), with launchers from 1.0.74 on: SCENE is its tab. first: the first row of a long list that is seen.
P.SCENE, P.first = 3, 1

local PLAIN = Layers.PLAIN
local NO_FX = { filter = 1, power = 50, tint = 1, tone = 30, vignette = 0, grain = 0, lines = 0, bars = 1, fade_in = 0, fade_out = 0 }

local function new_clip(name: string, ms: number)
	return Scene.fit(Studio.fit(Layers.fit({ name = name, ms = ms, from = 0, to = ms, rate = 100, fx = copy(NO_FX) })))
end
local function here() -- the clip in the project
	return project.clips[at_clip]
end
function V.lay() -- the launcher plays those of the open clip
	if not V.can then
		return
	end
	local out, faces = {}, {}
	for _, x in here().voices do
		local k = V.known[x.name]
		if k and k.sound then
			table.insert(out, { name = x.name, at = x.t, from = x.from, len = x.len, volume = x.volume / 100 })
		end
		if k and k.face and x.face > 0 then
			table.insert(faces, { name = x.name, at = x.t, from = x.from, len = x.len, who = x.who, strength = x.face / 100 })
		end
	end
	local ok, good, why = pcall(clips.voices, out)
	if not (ok and good) then
		print("the voices are not heard: " .. tostring(if ok then why else good))
	end
	if V.face then
		ok, good, why = pcall(clips.faces, faces)
		if not (ok and good) then
			print("the faces are not seen: " .. tostring(if ok then why else good))
		end
	end
end
function P.standing(i: number) -- where target `i` stands now, if they are one a scene can take over
	local x = E and E.targets[i]
	if not x or x.person ~= true or type(x.model) ~= "string" or not P.scene then
		return nil
	end
	local ok, at = pcall(clips.target, i, clamp(E.shown, x.from or 0, x.to or E.ms))
	return if ok and type(at) == "table" and at.vehicle ~= true and E.shown >= (x.from or 0) - 300 and E.shown <= (x.to or E.ms) + 300 then at else nil -- nobody is written down at 0.00 yet, nor at the very end
end
function P.lay() -- cars and people other than recorded
	if not P.can or not E then
		return
	end
	local all = Studio.dress(here(), #E.targets)
	if P.scene and type(clips.city) == "function" then
		local st = here().scene.street or {}
		all = Acts.street(st, all, here().wear, E.targets)
		local live = st.live or 1
		pcall(clips.city, { people = live == 2 or live == 4, traffic = live == 3 or live == 4, parked = st.parked ~= 2 })
	end
	if type(clips.wear) == "function" then -- launcher 1.0.75: other clothes on those who move as recorded
		local on_ = {}
		for _, w in here().wear do
			if w.who <= #E.targets and (w.sex and w.wears or w.preset) then
				table.insert(on_, { who = w.who, pieces = if w.sex then Wear.pieces(w) else nil, preset = if w.sex then nil else w.preset })
			end
		end
		local fine, good, why = pcall(clips.wear, on_)
		if not (fine and good) then
			print("their clothes stay as recorded: " .. tostring(if fine then why else good))
		end
	end
	local ok, good, why = pcall(clips.dress, all)
	if not (ok and good) then
		print("cars and people stay as recorded: " .. tostring(if ok then why else good))
	end
end
function P.grade(f) -- the picture of the open clip; nil: as the game draws it
	if not P.can then
		return
	end
	local want, key = if f then Studio.look(f) else nil, ""
	local shafts = if f and P.rays then P.rays(f) else nil
	if shafts then
		want = want or Studio.look(f, true)
		want.rays = shafts
		for _, r in shafts do
			key ..= string.format("%.3f,%.2f,%.4f,%.4f,%.3f;", r.much, r.long, r.x, r.y, r.size or 0)
		end
	end
	local fog = f and P.rays and here().scene and here().scene.sky.fog or 0
	if fog > 0 then -- every light of the city has a glow around it then
		want = want or Studio.look(f, true)
		want.bloom = math.max(want.bloom, fog / 100 * 0.55)
	end
	if want then
		for _, id in { "exposure", "contrast", "highlights", "shadows", "saturation", "warmth", "tint", "gamma", "sharp", "bloom", "flare", "fringe", "isolate", "hue", "width", "filter", "power" } do
			key ..= want[id] .. ","
		end
	end
	if key == P.graded then
		return
	end
	P.graded = key
	local ok, good, why = pcall(clips.grade, want)
	if want and not (ok and good) and not P.told then
		P.told = true
		print("the picture can't be changed: " .. tostring(if ok then why else good))
		say("This computer can't show filters.")
	end
end
function V.read() -- the recordings on the disk
	if not V.can then
		return
	end
	local ok, l = pcall(clips.voice_list)
	V.list, V.known = if ok then list_of(l) else {}, {}
	for _, x in V.list do
		V.known[x.name] = { peaks = list_of(x.peaks), sound = x.sound ~= false, face = V.face and x.face == true }
	end
	V.at = clamp(V.at, 1, math.max(1, #V.list))
end
local function cur() -- its shot at the playhead
	return (Layers.shot(here(), E.at))
end

local function where(who: number, t: number)
	local x = E and E.targets[who]
	if not x then
		return nil
	end
	local ok, at = pcall(clips.target, who, clamp(t, x.from or 0, x.to or E.ms))
	return if ok and type(at) == "table" and at.x then at else nil
end

local function key_here(): number?
	local s = cur()
	if s.angle ~= "own" then
		return nil
	end
	for i, k in s.keys do
		if math.abs(k.t - E.at) <= 25 then
			return i
		end
	end
	return nil
end

-- The camera as it was when it was recorded.
local function recorded(t: number)
	local ok, c = pcall(clips.seen, t)
	if not (ok and type(c) == "table" and c.x) then
		local me = where(1, t) or { x = 0, y = 0, z = 0 }
		c = { x = me.x, y = me.y - 4, z = me.z + 1, pitch = -5, heading = 0, fov = 50 }
	end
	local s = copy(PLAIN)
	for k, v in c do
		s[k] = v
	end
	return s
end
-- No wall between the target and a ready-made angle: it comes closer instead. Asked ten times a second.
local function clear_of_walls(s, sh, t: number)
	local at = where(sh.who, t)
	if not at or type(world) ~= "table" or type(world.raycast) ~= "function" then
		return s
	end
	local x, y, z = s.x - at.x, s.y - at.y, s.z - at.z - 0.5
	local far = math.sqrt(x * x + y * y + z * z)
	if far < 1.2 then
		return s
	end
	local W = E.wall
	if not W or W.shot ~= sh then
		W = { shot = sh, near = 1, want = 1, asked = -1, t = now() }
		E.wall = W
	end
	local t_now = now()
	if t_now - W.asked >= 0.1 then
		local first = W.asked < 0
		W.asked = t_now
		local a = 0.9 / far
		local ok, hit = pcall(world.raycast, { x = at.x + x * a, y = at.y + y * a, z = at.z + 0.5 + z * a }, { x = s.x, y = s.y, z = s.z })
		W.want = 1
		if ok and type(hit) == "table" and type(hit.x) == "number" then
			local gone = math.sqrt((hit.x - at.x) ^ 2 + (hit.y - at.y) ^ 2 + (hit.z - at.z - 0.5) ^ 2)
			if gone > 0.8 and gone < far + 0.5 then -- else it isn't on that line
				W.want = clamp((gone - 0.25) / far, 0.3, 1)
			end
		end
		if first then
			W.near = W.want
		end
	end
	W.near += (W.want - W.near) * clamp((t_now - W.t) * 6, 0, 1)
	W.t = t_now
	s.x, s.y, s.z = at.x + x * W.near, at.y + y * W.near, at.z + 0.5 + z * W.near
	return s
end
local function shot(t: number)
	local sh, _, till = Layers.shot(here(), t)
	if E.held and E.held_for == sh then
		return Look.shot(E.held, t, where)
	elseif sh.angle == "own" then
		return Look.at(sh.keys, t, where) or sh.still and Look.shot(sh.still, t, where) or recorded(t)
	elseif sh.angle ~= "seen" then
		local s = Layers.look(sh.angle, sh.who, t, sh.t, till, where)
		if s then
			return clear_of_walls(s, sh, t)
		end
	end
	return recorded(t)
end
-- The camera whose numbers the rows show: the one held, the keyframe at the playhead, or what is on the screen.
local function view()
	local k = key_here()
	if E.held then
		return E.held
	elseif k then
		return cur().keys[k]
	end
	local s = shown_view or shot(E.shown)
	return setmetatable({ mode = set.mode, who = set.who, ease = set.ease }, { __index = s })
end

local function remember(what: string) -- for Undo; the same slider moved on and on is one step
	if E.last == what and now() - E.last_at < 0.8 and what ~= "" then
		E.last_at = now()
		return
	end
	E.last, E.last_at = what, now()
	local c = here()
	table.insert(E.undo, { shots = copy(c.shots), acts = copy(c.acts), texts = copy(c.texts), voices = copy(c.voices), held = copy(E.held), from = c.from, to = c.to, rate = c.rate, fx = copy(c.fx), studio = copy(c.studio), wear = copy(c.wear), scene = copy(c.scene) })
	if #E.undo > 50 then
		table.remove(E.undo, 1)
	end
end
local function changed()
	local s = cur()
	if E.held and E.held_for == s or #s.keys > 0 then
		s.still = if #s.keys == 0 then copy(E.held) else nil -- without keyframes the held one is the shot's camera
	end
	if s.angle == "own" and #s.keys == 0 and not s.still then
		s.angle = "seen"
	end
	stale = true
	V.lay()
	P.lay()
	save()
end
local function own(s) -- it was a ready-made angle, or as recorded
	if s.angle ~= "own" then
		s.angle, s.keys, s.still = "own", {}, nil
	end
end
local function take_over() -- the camera on the screen, held
	local s = cur()
	local k = Look.hold(shot(E.shown), set.mode, set.who, E.at, where)
	k.ease = set.ease
	own(s)
	E.held, E.held_for = k, s
end
-- What is held belongs to its shot: in another one, that one's camera.
local function settle_shot()
	local s = cur()
	if E.held and E.held_for ~= s then
		E.held, stale = nil, true
	end
	if E.held then
		return
	elseif E.edit then
		take_over()
	elseif s.angle == "own" and #s.keys == 0 and s.still then
		E.held, E.held_for, stale = copy(s.still), s, true
	end
end

local function change(id: string, value: any)
	if value == nil then
		return
	end
	local plain = id == "ease" or id == "who" and view().mode == "free" or id == "mode" and value == "free"
	if id == "ease" or id == "who" or id == "mode" then
		set[id] = value
	end
	local i = key_here()
	if plain and not E.held and not i then
		stale = true
		return
	end
	remember(id)
	if not E.held and not i then
		take_over()
	end
	local k = E.held or cur().keys[i]
	if (id == "mode" or id == "who") and k[id] ~= value then
		local s = Look.shot(k, E.shown, where)
		local mode, who = if id == "mode" then value else k.mode, if id == "who" then value else k.who
		local new = Look.hold(s, mode, who, k.t, where)
		for _, part in { "x", "y", "z", "pitch", "heading", "mode", "who" } do
			k[part] = new[part]
		end
	else
		k[id] = value
	end
	changed()
end

local function pace(c) -- slower where slow motion lies on the timeline
	local want = Layers.rate(c, E.at)
	if want ~= E.rate then
		E.rate = want
		clips.play({ rate = want })
	end
end
local function play(on_: boolean)
	local c = here()
	if on_ then
		if E.at >= c.to - 30 or E.at < c.from then
			E.at = c.from
			clips.play({ at = c.from })
			settle_shot()
		end
		if #cur().keys > 0 then
			E.held = nil
		end
		E.blown = E.at - 1
	end
	E.playing = on_
	E.rate = Layers.rate(c, E.at)
	clips.play({ playing = on_, rate = E.rate, ["until"] = c.to })
	stale = true
end
local function seek(ms: number)
	if #cur().keys > 0 and not E.edit then
		E.held = nil
	end
	E.playing = false
	E.at = clamp(ms, 0, E.ms)
	clips.play({ playing = false, at = E.at })
	settle_shot()
	stale = true
end

local function add_key()
	local c = cur()
	if #c.keys >= Config.most_keys and not key_here() then
		return say(`A shot holds up to {Config.most_keys} keyframes.`)
	end
	remember("")
	local k = if E.held then copy(E.held) else nil
	if not k then
		local i = key_here()
		if i then
			return say("There is a keyframe here already.")
		end
		k = Look.hold(shot(E.shown), set.mode, set.who, E.at, where)
		k.ease = set.ease
	end
	own(c)
	k.t = math.floor(E.at + 0.5)
	for i = #c.keys, 1, -1 do
		if math.abs(c.keys[i].t - k.t) <= 25 then
			table.remove(c.keys, i)
		end
	end
	table.insert(c.keys, k)
	table.sort(c.keys, function(a, b) return a.t < b.t end)
	if not E.edit then
		E.held = nil
	end
	say("Keyframe added.")
	changed()
end
local function delete_key()
	local i = key_here()
	if not i then
		return say("There is no keyframe at the playhead.")
	end
	remember("")
	table.remove(cur().keys, i)
	say("Keyframe removed.")
	changed()
end
local function key_step(way: number)
	local s, _, till = Layers.shot(here(), E.at)
	local to = nil
	for _, k in if s.angle == "own" then s.keys else {} do
		if k.t < s.t or k.t >= till then
			continue
		end
		if way > 0 and k.t > E.at + 25 then
			to = k.t
			break
		elseif way < 0 and k.t < E.at - 25 then
			to = k.t
		end
	end
	if to then
		seek(to)
	end
end
local function undo()
	local u = table.remove(E.undo)
	if not u then
		return
	end
	local c = here()
	c.shots, c.acts, c.texts, c.voices, c.from, c.to, c.rate, c.fx, c.studio, c.wear, c.scene, E.held = u.shots, u.acts, u.texts, u.voices, u.from, u.to, u.rate, u.fx, u.studio, u.wear, u.scene, u.held
	E.held_for, E.last, E.rate, item[2], item[3], item[4] = cur(), nil, nil, nil, nil, nil
	clips.play({ ["until"] = c.to })
	if E.edit and not E.held then
		take_over()
	end
	changed()
end

-- The mouse is the camera's, or the page's pointer.
local function edit(on_: boolean)
	if on_ == E.edit then
		return
	end
	E.edit, stale = on_, true
	pcall(camera.mouse) -- thrown away: what it moved until now
	if on_ then
		if not E.held then
			if cur().angle ~= "own" then
				remember("")
			end
			take_over()
		end
		SetNuiFocus(false, false)
	else
		local i = key_here()
		if i and E.held then -- unmoved: still the keyframe
			local a, b, same = cur().keys[i], E.held, true
			for _, id in { "x", "y", "z", "pitch", "heading", "fov", "roll" } do
				same = same and math.abs(a[id] - b[id]) < 0.001
			end
			if same then
				E.held = nil
			end
		end
		SetNuiFocus(true, true)
		lost_at = nil
		changed()
	end
end

-- The camera flown by hand, this frame.
local function fly(dt: number, held)
	local k = E.held
	local function on_(name: string): number
		return if input.down(name) then 1 else 0
	end
	local ahead, side, up = on_("w") - on_("s"), on_("d") - on_("a"), on_("e") - on_("q")
	local dx, dy = 0, 0
	local ok, mx, my = pcall(camera.mouse)
	if ok and type(mx) == "number" then
		dx, dy = mx * 0.05, my * 0.05
	end
	if held then
		local function stick(v: number): number
			local a = math.abs(v)
			return if a < 0.15 then 0 else math.sign(v) * ((a - 0.15) / 0.85) ^ 1.6
		end
		ahead += stick(held.ly)
		side += stick(held.lx)
		up += (if held.rb then 1 else 0) - (if held.lb then 1 else 0)
		dx += stick(held.rx) * 110 * dt
		dy -= stick(held.ry) * 80 * dt
	end
	if dx == 0 and dy == 0 and ahead == 0 and side == 0 and up == 0 then
		return
	end
	if now() - (E.flown or 0) > 1 then
		remember("")
	end
	E.flown = now()
	local slow = clamp(k.fov / 50, 0.15, 1.3) -- zoomed in, it turns slower
	k.heading = if k.mode == "look" then clamp(k.heading - dx * slow, -60, 60) else (k.heading - dx * slow) % 360
	k.pitch = clamp(k.pitch - dy * slow, if k.mode == "look" then -45 else -89, if k.mode == "look" then 45 else 89)
	local s = Look.shot(k, E.shown, where)
	local x, y, z = Look.ahead(s.pitch, s.heading)
	local h = math.rad(s.heading)
	local mx2, my2, mz2 = x * ahead + math.cos(h) * side, y * ahead + math.sin(h) * side, z * ahead + up
	local far = math.sqrt(mx2 * mx2 + my2 * my2 + mz2 * mz2)
	if far > 0.001 then
		local quick = speed * 0.6 * (if input.down("shift") then 3 else 1) * (if input.down("alt") then 0.25 else 1)
		local step = quick * dt * math.min(far, 1) / far
		k.x, k.y, k.z = clamp(k.x + mx2 * step, -90000, 90000), clamp(k.y + my2 * step, -90000, 90000), clamp(k.z + mz2 * step, -900, 9000)
	end
end

---------------------------------------------------------------------------
-- The effects: the game's filters, and what the page draws over the picture (which the film sees too)
---------------------------------------------------------------------------

local fx_sent, filter_on, words_sent = "", nil, ""
local function filter(name: string?, strength: number?)
	local want = if name then `{name}:{strength}` else nil
	if want == filter_on then
		return
	end
	filter_on = want
	if type(screen) == "table" and type(screen.filter) == "function" then
		pcall(screen.filter, name, if name then { strength = clamp((strength or 50) / 100, 0, 1), ms = 0 } else nil)
	end
end
local function effects(c, black: number?)
	P.grade(if c then c.fx else nil)
	if not c then
		filter(nil)
		if fx_sent ~= "" then
			fx_sent = ""
			SendNUIMessage({ action = "fx" })
		end
		if words_sent ~= "" then
			words_sent = ""
			SendNUIMessage({ action = "words" })
		end
		return
	end
	local words, said = Layers.words(c, E.shown), ""
	for _, x in words do
		said ..= table.concat({ x.text, x.style, x.place, x.colour, x.seen, x.n or "" }, "\1") .. "\2"
	end
	if said ~= words_sent then
		words_sent = said
		SendNUIMessage({ action = "words", list = words })
	end
	local f = c.fx
	filter(Config.filters[f.filter] and Config.filters[f.filter][2], f.power)
	local dark = black or 0
	local left, gone = Layers.length(c, E.at, c.to), Layers.length(c, c.from, E.at)
	if f.fade_in > 0 then
		dark = math.max(dark, 1 - gone / (f.fade_in * 1000))
	end
	if f.fade_out > 0 then
		dark = math.max(dark, 1 - left / (f.fade_out * 1000))
	end
	dark = math.floor(clamp(dark, 0, 1) * 50 + 0.5) / 50
	local _, flash, colour = Layers.over(c, E.shown, shown_view, where)
	flash = math.floor(flash * 30 + 0.5) / 30
	local now_ = table.concat({ f.tint, f.tone, f.vignette, f.grain, f.lines, f.bars, dark, flash, colour }, ",")
	if now_ ~= fx_sent then
		fx_sent = now_
		SendNUIMessage({ action = "fx", tint = Config.tints[f.tint], tone = f.tone, vignette = f.vignette, grain = f.grain, lines = f.lines, bars = Config.bars[f.bars], black = dark, flash = flash, light = Layers.COLOURS[colour] })
	end
end

local lit = {} -- lamps of ours, by name
local function lamps(c)
	if type(light) ~= "table" or type(light.set) ~= "function" then
		return
	end
	local want = {}
	for _, x in if c then Layers.lamps(c, E.shown) else {} do
		local i, a = x[1], x[2]
		local at = Layers.spot(a, E.shown, where)
		if at then
			want[`lamp{i}`] = true
			pcall(light.set, `lamp{i}`, { x = at.x, y = at.y, z = at.z, colour = Layers.RGB[a.colour or 1], range = 14, intensity = if P.can then clamp(Studio.power(a.power), 1, 5000) else clamp(a.power / 5, 1, 20) })
		end
	end
	local points = {}
	P.beams = nil
	if c and P.can then
		points, P.beams = Studio.points(c, E.shown, where, true, P.reach)
		for _, w in c.wear do -- fog lights
			local p = if (w.fog or 1) > 1 and w.show ~= 3 and w.show ~= 4 then where(w.who, E.shown) else nil
			if p and p.vehicle then
				table.move(Air.car(`fog{w.who}`, p, w.fog), 1, 5, #points + 1, points)
			end
		end
	end
	if c and P.can and P.scene and P.scene.lamps then
		local more
		more, P.bars = P.scene.lamps(E.shown, P.idle or 0)
		table.move(more, 1, #more, #points + 1, points)
	else
		P.bars = nil
	end
	P.points = points
	for _, x in points do
		want[x.id] = true
		pcall(light.set, x.id, { x = x.x, y = x.y, z = x.z, colour = x.colour, range = x.range, intensity = x.intensity })
	end
	for id in lit do
		if not want[id] then
			pcall(light.clear, id)
		end
	end
	lit = want
end
local function blast(at, big: boolean, kind: number?): boolean -- `kind`: one of the game's own, with newer launchers
	local ok, went, why = pcall(clips.blast, at, big, kind)
	if not (ok and went) and not E.no_blast then
		E.no_blast = true
		print("no explosion: " .. tostring(if ok then why else went))
	end
	return ok and went == true
end
-- A big one is several, close together and one after the other: {seconds later, x, y, z beside it, the strong kind}.
-- The launcher shows eight in a second at most.
local BIG = { { 0.05, 1.3, 0.4, 0.2, true }, { 0.11, -1.1, 0.9, 0.5, true }, { 0.18, 0.2, -1.4, 1.1, true }, { 0.27, -0.5, -0.4, 2, false }, { 0.38, 0.6, 0.7, 2.8, false } }
local function blow(a): boolean -- an explosion, now
	local at = Layers.spot(a, E.shown, where)
	if not at or type(clips.blast) ~= "function" then
		return false
	end
	if a.kind == "big" then
		for _, b in BIG do
			table.insert(E.fuses, { t = now() + b[1], at = { x = at.x + b[2], y = at.y + b[3], z = at.z + b[4] }, big = b[5], kind = if b[5] then a.blast else nil })
		end
	end
	return blast(at, a.kind == "big", a.blast)
end
local function fuses() -- the rest of the big ones
	for i = #E.fuses, 1, -1 do
		if now() >= E.fuses[i].t then
			local f = table.remove(E.fuses, i)
			blast(f.at, f.big, f.kind)
		end
	end
end
local function action(c)
	if E.playing then
		pace(c)
		for _, a in Layers.due(c, E.blown or E.shown, E.shown) do
			blow(a)
		end
		E.blown = math.max(E.blown or 0, E.shown)
	end
	lamps(c)
end

---------------------------------------------------------------------------
-- Putting a clip on the street
---------------------------------------------------------------------------

local L = nil -- {name, stage = "read" | "place", since, far, done, failed}
local watching = false -- our camera is up

local function look_through(on_: boolean): boolean
	if on_ == watching then
		return true
	end
	local ok, taken = pcall(camera.spectate, on_, false)
	if on_ and not (ok and taken == true) then
		return false
	end
	watching = on_
	if not on_ then
		pcall(camera.clear, 0)
	end
	return true
end

local function leave_clip() -- the city as it is
	V.take = nil
	if P.scene then
		P.scene.clear()
	end
	E, L, shown_view, inside, item[2], item[3], item[4] = nil, nil, nil, false, nil, nil, nil
	effects(nil)
	lamps(nil)
	P.no_air()
	pcall(clips.close)
	look_through(false)
end

local last_place = nil
function P.reach(i: number, a, b): number? -- how far a beam gets; asked ten times a second
	P.reached = P.reached or {}
	local r = P.reached[i]
	if not r or now() - r.t > 0.1 then
		local hit = P.ray(a.x + (b.x - a.x) * 0.3, a.y + (b.y - a.y) * 0.3, a.z + (b.z - a.z) * 0.3, a.x + (b.x - a.x) * 90, a.y + (b.y - a.y) * 90, a.z + (b.z - a.z) * 90)
		r = { t = now(), far = if hit then math.sqrt((hit.x - a.x) ^ 2 + (hit.y - a.y) ^ 2 + (hit.z - a.z) ^ 2) else nil }
		P.reached[i] = r
	end
	return r.far
end
function P.no_air()
	if P.air_on then
		P.air_on, P.cells = false, nil
		SendNUIMessage({ action = "air" })
	end
end
local function place(c, extra)
	local s = extra or shot(E.shown)
	shown_view = s
	local sh = Layers.shot(c, E.shown)
	local track = where(if E.held then E.held.who elseif sh.angle ~= "own" then sh.who else set.who, E.shown)
	if #sh.keys > 0 and sh.angle == "own" and not E.held then
		for _, k in sh.keys do
			if k.t <= E.shown or k == sh.keys[1] then
				track = where(k.who, E.shown) or track
			end
		end
	end
	local shaken = Layers.over(c, E.shown, s, where)
	local lens = Look.lens(s, E.shown, track, shaken)
	P.focus, P.lens = lens.focus, lens
	local ok, taken, why = pcall(camera.place, lens)
	if not (ok and taken) then
		E.failed = (E.failed or 0) + 1
		if E.failed == 60 then
			print("the camera can't be placed: " .. tostring(if ok then why else taken))
		end
	else
		E.failed = 0
	end
	last_place = s
end

local function load_clip(n: number, done: () -> (), failed: (string) -> ())
	at_clip = n
	local c = Scene.fit(Studio.fit(Layers.fit(here())))
	lamps(nil)
	P.no_air()
	P.dress = false
	if P.scene then
		P.scene.clear()
	end
	E, shown_view, inside, item[2], item[3] = nil, nil, false, nil, nil
	pcall(clips.close)
	P.graded = "" -- the launcher forgets the picture with the clip
	L = { name = c.name, stage = "read", since = now(), far = 0, done = done, failed = failed }
	local ok, went, why = pcall(clips.open, c.name)
	if not (ok and went) then
		L = nil
		return failed(tostring(if ok then why else went))
	end
	page, stale = "load", true
end

local function loading(t: number)
	if L.stage == "read" then
		local ok, r = pcall(clips.loading)
		if not ok or type(r) ~= "table" or r.failed then
			local back, why = L.failed, if ok and type(r) == "table" then r.failed else "it went away"
			L = nil
			return back(tostring(why))
		end
		L.far = (tonumber(r.far) or 0) * 0.3
		if not r.ready then
			return
		end
		local c = here()
		c.ms = r.ms
		c.to = clamp(c.to, 100, r.ms)
		c.from = clamp(c.from, 0, c.to - 100)
		E = { n = at_clip, ms = r.ms, at = c.from, shown = c.from, playing = false, targets = list_of(clips.targets()), edit = false, undo = {}, blown = c.from - 1, fuses = {} }
		if set.who > #E.targets then
			set.who = 1
		end
		for _, s in c.shots do
			if s.who > math.max(1, #E.targets) then
				s.who = 1
			end
		end
		clips.play({ playing = false, at = c.from, rate = c.rate / 100, ["until"] = c.to })
		local ok, can = pcall(function() return V.face and clips.face_can() end)
		V.camera, V.who = ok and can == true, 1
		for _, x in c.voices do
			if x.who > math.max(1, #E.targets) then
				x.who = 1
			end
		end
		V.read()
		V.lay()
		P.lay()
		P.who = clamp(P.who, 1, math.max(1, #E.targets))
		settle_shot()
		local first = shot(c.from)
		local far = if last_place then math.sqrt((last_place.x - first.x) ^ 2 + (last_place.y - first.y) ^ 2) else 1e6
		if not look_through(true) then
			local back = L.failed
			leave_clip()
			return back("the camera is taken")
		end
		L.stage, L.since, L.need, stale = "place", t, if far < 120 then 1.2 else 4, true
	end
	-- The street around the camera and the people have to be there.
	local s = clips.state()
	if type(s) ~= "table" then
		local back = L.failed
		L = nil
		return back("it went away")
	end
	E.at, E.shown = s.at, s.shown
	place(here())
	if P.scene then
		P.scene.sync(t)
	end
	local gone = t - L.since
	local there = if s.people > 0 then s.made / s.people else 1
	L.far = math.max(L.far, 0.3 + 0.7 * math.min(gone / L.need, 0.4 + 0.6 * there, 1))
	if gone >= L.need and (there >= 1 and (not P.scene or P.scene.ready()) and (not V.can or clips.voices_ready()) or gone > L.need + 8) then
		if there < 1 then
			print(`{s.made} of {s.people} came for {L.name}`)
		end
		local done = L.done
		L = nil
		done()
	end
end

---------------------------------------------------------------------------
-- Menus
---------------------------------------------------------------------------

local recorded_clips, by_name = {}, {} -- on the disk
local list_at, picked = 1, {} -- the row of a list; the clips ticked, by name
local naming = ""
local writing = nil -- the text of the timeline that is written, not a project's name
local BOARD = { "1234567890", "QWERTYUIOP", "ASDFGHJKL'", "ZXCVBNM,.!" } -- for a controller; under it Space, Delete, Done
local letter, caps = { 5, 10 }, true
local adding = false -- the ticked ones go into the open project
local question = nil -- {title, text, yes, act, back}

local go

local function read_clips()
	local ok, l = pcall(clips.list)
	recorded_clips, by_name = if ok then list_of(l) else {}, {}
	for _, c in recorded_clips do
		by_name[c.name] = c
	end
end
local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
local function when(r): string
	if type(r) ~= "table" or not r[5] then
		return ""
	end
	return string.format("%d %s %d  %02d:%02d", r[3], MONTHS[r[2]] or "?", r[1], r[4], r[5])
end
local function count(n: number, one: string): string
	return if n == 1 then `1 {one}` else `{n} {one}s`
end
local function project_ms(p): number
	local ms = 0
	for _, c in p.clips do
		ms += Layers.length(c, c.from, c.to)
	end
	return ms
end

go = function(to: string)
	page, stale, stale_list, list_at = to, true, true, 1
	if to == "pick" or to == "manage" or to == "menu" then
		read_clips()
	end
	if to == "pick" then
		picked = {}
	end
end

local function to_edit()
	page, stale, hidden = "edit", true, false
	SetNuiFocus(true, true)
	if tell_after then
		say(tell_after, 6)
		tell_after = nil
	end
end
local function open_project(p, n: number?)
	project = p
	if #p.clips == 0 then
		leave_clip()
		return go("menu")
	end
	n = clamp(n or 1, 1, #p.clips)
	load_clip(n, to_edit, function(why)
		print(`{p.clips[n].name} was not opened: {why}`)
		leave_clip()
		go("menu")
		say(if by_name[p.clips[n].name] then "This clip could not be opened." else "A recording of this project is gone. Pick another one.")
	end)
end
local function make_project(name: string, names)
	local p = { name = name, clips = {}, fps = 2, quality = 2 }
	for _, n in names do
		table.insert(p.clips, new_clip(n, by_name[n].ms))
	end
	table.insert(projects, 1, p)
	save(true)
	open_project(p)
end
-- A name that is given by itself, in their language. It is theirs from then on.
local function named(text: string): string
	local ok, own = pcall(call, "vice-lang", "say", text)
	return if ok and type(own) == "string" and own ~= "" then own else text
end
local function free_name(): string
	local n = #projects + 1
	while true do
		local name, taken = named(`Project {n}`), false
		for _, p in projects do
			taken = taken or p.name == name
		end
		if not taken then
			return name
		end
		n += 1
	end
end
local function ask(title: string, text: string, yes: string, back: string, act: () -> ())
	question = { title = title, text = text, yes = yes, back = back, act = act }
	page, list_at, stale = "ask", 2, true
end

local close -- below

local MENU = {
	{ "Create New Project", function()
		if #recorded_clips == 0 then
			return say("Record a clip first.")
		elseif #projects >= Config.most_projects then
			return say("There are too many projects. Delete one first.")
		end
		naming, adding, writing = free_name(), false, nil
		letter, caps = { 5, 10 }, true
		go("name")
	end },
	{ "Load Project", function()
		if #projects == 0 then
			return say("You have no projects yet.")
		end
		go("projects")
	end },
	{ "Clip Management", function()
		if #recorded_clips == 0 then
			return say("Record a clip first.")
		end
		go("manage")
	end },
	{ "Exit ViceEditor", function() close() end },
}
local function menu_text(i: number): string
	local how = `Record with /{Config.command} or hold L3+R3.`
	return ({
		`Start a new project from your recorded clips. Name it, pick the clips, then place cameras, set the look and export.\n\n{count(#recorded_clips, "clip")} recorded. {how}`,
		`Go on with a project you have made.\n\n{count(#projects, "project")} saved.`,
		`Look through your recorded clips and delete the ones you don't need. A clip that is deleted is gone from your projects too.\n\n{count(#recorded_clips, "clip")} recorded. {how}`,
		"Back to the city.",
	})[i]
end

local function chosen_names()
	local names = {}
	for _, c in recorded_clips do -- in the order listed
		if picked[c.name] then
			table.insert(names, c.name)
		end
	end
	return names
end
local function create()
	local names = chosen_names()
	if #names == 0 then
		return say("Pick a clip first.")
	elseif #names + (if adding then #project.clips else 0) > Config.most_clips then
		return say(`A project holds up to {Config.most_clips} clips.`)
	end
	if not adding then
		return make_project(naming, names)
	end
	local n = #project.clips
	for _, name in names do
		table.insert(project.clips, new_clip(name, by_name[name].ms))
	end
	save(true)
	open_project(project, n + 1)
end

---------------------------------------------------------------------------
-- All clips one after the other, on the screen or into a film
---------------------------------------------------------------------------

local R = nil -- {film, list, i, stage, since, name, only}

local function run_over(why: string?)
	local r = R
	R = nil
	if r and r.film then
		pcall(clips.film_stop)
	end
	if page == "load" then -- in between two clips
		L = nil
	end
	tell_after = why
	open_project(project, r and r.back or at_clip)
end
local function run_next()
	local n = R.list[R.i]
	load_clip(n, function()
		page, stale, R.stage, R.since = "run", true, "ready", now()
	end, function(why)
		print(`left out: {why}`)
		R.i += 1
		if R.list[R.i] then
			run_next()
		else
			run_over("A recording of this project is gone.")
		end
	end)
end
local function run(film: boolean, only: boolean)
	if E.edit then
		edit(false)
	end
	local list = {}
	for i in project.clips do
		if not only or i == at_clip then
			table.insert(list, i)
		end
	end
	save_now()
	R = { film = film, list = list, i = 1, stage = "load", back = at_clip, filming = false }
	run_next()
end
local function film_state()
	local ok, f = pcall(clips.film_state)
	return if ok and type(f) == "table" then f else {}
end
local function running(t: number)
	local gone = t - R.since
	if R.film and R.filming then
		local f = film_state()
		if f.failed then
			return run_over("The film stopped: " .. tostring(f.failed) .. ".")
		end
	end
	if R.stage == "ready" then -- the menus are off the picture
		if gone < 0.5 then
			return
		elseif R.film and not R.filming then
			local fps, mbps = if project.fps == 1 then 30 else 60, Config.quality[project.quality][2]
			local ok, file, why = pcall(clips.film, if #R.list == 1 and #project.clips > 1 then `{project.name} {at_clip}` else project.name, fps, mbps)
			if not (ok and file) then
				return run_over("It can't be filmed: " .. tostring(if ok then why else file) .. ".")
			end
			R.filming, R.file, R.stage, R.since = true, file, "first", t
			return
		elseif R.film then
			pcall(clips.film_hold, false)
		end
		R.stage = "play"
		play(true)
	elseif R.stage == "first" then -- its first picture is in
		if (film_state().frames or 0) > 0 or gone > 3 then
			R.stage = "play"
			play(true)
		end
	elseif R.stage == "play" and not E.playing then
		if R.list[R.i + 1] then
			R.i += 1
			if R.film then
				pcall(clips.film_hold, true)
			end
			return run_next()
		elseif not R.film then
			return run_over()
		end
		pcall(clips.film_stop)
		R.stage, R.since, page, stale = "end", t, "load", true
	elseif R.stage == "end" then
		local f = film_state()
		if f.on == false or gone > 60 then
			R.film = false
			run_over(if f.on == false then `Saved: Videos > Vice Republic > {R.file}` else "The film was not finished.")
		end
	end
end

---------------------------------------------------------------------------
-- What the rows ask for
---------------------------------------------------------------------------

local function chosen() -- on the timeline: the list of its row, the item, which one
	local c = here()
	local list = if lane == 2 then c.acts elseif lane == 3 then c.texts elseif lane == 4 then c.voices else nil
	return list, list and item[lane] and list[item[lane]] or nil, item[lane]
end
local function rows_now()
	if tab ~= LANES then
		local list = rows[tab][2]
		if type(list) == "function" then -- the rows of the light or the car shown
			list = list()
			row_at[tab] = clamp(row_at[tab], 1, #list)
		end
		return list
	end
	local _, x = chosen()
	local list = Rows.beside(lane, x)
	row_at[tab] = clamp(row_at[tab], 1, #list)
	return list
end
local function lane_go(way: number)
	lane, row_at[LANES], stale = (lane - 1 + way) % (if V.can then 4 else 3) + 1, 1, true
end
local function item_go(way: number) -- to the next cut, effect or text; the playhead goes with it
	local c = here()
	if lane == 1 then
		local s, n = Layers.shot(c, E.at)
		if way < 0 and E.at > math.max(s.t, c.from) + 60 then
			return seek(math.max(s.t, c.from))
		end
		local to = c.shots[n + way]
		return seek(if to then clamp(to.t, c.from, c.to) elseif way > 0 then c.to else c.from)
	end
	local list, x, i = chosen()
	if #list == 0 then
		return say(if lane == 2 then "No effects yet. Add one." elseif lane == 3 then "No texts yet. Add one." else "No recordings yet. Add one.")
	end
	if x then
		i = clamp(i + way, 1, #list)
	else
		i = if way > 0 then #list else 1
		for j = if way > 0 then #list else 1, if way > 0 then 1 else #list, -way do
			if (list[j].t - E.at) * way >= 0 then
				i = j
			end
		end
	end
	item[lane], row_at[LANES] = i, 1
	seek(list[i].t)
end
-- What the middle of the picture shows, up to 80 m away.
-- What it goes through: people. An effect belongs to the street or a wall, not to who stands in front of it (there is On Target for that).
local function ray(ax, ay, az, bx, by, bz) -- the first thing on a line, if that is where the game says it is
	if type(world) ~= "table" or type(world.raycast) ~= "function" then
		return nil
	end
	local ok, hit = pcall(world.raycast, { x = ax, y = ay, z = az }, { x = bx, y = by, z = bz })
	if not (ok and type(hit) == "table" and type(hit.x) == "number") then
		return nil
	end
	local x, y, z = bx - ax, by - ay, bz - az
	local long = math.sqrt(x * x + y * y + z * z)
	local dx, dy, dz = hit.x - ax, hit.y - ay, hit.z - az
	local far = (dx * x + dy * y + dz * z) / long
	local beside = math.sqrt(math.max(0, dx * dx + dy * dy + dz * dz - far * far))
	return if far > -0.1 and far < long + 1 and beside < 1 then hit else nil
end
P.ray = ray
local function somebody(at): boolean -- stands there, on foot
	for i in E.targets do
		local p = where(i, E.shown)
		if p and p.vehicle ~= true and math.abs(at.z - p.z) < 1.4 and (at.x - p.x) ^ 2 + (at.y - p.y) ^ 2 < 0.9 then
			return true
		end
	end
	return false
end
local function on_ground(x, y, z) -- the street under a place, or as high as it was
	local hit = ray(x, y, z + 1.5, x, y, z - 8)
	return { x = x, y = y, z = if hit then hit.z + 0.1 else z }
end
local function aimed()
	local s = shown_view or shot(E.shown)
	local x, y, z = Look.ahead(s.pitch, s.heading)
	local from = 0.3
	for _ = 1, 6 do
		local hit = ray(s.x + x * from, s.y + y * from, s.z + z * from, s.x + x * 80, s.y + y * 80, s.z + z * 80)
		if not hit then
			break
		elseif not somebody(hit) then
			return { x = hit.x, y = hit.y, z = hit.z + 0.1 }
		end
		from = (hit.x - s.x) * x + (hit.y - s.y) * y + (hit.z - s.z) * z + 1.2
	end
	-- Nothing told: some way ahead, on the ground they stand on.
	local me = where(1, E.shown)
	return { x = s.x + x * 10, y = s.y + y * 10, z = if me then me.z - 0.8 else s.z + z * 10 }
end
-- A new explosion: so far from the one the shot is about that it isn't on top of them, on the far side as the camera sees it.
local function apart(at, far: number)
	local me = where(cur().who or 1, E.shown)
	if not me or (at.x - me.x) ^ 2 + (at.y - me.y) ^ 2 >= far * far then
		return at
	end
	local x, y = Look.ahead(0, (shown_view or shot(E.shown)).heading)
	local wall = ray(me.x + x, me.y + y, me.z + 0.5, me.x + x * far, me.y + y * far, me.z + 0.5)
	if wall and not somebody(wall) then
		return { x = wall.x - x * 0.3, y = wall.y - y * 0.3, z = wall.z }
	end
	return on_ground(me.x + x * far, me.y + y * far, me.z - 0.8)
end
local function item_put(x) -- a new one, chosen at once
	local list = chosen()
	if #list >= Config.most_items then
		return say(`This row holds up to {Config.most_items}.`)
	end
	remember("")
	table.insert(list, x)
	item[lane], row_at[LANES], inside = Layers.sort(list, x), 1, true
	changed()
end
local function item_add(what)
	local t = clamp(math.floor(E.at), 0, E.ms)
	if lane == 3 then
		return item_put({ t = t, len = 3000, text = Config.phrases[1], style = what, place = if what == 2 then 2 else 1, colour = if what == 3 then 2 else 1 })
	end
	local k = Layers.about(Layers.KINDS, what)
	local x = { t = t, len = k.len or 0, kind = what, power = k.power, who = set.who, colour = 1 }
	local at = aimed()
	if what == "boom" or what == "big" then
		at = apart(at, if what == "big" then 7 else 4)
	end
	x.x, x.y, x.z = at.x, at.y, at.z
	item_put(x)
	if (what == "boom" or what == "big") and not E.playing then
		blow(x)
	end
end
local function item_remove()
	if lane == 1 then
		local _, n = Layers.shot(here(), E.at)
		remember("")
		Layers.uncut(here(), n)
		E.held = nil
		settle_shot()
		say("Shot removed.")
	else
		local list, x, i = chosen()
		if not x then
			return say("Pick one on the timeline first.")
		end
		remember("")
		table.remove(list, i)
		item[lane], inside = if #list > 0 then math.min(i, #list) else nil, false
		say("Removed.")
	end
	row_at[LANES] = 1
	changed()
end
local function cut()
	local c = here()
	if #c.shots >= Config.most_items then
		return say(`A clip holds up to {Config.most_items} shots.`)
	end
	remember("")
	local held = if E.held then copy(E.held) else nil
	local n = Layers.cut(c, E.at)
	if not n then
		table.remove(E.undo)
		return say("Too close to another cut. Move the playhead first.")
	end
	E.held = held
	E.held_for = c.shots[n]
	row_at[LANES], inside = 1, true
	say("Cut. Now pick an angle for this shot.")
	changed()
end
local function lane_add()
	if lane == 1 then
		return cut()
	end
	item[lane], row_at[LANES], inside, stale = nil, 1, true, true
end
local function edit_words(x)
	seek(E.at)
	writing, naming, letter, caps = x, x.text, { 5, 10 }, true
	page, stale = "name", true
end

---------------------------------------------------------------------------
-- A voice, a face or both, made while the clip plays
---------------------------------------------------------------------------

local SPOKEN = { voice = "your voice", face = "your face", both = "your voice and face" }
function V.cannot(what: string, why): string
	return (if what == "voice" then "The microphone can't be used: " elseif what == "face" then "The camera can't be used: " else "It can't record: ") .. tostring(why) .. "."
end
function V.start(what: string, again) -- `again`: the one on the timeline that is made once more
	local c = here()
	if not again and #c.voices >= Config.most_items then
		return say(`This row holds up to {Config.most_items}.`)
	elseif E.at < c.from or E.at > c.to - 500 then
		return say("Put the playhead further from the end first.")
	end
	seek(E.at)
	local ok, name, why = pcall(clips.voice_open, what, if again then again.who else V.who)
	if not (ok and name) then
		return say(V.cannot(what, if ok then why else name))
	end
	V.take = { at = math.floor(E.at), stage = "open", since = now(), again = again, level = 0, what = what }
	stale = true
end
function V.stop(keep: boolean, word: string?)
	local k = V.take
	if not k then
		return
	end
	V.take = nil
	play(false)
	local ok, name, ms, why = pcall(clips.voice_end, keep and k.stage == "on")
	V.read()
	if not (ok and name) then
		return say(word or (if not ok or why then "It was not kept: " .. tostring(if ok then why else name) .. "." elseif keep then "That was too short to keep." else "Not kept."))
	end
	local c = here()
	remember("")
	local x = k.again or { t = k.at, volume = 100, who = V.who, face = 100 }
	x.name, x.ms, x.from, x.len = name, ms, 0, math.max(100, math.min(ms, c.ms - k.at))
	if not k.again then
		table.insert(c.voices, x)
	end
	lane, inside, row_at[LANES], item[4] = 4, true, 1, Layers.sort(c.voices, x)
	seek(k.at)
	local got = V.known[name]
	say(if k.what ~= "voice" and not (got and got.face) then "Your voice was recorded, but the camera saw no face." elseif k.what == "face" then "Recorded. Press Play to see it." else "Recorded. Press Play to hear it.")
	changed()
end
function V.tick(t: number)
	local k = V.take
	if not k then
		return
	end
	local ok, s = pcall(clips.voice_state)
	if not ok or type(s) ~= "table" or s.failed then
		return V.stop(k.stage == "on", if k.stage == "on" then nil else V.cannot(k.what, ok and type(s) == "table" and s.failed or "it went away"))
	end
	k.level, k.face = s.level or 0, s.face
	if k.stage == "open" then
		if s.ready then
			k.stage, k.till = "count", t + 3
		elseif t - k.since > (if k.what == "voice" then 6 else 40) then
			return V.stop(false, if k.what == "voice" then "Nothing comes from the microphone. Pick another one in Settings." else "The camera doesn't see your face. Try with more light.")
		end
	elseif k.stage == "count" and t >= k.till then
		k.stage, k.since = "on", t
		play(true)
		pcall(clips.voice_go)
	elseif k.stage == "on" and not E.playing and t - k.since > 0.3 then
		return V.stop(true)
	end
	if t - (k.drawn or 0) > 0.1 then
		k.drawn, stale = t, true
	end
end
function V.key(name: string) -- the only two things to do meanwhile
	if name == "back" then
		V.stop(false)
	elseif name == "enter" or name == "play" then
		V.stop(true)
	end
end
function V.notice(): string
	local k = V.take
	if k.stage == "open" then
		return if k.what == "voice" then "Opening the microphone..."
			elseif k.face == "rest" then "Look at the camera, with your mouth closed..."
			elseif k.face == "none" then "The camera doesn't see your face yet."
			else "Opening the camera..."
	elseif k.stage == "count" then
		return `{if k.what == "face" then "Go" else "Speak"} in {math.max(1, math.ceil(k.till - now()))}`
	elseif k.what ~= "voice" and k.face == "none" then
		return "The camera doesn't see your face."
	end
	return `Recording {SPOKEN[k.what]}: {time((now() - k.since) * 1000)}`
end
function V.blocks(c)
	return Layers.voice_blocks(c, V.known)
end

local function clip_go(n: number)
	if #project.clips > 1 then
		save_now()
		open_project(project, (n - 1) % #project.clips + 1)
	end
end

---------------------------------------------------------------------------
-- The photo studio
---------------------------------------------------------------------------

function P.one() -- the light shown
	return here().studio[P.light]
end
function P.light_set(id: string, v)
	local l = P.one()
	remember("light" .. id)
	if id == "on" and v and not l.x then
		local at = where(cur().who or 1, E.shown) or { x = 0, y = 0, z = 0 }
		local p = Studio.first(P.light, at, shown_view or shot(E.shown))
		l.x, l.y, l.z = p.x, p.y, p.z
	elseif id == "follow" then -- it stays where it is now
		local at = Studio.at(l, E.shown, where)
		l.follow, l.who = v, if cur().angle == "own" then view().who else cur().who
		if at then
			Studio.put(l, at, E.shown, where)
		end
		return changed()
	end
	l[id] = v
	changed()
end
function P.light_move(ahead: number, right: number, up: number)
	local l = P.one()
	local at = Studio.at(l, E.shown, where)
	if at then
		remember("light move")
		local x, y = Look.ahead(0, (shown_view or shot(E.shown)).heading)
		Studio.put(l, { x = at.x + x * ahead + y * right, y = at.y + y * ahead - x * right, z = at.z + up }, E.shown, where)
		changed()
	end
end
function P.photo() -- the menus go off the picture first
	if P.shot then
		return
	elseif E.playing then
		seek(E.at)
	end
	page, stale, P.shot = "snap", true, { since = now() }
end
function P.snap(t: number)
	local s = P.shot
	local function over(word: string)
		P.shot, page, stale = nil, "edit", true
		say(word, 6)
	end
	if not s.asked and t - s.since >= 0.25 then
		local x, y = (Config.aspects[aspect] or ""):match("([%d.]+):([%d.]+)")
		local ok, file, why = pcall(clips.photo, project.name, if aspect > 1 and x then tonumber(x) / tonumber(y) else nil)
		if not (ok and file) then
			return over("The photo was not saved: " .. tostring(if ok then why else file) .. ".")
		end
		s.asked = t
	elseif s.asked then
		local ok, r = pcall(clips.photo_state)
		if not ok or type(r) ~= "table" or r.failed or t - s.asked > 12 then
			return over("The photo was not saved: " .. tostring(if ok and type(r) == "table" and r.failed then r.failed else "it took too long") .. ".")
		elseif r.on == false then
			return over(`Saved: Pictures > Vice Republic > {r.file}`)
		end
	end
end
function P.focus_dots() -- some places a frame, all of them a few times a second
	local cam = shown_view
	if not cam then
		return
	end
	for _ = 1, 5 do
		local u, v, x, y, z = Studio.ray(cam, P.n, P.ratio)
		local hit = ray(cam.x + x * 0.3, cam.y + y * 0.3, cam.z + z * 0.3, cam.x + x * 150, cam.y + y * 150, cam.z + z * 150)
		local ax, ay, az = Look.ahead(cam.pitch, cam.heading)
		local away = if hit then (hit.x - cam.x) * ax + (hit.y - cam.y) * ay + (hit.z - cam.z) * az else 1e4
		P.dots[P.n + 1] = if P.focus == nil or Studio.sharp(away, P.focus, cam.aperture or 11.7) then 1 else 0
		P.n += 1
		if P.n >= Studio.COLS * Studio.ROWS then
			P.n = 0
			SendNUIMessage({ action = "focus", cols = Studio.COLS, dots = P.dots })
			break
		end
	end
end

-- Smoke, fog and beams: the page draws them (ui/air.js) from what it gets here every frame while there are any.
function P.hours(c): number -- what time it is in the picture, 0 to 24
	local hour, minute = Scene.clock(c.scene.sky, math.max(0, E.shown - c.from) / 1000)
	if hour then
		return hour + minute / 60
	end
	local t = now()
	if t - (P.clocked or -9) > 5 then
		P.clocked = t
		local ok, k = pcall(world.clock)
		P.hour = if ok and type(k) == "table" and tonumber(k.hour) then k.hour + (tonumber(k.minute) or 0) / 60 else 12
	end
	return P.hour
end
if type(clips.wear) == "function" then -- launcher 1.0.75: god rays
	function P.rays(f) -- up to four sources: the one chosen in Effects, and in fog every light of one's own by itself
		local c, cam, out = here(), P.lens, {}
		if not cam then
			return nil
		end
		if (f.rays or 0) > 0 then
			local much, long, r = f.rays / 100, f.ray_long / 100, nil
			if f.ray_from == 1 then
				local x, y, z = Studio.sun(P.hours(c))
				r = Studio.ray_from(much * clamp((z + 0.06) / 0.1, 0, 1), long, cam, P.ratio, x, y, z, true) -- gone with the sun
			elseif f.ray_from == 2 then
				r = Studio.ray_from(much, long, cam, P.ratio, f.ray_x, f.ray_y, f.ray_z, f.ray_sky == 1)
			else
				local l = c.studio[f.ray_from - 2]
				local at = if l and l.on then Studio.at(l, E.shown, where) else nil
				r = at and Studio.ray_from(much, long, cam, P.ratio, at.x, at.y, at.z, false, 1.5)
			end
			table.insert(out, r or nil)
		end
		local fog = c.scene and c.scene.sky.fog or 0
		if fog > 0 then
			local near = {}
			for _, l in P.points or {} do
				local far = math.sqrt((l.x - cam.x) ^ 2 + (l.y - cam.y) ^ 2 + (l.z - cam.z) ^ 2)
				if far < 60 and not (l.id:find("^fog") and not l.id:find("_[12]$")) then -- of a car's fog lights only the lamps themselves
					local r = Studio.ray_from(clamp((0.35 + fog / 130) * math.sqrt(l.intensity / 250), 0, 0.9), 0.5, cam, P.ratio, l.x, l.y, l.z, false, 0.9)
					if r then
						table.insert(near, { r = r, v = r.much / (1 + far / 12) })
					end
				end
			end
			table.sort(near, function(x, y) return x.v > y.v end)
			for _, n in near do
				if #out >= 4 then
					break
				end
				local twin_ = false -- the next lamp of the same tube is as good as the same source
				for _, o in out do
					twin_ = twin_ or (o.x - n.r.x) ^ 2 + (o.y - n.r.y) ^ 2 < 0.003
				end
				if not twin_ then
					table.insert(out, n.r)
				end
			end
		end
		return if out[1] then out else nil
	end
	function P.ray_dot() -- where the dot is: a lamp, or a place in the sky
		local s, f = shown_view or shot(E.shown), here().fx
		local x, y, z = Look.ahead(s.pitch, s.heading)
		local hit = P.ray(s.x + x * 0.3, s.y + y * 0.3, s.z + z * 0.3, s.x + x * 300, s.y + y * 300, s.z + z * 300)
		f.ray_from, f.ray_sky = 2, if hit then 0 else 1
		if hit then
			x, y, z = hit.x, hit.y, hit.z
		end
		f.ray_x, f.ray_y, f.ray_z = x, y, z
	end
	function P.ray_from(way: number) -- 0: where the dot is now
		remember("ray from")
		local f = here().fx
		local i = if way == 0 then 2 else (f.ray_from - 1 + way) % (2 + Studio.LIGHTS) + 1
		if i == 2 then
			P.ray_dot()
		else
			f.ray_from = i
		end
		changed()
	end
	function P.ray_name(): string
		local n = here().fx.ray_from
		return if n == 1 then "Sun" elseif n == 2 then "The Dot" else `Light {n - 2}{if here().studio[n - 2].on then "" else " (off)"}`
	end
end
P.CELLS = { fog = { 32, 18 }, smoke = { 48, 27 } }
function P.air(t: number, dt: number)
	local c, cam = here(), P.lens
	local shown = E.shown
	if not E.playing and not R then
		P.idle = (P.idle or 0) + math.min(dt, 0.1) -- it goes on while the clip stands
	end
	local list = if P.scene then P.scene.air(shown) else {}
	for i, a in c.acts do
		if a.kind == "smoke" and shown >= a.t and shown < a.t + a.len + Air.KINDS[1].life * 1000 then
			local x, rgb = Air.act(a)
			local p = Air.puffs(x, 1000 + i, shown, function(when) return Layers.spot(a, when, where) end, a.on == true, if E.playing or R then a.t else a.t - 6000, a.t + a.len)
			if p then
				p.rgb = rgb or p.rgb
				table.insert(list, p)
			end
		end
	end
	local sky, fog = c.scene.sky, nil
	if sky.fog > 0 then
		local f = sky.fog / 100
		local rgb = Studio.rgb(sky.fog_hue, sky.fog_strength)
		fog = { much = math.min(0.97, 0.3 + 0.75 * f), start = sky.fog_from, reach = 8 + 170 * (1 - f) ^ 2.2, rgb = { rgb[1] / 330, rgb[2] / 320, rgb[3] / 310 } }
	end
	local beams = {}
	for _, b in P.beams or {} do
		if b[12] > 0 then
			table.insert(beams, b)
		end
	end
	for _, l in if list[1] or fog then P.points or {} else {} do -- the fog lights are seen in fog
		if l.id:find("^fog.*_[12]$") then
			table.insert(beams, { l.x, l.y, l.z, 0, 0, 1, 0.2, 90, l.colour[1] / 255, l.colour[2] / 255, l.colour[3] / 255, 1 })
		end
	end
	local bars = P.bars or {}
	if not cam or not (list[1] or fog or beams[1] or bars[1]) then
		return P.no_air()
	end
	P.air_on = true
	-- Who can stand in front of it: the nearest, chosen a few times a second.
	if not P.folk or t - P.folk.t > 0.25 or P.folk.n ~= E.n then
		local all = {}
		for i, x in E.targets do
			local at, w = where(i, shown), Studio.wear(c, i)
			if at and at.vehicle ~= true and not (w and (w.show == 2 or w.show == 4)) and shown >= (x.from or 0) - 300 and shown <= (x.to or E.ms) + 300 then
				local far = (at.x - cam.x) ^ 2 + (at.y - cam.y) ^ 2 + (at.z - cam.z) ^ 2
				if far < 60 * 60 then
					table.insert(all, { i = i, far = far })
				end
			end
		end
		table.sort(all, function(a, b) return a.far < b.far end)
		P.folk = { t = t, n = E.n, who = table.move(all, 1, math.min(#all, Air.PEOPLE), 1, {}) }
	end
	local people = {}
	local function stands(at)
		if at and #people < Air.PEOPLE * 3 then
			for _, id in { "x", "y", "z" } do
				table.insert(people, math.floor(at[id] * 100 + 0.5) / 100)
			end
		end
	end
	for _, x in P.folk.who do
		stands(where(x.i, shown))
	end
	for _, at in if P.scene then P.scene.folk(shown) else {} do
		if (at.x - cam.x) ^ 2 + (at.y - cam.y) ^ 2 < 40 * 40 then
			stands(at)
		end
	end
	-- What else is in front of it.
	local grid_ = if fog or beams[1] then P.CELLS.fog else P.CELLS.smoke
	local cols, rows_ = grid_[1], grid_[2]
	if not P.cells or P.cells.cols ~= cols then
		P.cells = { cols = cols, at = 0, order = Air.order(cols, rows_) }
	end
	local box = if fog or beams[1] then { 0, 0, 1, 1 } else nil
	for _, p in if box then {} else list do
		box = Air.join(box, Air.box(cam, p, P.ratio))
	end
	for _, b in if fog or beams[1] then {} else bars do
		box = Air.join(box, Air.box(cam, Glow.hull(b), P.ratio))
	end
	if box then
		local at, d, tried = {}, {}, 0
		while #at < 16 and tried < cols * rows_ do
			local n = P.cells.order[P.cells.at + 1]
			P.cells.at, tried = (P.cells.at + 1) % (cols * rows_), tried + 1
			if Air.inside(n, cols, rows_, box) then
				local x, y, z = Studio.through(cam, (n % cols + 0.5) / cols, (n // cols + 0.5) / rows_, P.ratio)
				local hit = ray(cam.x + x * 0.3, cam.y + y * 0.3, cam.z + z * 0.3, cam.x + x * 200, cam.y + y * 200, cam.z + z * 200)
				local ax, ay, az = Look.ahead(cam.pitch, cam.heading)
				local away = if hit then math.max(0, (hit.x - cam.x) * ax + (hit.y - cam.y) * ay + (hit.z - cam.z) * az) else 1e6
				table.insert(at, n)
				table.insert(d, math.floor(away / (away + 10) * 255 + 0.5))
			end
		end
		if at[1] then
			SendNUIMessage({ action = "airfar", cols = cols, rows = rows_, at = at, d = d })
		end
	end
	-- How light it is, and the lamps that shine on it.
	local h = P.hours(c)
	local day = 0.16 + 0.84 * math.min(clamp((h - 5) / 2.5, 0, 1), clamp((20.5 - h) / 2.5, 0, 1))
	local lights = {}
	for _, l in P.points or {} do
		if #lights < 12 then
			table.insert(lights, { l.x, l.y, l.z, l.colour[1] / 255, l.colour[2] / 255, l.colour[3] / 255, math.min(2.5, math.sqrt(l.intensity / 200)), math.max(1, l.range * 0.5) })
		end
	end
	-- The picture's settings are worked in under the page: so that smoke has them too, roughly.
	local f = Studio.look(c.fx)
	local look = if f then string.format("brightness(%.2f) contrast(%.2f) saturate(%.2f)", 2 ^ f.exposure, 1 + f.contrast * 0.6, if f.filter == 1 then 0 else math.max(0, 1 + f.saturation)) else nil
	SendNUIMessage({ action = "air", t = shown / 1000, idle = P.idle, cam = cam, list = list, beams = beams, bars = bars, fog = fog, people = people, lights = lights, day = day, look = look })
end

-- Other clothes for those who move as they were recorded (launcher 1.0.75). `P.dress`: the rows are those of what they have on.
function P.worn(make: boolean?) -- {sex, wears} of the one shown in the Street tab, or nil when it isn't somebody dressed piece by piece
	local x, w = E.targets[P.who], Studio.wear(here(), P.who)
	if w and w.sex and w.wears then
		return w
	end
	local sex, look = Wear.read(x and x.model, x and x.pieces)
	if not sex and x and x.me then
		local ok, st = pcall(call, "xel_character", "standing")
		sex, look = Wear.read(ok and type(st) == "table" and st.model, ok and type(st) == "table" and st.pieces)
	end
	if not sex then
		return nil
	elseif not make then
		return { sex = sex, wears = look }
	end
	w = Studio.wear(here(), P.who, true)
	w.sex, w.wears = sex, look
	return w
end
function P.outfit(way: number) -- of the city's people: whole ones
	local x = E.targets[P.who]
	local known = P.scene.outfits[x.model] or {}
	P.scene.outfits[x.model] = known
	if x.preset and not table.find(known, x.preset) then
		table.insert(known, 1, x.preset)
	end
	local w = Studio.wear(here(), P.who)
	local i = table.find(known, w and w.preset or x.preset or "") or 0
	local to = known[i + way]
	local who = P.who
	local function put(key: string)
		if E then
			remember("outfit")
			Studio.wear(here(), who, true).preset = key
			changed()
		end
	end
	if to then
		put(to)
	elseif way > 0 and not P.scene.scouting then
		say("Looking for another outfit...")
		P.scene.scout(x.model, function(key, new)
			put(key)
			say(if new then "Another outfit." else "The game keeps giving the same ones: that may be all of them.")
		end)
	end
end
function P.clothes(K)
	local x = E.targets[P.who]
	if not x or type(x.model) ~= "string" then
		return {}
	end
	local w = P.worn()
	if P.dress and w then
		w = P.worn(true)
		local function done()
			P.dress, row_at[tab], P.first, stale = false, 1, 1, true
		end
		local list = P.scene.dress_rows(w, K, done, function(i) row_at[tab] = i end)
		list[1].help = "Back to the other rows."
		return list
	end
	local out, said = {}, Studio.wear(here(), P.who)
	if w then
		table.insert(out, K.action("Clothes and Face", "Every piece they have on, hair and face too. They go on moving as they were recorded.", function()
			remember("")
			P.worn(true)
			P.dress, row_at[tab], P.first = true, 1, 1
			changed()
		end))
		table.insert(out, K.action("Random Clothes", "Something else from head to toe.", function()
			remember("")
			Wear.random(P.worn(true), false)
			changed()
		end))
	elseif x.person then
		table.insert(out, { label = "Outfit", help = "Left and right: other clothes. The city's people wear whole outfits. A new one takes a moment to find.", kind = "choice", show = function()
			local i = table.find(P.scene.outfits[x.model] or {}, said and said.preset or x.preset or "")
			return if P.scene.scouting then "..." elseif i then tostring(i) else "As recorded"
		end, go = P.outfit })
	end
	if said and (said.sex or said.preset) then
		table.insert(out, K.action("Own Clothes Again", "What they had on when you recorded.", function()
			remember("")
			said.sex, said.wears, said.preset, said.model = nil, nil, nil, nil
			changed()
		end))
	end
	return out
end

function P.target_name(i: number): string
	local x = E.targets[i]
	if not x then
		return "Player"
	elseif x.me then
		return "Player"
	elseif not x.person and x.name and x.name ~= "" then
		return x.name
	end
	local n = 0
	for j = 1, i do
		if E.targets[j].person and E.targets[j].vehicle == x.vehicle then
			n += 1
		end
	end
	return if x.vehicle then `Vehicle {n}` else `Person {n}`
end
function P.hide_recorded(far: number): boolean -- the person or the car at the dot, no further away than what is seen there
	local s = shown_view or shot(E.shown)
	local x, y, z = Look.ahead(s.pitch, s.heading)
	local best, near = nil, far + 2.5
	for i, t in E.targets do
		local at, w = where(i, E.shown), Studio.wear(here(), i)
		if at and not t.me and not (w and (w.show == 2 or w.show == 4)) and E.shown >= (t.from or 0) - 300 and E.shown <= (t.to or E.ms) + 300 then
			local dx, dy, dz = at.x - s.x, at.y - s.y, at.z - s.z
			local along = dx * x + dy * y + dz * z
			local px, py, pz = dx - along * x, dy - along * y, dz - along * z
			local flat, high = math.sqrt(px * px + py * py), math.abs(pz)
			local wide = if at.vehicle then 1.7 else 0.55
			if along > 0.5 and along < near and flat < wide and high < (if at.vehicle then 1.3 else 1) then
				best, near = i, along
			end
		end
	end
	if not best then
		return false
	end
	remember("")
	local at = where(best, E.shown)
	for i in E.targets do -- and who sits in the same car
		local o = where(i, E.shown)
		if i == best or at and at.vehicle and o and o.vehicle and (o.x - at.x) ^ 2 + (o.y - at.y) ^ 2 + (o.z - at.z) ^ 2 < 2.5 then
			Studio.wear(here(), i, true).show = if o and o.vehicle then 4 else 2
		end
	end
	say(`{P.target_name(best)} deleted from this clip. Undo brings it back.`)
	changed()
	return true
end
function P.arrows() -- the gizmo, as it lies in the picture now
	local g = nil
	if page == "edit" and tab == P.SCENE and not hidden and not E.playing then
		g = P.scene.gizmo()
	end
	local key = ""
	if g then
		key = `{g.mode}{g.held or ""}{g.at[1]},{g.at[2]}`
		for _, l in g.lines do
			key ..= table.concat(l, ",")
		end
	end
	if key ~= P.arrows_sent then
		P.arrows_sent = key
		SendNUIMessage({ action = "gizmo", on = g ~= nil, mode = g and g.mode, at = g and g.at, lines = g and g.lines, held = g and g.held })
	end
end
if P.can and type(clips.sky) == "function" and type(props) == "table" and type(peds) == "table" and type(world) == "table" and type(world.project) == "function" then
	P.scene = Scene.make({
		here = here, where = where, say = say, remember = remember, changed = changed, edit = edit,
		cam = function() return shown_view or shot(E.shown) end,
		ratio = function() return P.ratio end,
		at = function() return E.shown end,
		from = function() return here().from end,
		playing = function() return E.playing end,
		row = function(i) row_at[P.SCENE], P.first, stale = i, 1, true end,
		stay = function(i) row_at[P.SCENE] = i end,
		fresh = function() -- a word in a row is another now; kept, but no step for Undo
			stale = true
			save()
		end,
		take_me = function() -- the recorded player is gone; where they stood, unless they sat in a car
			for i, t in E.targets do
				local at = t.me and where(i, E.shown)
				if at and at.vehicle ~= true then
					Studio.wear(here(), i, true).show = 2
					return at
				end
			end
			return nil
		end,
		hide_recorded = function(far) return P.hide_recorded(far) end,
		target_name = function(i) return P.target_name(i) end,
		target_step = function(i, way) return if #E.targets == 0 then 1 else (i - 1 + way) % #E.targets + 1 end,
		write = function(title, sub, text, done)
			writing, naming, letter, caps = { title = title, sub = sub, text = text, done = done }, text, { 5, 10 }, true
			page, stale = "name", true
		end,
		everywhere = function()
			for i, c in project.clips do
				if i ~= at_clip then
					c.scene = copy(here().scene)
				end
			end
			say("Every clip has this scene now.")
			changed()
		end,
	})
end

rows = Rows.make({
	at = function() return E.at end,
	shot = function()
		local c = here()
		local s, n, till = Layers.shot(c, E.at)
		return s, n, if n > 1 then c.shots[n - 1].t + 100 else 0, till - 100
	end,
	angle_set = function(id)
		remember("angle")
		cur().angle, E.held = id, nil
		settle_shot()
		changed()
	end,
	shot_who = function()
		return if cur().angle == "own" then view().who else cur().who
	end,
	shot_who_set = function(who)
		if cur().angle == "own" then
			return change("who", who)
		end
		remember("shot who")
		cur().who, set.who = who, who
		changed()
	end,
	cut = cut,
	cut_move = function(v)
		local c = here()
		local _, n = Layers.shot(c, E.at)
		remember("cut")
		Layers.move_cut(c, n, v)
		seek(c.shots[n].t)
		changed()
	end,
	uncut_all = function()
		remember("")
		here().shots, E.held = nil, nil
		Layers.fit(here())
		row_at[LANES] = 1
		changed()
	end,
	auto = function()
		remember("")
		E.mix = (E.mix or 0) + 1
		E.held = nil
		Layers.auto(here(), set.who, E.mix)
		settle_shot()
		say(`Cut into {count(#here().shots, "shot")}. Press Play to see it.`)
		changed()
	end,
	item_add = item_add, item_remove = item_remove,
	item_copy = function()
		local _, x = chosen()
		x = copy(x)
		x.t = clamp(math.floor(E.at), 0, E.ms)
		item_put(x)
		say("Duplicated.")
	end,
	item_set = function(id, v)
		local list, x = chosen()
		remember("item" .. id)
		x[id] = v
		if id == "t" then
			item[lane] = Layers.sort(list, x)
			seek(v)
		end
		E.rate = nil
		changed()
	end,
	item_here = function()
		local _, x = chosen()
		remember("")
		local at = aimed()
		x.x, x.y, x.z, x.on = at.x, at.y, at.z, false
		if x.kind ~= "light" then
			blow(x)
		end
		say("Put there.")
		changed()
	end,
	-- A step away from the camera or to its right, along the ground.
	item_move = function(away: number, right: number)
		local _, x = chosen()
		remember("move")
		local ax, ay = Look.ahead(0, (shown_view or shot(E.shown)).heading)
		local at = on_ground(x.x + ax * away + ay * right, x.y + ay * away - ax * right, x.z)
		x.x, x.y, x.z, x.on = at.x, at.y, at.z, false
		E.show_at = if x.kind == "light" then nil else now() + 0.35 -- once they stop pressing
		changed()
	end,
	item_far = function(): string -- from the one the shot is about
		local _, x = chosen()
		local me = where(cur().who or 1, E.shown)
		return if me then string.format("%.0f m", math.sqrt((x.x - me.x) ^ 2 + (x.y - me.y) ^ 2)) else ""
	end,
	kind_set = function(id)
		local _, x = chosen()
		remember("kind")
		local k = Layers.about(Layers.KINDS, id)
		x.kind, x.power, x.len = id, k.power, k.len or 0
		if not x.x then
			local at = aimed()
			x.x, x.y, x.z = at.x, at.y, at.z
		end
		changed()
	end,
	write = function()
		local _, x = chosen()
		edit_words(x)
	end,
	voice = if V.can then {
		start = function(what) V.start(what) end,
		camera = function() return V.camera end,
		who = function() return V.who end,
		who_step = function(way) V.who, stale = (V.who - 1 + way) % math.max(1, #E.targets) + 1, true end,
		about = function(x) return V.known[x.name] end,
		mine = function() -- the one shown in My Recordings, or nil without any
			local x = V.list[V.at]
			local k = x and V.known[x.name]
			return if x then `{V.at} of {#V.list}: {time(x.ms)}{if not k.face then "" elseif k.sound then " + face" else " face"}` else nil
		end,
		step = function(way) V.at, stale = (V.at - 1 + way) % #V.list + 1, true end,
		add = function()
			local x, t = V.list[V.at], clamp(math.floor(E.at), 0, E.ms - 100)
			item_put({ t = t, name = x.name, ms = x.ms, from = 0, len = math.max(100, math.min(x.ms, E.ms - t)), volume = 100, who = V.who, face = 100 })
		end,
		delete = function()
			local x = V.list[V.at]
			ask("Delete Recording", `Delete recording {V.at} ({time(x.ms)}) from this computer? Where a project uses it, it will be silent.`, "Delete", "edit", function()
				local ok, good, why = pcall(clips.voice_delete, x.name)
				V.read()
				V.lay()
				page, stale = "edit", true
				say(if ok and good then "Deleted." else "It was not deleted: " .. tostring(if ok then why else good) .. ".")
			end)
		end,
		skip = function(v)
			local _, x = chosen()
			remember("skip")
			local till = x.from + x.len
			x.from = v
			x.len = math.max(100, math.min(till, x.ms) - v)
			changed()
		end,
		split = function()
			local _, x = chosen()
			remember("")
			local new = Layers.split(here(), x, E.at)
			if not new then
				table.remove(E.undo)
				return say("Put the playhead inside the recording first.")
			end
			item[4] = table.find(here().voices, new)
			say("Split in two.")
			changed()
		end,
		again = function()
			local _, x = chosen()
			local k = V.known[x.name]
			local what = if not (k and k.face) then "voice" elseif k.sound then "both" else "face"
			if what ~= "voice" and not V.camera then
				return say("A face can't be recorded on this computer.")
			end
			seek(x.t)
			V.start(what, x)
		end,
	} else nil,
	studio = if P.can then {
		guide = function() return P.guide end,
		guide_set = function(on_)
			P.guide, P.n, stale = on_, 0, true
		end,
		photo = P.photo,
		reset = function(list)
			remember("")
			for id, v in list do
				here().fx[id] = v
			end
			changed()
		end,
		clear_filters = function()
			remember("")
			local f = here().fx
			for _, list in { NO_FX, Studio.FILTER } do
				for id, v in list do
					f[id] = v
				end
			end
			changed()
		end,
		light = P.one, light_set = P.light_set, light_move = P.light_move,
		clothes = if P.scene and type(clips.wear) == "function" then P.clothes else nil,
		ray_name = P.ray_name, ray_from = P.ray_from,
		dressing = function() return P.dress == true and P.worn() ~= nil end,
		light_aim = function(): string
			local l = P.one()
			return if l.aim then "The Dot" else P.target_name(l.who or 1)
		end,
		light_aim_set = function(way) -- 0: where the dot is now; else through the targets, and the dot
			local l = P.one()
			remember("light aim")
			local n = #E.targets
			local i = if l.aim then 0 else l.who or 1
			i = if way == 0 or n == 0 then 0 else (i + way) % (n + 1)
			if i == 0 then
				l.aim = aimed()
			elseif l.follow and (l.who or 1) ~= i then -- it stays where it is, and goes along with the new one
				local at = Studio.at(l, E.shown, where)
				l.aim, l.who = nil, i
				if at then
					Studio.put(l, at, E.shown, where)
				end
			else
				l.aim, l.who = nil, i
			end
			changed()
		end,
		light_name = function()
			return `{P.light} of {Studio.LIGHTS}{if P.one().on then "" else " (off)"}`
		end,
		light_step = function(step)
			P.light, stale = (P.light - 1 + step) % Studio.LIGHTS + 1, true
		end,
		light_far = function(): string
			local at, me = Studio.at(P.one(), E.shown, where), where(cur().who or 1, E.shown)
			return if at and me then string.format("%.1f m", math.sqrt((at.x - me.x) ^ 2 + (at.y - me.y) ^ 2 + (at.z - me.z) ^ 2)) else ""
		end,
		light_here = function()
			remember("")
			local s = shown_view or shot(E.shown)
			Studio.put(P.one(), { x = s.x, y = s.y, z = s.z }, E.shown, where)
			say("The light is where the camera is.")
			changed()
		end,
		lights_off = function()
			remember("")
			for _, l in here().studio do
				l.on = false
			end
			changed()
		end,
		who = function() return P.who end,
		who_step = function(step)
			P.who, stale = (P.who - 1 + step) % math.max(1, #E.targets) + 1, true
		end,
		has_car = function(): boolean
			local x = E.targets[P.who]
			return x ~= nil and x.vehicle == true
		end,
		wear = function() return Studio.wear(here(), P.who) or { show = 1, head = 1, brake = 1, fog = 1, signal = 1, siren = 1 } end,
		wear_set = function(id, v)
			remember("wear" .. id)
			local w = Studio.wear(here(), P.who, true)
			w[id] = v
			if id == "doors" then
				w.doors_at = 0
			elseif id == "stay" then
				w.at = E.shown
			end
			changed()
		end,
		doors_now = function() -- they open at this moment of the clip
			remember("")
			Studio.wear(here(), P.who, true).doors_at = E.shown
			changed()
			say("The doors do that from here on.")
		end,
		doors_time = function(): string
			local w = Studio.wear(here(), P.who)
			return if w and (w.doors_at or 0) > 0 then time(w.doors_at) else "From the Start"
		end,
		doors_can = P.rays ~= nil,
		wear_clear = function()
			remember("")
			P.dress = false
			here().wear = {}
			if here().scene then
				here().scene.street = {}
			end
			say("All as recorded.")
			changed()
		end,
		street = if P.scene and type(clips.city) == "function" then function() return here().scene.street end else nil,
		street_set = function(id, v)
			remember("street" .. id)
			local st = here().scene.street
			st[id] = v
			if id == "foot" or id == "cars" then
				st.at = E.shown
			end
			changed()
		end,
		can_adopt = function() return P.standing(P.who) ~= nil end,
		adopt = function()
			local at = P.standing(P.who)
			if at and P.scene.room("person") then
				remember("")
				P.scene.choose(P.scene.adopt(E.targets[P.who], at))
				Studio.wear(here(), P.who, true).show = 2
				tab, row_at[P.SCENE], P.first = P.SCENE, 1, 1
				say("Yours to direct: choose a pose or drag the arrows.")
				changed()
			end
		end,
		adopt_all = function()
			local n = 0
			remember("")
			for i, x in E.targets do
				local at = if x.person == true then P.standing(i) else nil
				local w = Studio.wear(here(), i)
				if at and not (w and w.show == 2) then
					if not P.scene.room("person") then
						break
					end
					P.scene.adopt(x, at)
					Studio.wear(here(), i, true).show = 2
					n += 1
				end
			end
			if n == 0 then
				return say("Nobody is on foot at this moment.")
			end
			P.scene.choose(nil)
			tab, row_at[P.SCENE], P.first = P.SCENE, 1, 1
			say(`{n} people are yours now. Pick what Everybody Does.`)
			changed()
		end,
	} else nil,
	scene = P.scene, view = view, change = change, time = time, clip = here,
	editing = function() return E.edit end, edit = edit,
	speed = function() return speed end,
	speed_set = function(v)
		speed, stale = v, true
		pcall(store.set, "speed", v)
	end,
	target_name = P.target_name,
	target_step = function(i, step)
		return if #E.targets == 0 then 1 else (i - 1 + step) % #E.targets + 1
	end,
	add_key = add_key, delete_key = delete_key,
	key_name = function()
		local i = key_here()
		return if i then `{i} of {#cur().keys}` else "None"
	end,
	key_count = function()
		local n = 0
		for _, s in here().shots do
			n += if s.angle == "own" then #s.keys else 0
		end
		return tostring(n)
	end,
	clear_keys = function()
		remember("")
		here().shots, E.held = nil, nil
		Layers.fit(here())
		changed()
	end,
	aspect = function() return aspect end,
	aspect_set = function(i) aspect, stale = i, true end,
	grid = function() return grid end,
	grid_set = function(on_) grid, stale = on_, true end,
	fx = function() return here().fx end,
	fx_set = function(id, v)
		remember("fx" .. id)
		here().fx[id] = v
		changed()
	end,
	fx_all = function()
		for i, c in project.clips do
			if i ~= at_clip then
				c.fx = copy(here().fx)
			end
		end
		say("Every clip has these effects now.")
		changed()
	end,
	fx_clear = function()
		remember("")
		here().fx = copy(NO_FX)
		Studio.fit(here())
		changed()
	end,
	clip_name = function() return `{at_clip} of {#project.clips}` end,
	clip_step = function(step) clip_go(at_clip + step) end,
	rate = function() return here().rate end,
	rate_set = function(v)
		remember("rate")
		here().rate = v
		pace(here())
		changed()
	end,
	trim = function(side)
		local c = here()
		remember("")
		if side == "from" then
			c.from = clamp(math.floor(E.at), 0, c.to - 100)
		else
			c.to = clamp(math.floor(E.at), c.from + 100, E.ms)
		end
		clips.play({ ["until"] = c.to })
		changed()
	end,
	trim_reset = function()
		remember("")
		here().from, here().to = 0, E.ms
		clips.play({ ["until"] = E.ms })
		changed()
	end,
	move = function(way)
		local to = at_clip + way
		if to < 1 or to > #project.clips then
			return say(if way < 0 then "It is the first clip already." else "It is the last clip already.")
		end
		local c = table.remove(project.clips, at_clip)
		table.insert(project.clips, to, c)
		at_clip = to
		changed()
	end,
	clip_add = function()
		save_now()
		leave_clip()
		adding = true
		go("pick")
	end,
	clip_remove = function()
		if #project.clips == 1 then
			return say("It is the only clip of this project.")
		end
		table.remove(project.clips, at_clip)
		save(true)
		open_project(project, math.min(at_clip, #project.clips))
	end,
	god = function() -- nil: not staff
		local ok, on_ = pcall(call, "txadmin-menu", "god")
		return if ok and type(on_) == "boolean" then on_ else nil
	end,
	god_set = function()
		pcall(call, "txadmin-menu", "god", true)
		stale = true
	end,
	run = run,
	total = function() return time(project_ms(project)) end,
	fps = function() return project.fps end,
	fps_set = function(i)
		project.fps, stale = i, true
		save()
	end,
	quality = function() return project.quality end,
	quality_set = function(i)
		project.quality, stale = i, true
		save()
	end,
})

local function row_do(i: number, what: string, far: number?)
	local r = rows_now()[i]
	if not r then
		return
	end
	row_at[tab], stale, inside = i, true, true
	if what == "look" and r.kind == "model" then
		P.scene.look(i)
	elseif what == "set" and r.set and far then
		r.set(clamp(far, 0, 1))
	elseif (what == "left" or what == "right") and r.go then
		r.go(if what == "left" then -1 else 1)
	elseif what == "press" then
		if r.press then
			r.press()
		elseif r.kind == "choice" then
			r.go(1)
		end
	end
end
local function tab_go(i: number)
	tab, stale, inside = (i - 1) % #rows + 1, true, false
	if P.scene and P.scene.pick then
		P.scene.keep()
	end
end

---------------------------------------------------------------------------
-- What the page draws
---------------------------------------------------------------------------

-- Are the buttons of a controller shown? On the page for a name: what it is written with, it has letters to pick from.
local function buttons(): boolean
	return if page == "name" then pad else VWPad(pad)
end
-- What a row says while buttons are shown, where it names a key.
local NO_KEYS = {
	["On: the mouse and WASD move the camera. Off: the mouse is a pointer. (F)"] = "On: the sticks move the camera. Off: they do nothing.",
	["Saves the picture to your Pictures folder, in the shape of Aspect Ratio. (P)"] = "Saves the picture to your Pictures folder, in the shape of Aspect Ratio.",
	["Move the camera of this shot yourself. It starts from what you see now. (F)"] = "Move the camera of this shot yourself. It starts from what you see now.",
	["Saves the picture you see to your Pictures folder. (P)"] = "Saves the picture you see to your Pictures folder.",
	["Drag the arrows, or the middle to slide it over things. Turn: drag the rings. (R)"] = "The arrows move it, the rings turn it.",
	["WASD moves it, Q and E lower and raise it, R and F turn it, Shift slowly. (G)"] = "The left stick moves it, LB and RB lower and raise it, LT and RT turn it.",
}

-- {what it says, keys, buttons, what it does}
local function prompts()
	local BACK = { "Back", { "Esc" }, { "B" }, "back" }
	if page == "menu" then
		return { { "Exit ViceEditor", { "Esc" }, { "B" }, "back" }, { "Select", { "Enter" }, { "A" }, "enter" } }
	elseif page == "name" and pad then
		return { BACK, { "Capitals", {}, { "LB" } }, { "Space", {}, { "Y" } }, { "Delete", {}, { "X" } }, { "Type", {}, { "A" } }, { "Done", {}, { "RB" } } }
	elseif page == "name" then
		return { BACK, { if writing then "Done" else "Continue", { "Enter" }, { "A" }, "done" } }
	elseif page == "pick" then
		return { BACK, { "Toggle", { "Enter" }, { "A" }, "enter" }, { if adding then "Add Clips" else "Create Project", { "Space" }, { "X" }, "create" } }
	elseif page == "projects" then
		return { BACK, { "Delete", { "Del" }, { "Y" }, "delete" }, { "Open", { "Enter" }, { "A" }, "enter" } }
	elseif page == "manage" then
		return { BACK, { "Delete", { "Del" }, { "Y" }, "delete" }, { "New Project", { "Enter" }, { "A" }, "enter" } }
	elseif page == "ask" then
		return { BACK, { "Select", { "Enter" }, { "A" }, "enter" } }
	elseif page == "run" and not R.film then
		return { { "Stop", { "Esc" }, { "B" }, "back" } }
	elseif page == "snap" then
		return {}
	elseif page == "edit" and V.take then
		return { { "Finish", { "Enter" }, { "A" }, "enter" }, { "Throw Away", { "Esc" }, { "B" }, "back" } }
	elseif page == "edit" and E.edit then
		local list = { { "Move", { "WASD", "Q", "E" }, { "L" } }, { "Look", { "Mouse" }, { "R" } }, { "Add Key", { "K" }, { "Y" }, "add" }, { "Done", { "F" }, { "B" }, "back" } }
		if P.scene and tab == P.SCENE then
			table.insert(list, 3, { "Delete", { "Del" }, { "R3" }, "remove" })
		end
		return list
	elseif page == "edit" and P.scene and P.scene.steer then
		return { { "Move", { "WASD" }, { "L" } }, { "Lower / Higher", { "Q", "E" }, { "LB", "RB" } }, { "Turn", { "R", "F" }, { "RT", "LT" } }, { "Slowly", { "Shift" }, {} }, { "Cancel", { "Esc" }, { "B" }, "back" }, { "Done", { "Enter" }, { "A" }, "enter" } }
	elseif page == "edit" and tab == LANES then
		local _, x = chosen()
		local list = { { "Scrub", { ",", "." }, { "LT", "RT" } }, { if E.playing then "Pause" else "Play", { "Space" }, { "X" }, "play" } }
		if #E.undo > 0 then
			table.insert(list, { "Undo", { "Ctrl Z" }, { "View" }, "undo" })
		end
		if x or lane == 1 and #here().shots > 1 then
			table.insert(list, { "Remove", { "Del" }, { "R3" }, "remove" })
		end
		if inside then
			table.insert(list, { if lane > 1 and not x then "Add" else "Change", { "Enter" }, { "A" }, "enter" })
			table.insert(list, { "To the Timeline", { "Esc" }, { "B" }, "back" })
			return list
		end
		table.insert(list, { "Jump", { "\u{2190}", "\u{2192}" }, { "\u{2190}", "\u{2192}" } })
		table.insert(list, { if lane == 1 then "Cut Here" elseif lane == 2 then "Add Effect" elseif lane == 3 then "Add Text" else "Add Voice", { "K" }, { "Y" }, "add" })
		if lane == 1 or x then
			table.insert(list, { "Change", { "Enter" }, { "A" }, "enter" })
		end
		table.insert(list, BACK)
		return list
	elseif page == "edit" then
		local list = {
			{ "Start / End", { "Home", "End" }, { "LT+LB", "RT+RB" }, "start" }, { "Scrub", { ",", "." }, { "LT", "RT" } }, { if E.playing then "Pause" else "Play", { "Space" }, { "X" }, "play" },
			{ "Add Key", { "K" }, { "Y" }, "add" },
		}
		if #E.undo > 0 then
			table.insert(list, { "Undo", { "Ctrl Z" }, { "View" }, "undo" })
		end
		if P.scene and tab == P.SCENE and not P.scene.pick then
			table.insert(list, { if P.scene.one() then "Remove" else "Delete", { "Del" }, { "R3" }, "remove" })
		end
		if P.can and not buttons() then
			table.insert(list, { "Photo", { "P" }, {}, "photo" })
		end
		table.insert(list, { "Hide UI", { "H" }, { "L3" }, "hide" })
		table.insert(list, BACK)
		return list
	end
	return {}
end

local function notice(): string?
	if V.take and page == "edit" then
		return V.notice()
	elseif toast and now() < toast_till then
		return toast
	elseif page ~= "edit" then
		return nil
	elseif E.edit then
		return if buttons() then "Editing the camera: use the sticks. B when done." else "Editing the camera: use the mouse and WASD. F when done."
	elseif tab == LANES then
		return if lane == 2 and inside then "Effects are put where the dot is." else nil
	elseif E.held then
		return "Camera held here. Add a keyframe to keep this view."
	elseif cur().angle == "seen" then
		return "The camera as recorded. Turn on Edit Camera to take it over."
	elseif cur().angle ~= "own" then
		return `Angle of this shot: {(Layers.about(Layers.ANGLES, cur().angle))[2]}. Edit Camera takes it over.`
	end
	return nil
end

local function list_rows()
	local out = {}
	if page == "pick" or page == "manage" then
		for i, c in recorded_clips do
			out[i] = { name = c.name, right = time(c.ms), pic = c.name }
		end
	elseif page == "projects" then
		for i, p in projects do
			out[i] = { name = p.name, right = time(project_ms(p)), pic = p.clips[1] and p.clips[1].name }
		end
	end
	return out
end

local function draw()
	stale = false
	local v = { action = "view", page = if page == "snap" then "run" else page, pad = buttons(), ps = ps, prompts = prompts(), notice = notice(), sel = list_at }
	if page == "menu" then
		local names = {}
		for i, m in MENU do
			names[i] = m[1]
		end
		v.title, v.rows, v.sel, v.text = "Main Menu", names, menu_at, menu_text(menu_at)
	elseif page == "ask" then
		v.title, v.rows, v.text = question.title, { question.yes, "Keep" }, question.text
	elseif page == "name" then
		v.title, v.sub, v.name = if writing then writing.title or "Text" else "Create New Project", if writing then writing.sub or "Write what the picture says." else "Name your project.", naming
		v.hint = if pad then "Pick letters with the D-pad. Done takes it as it is." elseif writing then "Type the words." else "Type a name."
		if pad then
			local show = {}
			for i, line in BOARD do
				show[i] = if caps then line else line:lower()
			end
			v.board, v.letter, v.caps = show, letter, caps
		end
	elseif page == "pick" or page == "manage" then
		local c, n = recorded_clips[list_at], #chosen_names()
		v.title = if page == "pick" then "Select Clips" else "Clip Management"
		v.sub = if page == "manage" then count(#recorded_clips, "clip") .. " recorded." elseif adding then project.name else naming
		v.checks = if page == "pick" then {} else nil
		if v.checks then
			for i, r in recorded_clips do
				v.checks[i] = picked[r.name] == true
			end
		end
		if c then
			v.pic, v.card = c.name, { c.name, `Recorded {when(c.recorded)}`, `Length {time(c.ms)}`, if page == "pick" then `{count(n, "clip")} selected. They play in the order listed.` else `{c.people or 0} people and players in it.` }
		end
	elseif page == "projects" then
		local p = projects[list_at]
		v.title, v.sub = "Load Project", count(#projects, "project") .. " saved."
		if p then
			local keys = 0
			for _, c in p.clips do
				keys += #(c.shots or {})
			end
			v.pic, v.card = p.clips[1] and p.clips[1].name, { p.name, count(#p.clips, "clip"), `Length {time(project_ms(p))}`, count(keys, "shot") }
		end
	elseif page == "load" then
		local over = R and R.stage == "end"
		v.title, v.sub = if over then "Exporting" else "Loading", if over then "Finishing the film..." elseif L and L.stage == "read" then "Reading the clip..." else "Placing the scene..."
		v.what = if over then `Saving {R.file}` else `Loading {here().name}`
		if R and R.film and #R.list > 1 then
			v.sub = `Clip {R.i} of {#R.list}. {v.sub}`
		end
	elseif page == "edit" then
		local c = here()
		local list = {}
		local all = rows_now()
		local first, last_row = 1, #all
		if #all > 40 then -- a message to the page has room for the rows that are seen
			P.first = clamp(clamp(P.first, row_at[tab] - 13, row_at[tab]), 1, #all - 13)
			first, last_row = P.first, P.first + 13
			v.skip, v.many = first - 1, #all
		end
		for i = first, last_row do
			local r = all[i]
			list[i - first + 1] = { label = r.label, kind = r.kind, value = r.show(), far = r.far and r.far() }
		end
		local r = all[row_at[tab]]
		local keys, cuts = {}, {}
		for i, s in c.shots do
			local after = c.shots[i + 1]
			if i > 1 then
				table.insert(cuts, s.t)
			end
			for _, k in if s.angle == "own" then s.keys else {} do
				if k.t >= s.t and k.t < (if after then after.t else c.ms + 1) then
					table.insert(keys, k.t)
				end
			end
		end
		v.tab, v.rows, v.sel, v.help = tab, list, row_at[tab], if type(r.help) == "function" then r.help() else r.help
		v.help = buttons() and NO_KEYS[v.help] or v.help
		v.cuts = cuts
		if tab == LANES then
			local _, x, i = chosen()
			local shots, acts, texts = Layers.blocks(c)
			local _, n = Layers.shot(c, E.at)
			v.lanes = { at = lane, sel = if lane == 1 then n elseif x then i else 0, rows = { shots, acts, texts, if V.can then V.blocks(c) else nil } }
			v.name = if lane == 1 then `Shot {n} of {#c.shots}` elseif x then (if lane == 2 then (Layers.about(Layers.KINDS, x.kind))[2] elseif lane == 3 then "Text" else Layers.voice_name(x, i, V.known)) elseif lane == 2 then "Add Effect" elseif lane == 3 then "Add Text" else "Add Voice"
			v.dot = lane == 2
			if not inside then
				v.sel = 0
				v.help = if buttons() then "Up and down: the rows of the timeline. Left and right: from one part to the next." else "Arrow keys go along the timeline. With the mouse, drag a part or its end."
			end
		end
		v.clip, v.ms, v.at, v.from, v.to, v.keys = c.name, E.ms, E.at, c.from, c.to, keys
		v.mic = if V.take then { level = V.take.level, on = V.take.stage == "on" } else nil
		if P.can then
			v.tabs, v.focus = {}, P.guide
			for i, x in rows do
				v.tabs[i] = x[1]
			end
		end
		if P.scene and tab == P.SCENE then
			local x = P.scene.one()
			v.dot, v.name = not x or P.scene.carry, if P.scene.pick then (if P.scene.pick.kind == "pose" then "Pick a Pose" else "Pick One") elseif x then x.name else nil
		end
		v.hidden, v.edit, v.aspect, v.grid = hidden, E.edit, if aspect > 1 then Config.aspects[aspect] else nil, grid
	end
	SendNUIMessage(v)
	if stale_list then
		stale_list = false
		SendNUIMessage({ action = "list", rows = list_rows() })
	end
end

---------------------------------------------------------------------------
-- Keys
---------------------------------------------------------------------------

local function back()
	if page == "menu" then
		close()
	elseif page == "name" and writing then
		writing, page, stale = nil, "edit", true
	elseif page == "name" then
		go("menu")
	elseif page == "pick" then
		if adding then
			adding = false
			return open_project(project, at_clip)
		end
		page, stale = "name", true
	elseif page == "projects" or page == "manage" then
		go("menu")
	elseif page == "ask" then
		page, stale, stale_list = question.back, true, true
		list_at = 1
	elseif page == "run" or page == "load" and R and R.stage ~= "end" then
		run_over(if R.film then "The export was stopped." else nil)
	elseif page == "load" and not R then
		leave_clip()
		go("menu")
	elseif page == "edit" then
		if hidden then
			hidden, stale = false, true
		elseif E.edit then
			edit(false)
		elseif P.dress and tab ~= P.SCENE and rows_now()[1].label == "Done" then
			P.dress, row_at[tab], P.first, stale = false, 1, 1, true
		elseif P.scene and tab == P.SCENE and P.scene.back() then
			stale = true
		elseif tab == LANES and inside then
			inside, stale = false, true
		else
			save_now()
			leave_clip()
			go("menu")
		end
	end
end

local function delete()
	if page == "projects" then
		local p = projects[list_at]
		if p then
			ask("Delete Project", `{p.name} and its cameras go for good. The recordings stay.`, "Delete", "projects", function()
				table.remove(projects, table.find(projects, p) or 0)
				save(true)
				go(if #projects > 0 then "projects" else "menu")
				say("Project deleted.")
			end)
		end
	elseif page == "manage" then
		local c = recorded_clips[list_at]
		if c then
			ask("Delete Clip", `{c.name} goes for good, also from the projects it is in.`, "Delete", "manage", function()
				local ok, went, why = pcall(clips.delete, c.name)
				if not (ok and went) then
					go("manage")
					return say("It could not be deleted: " .. tostring(if ok then why else went) .. ".")
				end
				for i = #projects, 1, -1 do
					local l = projects[i].clips
					for j = #l, 1, -1 do
						if l[j].name == c.name then
							table.remove(l, j)
						end
					end
					if #l == 0 then
						table.remove(projects, i)
					end
				end
				save(true)
				read_clips()
				go(if #recorded_clips > 0 then "manage" else "menu")
				say("Clip deleted.")
			end)
		end
	end
end

local function name_done()
	naming = naming:match("^%s*(.-)%s*$")
	if writing and writing.done then
		local w = writing
		writing, page, stale = nil, "edit", true
		return w.done(naming)
	elseif writing then
		if naming ~= "" and naming ~= writing.text then
			remember("")
			writing.text = naming
			changed()
		end
		writing, page, stale = nil, "edit", true
		return
	end
	if naming == "" then
		naming = free_name()
	end
	go("pick")
end
local function name_type(s: string) -- "\8" takes the last one away
	for _, code in utf8.codes(s) do
		if code == 8 then
			naming = naming:sub(1, (utf8.offset(naming, -1) or 1) - 1)
		elseif code >= 32 and code ~= 127 and (utf8.len(naming) or 99) < (if writing then 48 else 32) then
			naming ..= utf8.char(code)
		end
	end
	stale = true
end
local function letter_go(down: number, side: number)
	local y = (letter[1] - 1 + down) % 5 + 1
	local x = letter[2]
	if side ~= 0 then
		if y == 5 then -- three wide ones
			x = ((math.ceil(x * 3 / 10) - 1 + side) % 3) * 4 + 1
		else
			x = (x - 1 + side) % 10 + 1
		end
	end
	letter, stale = { y, x }, true
end
local function letter_press()
	if letter[1] < 5 then
		local s = BOARD[letter[1]]:sub(letter[2], letter[2])
		name_type(if caps then s else s:lower())
	else
		local which = math.ceil(letter[2] * 3 / 10)
		if which == 3 then
			return name_done()
		end
		name_type(if which == 1 then " " else "\8")
	end
end

local function enter()
	if page == "menu" then
		MENU[menu_at][2]()
	elseif page == "name" and pad then
		letter_press()
	elseif page == "name" then
		name_done()
	elseif page == "pick" then
		local c = recorded_clips[list_at]
		if c then
			picked[c.name] = not picked[c.name] or nil
		end
	elseif page == "projects" then
		if projects[list_at] then
			read_clips()
			open_project(projects[list_at])
		end
	elseif page == "manage" then
		local c = recorded_clips[list_at]
		if c and #projects < Config.most_projects then
			adding = false
			make_project(free_name(), { c.name })
		end
	elseif page == "ask" then
		if list_at == 1 then
			question.act()
		else
			back()
		end
	elseif page == "edit" and tab == LANES and not inside then
		if lane == 1 or select(2, chosen()) then
			inside, row_at[tab] = true, 1
		else
			lane_add()
		end
	elseif page == "edit" then
		row_do(row_at[tab], "press")
	end
	stale = true
end

local function step(way: number)
	stale = true
	if page == "menu" then
		menu_at = (menu_at - 1 + way) % #MENU + 1
	elseif page == "ask" then
		list_at = 3 - list_at
	elseif page == "edit" and tab == LANES and not inside then
		lane_go(way)
	elseif page == "edit" then
		row_at[tab] = (row_at[tab] - 1 + way) % #rows_now() + 1
		if P.scene and tab == P.SCENE and P.scene.pick then
			P.look_at = now() + 0.12 -- once the arrows rest
		end
	else
		local n = if page == "projects" then #projects else #recorded_clips
		if n > 0 then
			list_at = (list_at - 1 + way) % n + 1
		end
	end
end

local ACTS = {
	back = back, enter = enter, delete = delete, up = function() step(-1) end, down = function() step(1) end,
	create = function() if page == "pick" then create() end end,
	left = function() if tab == LANES and not inside then item_go(-1) else row_do(row_at[tab], "left") end end,
	right = function() if tab == LANES and not inside then item_go(1) else row_do(row_at[tab], "right") end end,
	done = function() if page == "name" then name_done() end end,
	b_up = function() letter_go(-1, 0) end, b_down = function() letter_go(1, 0) end, b_left = function() letter_go(0, -1) end, b_right = function() letter_go(0, 1) end,
	b_erase = function() name_type("\8") end, b_space = function() name_type(" ") end, b_caps = function() caps, stale = not caps, true end,
	tab_left = function() tab_go(tab - 1) end, tab_right = function() tab_go(tab + 1) end,
	play = function() play(not E.playing) end, undo = undo,
	add = function() if tab == LANES and not E.edit then lane_add() else add_key() end end,
	remove = function()
		if tab == LANES and not E.edit then
			item_remove()
		elseif P.scene and tab == P.SCENE then
			if P.scene.one() then
				P.scene.remove()
			else
				P.scene.erase()
			end
		else
			delete_key()
		end
	end,
	photo = function() if P.can then P.photo() end end,
	hide = function() hidden, stale = not hidden, true end, edit = function() edit(not E.edit) end,
	start = function() seek(here().from) end, finish = function() seek(here().to) end,
	key_before = function() key_step(-1) end, key_after = function() key_step(1) end,
	page_up = function() for _ = 1, 8 do if list_at > 1 then step(-1) end end end,
	page_down = function() for _ = 1, 8 do if list_at < #recorded_clips then step(1) end end end,
}
-- Those that need an open clip.
local EDITING = { "photo", "left", "right", "tab_left", "tab_right", "play", "add", "undo", "remove", "hide", "edit", "start", "finish", "key_before", "key_after" }
local function act(name: string, by_pad: boolean)
	if pad ~= by_pad then
		pad, stale = by_pad, true
	end
	if table.find(EDITING, name) and (page ~= "edit" or not E) then
		return
	end
	if P.scene and P.scene.steer then -- clicked on, while a thing is moved with the keys
		P.scene.steer_off(name == "back")
		if name == "back" or name == "enter" then
			return
		end
	end
	if page == "snap" then
		return -- a moment
	elseif hidden and page == "edit" and name == "enter" and P.can then
		return P.photo() -- for a controller: the picture first, then the button
	end
	if hidden and page == "edit" and name ~= "photo" and name ~= "hide" and name ~= "back" and name ~= "play" and name ~= "start" and name ~= "finish" then
		return
	end
	if V.take and page == "edit" then
		return V.key(name)
	end
	ACTS[name]()
end

local REPEAT = { up = true, down = true, left = true, right = true, page_up = true, page_down = true, b_up = true, b_down = true, b_left = true, b_right = true, b_erase = true }
local function pressed(id: string, down: boolean, first: boolean, t: number): boolean -- held down, some go on
	if first then
		due[id] = t + 0.4
		return true
	elseif not down then
		due[id] = nil
	elseif due[id] and t >= due[id] then
		due[id] = t + 0.05
		return true
	end
	return false
end

local KEYS = {} -- what each key and button does
KEYS.list = { up = "up", down = "down", enter = "enter", back = "escape", create = "space", delete = "delete", page_up = "pageup", page_down = "pagedown" }
KEYS.edit = {
	up = "up", down = "down", left = "left", right = "right", enter = "enter", back = "escape", play = "space", add = "k", remove = "delete", hide = "h", edit = "f",
	photo = "p", start = "home", finish = "end", key_before = "pageup", key_after = "pagedown", tab_right = "tab",
}
KEYS.pad_list = { up = "up", down = "down", enter = "a", back = "b", create = "x", delete = "y", page_up = "lb", page_down = "rb" }
KEYS.pad_name = { b_up = "up", b_down = "down", b_left = "left", b_right = "right", enter = "a", back = "b", b_erase = "x", b_space = "y", b_caps = "lb", done = "rb" }
KEYS.pad_edit = { up = "up", down = "down", left = "left", right = "right", enter = "a", back = "b", play = "x", add = "y", remove = "rs", hide = "ls", undo = "view", tab_left = "lb", tab_right = "rb" }

-- The thing chosen in the Scene tab, moved with the keys: they are all its own meanwhile.
function P.steer(dt: number)
	local held = if type(input.pad) == "function" then input.pad() else nil
	held = if type(held) == "table" then held else nil
	local function hit(key: string, button: string): boolean
		local down = held ~= nil and held[button] == true
		local first = down and not was[button]
		was[button] = down
		return first or input.pressed(key)
	end
	local out, done = hit("escape", "b"), hit("enter", "a")
	if out or done or input.pressed("g") then
		return P.scene.steer_off(out)
	end
	local function on_(name: string): number
		return if input.down(name) then 1 else 0
	end
	local function stick(v): number
		v = v or 0
		return if math.abs(v) < 0.15 then 0 else v
	end
	local away, right, up = on_("w") - on_("s") + on_("up") - on_("down"), on_("d") - on_("a") + on_("right") - on_("left"), on_("e") - on_("q")
	local turn = on_("f") - on_("r")
	if away ~= 0 or right ~= 0 or up ~= 0 or turn ~= 0 then
		pad, stale = false, stale or pad
	elseif held then
		away, right = stick(held.ly), stick(held.lx)
		up = (if held.rb then 1 else 0) - (if held.lb then 1 else 0)
		turn = stick(held.lt) - stick(held.rt)
		if away ~= 0 or right ~= 0 or up ~= 0 or turn ~= 0 then
			pad, stale = true, stale or not pad
		end
	end
	P.scene.steer_by(clamp(away, -1, 1), clamp(right, -1, 1), up, turn, input.down("shift"), dt)
end

local scrubbed = 0
local function keys(t: number, dt: number)
	local typed = input.typed()
	local editing = page == "edit"
	if P.scene and P.scene.steer then
		if editing and tab == P.SCENE and not E.edit then
			return P.steer(dt)
		end
		P.scene.steer_off()
	end
	if page == "name" and type(typed) == "string" and typed ~= "" then
		name_type(typed)
		pad = false
	end
	if editing and input.down("ctrl") then
		if input.pressed("z") then
			return act("undo", false)
		elseif P.scene and tab == P.SCENE and input.pressed("d") then
			return P.scene.copy()
		end
	end
	for name, key in if editing then KEYS.edit else KEYS.list do
		if page == "name" and name ~= "enter" and name ~= "back" then
			continue
		end
		local first = input.pressed(key)
		if pressed(name, REPEAT[name] == true and input.down(key), first, t) and (first or REPEAT[name]) then
			if name == "tab_right" and input.down("shift") then
				name = "tab_left"
			end
			act(name, false)
			if page ~= (if editing then "edit" else page) then
				return
			end
		end
	end
	if not open or (editing and (page ~= "edit" or not E)) then
		return
	end
	if editing and P.scene and tab == P.SCENE and P.scene.one() and not E.edit and input.pressed("r") then
		P.scene.mode, stale = if P.scene.mode == "move" then "turn" else "move", true
	end
	if editing and P.scene and tab == P.SCENE and P.scene.one() and not P.scene.pick and not E.edit and not hidden and input.pressed("g") then
		return P.scene.steer_on()
	end
	if editing and not E.edit then
		for key, way in { q = "tab_left", e = "tab_right" } do
			if input.pressed(key) then
				act(way, false)
			end
		end
	end
	local held = if type(input.pad) == "function" then input.pad() else nil
	if type(held) ~= "table" then
		held = nil
		was = {}
	else
		local lt, rt = held.lt or 0, held.rt or 0
		local list = if page == "edit" then KEYS.pad_edit elseif page == "name" then KEYS.pad_name else KEYS.pad_list
		for name, button in list do
			local down = held[button] == true
			local first = down and not was[button]
			if pressed("pad_" .. name, REPEAT[name] == true and down, first, t) and (first or REPEAT[name]) then
				if page == "edit" and (button == "lb" or button == "rb") then
					if (if button == "lb" then lt else rt) > 0.3 then
						name = if button == "lb" then "start" else "finish"
					elseif E.edit then
						continue -- down and up
					end
				end
				was[button] = true
				act(name, true)
				if not open or page ~= "edit" or list ~= KEYS.pad_edit then
					break
				end
			end
		end
		for _, button in { "a", "b", "x", "y", "lb", "rb", "ls", "rs", "up", "down", "left", "right", "view" } do
			was[button] = held[button] == true
		end
	end
	if not open or page ~= "edit" or not E or V.take then
		return
	end
	-- Along the line: slowly at first, faster the longer or the harder it is held.
	local way = (if input.down("period") then 1 else 0) - (if input.down("comma") then 1 else 0)
	local hard = 1
	if held and not held.lb and not held.rb then
		local v = (held.rt or 0) - (held.lt or 0)
		if math.abs(v) > 0.12 then
			way, hard = math.sign(v), v * v * 2
			if not pad then
				pad, stale = true, true
			end
		end
	end
	if way == 0 then
		scrubbed = 0
	else
		scrubbed += dt
		seek(E.at + way * hard * dt * 1000 * clamp(0.3 + scrubbed * 0.8, 0.3, 3))
	end
	if E.edit then
		local turned = input.wheel()
		if turned ~= 0 then
			speed, stale = clamp(speed + turned, 1, 100), true
		end
		fly(dt, held)
		if held and (math.abs(held.lx) > 0.3 or math.abs(held.ly) > 0.3 or math.abs(held.rx) > 0.3 or math.abs(held.ry) > 0.3) and not pad then
			pad, stale = true, true
		end
	end
end

---------------------------------------------------------------------------
-- Opening and closing
---------------------------------------------------------------------------

local function hands(on_: boolean)
	input.capture(on_)
	input.text(on_)
end

local REC -- recording since
local function rec_over(quiet: boolean?)
	if not REC then
		return
	end
	REC = nil
	SendNUIMessage({ action = "rec" })
	local ok, name, why = pcall(clips.record, false)
	if not open then
		SetNuiPersistent(false)
	end
	if quiet then
		return
	elseif ok and type(name) == "string" then
		ui.notify(`Clip saved: {name}`, 5000)
	elseif ok and name == nil then
		ui.notify("That was too short to keep.", 4000)
	else
		ui.notify("The clip was not saved: " .. tostring(if ok then why else name), 6000)
	end
end
local function in_city(): boolean
	local ok, x, why = pcall(call, "xel_core", "hudNow")
	if ok and x == nil and why == "xel_core is not running" then
		return true -- a server without XEL: server.luau asks for the player itself
	end
	return ok and type(x) == "table" and (x.visible == true or type(x.job) == "string" and x.job ~= "")
end
local function rec_start()
	if open or asked_at then
		return
	elseif not in_city() then
		return ui.notify("You are not in the city yet.", 4000)
	end
	local ok, name, why = pcall(clips.record, true)
	if not (ok and type(name) == "string") then
		return ui.notify("It can't record now: " .. tostring(if ok then why else name), 5000)
	end
	REC = now()
	SetNuiPersistent(true)
	SendNUIMessage({ action = "rec", on = true })
	ui.notify(`Recording. Stop with /{Config.command} or hold L3+R3.`, 5000)
end
local function rec_switch()
	if REC then
		rec_over()
	else
		rec_start()
	end
end

-- The game's own signs at the top right, up when the police see or look for somebody: not in the editor nor in its films.
local SIGNS = { "0x23417704", "0x65e0fdc2" }
local function sign(off: boolean)
	if type(hud) == "table" and type(hud.widget) == "function" then
		for _, id in SIGNS do
			pcall(hud.widget, id, off)
		end
	end
end

close = function()
	if not open then
		return
	end
	open, lost_at, asked_at = false, nil, nil
	if save_at then
		save_now()
	end
	if R and R.film then
		pcall(clips.film_stop)
	end
	R, project, P.shot, P.name = nil, nil, nil, nil
	leave_clip()
	sign(false)
	net.emit("vice-editor:close")
	SendNUIMessage({ action = "close" })
	SetNuiFocus(false, false)
	pcall(call, "xel_core", "clearScreen", "vice-editor", false)
	if from_menu then
		from_menu = false
		set_timeout(50, function()
			pcall(call, "vice-pause", "back", "editor")
		end)
	end
	-- A moment later, or the key that closed it does something in the game.
	set_timeout(250, function()
		if not open then
			hands(false)
			SetNuiPersistent(false)
		end
	end)
end

local function show(menu: boolean): boolean
	if open or asked_at then
		return true
	elseif not in_city() then
		return false
	end
	rec_over()
	from_menu, asked_at = menu, now()
	SetNuiPersistent(true) -- the page loads meanwhile
	net.emit("vice-editor:open")
	return true
end
net.on("vice-editor:may", function(may, why)
	if not asked_at then
		if may then
			net.emit("vice-editor:close")
		end
		return
	end
	asked_at = nil
	SetNuiFocusKeepInput(true)
	if may == true and not SetNuiFocus(true, true) then
		may, why = false, "Another page is open."
		net.emit("vice-editor:close")
	end
	if may ~= true then
		SetNuiPersistent(false)
		why = if type(why) == "string" then why else "The editor can't open now."
		if P.name then -- the moment isn't lost: in a car, say
			P.kept, P.name = P.name, nil
			why ..= ` Your moment is kept: then type /{Config.photo} again.`
		end
		set_timeout(400, function()
			ui.notify(why, 8000)
		end)
		if from_menu then
			from_menu = false
			pcall(call, "vice-pause", "back", "editor")
		end
		return
	end
	open, opened_at, lost_at, menu_at, hidden, toast = true, now(), nil, 1, false, nil
	sign(true)
	last_place = camera.get()
	local ok, buttons = pcall(call, "vice-lang", "pads")
	ps = ok and buttons == "playstation"
	fx_sent = ""
	was = { a = true, b = true, view = true }
	hands(true)
	go("menu")
	if P.name then
		local name = P.name
		P.name = nil
		if not by_name[name] then
			say("That moment was not recorded. Try again.")
		elseif #projects >= Config.most_projects then
			say("There are too many projects. Delete one first.")
		else
			local n, taken = 0, true
			while taken do
				n += 1
				taken = false
				for _, p in projects do
					taken = taken or p.name == named(`Photo {n}`)
				end
			end
			make_project(named(`Photo {n}`), { name })
		end
	end
end)
-- This moment: about a second of it is recorded, and the editor opens there.
function P.begin()
	if open or asked_at or P.soon then
		return
	elseif not in_city() then
		return ui.notify("You are not in the city yet.", 4000)
	elseif REC then
		return ui.notify(`Stop the recording first: /{Config.command}`, 4000)
	end
	if P.kept then
		P.name, P.kept = P.kept, nil
		show(false)
		return
	end
	local ok, name, why = pcall(clips.record, true)
	if not (ok and type(name) == "string") then
		return ui.notify("It can't take a photo now: " .. tostring(if ok then why else name), 5000)
	end
	P.soon = { since = now() }
	SetNuiPersistent(true) -- the page loads meanwhile
end
function P.soon_tick(t: number)
	local s = P.soon
	if not s.name then
		if t - s.since < 1.2 then
			return
		end
		local ok, name = pcall(clips.record, false)
		if not (ok and type(name) == "string") then
			P.soon = nil
			SetNuiPersistent(false)
			return ui.notify("That moment was not recorded. Try again.", 5000)
		end
		s.name, s.since, s.looked = name, t, t
	elseif t - s.looked >= 0.15 then -- written by now?
		s.looked = t
		read_clips()
		if by_name[s.name] or t - s.since > 4 then
			P.soon, P.name = nil, s.name
			if not show(false) then
				P.name = nil
				SetNuiPersistent(false)
			end
		end
	end
end

RegisterNUICallback("ready", function(data, cb)
	cb({})
	local wide = type(data) == "table" and tonumber(data.wide)
	if wide and wide > 0.3 and wide < 6 then
		P.ratio = wide
	end
	loaded, fx_sent = true, ""
	stale, stale_list = true, true
	if REC then
		SendNUIMessage({ action = "rec", on = true })
	end
end)
-- The pictures of the clips asked for; sending: the one on its way; PART: how many letters of it go at once.
local PICS = { wanted = {}, sending = nil, PART = 28000 }
RegisterNUICallback("pic", function(data, cb)
	cb({})
	if open and type(data) == "table" and type(data.name) == "string" and by_name[data.name] and #PICS.wanted < 400 then
		table.insert(PICS.wanted, 1, data.name) -- what was looked at last comes first
	end
end)
RegisterNUICallback("act", function(data, cb)
	cb({})
	if not open or type(data) ~= "table" or type(data.name) ~= "string" then
		return
	end
	local i, name = tonumber(data.i), data.name
	if ACTS[name] then
		act(name, false)
	elseif V.take then
		return
	elseif name == "gizmo" and P.scene and E and page == "edit" and tab == P.SCENE and not hidden then
		local u, w = tonumber(data.u) or 0.5, tonumber(data.v) or 0.5
		if data.side == "down" and (data.id == "x" or data.id == "y" or data.id == "z" or data.id == "c") then
			P.scene.grab(data.id, u, w)
		elseif data.side == "move" then
			P.scene.pull(u, w, data.step == true)
		elseif data.side == "up" then
			P.scene.let_go()
		elseif data.side == "click" and not P.scene.pick then
			P.scene.click(u, w)
		end
		stale = true
	elseif name == "tab" and i and E and page == "edit" then
		tab_go(i)
	elseif name == "row" and i and E and page == "edit" then
		if P.scene and P.scene.steer then
			P.scene.steer_off()
		end
		row_do(i, tostring(data.what), tonumber(data.far))
	elseif name == "lane" and E and page == "edit" and tab == LANES and (i == 1 or i == 2 or i == 3 or i == 4 and V.can) then -- a click on an empty place of a row
		lane, inside, stale = i, false, true
		item[2], item[3], item[4] = nil, nil, nil
		if tonumber(data.ms) then
			seek(tonumber(data.ms) :: number)
		end
	elseif name == "part" and E and page == "edit" and tab == LANES and i and (data.lane == 1 or data.lane == 2 or data.lane == 3 or data.lane == 4 and V.can) then
		local c = here()
		local list = if data.lane == 1 then c.shots elseif data.lane == 2 then c.acts elseif data.lane == 3 then c.texts else c.voices
		local x, side, ms = list[i], data.side, tonumber(data.ms)
		if not x then
			return
		end
		lane, stale = data.lane, true
		if lane > 1 then
			item[lane] = i
		end
		if side == "press" then -- chosen
			inside, row_at[LANES] = true, 1
			local till = if lane == 1 then (if list[i + 1] then list[i + 1].t else c.ms) else x.t + math.max(x.len, 30)
			if E.at < x.t or E.at >= till then
				seek(x.t)
			end
		elseif side == "drop" then
			if lane > 1 then
				item[lane] = Layers.sort(list, x)
			end
		elseif ms then
			remember(`part{lane}{i}{side}`)
			if lane == 1 then
				Layers.move_cut(c, i, ms)
				seek(c.shots[i].t)
			elseif side == "to" then
				if x.len > 0 then
					x.len = math.floor(clamp(ms - x.t, 100, if lane == 4 then x.ms - x.from else 60000))
				end
			else
				x.t = math.floor(clamp(ms, 0, c.ms))
				seek(x.t)
			end
			E.rate = nil
			changed()
		end
	elseif name == "seek" and E and page == "edit" and tonumber(data.ms) then
		seek(tonumber(data.ms) :: number)
	elseif name == "trim" and E and page == "edit" and tonumber(data.ms) then
		local c, ms = here(), math.floor(tonumber(data.ms) :: number)
		remember("trim" .. tostring(data.side))
		if data.side == "from" then
			c.from = clamp(ms, 0, c.to - 100)
			seek(c.from)
		else
			c.to = clamp(ms, c.from + 100, E.ms)
			seek(c.to)
			clips.play({ ["until"] = c.to })
		end
		changed()
	elseif (name == "over" or name == "click") and i and page ~= "edit" then
		local n = if page == "menu" then #MENU elseif page == "ask" then 2 elseif page == "projects" then #projects else #recorded_clips
		if i >= 1 and i <= n and (page == "menu" or page == "ask" or page == "projects" or page == "pick" or page == "manage") then
			if page == "menu" then
				menu_at = i
			else
				list_at = i
			end
			stale = true
			-- In the lists of clips and projects a click chooses; a second one, or the box, does it.
			if name == "click" and (page == "menu" or page == "ask" or page == "pick" or data.twice == true) then
				enter()
			end
		end
	end
end)
on("nui_unloaded", function()
	loaded = false
	if open then
		from_menu = false
		close()
	end
end)

provide("open", function(menu) -- the pause menu's row
	return show(menu == true)
end)
provide("is_open", function()
	return open
end)
provide("can", function()
	return true
end)
register_command("editor", function()
	if not show(false) then
		ui.notify("You are not in the city yet.", 4000)
	end
end, { help = "The Vice Editor: films your recorded clips again with cameras of your own", usage = "/editor" })
register_command(Config.command, rec_switch, { help = "Starts recording a clip for the Vice Editor, and ends it", usage = "/" .. Config.command })

if P.can then
	register_command(Config.photo, P.begin, { help = "Freezes this moment in the Vice Editor, to take a photo of it", usage = "/" .. Config.photo })
end

local last, held_since, lease = now(), nil, 0
on("tick", function()
	local t = now()
	local dt = clamp(t - last, 0, 0.1)
	last = t
	if asked_at and t - asked_at > 8 then
		asked_at = nil
		from_menu = false
		SetNuiPersistent(false)
		ui.notify("The editor didn't open. Try again.", 5000)
	end
	if not open then
		if P.soon then
			P.soon_tick(t)
		end
		if REC then
			if clips.recording() == nil then
				rec_over() -- it ended by itself: the longest there is
			end
		end
		if input.overlay_busy() then
			held_since = nil
			return
		end
		local both = if type(input.pad) == "function" then input.pad() else nil
		if type(both) == "table" and both.ls and both.rs then
			held_since = held_since or t
			if held_since > 0 and t - held_since >= Config.hold then
				held_since = 0 -- once for each time they are held
				rec_switch()
			end
		else
			held_since = nil
		end
		return
	end
	if t > lease then
		lease = t + 1
		pcall(call, "xel_core", "clearScreen", "vice-editor", true)
	end
	if not (E and E.edit) then
		if IsNuiFocused() then
			lost_at = nil
		else
			lost_at = lost_at or t
			if t - lost_at > 1 and not (R and R.film) then
				from_menu = false
				return close() -- another page or the console took over
			end
		end
	end
	if t - opened_at < 0.25 then
		input.typed()
	else
		keys(t, dt)
	end
	if not open then
		return
	end
	if L then
		loading(t)
		if L then
			local far = math.floor(L.far * 100)
			if far ~= L.told then
				L.told = far
				SendNUIMessage({ action = "far", far = far })
			end
		end
	elseif E and (page == "edit" or page == "run" or page == "name" or page == "snap" or R) then
		local s = clips.state()
		if type(s) ~= "table" then
			leave_clip()
			R = nil
			go("menu")
			say("The clip went away.")
		else
			if s.at ~= E.told then
				E.at, E.told = s.at, s.at
				settle_shot()
				if page == "edit" then
					local _, n = Layers.shot(here(), s.at)
					if n ~= E.shot_n then
						E.shot_n, stale = n, true
					end
					local on_key = key_here()
					if on_key ~= E.on_key then
						E.on_key, stale = on_key, true
					end
					SendNUIMessage({ action = "time", at = s.at })
				end
			end
			E.shown = s.shown
			if s.lost and s.lost ~= E.lost then
				E.lost = s.lost
				say("A recording could not be saved: " .. tostring(s.lost) .. ".", 6)
			end
			if E.playing and not s.playing then
				E.playing, stale = false, true
			end
			V.tick(t) -- after that: it may start the clip, which `s` doesn't know yet
			if page ~= "load" then
				if P.scene then
					if P.look_at and t >= P.look_at then
						P.look_at = nil
						if P.scene.pick and page == "edit" and tab == P.SCENE then
							P.scene.look(row_at[tab])
						end
					end
					if P.scene.carry and E.edit then
						P.scene.here(true)
					end
				end
				place(here())
				effects(here())
				action(here())
				P.air(t, dt)
				if P.scene then
					P.scene.sync(t)
					P.arrows()
				end
			end
			if R then
				running(t)
			elseif P.shot then
				P.snap(t)
			elseif P.guide and page == "edit" then
				P.focus_dots()
			end
		end
	end
	if E and page == "edit" and E.edit and t - (E.drawn or 0) > 0.1 then
		E.drawn, stale = t, true -- the numbers follow the camera
	end
	if toast and t >= toast_till then
		toast, stale = nil, true
	end
	if save_at and t >= save_at then
		save_now()
	end
	if E and #E.fuses > 0 then
		fuses()
	end
	if E and E.show_at and t >= E.show_at then
		E.show_at = nil
		local _, x = chosen()
		if x and lane == 2 and (x.kind == "boom" or x.kind == "big") and not E.playing then
			blow(x)
		end
	end
	if loaded and (PICS.sending or #PICS.wanted > 0) then
		if not PICS.sending then
			local name = table.remove(PICS.wanted, 1)
			local ok, data = pcall(clips.picture, name)
			PICS.sending = { name = name, data = if ok and type(data) == "string" then data else "", at = 1 }
		end
		-- A message to the page holds 32 KB: a picture goes in parts, one a frame.
		local part = PICS.sending.data:sub(PICS.sending.at, PICS.sending.at + PICS.PART - 1)
		PICS.sending.at += PICS.PART
		local last = PICS.sending.at > #PICS.sending.data
		SendNUIMessage({ action = "pic", name = PICS.sending.name, data = part, last = last })
		if last then
			PICS.sending = nil
		end
	end
	if loaded and stale then
		draw()
	end
end)

on("resource_stopping", function()
	from_menu = false
	if P.soon and not P.soon.name then
		pcall(clips.record, false)
	end
	rec_over(true)
	close()
	hands(false)
end)
