-- Copyright (c) 2026 Vice Republic. MIT License: see LICENSE.
-- Whole scenarios for the Scene tab, put there at once and then changed piece by piece, and what everybody can be told to do.
-- A piece: {kind, name, to the right, ahead (m), turn (degrees; 0 looks away from the camera), pose, movement, speed}. A name or pose that
-- begins with "@" is one of a list below, another each time.
Acts = {}

-- Whom "@..." may be: {groups of Things.person, part of the name it must have or nil, part it must not have}
Acts.CAST = {
	anybody = { { "Women", "Men" }, nil, "Swim" },
	swimmer = { { "Women", "Men" }, "Swim", nil },
	officer = { { "Police" }, "Policeambient", nil },
	crew = { { "Workers" }, "Constructionworker", nil },
	medic = { { "Workers" }, "Medicalstaff", nil },
	firefighter = { { "Workers" }, "Firefighteruniform", nil },
	gang = { { "Gangs" }, nil, "Copsc" },
	dj = { { "Workers" }, "Dj", nil },
	barista = { { "Workers" }, "Barista", nil },
}

-- What everybody may be told: {name, poses by their exact names}
Acts.DOES = {
	{ "Stand Around", { "Generic 1", "Generic 2", "Generic 3", "Generic 4", "Arms Crossed 1", "Arms Crossed 2", "Wait 1", "Wait 2" } },
	{ "Dance", {
		"Stand Dance Hiphop High 1", "Stand Dance Hiphop High 2", "Stand Dance Hiphop Med", "Stand Dance Latin High", "Stand Dance Latin Med",
		"Stand Dance Techno High 1", "Stand Dance Techno High 2", "Stand Dance Techno Hands in Air High 1", "Stand Dance Techno Hands in Air Med", "Stand Dance Rock Med",
	} },
	{ "Cheer", { "Cheer", "Stand Cheer Drink", "Stand Cheer Smoke" } },
	{ "Film It", { "Stand Cellphone Camera", "Stand Cellphone Camera Overhead", "Stand Camera Take Photo" } },
	{ "On the Phone", { "Stand Cellphone 1", "Stand Cellphone 2", "Stand Cellphone 3" } },
	{ "Selfies", { "Stand Cellphone Camera Selfie" } },
	{ "Drink", { "Stand Drink", "Stand Drink Cellphone", "Stand Drink Drunk" } },
	{ "Smoke", { "Stand Smoke", "Stand Smoke Gang Vibe", "Stand Smoke Drunk" } },
	{ "Sit on the Ground", { "Ground 1", "Ground 2", "Ground Bored", "Ground Exhausted" } },
	{ "Lie Down", { "Ground On Back", "Ground On Left", "Ground On Right" } },
	{ "Work Out", { "Stand Burpee", "Stand Stretch", "Stand Stretch Arms", "Lying Ground Situps" } },
	{ "Look Tough", { "Arms Crossed Gang Vibe", "Generic Gang Vibe 1", "Generic Gang Vibe 2" } },
	{ "Stressed", { "Stressed", "Exhausted", "Ill" } },
}

local function ring(what: string, pose: string, n: number, r: number, x: number, y: number, out) -- people around a place, looking at it
	for i = 1, n do
		local a = (i - 0.5) / n * 2 * math.pi
		table.insert(out, { "person", what, x + math.sin(a) * r, y + math.cos(a) * r, 180 - math.deg(a), pose })
	end
	return out
end
local function line(kind: string, name: string, n: number, gap: number, y: number, turn: number, out, pose: string?)
	for i = 1, n do
		table.insert(out, { kind, name, (i - (n + 1) / 2) * gap, y, turn, pose })
	end
	return out
end
local function with(...)
	local out = {}
	for _, l in { ... } do
		for _, p in l do
			table.insert(out, p)
		end
	end
	return out
end

