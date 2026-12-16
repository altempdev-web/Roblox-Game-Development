--!strict
-- Names of the RemoteEvents used by the chug loop. The server creates them
-- under ReplicatedStorage.ChugRemotes; the client waits for them.
--
--   Tap     client -> server   (no args) one tap of the chug button
--   Banked  server -> client   (amount: number) streak bonus was banked
--   Popped  server -> all      (who: Player, lost: number) someone popped
--
-- The tap rate limit is enforced on the server; the client never sends state.

local ChugRemotes = {
	FolderName = "ChugRemotes",
	Tap = "Tap",
	Banked = "Banked",
	Popped = "Popped",
}

-- Player attributes the server keeps up to date for the HUD.
ChugRemotes.Attributes = {
	Capacity = "ChugCapacity",
	Stomach = "ChugStomach",
	Pace = "ChugPace",
	Unbanked = "ChugUnbanked",
	Streak = "ChugStreak",
	Zone = "ChugZone",
}

return table.freeze(ChugRemotes)
