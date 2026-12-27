-- Copyright (c) 2026 Vice Republic. MIT License: see LICENSE.
Config = {
	command = "record", -- starts and ends a recording; both sticks held down do too
	photo = "photo", -- the moment now, in the editor (launchers with the photo studio)
	hold = 0.6, -- seconds the sticks are to be held
	speed = 6, -- % a new camera moves with
	most_projects = 60,
	most_clips = 40, -- in one project
	most_keys = 100, -- in one shot
	most_items = 60, -- shots, effects or texts on the timeline of one clip
	phrases = { "VICE REPUBLIC", "CHAPTER ONE", "CHAPTER TWO", "THREE DAYS LATER", "MEANWHILE...", "THE NEXT MORNING", "TO BE CONTINUED", "THE END" },
	-- The colour filters the launcher knows, and what they are called here.
	filters = { { "None" }, { "Sunburn", "POSTFX_DRUG_cokeGOOD" }, { "Haze", "MKU_drugtrip_intro" }, { "Neon", "Drug_Mandy_Spangled" }, { "Fast Clouds", "timelapse_sleep" } },
	tints = { "None", "Warm", "Cold", "Pink", "Teal", "Night", "Sepia" },
	bars = { "Off", "1.85:1", "2.39:1", "2.76:1", "4:3", "1:1", "9:16" },
	aspects = { "16:9", "21:9", "2.39:1", "4:3", "1:1", "4:5", "3:4", "9:16" },
	shutters = { 1000, 500, 250, 125, 60, 48, 30, 24 },
	quality = { { "Low", 12 }, { "Medium", 25 }, { "High", 50 } }, -- megabits a second
}
