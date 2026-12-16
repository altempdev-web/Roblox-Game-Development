--!strict
-- Shared tuning values for Liquid Chugging Simulator.
-- These are placeholders for the core chug prototype; final numbers are still open design questions.

local Config = {}

Config.GameName = "Liquid Chugging Simulator"

-- Capacity meter (fill / digest / pop risk)
Config.Capacity = {
	StartingMax = 100,
	DigestPerSecond = 2, -- capacity drains continuously
	InflateThreshold = 0.75, -- avatar visibly inflates from 75% full
	PopThreshold = 1.0, -- above 100% the player pops and loses unbanked streak
}

-- Chug-control meter (tap pacing), kept separate from capacity
Config.ChugControl = {
	TargetTapsPerSecond = 4,
	ToleranceTapsPerSecond = 1.5,
}

return Config