Acts.SETS = {
	{ "Street Party", "A DJ with lights and speakers, and a dancing crowd.", with({
		{ "prop", "Dj Desk 1a", 0, 6, 180 }, { "person", "@dj", 0, 7, 180, "@Dance" }, { "prop", "Speaker Stage 1a", -2.6, 6, 180 }, { "prop", "Speaker Stage 1a", 2.6, 6, 180 },
		{ "prop", "Stage Light 2a", -4, 6.5, 160 }, { "prop", "Stage Light 2a", 4, 6.5, 200 }, { "prop", "Crate Beer Pisswasser 1a", 5, 3, 0 },
		{ "person", "@anybody", 5.4, 2, 90, "@Drink" }, { "person", "@anybody", -5.4, 2, 270, "@Film It" },
	}, ring("@anybody", "@Dance", 6, 1.6, -1.4, 1.5, {}), ring("@anybody", "@Dance", 5, 1.5, 2.2, 2, {})) },
	{ "Police Roadblock", "Two police cars across the road, cones, barriers and officers.", with({
		{ "car", "Police Buffalo", -3, 4, 90 }, { "car", "Police Buffalo", 3.2, 4, 270 }, { "person", "@officer", -1.6, 1.6, 180, "Police Guard" },
		{ "person", "@officer", 1.8, 1.4, 180, "Arms Crossed 1" }, { "person", "@officer", 5.6, 2.2, 180, "Police Guard" }, { "person", "@officer", -5.4, 6.6, 200, "Write Notebook" },
	}, line("prop", "Roadcone 1a", 7, 1.8, -1.5, 0, {}), line("prop", "Barrier Noentry 1a", 2, 5, 0, 180, {})) },
	{ "Car Meet", "Six cars in two rows, music and people taking pictures.", {
		{ "car", "Banshee", -5, 1, 60 }, { "car", "Elegy", -5, 5, 60 }, { "car", "Infernus2", -5, 9, 60 }, { "car", "Jugular", 5, 1, 300 }, { "car", "Gauntlet5", 5, 5, 300 }, { "car", "Coquette4", 5, 9, 300 },
		{ "prop", "Speaker Portable 1a", 0, 9.5, 180 }, { "person", "@anybody", -1.4, 1, 90, "@Film It" }, { "person", "@anybody", 1.2, 4.6, 270, "@Film It" }, { "person", "@anybody", 0.2, 6.6, 180, "@Drink" },
		{ "person", "@anybody", -0.9, 7.3, 230, "@Smoke" }, { "person", "@anybody", 1.4, 7.4, 130, "@Stand Around" }, { "person", "@anybody", 1.6, 0.4, 250, "@Selfies" }, { "person", "@anybody", -1.2, 4, 80, "@Look Tough" },
	} },
	{ "Crash Site", "Two wrecks and debris, help on the way and onlookers.", with({
		{ "prop", "Wreck Sedan Emperor 1a", -1.6, 3, 40 }, { "prop", "Wreck Muscle Vamos 1a", 1.8, 5, 290 }, { "prop", "Rub Debris 1a", 0, 3.4, 0 }, { "prop", "Rub Glass 1a", 0.6, 2.6, 80 },
		{ "car", "Ambulance", -7, 7, 130 }, { "car", "Firetruk2", 7.5, 9, 230 }, { "person", "@medic", -2.6, 0.6, 200, "Write Notebook" }, { "person", "@firefighter", 3.8, 3, 90, "Arms Crossed 1" },
		{ "person", "@firefighter", 3.4, 6.8, 120, "@Stand Around" }, { "person", "@anybody", -3.4, 0.2, 180, "Ground Exhausted" }, { "person", "@officer", 0, -0.8, 180, "Police Guard" },
		{ "person", "@anybody", 5.5, -1.5, 40, "@Film It" }, { "person", "@anybody", 6.5, -1, 50, "@Film It" }, { "person", "@anybody", 4.4, -2, 25, "@Stressed" },
	}, line("prop", "Roadcone 1a", 5, 2, -2.6, 0, {})) },
	{ "Crime Scene", "Police tape, officers taking notes and a crowd of onlookers.", with({
		{ "prop", "Police Tape Crimescene 1a", -1.6, 0, 0 }, { "prop", "Police Tape Crimescene 1a", 1.6, 0, 0 }, { "car", "Police Buffalo", -5.5, 5, 130 }, { "car", "Police Granger", 6, 6, 220 },
		{ "person", "@officer", -0.8, 3, 200, "Write Notebook" }, { "person", "@officer", 1, 3.6, 150, "Stand Camera Take Photo" }, { "person", "@officer", 2.8, 1, 180, "Police Guard" }, { "person", "@officer", -2.8, 1, 180, "Police Guard" },
	}, line("person", "@anybody", 5, 1.3, -2.2, 0, {}, "@Film It")) },
	{ "Beach Day", "Parasols, towels, sunbathers and a game of volleyball.", {
		{ "prop", "Parasol Beach 1a", -3, 2, 0 }, { "prop", "Towel Beach 2a", -3.8, 1.4, 0 }, { "prop", "Towel Beach 2a", -2.2, 1.4, 0 }, { "person", "@swimmer", -3.8, 1.4, 0, "Ground Sunbathe Faceup" },
		{ "person", "@swimmer", -2.2, 1.4, 0, "Ground Sunbathe Facedown" }, { "prop", "Parasol Beach 1a", 2.8, 1.4, 0 }, { "prop", "Towel Beach 2a", 2.6, 0.8, 0 }, { "person", "@swimmer", 2.6, 0.8, 180, "Ground 1" },
		{ "prop", "Ice Cooler 1a", 3.8, 1.2, 180 }, { "person", "@swimmer", 0.4, 0.2, 180, "Apply Sun Lotion" }, { "prop", "Volleyball Net 1a", 0, 8, 90 }, { "prop", "Volleyball 1a", -1, 7, 0 },
		{ "person", "@swimmer", -2.8, 7.6, 270, "@Cheer" }, { "person", "@swimmer", -3, 9.2, 270, "@Stand Around" }, { "person", "@swimmer", 2.8, 7.8, 90, "@Stand Around" }, { "person", "@swimmer", 3, 9.4, 90, "@Film It" }, { "prop", "Beachball 1a", 1.4, 2.6, 0 },
	} },
	{ "Road Works", "A closed lane with a digger and workers.", with({
		{ "car", "Digger", 0, 7, 60 }, { "prop", "Generator 1a", -4, 5, 0 }, { "prop", "Construction Bag 1a", 3.6, 5.6, 0 }, { "prop", "Sign Roadhazard 1a", 0, -1.4, 180 },
		{ "person", "@crew", -1.8, 0, 180, "Stand Construction Flagger" }, { "person", "@crew", 2.6, 3.4, 120, "Stand Survey Construction" }, { "person", "@crew", -2.6, 4, 240, "Stand Clipboard Inventory" },
		{ "person", "@crew", 3.6, 3.9, 60, "@Smoke" }, { "person", "@crew", -3.4, 2.4, 200, "Stand Sweep with Push Broom 1" },
	}, line("prop", "Barrier Plastic 1a", 3, 2.4, 1.2, 180, {}), line("prop", "Roadcone 1a", 6, 1.8, -2.4, 0, {})) },
	{ "Street Café", "Tables with parasols, guests and a waiter.", {
		{ "prop", "Table Metalpatio 1a", -2.6, 2, 0 }, { "prop", "Chair Metalpatio 1a", -3.5, 2, 270 }, { "prop", "Chair Metalpatio 1a", -1.7, 2, 90 }, { "person", "@anybody", -3.5, 2, 270, "Chair At Table 1" },
		{ "person", "@anybody", -1.7, 2, 90, "Sit Chair At Table Drink 1" }, { "prop", "Table Metalpatio 1a", 2.6, 2, 0 }, { "prop", "Chair Metalpatio 1a", 1.7, 2, 270 }, { "prop", "Chair Metalpatio 1a", 3.5, 2, 90 },
		{ "person", "@anybody", 1.7, 2, 270, "Chair At Table 2" }, { "person", "@anybody", 3.5, 2, 90, "Sit Chair At Table Cellphone" }, { "prop", "Parasol 1a", -2.6, 3.2, 0 }, { "prop", "Parasol 1a", 2.6, 3.2, 0 },
		{ "prop", "Menu Stand 10a", 0, -0.6, 180 }, { "person", "@barista", 0, 2.4, 180, "Write Notebook" }, { "person", "@anybody", 0.8, -0.8, 340, "Check Map" },
	} },
	{ "Film Set", "A camera, lights, a crew and two stars.", {
		{ "prop", "Camera Video 1a", 0, 0.4, 0 }, { "prop", "Light Stage 1a", -3, 1.6, 330 }, { "prop", "Light Stage 1a", 3, 1.6, 30 }, { "prop", "Generator 1a", -4.6, -0.6, 0 }, { "prop", "Speaker Portable 1a", 4.4, -0.4, 0 },
		{ "person", "Jason", -0.7, 5, 215, "Generic 1" }, { "person", "Lucia", 0.7, 5, 145, "Generic 2" }, { "person", "Photographer", 0.9, 0.2, 0, "Stand Camera Take Photo" }, { "person", "@anybody", -1.2, -0.4, 350, "Arms Crossed 2" },
		{ "person", "@anybody", -2.2, 0.2, 340, "Stand Clipboard Inventory" }, { "person", "@anybody", 2.4, -0.6, 20, "@Drink" }, { "person", "@anybody", 3.4, 0.2, 30, "Stand Tablet" },
	} },
	{ "Rally", "A speaker on the microphone, a cheering crowd and police.", with({
		{ "prop", "Microphone Stand 1a", 0, 5, 180 }, { "person", "@anybody", 0, 5.6, 180, "Cheer" }, { "prop", "Speaker Stage 1a", -2.4, 5.6, 180 }, { "prop", "Speaker Stage 1a", 2.4, 5.6, 180 },
		{ "person", "@officer", -5.4, 2.6, 270, "Police Guard" }, { "person", "@officer", 5.4, 2.6, 90, "Police Guard" },
	}, line("prop", "Barrier Metal 1a", 3, 2.4, 3.6, 0, {}), line("person", "@anybody", 6, 1.3, 2.2, 0, {}, "@Cheer"), line("person", "@anybody", 5, 1.4, 0.9, 0, {}, "@Cheer"), line("person", "@anybody", 4, 1.6, -0.5, 0, {}, "@Film It")) },
	{ "Camp Fire", "Two tents, a fire and friends around it.", with({
		{ "prop", "Beach Fire 3a", 0, 2, 0 }, { "prop", "Camping Tent S 1a", -4, 5.4, 150 }, { "prop", "Camping Tent S 1a", 4, 5.4, 210 }, { "prop", "Ice Cooler 1a", 2.6, 4.2, 180 }, { "prop", "Firewood Pile 1a", -2.8, 4.6, 0 },
	}, ring("@anybody", "@Sit on the Ground", 5, 1.9, 0, 2, {}), { { "person", "@anybody", 3, 2.8, 110, "@Drink" } }) },
	{ "Gang Standoff", "Two crews face to face in front of their cars.", with(
		{ { "car", "Baller2", -8, 3, 330 }, { "car", "Buccaneer", 8, 3, 30 } },
		{ { "person", "@gang", -2.2, 1.4, 270, "@Look Tough" }, { "person", "@gang", -2.8, 2.8, 270, "@Look Tough" }, { "person", "@gang", -2.5, 4.2, 270, "@Look Tough" }, { "person", "@gang", -4, 3.4, 270, "@Smoke" } },
		{ { "person", "@gang", 2.2, 1.6, 90, "@Look Tough" }, { "person", "@gang", 2.8, 3, 90, "@Look Tough" }, { "person", "@gang", 2.5, 4.4, 90, "@Look Tough" }, { "person", "@gang", 4, 2.6, 90, "@Smoke" } }
	) },
}

