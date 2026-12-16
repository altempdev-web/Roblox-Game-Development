--!strict
-- ChugConfig: every tuning number for the core chugging loop lives here.
--
-- Defaults follow "Chugging tuning sheet v0.1" (https://claude.ai/artifact/S5tP2YwmHMdiVDBTSnCxZa).
-- Nothing here is final balance. Tags:
--   [SHEET] taken from the tuning sheet (itself a first pass to playtest)
--   [GDD]   taken from the original design doc
--   [GUESS] picked for this prototype only, not in any design doc yet

local ChugConfig = {}

-- Pace meter (the skill meter, 0..100) ---------------------------------------
-- Each tap adds PacePerTap. Pace falls by
--   PaceDecayLinear + PaceDecayProportional * pace   (per second)
-- so a steady tap rate settles at a steady pace:
--   pace = (taps_per_second * PacePerTap - PaceDecayLinear) / PaceDecayProportional
-- With these values: ~2.0 taps/s reaches the green zone, 2.5 taps/s sits in
-- the middle of it (~57), above ~3.1 taps/s you gulp. Stopping from mid-green
-- drops to 0 in ~3 s.
--
-- Deviation from the sheet: the sheet's pure linear decay (-35/s) has no
-- stable level. Tapping 2.5/s holds whatever pace you already have, and from
-- a standstill it never leaves the Sip zone (found in the first Studio
-- playtest). The extra proportional term fixes that while keeping the
-- sheet's 2.5 taps/s = mid-green feel.

ChugConfig.PaceMax = 100
ChugConfig.PacePerTap = 14 -- [SHEET]
ChugConfig.PaceDecayLinear = 10 -- [GUESS] replaces the sheet's -35/s linear decay
ChugConfig.PaceDecayProportional = 0.44 -- [GUESS] per second, see above
ChugConfig.MaxTapsPerSecond = 8 -- [SHEET] caps autoclickers and mashing

-- Zones. Below SmoothMin is "Sip", SmoothMin..SmoothMax is "Smooth" (green),
-- above SmoothMax is "Gulp" (red).
ChugConfig.SmoothMin = 40 -- [SHEET]
ChugConfig.SmoothMax = 75 -- [SHEET]

-- Sip zone intake = flow * (pace / SipDivisor), so 0% to 78% of flow.
ChugConfig.SipDivisor = 50 -- [SHEET]
-- Gulp zone: drinks faster, pays less per mL, streak pauses.
ChugConfig.GulpFlowMultiplier = 1.5 -- [SHEET]
ChugConfig.GulpCoinMultiplier = 0.75 -- [SHEET]

-- The chug ends (and the streak banks) after pace sits at 0 this long.
ChugConfig.StopAfterIdleSeconds = 1.5 -- [SHEET]

-- Capacity (the risk meter, mL) ----------------------------------------------

ChugConfig.StartingStomach = 100 -- [SHEET] mL
-- Digestion is a share of the stomach per second, so rest time stays the
-- same as the stomach grows (85% -> 30% takes ~16 s of rest).
ChugConfig.DigestWhileChugging = 0.01 -- [SHEET] 1% of stomach per second
ChugConfig.DigestWhileResting = 0.035 -- [SHEET] 3.5% of stomach per second

-- Inflation and popping (fractions of the stomach).
ChugConfig.SwollenAt = 0.75 -- [GDD/SHEET] avatar starts inflating
ChugConfig.BurstingAt = 0.90 -- [SHEET] red vignette, "about to pop"
ChugConfig.PopAt = 1.0 -- [GDD/SHEET] over 100% pops

-- Coins and streak -----------------------------------------------------------
-- Coins per second = intake (mL/s) * liquid value * straw multiplier * streak.
-- The base part (streak 1.0x) is paid instantly. The extra from the streak is
-- unbanked until the chug ends; popping loses only that extra.

ChugConfig.StreakStep = 0.1 -- [SHEET] +0.1x ...
ChugConfig.StreakStepSeconds = 3 -- [SHEET] ... per 3 s in the Smooth zone
ChugConfig.StreakMax = 2.0 -- [SHEET] reached after 30 s

-- Placeholders until straws and liquid sources exist. The prototype treats
-- every player as holding the free Bendy Straw at a Puddle.
ChugConfig.DefaultStraw = {
	Name = "Bendy Straw", -- [SHEET]
	Flow = 5, -- [SHEET] mL/s in the Smooth zone
	CoinMultiplier = 1.0, -- [SHEET]
}
ChugConfig.DefaultLiquid = {
	Name = "Puddle", -- [SHEET]
	CoinsPerMl = 1, -- [SHEET]
}

-- Pop and respawn ------------------------------------------------------------

ChugConfig.RespawnSeconds = 3 -- [SHEET]

-- Prototype-only values ------------------------------------------------------

-- Server tick. Pace, intake, digestion and coins advance once per tick.
ChugConfig.TickSeconds = 0.1 -- [GUESS] 10 Hz feels responsive, cheap enough

-- Body width/depth scale when about to pop. Height is untouched so the camera
-- and movement stay readable on small screens.
ChugConfig.MaxInflateWidth = 1.8 -- [GUESS]
-- Inflation is applied in a few discrete steps so the character isn't rebuilt
-- every tick (mobile performance).
ChugConfig.InflateSteps = 5 -- [GUESS]
-- Walk speed multiplier at full inflation (bloated = a bit sluggish).
ChugConfig.MinWalkSpeedFactor = 0.6 -- [GUESS]

return table.freeze(ChugConfig)
