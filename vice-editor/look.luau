-- Copyright (c) 2026 Vice Republic. MIT License: see LICENSE.
-- The camera of the editor, as plain sums: no part of the game is asked here. Degrees and metres, heading 0 is north and turns left.
-- A keyframe: {t, mode = "free" | "look" | "follow", who, ease = "smooth" | "ease" | "linear" | "cut", x, y, z, pitch, heading, fov, roll,
-- dof, focus, on_target, aperture, shutter, shake}. "look": pitch and heading are off the line to the target. "follow": x, y, z are off the target.
-- `where(who, t)` says where a target is.
Look = {}

local CHEST = 0.5 -- above where the game has a character's middle

local function clamp(v: number, low: number, high: number): number
	return math.min(high, math.max(low, v))
end
local function mix(a: number, b: number, u: number): number
	return a + (b - a) * u
end
local function turn(from: number, to: number): number -- the short way round
	return (to - from + 180) % 360 - 180
end
Look.clamp, Look.mix, Look.turn = clamp, mix, turn

function Look.aim(x: number, y: number, z: number, to): (number, number)
	local dx, dy, dz = to.x - x, to.y - y, to.z + CHEST - z
	local flat = math.sqrt(dx * dx + dy * dy)
	if flat < 0.01 and math.abs(dz) < 0.01 then
		return 0, 0
	end
	return math.deg(math.atan2(dz, flat)), math.deg(math.atan2(-dx, dy)) % 360
end

function Look.ahead(pitch: number, heading: number): (number, number, number)
	local p, h = math.rad(pitch), math.rad(heading)
	return -math.sin(h) * math.cos(p), math.cos(h) * math.cos(p), math.sin(p)
end

local SAME = { "fov", "roll", "dof", "focus", "on_target", "aperture", "shutter", "shake" }

-- One keyframe at a moment, as a place in the world.
function Look.shot(k, t: number, where)
	local at = if k.mode == "free" then nil else where(k.who, t)
	local s = { x = k.x, y = k.y, z = k.z, pitch = k.pitch, heading = k.heading }
	if at and k.mode == "follow" then
		s.x += at.x
		s.y += at.y
		s.z += at.z
	elseif at and k.mode == "look" then
		local p, h = Look.aim(s.x, s.y, s.z, at)
		s.pitch, s.heading = clamp(p + k.pitch, -89, 89), (h + k.heading) % 360
	end
	for _, id in SAME do
		s[id] = k[id]
	end
	return s
end

-- The keyframe that shows shot `s`.
function Look.hold(s, mode: string, who: number, t: number, where)
	local k = { t = t, mode = mode, who = who, x = s.x, y = s.y, z = s.z, pitch = s.pitch, heading = s.heading }
	local at = if mode == "free" then nil else where(who, t)
	if at and mode == "follow" then
		k.x -= at.x
		k.y -= at.y
		k.z -= at.z
	elseif at and mode == "look" then
		k.pitch, k.heading = 0, 0
	end
	for _, id in SAME do
		k[id] = s[id]
	end
	return k
end

-- Between two values with the speeds they have there (both over the whole way): never a jolt where two ways meet.
local function bend(a: number, b: number, ma: number, mb: number, u: number): number
	local u2, u3 = u * u, u * u * u
	return (2 * u3 - 3 * u2 + 1) * a + (u3 - 2 * u2 + u) * ma + (3 * u2 - 2 * u3) * b + (u3 - u2) * mb
end

-- The camera at `t`: before the first keyframe and after the last it stays with them. They are in the order of time.
function Look.at(keys, t: number, where)
	local n = 0
	for i, k in keys do
		if k.t > t then
			break
		end
		n = i
	end
	if #keys == 0 then
		return nil
	elseif n == 0 then
		return Look.shot(keys[1], t, where)
	elseif n == #keys or keys[n].ease == "cut" then
		return Look.shot(keys[n], t, where)
	end
	local ka, kb = keys[n], keys[n + 1]
	local a, b = Look.shot(ka, t, where), Look.shot(kb, t, where)
	local way = kb.t - ka.t
	local u = (t - ka.t) / way
	local s = { dof = if u < 0.5 then a.dof else b.dof, on_target = if u < 0.5 then a.on_target else b.on_target }
	-- Each way round is the short one from the keyframe before.
	b.heading = a.heading + turn(a.heading, b.heading)
	local MOVE = { "x", "y", "z", "pitch", "heading", "fov", "roll" }
	if ka.ease == "smooth" then
		local before = if n > 1 and keys[n - 1].ease ~= "cut" then keys[n - 1] else nil
		local after = if kb.ease ~= "cut" then keys[n + 2] else nil
		local p, q = before and Look.shot(before, t, where), after and Look.shot(after, t, where)
		if p then
			p.heading = a.heading + turn(a.heading, p.heading)
		end
		if q then
			q.heading = b.heading + turn(b.heading, q.heading)
		end
		for _, id in MOVE do
			local ma = if p then (b[id] - p[id]) / (kb.t - before.t) * way else 0
			local mb = if q then (q[id] - a[id]) / (after.t - ka.t) * way else 0
			s[id] = bend(a[id], b[id], ma, mb, u)
		end
	else
		local e = if ka.ease == "ease" then u * u * (3 - 2 * u) else u
		for _, id in MOVE do
			s[id] = mix(a[id], b[id], e)
		end
	end
	for _, id in { "focus", "aperture", "shake" } do
		s[id] = mix(a[id], b[id], u)
	end
	s.shutter = math.exp(mix(math.log(a.shutter), math.log(b.shutter), u))
	-- Two that look at the same one: it stays where it is in the picture all the way.
	if ka.mode == "look" and kb.mode == "look" and ka.who == kb.who then
		local at = where(ka.who, t)
		if at then
			local pitch, heading = Look.aim(s.x, s.y, s.z, at)
			local e = u * u * (3 - 2 * u)
			s.pitch, s.heading = pitch + mix(ka.pitch, kb.pitch, e), heading + mix(ka.heading, kb.heading, e)
		end
	end
	s.pitch, s.heading, s.fov = clamp(s.pitch, -89, 89), s.heading % 360, clamp(s.fov, 5, 120)
	return s
end

-- What the launcher's camera is given: with the shake of a hand, where it is sharp, and how much a movement smears.
function Look.lens(s, t: number, target, more: number?)
	local shake, x = ((s.shake or 0) + (more or 0)) / 100, t / 1000
	local function wave(a: number, b: number): number
		return (math.sin(x * a) + 0.6 * math.sin(x * a * 2.3 + b) + 0.35 * math.sin(x * a * 4.1 + b * 2)) / 1.95
	end
	local out = {
		x = s.x, y = s.y, z = s.z, pitch = clamp(s.pitch + shake * 3 * wave(5.3, 1.3), -89, 89), heading = (s.heading + shake * 3 * wave(4.6, 4.1)) % 360,
		roll = (s.roll or 0) + shake * 2 * wave(3.7, 2.6), fov = clamp(s.fov, 5, 120),
	}
	if s.dof then
		out.focus = s.focus
		if s.on_target and target then
			out.focus = clamp(math.sqrt((target.x - s.x) ^ 2 + (target.y - s.y) ^ 2 + (target.z + CHEST - s.z) ^ 2), 0.2, 1000)
		end
	end
	local n = s.shutter or 1000
	out.smear = if n >= 999 then 0 else clamp((1 / n - 0.001) / (1 / 24 - 0.001), 0, 1)
	return out
end
