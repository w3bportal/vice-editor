-- Copyright (c) 2026 Vice Republic. MIT License: see LICENSE.
-- The tabs of the editor, row by row: what each is called, shows, does and explains. `S` is what client.luau gives them.
-- A row: {label, help, kind = "choice" | "slider" | "action", show() -> text, far?() -> 0 to 1, go?(step), set?(0 to 1), press?()}.
Rows = {}

local function find(list, value, by): number
	for i, v in list do
		if (if by then v[by] else v) == value then
			return i
		end
	end
	return 1
end
local function about(value: number, step: number): number
	return math.floor(value / step + 0.5) * step
end
local function percent(v): string
	return `{math.floor(v + 0.5)}%`
end

function Rows.make(S)
	local clamp = Look.clamp
	local function choice(label, help, list, get, set)
		return {
			label = label, help = help, kind = "choice", show = function() return tostring(list[get()] or "") end,
			go = function(step)
				set((get() - 1 + step) % #list + 1)
			end,
		}
	end
	local function switch(label, help, get, set)
		return choice(label, help, { "Off", "On" }, function() return if get() then 2 else 1 end, function(i) set(i == 2) end)
	end
	local function slider(label, help, low, high, step, get, set, show)
		return {
			label = label, help = help, kind = "slider", show = function() return show(get()) end,
			far = function() return clamp((get() - low) / (high - low), 0, 1) end,
			go = function(way) set(clamp(about(get() + way * step, step), low, high)) end,
			set = function(far) set(clamp(about(low + far * (high - low), step), low, high)) end,
		}
	end
	local function action(label, help, press, show)
		return { label = label, help = help, kind = "action", press = press, show = show or function() return "" end }
	end
	-- A value of the camera at the playhead, or of the effects of the clip.
	local function cam(id)
		return function() return S.view()[id] end, function(v) S.change(id, v) end
	end
	local function fx(id)
		return function() return S.fx()[id] end, function(v) S.fx_set(id, v) end
	end

	local MODES, MODE_NAMES = { "free", "look", "follow" }, { "Free", "Look At", "Follow" }
	local MODE_HELP = {
		free = "Free: stays where you put it.", look = "Look At: stays in place and keeps the target in view.",
		follow = "Follow: moves along with the target, as far from it as you put it.",
	}
	local EASES, EASE_NAMES = { "smooth", "ease", "linear", "cut" }, { "Smooth", "Ease", "Linear", "Cut" }
	local EASE_HELP = {
		smooth = "How the camera gets to the next keyframe. Smooth: one flowing move through all of them.",
		ease = "How the camera gets to the next keyframe. Ease: starts and stops softly at each.",
		linear = "How the camera gets to the next keyframe. Linear: at the same speed all the way.",
		cut = "How the camera gets to the next keyframe. Cut: stays, then jumps there.",
	}

	local mode = choice("Camera Mode", "", MODE_NAMES, function() return find(MODES, S.view().mode) end, function(i) S.change("mode", MODES[i]) end)
	mode.help = function() return MODE_HELP[S.view().mode] end
	local ease = choice("Transition", "", EASE_NAMES, function() return find(EASES, S.view().ease) end, function(i) S.change("ease", EASES[i]) end)
	ease.help = function() return EASE_HELP[S.view().ease] end
	local target = {
		label = "Target", help = "What the camera tracks: the player, or any recorded vehicle or person.", kind = "choice",
		show = function() return S.target_name(S.view().who) end,
		go = function(step) S.change("who", S.target_step(S.view().who, step)) end,
	}
	local aperture_get, aperture_set = cam("aperture")
	local far_get, far_set = cam("focus")
	local far = slider("Focus Distance", "How far away the picture is sharp.", 0.5, 300, 0.1, far_get, far_set, function(v) return string.format("%.1f m", v) end)
	far.go = function(way) -- finer up close
		local v = far_get()
		local step = if v < 5 then 0.1 elseif v < 20 then 0.5 elseif v < 80 then 2 else 10
		far_set(clamp(about(v + way * step, step), 0.5, 300))
	end
	local SHUT = Config.shutters
	local shut = {
		label = "Shutter Speed", help = "Slower shutter speeds add motion blur.", kind = "slider", show = function() return `1/{math.floor(S.view().shutter + 0.5)}` end,
	}
	local function shut_at(): number
		local best, off = 1, math.huge
		for i, n in SHUT do
			local d = math.abs(math.log(n / S.view().shutter))
			if d < off then
				best, off = i, d
			end
		end
		return best
	end
	shut.far = function() return (shut_at() - 1) / (#SHUT - 1) end
	shut.go = function(way) S.change("shutter", SHUT[clamp(shut_at() + way, 1, #SHUT)]) end
	shut.set = function(f) S.change("shutter", SHUT[clamp(math.floor(f * (#SHUT - 1) + 1.5), 1, #SHUT)]) end

	local fov_get, fov_set = cam("fov")
	local roll_get, roll_set = cam("roll")
	local shake_get, shake_set = cam("shake")
	local dof_get, dof_set = cam("dof")
	local on_get, on_set = cam("on_target")
	local camera_tab = {
		switch("Edit Camera", "On: the mouse and WASD move the camera. Off: the mouse is a pointer. (F)", S.editing, S.edit),
		slider("Speed", "The movement speed of the camera.", 1, 100, 1, S.speed, S.speed_set, percent),
		mode, target, ease,
		action("Add Keyframe", "Keep this view at the playhead (Y). The camera moves from one keyframe to the next.", S.add_key),
		action("Delete Keyframe", "Remove the keyframe at the playhead (R3). PgUp / PgDn go to the previous and next one.", S.delete_key, S.key_name),
		slider("Field of View", "How wide the lens is. Lower values zoom in.", 5, 120, 0.5, fov_get, fov_set, function(v) return string.format("%.1f\u{b0}", v) end),
		slider("Roll", "Tilts the camera to one side.", -90, 90, 1, roll_get, roll_set, function(v) return `{math.floor(v + 0.5)}\u{b0}` end),
		switch("Depth of Field", "Blur what is in front of and behind the focus distance.", dof_get, dof_set),
		far,
		switch("Focus on Target", "Keep the focus distance on the camera's target while it moves.", on_get, on_set),
		slider("Aperture", "The number on the lens. The game sets by itself how strong the blur is.", 1.4, 22, 0.1, aperture_get, aperture_set, function(v) return string.format("f/%.1f", v) end),
		shut,
		slider("Camera Shake", "The shake of a camera held by hand.", 0, 100, 1, shake_get, shake_set, percent),
		choice("Aspect Ratio", "The frame shown in the preview. Bars are a guide; export keeps the full frame.", Config.aspects, S.aspect, S.aspect_set),
		switch("Grid", "Lines that cut the picture in thirds. Not in the export.", S.grid, S.grid_set),
	}

	local P = S.studio -- nil with an older launcher
	if P then
		table.insert(camera_tab, switch("Focus Guide", "Green dots show what is sharp. Turn on Depth of Field first. Not in the export.", P.guide, P.guide_set))
		table.insert(camera_tab, 3, action("Save Photo", "Saves the picture to your Pictures folder, in the shape of Aspect Ratio. (P)", P.photo))
	end

	local names = {}
	for i, f in Config.filters do
		names[i] = f[1]
	end
	local filter_get, filter_set = fx("filter")
	local power_get, power_set = fx("power")
	local tint_get, tint_set = fx("tint")
	local tone_get, tone_set = fx("tone")
	local dark_get, dark_set = fx("vignette")
	local grain_get, grain_set = fx("grain")
	local lines_get, lines_set = fx("lines")
	local bars_get, bars_set = fx("bars")
	local in_get, in_set = fx("fade_in")
	local out_get, out_set = fx("fade_out")
	local function seconds(v): string
		return if v == 0 then "Off" else string.format("%.1f s", v)
	end
	local function signed(v): string
		v = math.floor(v + 0.5)
		return if v > 0 then `+{v}` else tostring(v)
	end
	local picture, filters = {}, {}
	if P then
		for _, r in {
			{ "exposure", "Exposure", "How bright the whole picture is." }, { "contrast", "Contrast", "The difference between dark and light." },
			{ "highlights", "Highlights", "Only the light parts: brighter or calmer." }, { "shadows", "Shadows", "Only the dark parts: lighter or darker." },
			{ "saturation", "Saturation", "How strong the colours are. All the way down is black and white." }, { "warmth", "Warmth", "Warmer (orange) or colder (blue)." },
			{ "hue", "Tint", "More pink, or more green." }, { "gamma", "Gamma", "Lifts or lowers the middle, without the black and the white." },
			{ "sharp", "Sharpness", "Makes edges crisper.", 0 }, { "bloom", "Bloom", "Light parts glow.", 0 },
			{ "flare", "Lens Flare", "Lights streak across the lens.", 0 }, { "fringe", "Colour Fringing", "Red and blue edges, as an old lens makes.", 0 },
		} do
			local get, set = fx(r[1])
			table.insert(picture, slider(r[2], r[3], r[4] or -100, 100, 5, get, set, if r[4] then percent else signed))
		end
		table.insert(picture, action("Reset", "All of these back to how the game looks.", function() P.reset(Studio.PICTURE) end))
		table.insert(picture, action("Use on All Clips", "Gives every clip of this project this look, with its filter and overlays.", S.fx_all))

		local style_get, style_set = fx("style")
		local much_get, much_set = fx("style_power")
		local one_get, one_set = fx("isolate")
		local hue_get, hue_set = fx("iso_hue")
		local wide_get, wide_set = fx("iso_width")
		filters = {
			choice("Filter", "A look for the whole picture. There are 17.", Studio.STYLES, style_get, style_set),
			slider("Filter Strength", "How much of the filter there is.", 0, 100, 5, much_get, much_set, percent),
			slider("One Colour Only", "Fades every colour but one.", 0, 100, 5, one_get, one_set, percent),
			slider("Which Colour", "The colour that stays.", 0, 355, 5, hue_get, hue_set, Studio.hue_name),
			slider("Colour Range", "How close to it a colour has to be to stay.", 5, 90, 5, wide_get, wide_set, function(v) return `{math.floor(v + 0.5)}\u{b0}` end),
		}
	end
	local effects = {
		choice(if P then "Game Filter" else "Filter", "A colour filter of the game over the whole clip.", names, filter_get, filter_set),
		slider(if P then "Game Filter Strength" else "Filter Strength", "How much of the filter there is.", 0, 100, 5, power_get, power_set, percent),
		choice("Colour Tint", "Colours the picture.", Config.tints, tint_get, tint_set),
		slider("Tint Strength", "How much of the colour there is.", 0, 100, 5, tone_get, tone_set, percent),
		slider("Vignette", "Darkens the edges of the picture.", 0, 100, 5, dark_get, dark_set, percent),
		slider("Film Grain", "The noise of an old film.", 0, 100, 5, grain_get, grain_set, percent),
		slider("Scan Lines", "The lines of an old television.", 0, 100, 5, lines_get, lines_set, percent),
		choice("Black Bars", "The shape of a cinema picture. These bars are in the export.", Config.bars, bars_get, bars_set),
		slider("Fade In", "The clip starts from black.", 0, 5, 0.1, in_get, in_set, seconds),
		slider("Fade Out", "The clip ends in black.", 0, 5, 0.1, out_get, out_set, seconds),
		action("Use on All Clips", "Gives every clip of this project these effects.", S.fx_all),
		action("Clear Effects", "Takes all effects off this clip.", S.fx_clear),
	}

	if P and P.ray_from then
		local rays_get, rays_set = fx("rays")
		local long_get, long_set = fx("ray_long")
		table.insert(effects, 3, slider("God Rays", "Light streams past everything in front of it: buildings, palms, people.", 0, 100, 5, rays_get, rays_set, percent))
		table.insert(effects, 4, { label = "Rays From", help = "Left and right: the sun, the place where the dot is, or one of your five lights. Press: where the dot is now, such as a street lamp or a window.", kind = "choice", show = P.ray_name, go = P.ray_from, press = function() P.ray_from(0) end })
		table.insert(effects, 5, slider("Ray Length", "How far they reach.", 0, 100, 5, long_get, long_set, percent))
	end

	-- The five lights, and what cars and people show.
	local function lights()
		local l = P.light()
		local function get(id)
			return function() return l[id] end, function(v) P.light_set(id, v) end
		end
		local list = {
			{ label = "Light", help = "Five lights of your own. They shine in the whole clip.", kind = "choice", show = P.light_name, go = P.light_step },
			switch("On", "Turns this light on or off.", get("on")),
		}
		if l.on then
			local WHAT = { "Spot: a small, strong light.", "Flood: lights a wide place.", "Softbox: a large, soft light, good for faces.", "Beam: shines one way, like a stage light or a torch. Beam Width makes it narrow or wide." }
			local kind_get, kind_set = get("kind")
			local power_get, power_set = get("power")
			local size_get, size_set = get("size")
			local hue_get, hue_set = get("hue")
			local strong_get, strong_set = get("strength")
			local function mover(label, help, show, ahead, right, up)
				return { label = label, help = help, kind = "choice", show = show, go = function(step) P.light_move(step * ahead, step * right, step * up) end }
			end
			for _, r in {
				choice("Type", WHAT[l.kind], Studio.TYPES, kind_get, kind_set),
				slider("Brightness", "How bright it is.", 5, 100, 5, power_get, power_set, percent),
				slider("Size", "How far its light gets.", 1, 30, 1, size_get, size_set, function(v) return `{math.floor(v + 0.5)} m` end),
				slider("Colour", "Its colour. Turn up Colour Strength to see it.", 0, 355, 5, hue_get, hue_set, function(v) return if l.strength == 0 then "White" else Studio.hue_name(v) end),
				slider("Colour Strength", "0% is white.", 0, 100, 5, strong_get, strong_set, percent),
				mover("Further / Closer", "Away from the camera or towards it. The number is how far it is from the target.", P.light_far, 0.5, 0, 0),
				mover("Left / Right", "To the side, as you see it.", function() return "" end, 0, 0.5, 0),
				mover("Up / Down", "Higher or lower.", function() return "" end, 0, 0, 0.25),
				action("Put at the Camera", "The light goes to where the camera is.", P.light_here),
				switch("Follow Target", "It goes along with the camera's target. Off: it stays where it is.", function() return l.follow == true end, function(v) P.light_set("follow", v) end),
			} do
				table.insert(list, r)
			end
			if l.kind == 4 then
				local wide_get, wide_set = get("width")
				local glow_get, glow_set = get("glow")
				list[5] = slider("Beam Width", "Narrow like a laser, or wide like a floodlight.", 4, 90, 2, wide_get, wide_set, function(v) return `{math.floor(v + 0.5)}\u{b0}` end)
				table.insert(list, 6, slider("Beam in the Air", "How much of the beam itself is seen, as in smoke. 0% shows only what it lights.", 0, 100, 5, glow_get, glow_set, percent))
				table.insert(list, 7, { label = "Shines At", help = "Left and right: the target, or the place where the dot is now. Press: the dot again.", kind = "choice", show = P.light_aim, go = P.light_aim_set, press = function() P.light_aim_set(0) end })
			end
		end
		table.insert(list, action("All Lights Off", "Turns all five off. They stay where they are.", P.lights_off))
		return list
	end
	local function cast()
		local who = P.who()
		if P.dressing and P.dressing() then
			return P.clothes({ choice = choice, switch = switch, slider = slider, action = action, percent = percent })
		end
		local w = P.wear()
		local function row(id, label, help)
			return choice(label, help, Studio.WEAR[id], function() return w[id] end, function(i) P.wear_set(id, i) end)
		end
		local list = {}
		if P.street then
			local function all(id, label, help, names)
				return choice(label, help, names, function() return P.street()[id] or 1 end, function(i) P.street_set(id, i) end)
			end
			list = {
				all("foot", "People on Foot", "Everybody who walked by: as they did, standing still from this moment, or gone.", Acts.FOOT),
				all("cars", "Traffic", "Every car that drove by: as it did, standing still from this moment, or gone.", Acts.CARS),
				all("parked", "Parked Cars", "The empty cars at the side of the road.", Acts.PARKED),
				all("live", "The City Now", "Who walks and drives there right now is in the clip too.", Acts.LIVE),
				action("Direct Them All", "Everybody on foot now becomes part of your scene: then tell them what to do.", P.adopt_all),
			}
		end
		table.insert(list, { label = "Who", help = "The player, or any recorded vehicle or person.", kind = "choice", show = function() return S.target_name(who) end, go = P.who_step })
		if P.has_car() then
			for _, r in {
				row("show", "Show", "Takes the car, or who is in it, out of the picture."),
				row("head", "Headlights", "The front lights of the car."), row("brake", "Brake Lights", "The red lights at the back."),
				row("fog", "Fog Lights", "Two low lamps at the front that light the road."),
				row("signal", "Turn Signals", "The blinking lights at the sides."), row("siren", "Siren", "The flashing lights, on a car that has them."),
			} do
				table.insert(list, r)
			end
			if P.doors_can then
				table.insert(list, choice("Doors", "Opens or shuts the doors, the hood and the boot of this car.", Studio.WEAR.doors, function() return w.doors or 1 end, function(i) P.wear_set("doors", i) end))
				if (w.doors or 1) > 1 then
					table.insert(list, action("Doors Move Now", "Press: they do that from this moment of the clip on. Before it they are as recorded.", P.doors_now, P.doors_time))
				end
			end
		else
			table.insert(list, switch("Hidden", "Takes this person out of the picture.", function() return w.show == 2 end, function(v) P.wear_set("show", if v then 2 else 1) end))
		end
		if P.clothes then -- also on those who walk, run and fight as recorded
			for _, r in P.clothes({ choice = choice, switch = switch, slider = slider, action = action, percent = percent }) do
				table.insert(list, r)
			end
		end
		if P.street then
			table.insert(list, choice("Does", "Stand Still: stays as in this moment while the clip goes on.", Acts.STAY, function() return w.stay or 1 end, function(i) P.wear_set("stay", i) end))
			if P.can_adopt() then
				table.insert(list, action("Direct This Person", "Becomes part of your scene: give them a pose, move them, let them walk.", P.adopt))
			end
		end
		table.insert(list, action("All as Recorded", "Everybody and every car as they were again.", P.wear_clear))
		return list
	end

	local clip = {
		{ label = "Clip", help = "The clips of the project, in the order they play. Each has its own cameras and effects.", kind = "choice", show = S.clip_name, go = S.clip_step },
		slider("Speed", "Slow motion below 100%, fast above.", 10, 200, 5, S.rate, S.rate_set, percent),
		action("Start Here", "The clip begins at the playhead. The left handle on the line does the same.", function() S.trim("from") end, function() return S.time(S.clip().from) end),
		action("End Here", "The clip ends at the playhead. The right handle on the line does the same.", function() S.trim("to") end, function() return S.time(S.clip().to) end),
		action("Whole Clip", "Start and end where they were recorded.", S.trim_reset),
		action("Move Earlier", "Plays this clip before the one in front of it.", function() S.move(-1) end),
		action("Move Later", "Plays this clip after the next one.", function() S.move(1) end),
		action("Add Clips", "Pick more of your clips for this project.", S.clip_add),
		action("Remove Clip", "Takes this clip out of the project. The recording stays.", S.clip_remove),
		action("Clear Cameras", "Takes away all keyframes of this clip: the camera as recorded is back.", S.clear_keys, S.key_count),
	}

	local QUALITY = {}
	for i, q in Config.quality do
		QUALITY[i] = q[1]
	end
	local export = {
		action("Play Project", "Plays all clips one after the other, as the film will be.", function() S.run(false, false) end, S.total),
		action("Export Project", "Films all clips into one video. The game has to stay in front until it is done.", function() S.run(true, false) end),
		action("Export This Clip", "Films only this clip.", function() S.run(true, true) end),
		choice("Frame Rate", "Pictures in a second.", { "30", "60" }, S.fps, S.fps_set),
		choice("Quality", "Higher quality makes a larger file.", QUALITY, S.quality, S.quality_set),
		{ label = "Resolution", help = "The film is as large as the game's window.", kind = "action", show = function() return "Game window" end },
		{ label = "Saved In", help = if S.voice then "Your Videos folder, in Vice Republic. Its sound is the voices on your timeline." else "Your Videos folder, in Vice Republic. The film has no sound yet.", kind = "action", show = function() return "Videos" end },
	}
	-- Beside the timeline: the rows of what is chosen there (`x`), or what can be added to that row of it.
	local function when(get, low, high, put)
		local row = slider("Starts At", "When it starts. Press to put it at the playhead.", low, high, 100, get, put, S.time)
		row.press = function() put(clamp(S.at(), low, high)) end
		return row
	end
	local function part(x, id, label, help, list)
		return choice(label, help, list, function() return x[id] or 1 end, function(i) S.item_set(id, i) end)
	end
	local function lasts(x)
		return slider("Length", "How long it lasts.", 100, 20000, 100, function() return x.len end, function(v) S.item_set("len", v) end, function(v) return string.format("%.1f s", v / 1000) end)
	end
	local function item_ends(list)
		table.insert(list, action("Duplicate", "Another one like it, at the playhead.", S.item_copy))
		table.insert(list, action("Remove", "Takes it off the timeline.", S.item_remove))
		return list
	end
	function Rows.beside(lane: number, x)
		if lane == 1 then
			local s, n, low, high = S.shot()
			local ids, angles = {}, {}
			for _, a in Layers.ANGLES do
				if a[1] ~= "own" or s.angle == "own" or #s.keys > 0 or s.still then
					table.insert(ids, a[1])
					table.insert(angles, a[2])
				end
			end
			local angle = choice("Angle", (Layers.about(Layers.ANGLES, s.angle))[3], angles, function() return find(ids, s.angle) end, function(i) S.angle_set(ids[i]) end)
			local list = {
				angle,
				{ label = "Target", help = "Who the camera of this shot is on.", kind = "choice", show = function() return S.target_name(S.shot_who()) end, go = function(step) S.shot_who_set(S.target_step(S.shot_who(), step)) end },
				switch("Edit Camera", "Move the camera of this shot yourself. It starts from what you see now. (F)", S.editing, S.edit),
				action("Cut Here", "A new shot starts at the playhead. Then pick its angle.", S.cut, function() return S.time(S.at()) end),
				action("Auto Edit", "Cuts the whole clip by itself, with a new angle every few seconds. Press again for another mix.", S.auto),
			}
			if n > 1 then
				table.insert(list, when(function() return s.t end, low, high, S.cut_move))
				table.insert(list, action("Remove Shot", "The shot before it goes on instead.", S.item_remove))
			end
			if n > 1 or high < S.clip().ms - 100 then
				table.insert(list, action("Remove All Cuts", "One shot again: the camera as recorded.", S.uncut_all))
			end
			return list
		elseif lane == 2 and not x then
			local list = {}
			for i, k in Layers.KINDS do
				list[i] = action("Add " .. k[2], k[3], function() S.item_add(k[1]) end)
			end
			return list
		elseif lane == 3 and not x then
			local WHAT = { "Big letters across the picture.", "Small words, as of somebody speaking.", "Handwriting, as on a postcard.", "Typed letter by letter." }
			local list = {}
			for i, name in Layers.STYLES do
				list[i] = action("Add " .. name, WHAT[i], function() S.item_add(i) end)
			end
			return list
		end
		if lane == 4 and not x then
			local list = { action("Record Voice", "Speak while the clip plays from the playhead. It counts down from 3 first. Nobody else hears or gets it.", function() S.voice.start("voice") end) }
			if S.voice.camera() then
				table.insert(list, action("Record Voice + Face", "Speak to your webcam: the character makes your face and says it. No picture of you is kept or sent.", function() S.voice.start("both") end))
				table.insert(list, action("Record Face", "Your face only, without a voice. No picture of you is kept or sent.", function() S.voice.start("face") end))
				table.insert(list, { label = "Face On", help = "Who gets your face.", kind = "choice", show = function() return S.target_name(S.voice.who()) end, go = S.voice.who_step })
			end
			if S.voice.mine() then
				table.insert(list, { label = "My Recordings", help = "What you recorded before. Press to put this one at the playhead.", kind = "choice", show = S.voice.mine, go = S.voice.step, press = S.voice.add })
				table.insert(list, action("Delete Recording", "Deletes the one shown in My Recordings from this computer.", S.voice.delete))
			end
			return list
		end
		local start = when(function() return x.t end, 0, S.clip().ms, function(v) S.item_set("t", v) end)
		if lane == 4 then
			local function sec(v)
				return string.format("%.1f s", v / 1000)
			end
			local k = S.voice.about(x)
			local list = { start }
			if not k or k.sound then
				table.insert(list, slider("Volume", "How loud it is. 100% is as you spoke.", 0, 300, 5, function() return x.volume end, function(v) S.item_set("volume", v) end, percent))
			end
			if k and k.face then
				table.insert(list, { label = "Face On", help = "Who gets this face.", kind = "choice", show = function() return S.target_name(x.who) end, go = function(step) S.item_set("who", S.target_step(x.who, step)) end })
				table.insert(list, slider("Face Strength", "How much of your face is seen. 0% is their own face.", 0, 150, 5, function() return x.face end, function(v) S.item_set("face", v) end, percent))
			end
			for _, r in {
				slider("Skip the Beginning", "Leaves out the first part of the recording.", 0, math.max(100, x.ms - 200), 100, function() return x.from end, S.voice.skip, sec),
				slider("Length", "How much of it is heard.", 100, math.max(200, x.ms - x.from), 100, function() return x.len end, function(v) S.item_set("len", math.min(v, x.ms - x.from)) end, sec),
				action("Split Here", "Cuts it in two at the playhead.", S.voice.split, function() return S.time(S.at()) end),
				action("Record Again", "Make this one once more, from where it starts.", S.voice.again),
			} do
				table.insert(list, r)
			end
			return item_ends(list)
		end
		if lane == 3 then
			return item_ends({
				action("Write", "Change the words. With a controller, letters are picked on the screen.", S.write, function() return if (utf8.len(x.text) or 0) > 18 then x.text:sub(1, (utf8.offset(x.text, 18) or 18) - 1) .. "..." else x.text end),
				choice("Ready-Made", "Words to pick from, without typing.", Config.phrases, function() return table.find(Config.phrases, x.text) or 0 end, function(i) S.item_set("text", Config.phrases[i]) end),
				part(x, "style", "Style", "How it is written.", Layers.STYLES), part(x, "place", "Place", "Where on the picture.", Layers.PLACES), part(x, "colour", "Colour", "The colour of the letters.", Layers.COLOURS),
				start, lasts(x),
			})
		end
		local names, ids = {}, {}
		for i, k in Layers.KINDS do
			ids[i], names[i] = k[1], k[2]
		end
		local blast = x.kind == "boom" or x.kind == "big"
		local list = { choice("Effect", (Layers.about(Layers.KINDS, x.kind))[3], names, function() return find(ids, x.kind) end, function(i) S.kind_set(ids[i]) end), start }
		if not blast then
			table.insert(list, lasts(x))
		end
		local low, high, name, help = 5, 100, "Strength", "How strong it is."
		if x.kind == "slow" then
			name, help = "Speed", "How fast the clip runs meanwhile."
		elseif blast or x.kind == "shake" then
			high = 200
			name, help = "Camera Shake", "How much it shakes the camera."
		elseif x.kind == "smoke" then
			name, help = "Amount", "How much smoke there is."
		end
		table.insert(list, slider(name, help, if blast then 0 else low, high, 5, function() return x.power end, function(v) S.item_set("power", v) end, percent))
		if blast or x.kind == "light" or x.kind == "smoke" then
			if not x.on then
				table.insert(list, { label = "Further / Closer", help = "Moves it along the street, away from the camera or towards it. The number is how far it is from the target.", kind = "choice", show = S.item_far, go = function(step) S.item_move(step, 0) end })
				table.insert(list, { label = "Left / Right", help = "Moves it along the street, to the side.", kind = "choice", show = function() return "" end, go = function(step) S.item_move(0, step) end })
			end
			table.insert(list, action("Put It Here", "Puts it on the street or the wall behind the dot in the middle of the picture.", S.item_here))
			table.insert(list, switch("On Target", "Right at somebody instead, wherever they are then.", function() return x.on == true end, function(v) S.item_set("on", v) end))
			if x.on then
				table.insert(list, { label = "Target", help = "Who it is at.", kind = "choice", show = function() return S.target_name(x.who or 1) end, go = function(step) S.item_set("who", S.target_step(x.who or 1, step)) end })
			end
		end
		if x.kind == "smoke" then
			table.insert(list, part(x, "colour", "Colour", "White is plain grey smoke.", Layers.COLOURS))
		elseif x.kind == "light" or x.kind == "flash" then
			table.insert(list, part(x, "colour", "Colour", "The colour of the light.", Layers.COLOURS))
		end
		return item_ends(list)
	end

	if P then
		table.remove(effects) -- its own Clear, and Use on All Clips
		table.remove(effects)
		for _, r in effects do
			table.insert(filters, r)
		end
		table.insert(filters, action("Clear Filters", "Takes all of these off this clip.", P.clear_filters))
		table.insert(export, 4, action("Save Photo", "Saves the picture you see to your Pictures folder. (P)", P.photo))
		local tabs = { { "Camera", camera_tab }, { "Timeline", {} }, { "Effects", picture }, { "Filters", filters }, { "Lights", lights }, { if P.street then "Street" else "Cars", cast }, { "Clip", function()
			if S.god() == nil then -- not staff
				return clip
			end
			local list = table.clone(clip)
			table.insert(list, switch("God Mode", "Staff only: nothing can hurt your own character while you play, so you can record any stunt. It stays on after you leave. Also: /god", S.god, S.god_set))
			return list
		end }, { "Export", export } }
		if S.scene then
			local kinds = { choice = choice, switch = switch, slider = slider, action = action, percent = percent }
			table.insert(tabs, 3, { "Scene", function() return S.scene.rows(kinds) end })
			table.insert(tabs, 4, { "Sky", function() return S.scene.sky_rows(kinds) end })
		end
		return tabs
	end
	return { { "Camera", camera_tab }, { "Timeline", {} }, { "Effects", effects }, { "Clip", clip }, { "Export", export } }
end