local named = {}
function Acts.find(kind: string, name: string) -- the row of a list, by its exact name
	local all = named[kind]
	if not all then
		all = {}
		for n in Things[kind] do
			for _, r in Scene.group(kind, n) do
				all[r[2]] = all[r[2]] or r
			end
		end
		named[kind] = all
	end
	return all[name]
end
function Acts.pose(name: string?)
	if name and name:sub(1, 1) == "@" then
		for _, d in Acts.DOES do
			if d[1] == name:sub(2) then
				name = d[2][math.random(1, #d[2])]
				break
			end
		end
	end
	return if name then Acts.find("pose", name) else nil
end
local casts = {}
function Acts.someone(name: string)
	local who = Acts.CAST[name:sub(2)]
	if name:sub(1, 1) ~= "@" or not who then
		return Acts.find("person", name)
	end
	local all = casts[name]
	if not all then
		all = {}
		for n, g in Things.person do
			if table.find(who[1], g[1]) then
				for _, r in Scene.group("person", n) do
					if (not who[2] or r[2]:find(who[2], 1, true)) and not (who[3] and r[2]:find(who[3], 1, true)) then
						table.insert(all, r)
					end
				end
			end
		end
		casts[name] = all
	end
	return all[math.random(1, #all)]
end
function Acts.count(set, kind: string): number
	local n = 0
	for _, p in set[3] do
		n += if p[1] == kind then 1 else 0
	end
	return n
end

-- What the recorded street does, as a whole: scene.street = {foot, cars, parked, live, at (the moment it stands still in)}
Acts.FOOT = { "As Recorded", "Stand Still", "Gone" }
Acts.CARS = { "As Recorded", "Stands Still", "Gone" }
Acts.PARKED = { "There", "Gone" }
Acts.LIVE = { "Nobody", "People", "Traffic", "People and Traffic" }
Acts.STAY = { "Like the Others", "As Recorded", "Stand Still" }
-- `list`: what the launcher is told of single ones (Studio.dress); `wear`: the clip's own list of them.
function Acts.street(st, list, wear, targets)
	local by, stay = {}, {}
	for _, d in list do
		by[d.who] = d
	end
	for _, w in wear do
		stay[w.who] = w
	end
	for i, x in targets do
		local w = stay[i]
		local own = w and w.stay or 1
		local all = if x.person ~= true then 1 elseif x.vehicle == true then st.cars or 1 else st.foot or 1
		if own == 1 and all == 1 then
			continue
		end
		local d = by[i]
		if not d and own ~= 2 then
			d = { who = i, no_person = false, no_car = false }
			table.insert(list, d)
		end
		if own == 3 then
			d.hold = w.at or 0
		elseif own == 1 and all == 2 then
			d.hold = st.at or 0
		elseif own == 1 and all == 3 then
			d.no_person, d.no_car = true, true
		end
	end
	return list
end
