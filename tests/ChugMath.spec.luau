--!strict
-- Unit tests for the pure chug rules. Run outside Roblox with tests/run.sh
-- (needs the standalone `luau` CLI).

local ChugConfig = require("./ChugConfig")
local ChugMath = require("./ChugMath")

local failures = 0
local function check(name: string, cond: boolean, detail: string?)
	if cond then
		print("  ok   " .. name)
	else
		failures += 1
		print("  FAIL " .. name .. (if detail then " (" .. detail .. ")" else ""))
	end
end
local function near(a: number, b: number, eps: number?): boolean
	return math.abs(a - b) <= (eps or 1e-6)
end

local DT = ChugConfig.TickSeconds
local FLOW = ChugConfig.DefaultStraw.Flow

-- Simulate a player tapping at `tps` taps per second for `seconds`.
-- The tap phase carries over between calls so short calls still tap.
local tapClock = 0
local function chug(state: ChugMath.ChugState, tps: number, seconds: number)
	local coins, banked, lost, popped = 0, 0, 0, false
	local t = 0
	while t < seconds - 1e-9 do
		if tps > 0 then
			tapClock += DT
			while tapClock >= 1 / tps do
				tapClock -= 1 / tps
				ChugMath.applyTap(state)
			end
		end
		local r = ChugMath.step(state, DT, FLOW, 1, 1)
		coins += r.coins
		banked += r.banked
		lost += r.lost
		if r.popped then
			popped = true
			break
		end
		t += DT
	end
	return coins, banked, lost, popped, t
end

print("zones")
check("0 is Rest", ChugMath.zone(0) == "Rest")
check("39 is Sip", ChugMath.zone(39) == "Sip")
check("40 is Smooth", ChugMath.zone(40) == "Smooth")
check("75 is Smooth", ChugMath.zone(75) == "Smooth")
check("76 is Gulp", ChugMath.zone(76) == "Gulp")
check("sip flow at 25 = 50%", near(ChugMath.flowFactor(25), 0.5))
check("gulp flow = 150%", near(ChugMath.flowFactor(90), 1.5))

print("streak")
check("starts at 1.0x", near(ChugMath.streakMultiplier(0), 1))
check("1.1x after 3 s", near(ChugMath.streakMultiplier(3), 1.1))
check("2.0x after 30 s", near(ChugMath.streakMultiplier(30), 2))
check("capped at 2.0x", near(ChugMath.streakMultiplier(120), 2))

print("pace")
do
	local s = ChugMath.newState()
	ChugMath.applyTap(s)
	check("one tap = 14", near(s.pace, 14))
	for _ = 1, 20 do
		ChugMath.applyTap(s)
	end
	check("pace clamps at 100", near(s.pace, 100))
	-- Regression: from a standstill, 2.5 taps/s must reach and hold the green
	-- zone (pure linear decay never left Sip).
	local s2 = ChugMath.newState()
	chug(s2, 2.5, 4)
	local lo, hi = math.huge, -math.huge
	for _ = 1, 40 do
		chug(s2, 2.5, DT)
		lo = math.min(lo, s2.pace)
		hi = math.max(hi, s2.pace)
	end
	check("2.5 taps/s from 0 settles in Smooth", lo >= 40 and hi <= 75, `{lo}..{hi}`)
	check("steady pace at 2.5 taps/s ~57", near(ChugMath.steadyPace(2.5), 56.8, 1))
	check("1.5 taps/s stays in Sip", ChugMath.zone(ChugMath.steadyPace(1.5)) == "Sip")
	check("4 taps/s is Gulp", ChugMath.zone(ChugMath.steadyPace(4)) == "Gulp")
	check(
		"decay is tick-rate independent",
		near(ChugMath.decayPace(ChugMath.decayPace(60, 0.5), 0.5), ChugMath.decayPace(60, 1))
	)
	-- Stopping from mid-green reaches 0 in about 3 s.
	local p, t = 57, 0
	while p > 0 and t < 10 do
		p = ChugMath.decayPace(p, DT)
		t += DT
	end
	check("stop from 57 hits 0 in ~3 s", t > 2 and t < 3.5, tostring(t))
end

print("capacity")
do
	-- Smooth chug: 5 mL/s in, 1 mL/s digested -> 30% to 85% in ~14 s.
	local s = ChugMath.newState()
	s.capacity = 30
	s.pace = 55
	local _, _, _, popped, _ = chug(s, 2.5, 13.75)
	check("smooth chug 30->85 in ~14 s", near(s.capacity, 85, 2), tostring(s.capacity))
	check("no pop", not popped)

	-- Rest: 3.5%/s -> 85% to 30% in ~16 s (1.5 s of that is the chug winding down).
	local r = ChugMath.newState()
	r.capacity = 85
	chug(r, 0, 15.7)
	check("rest 85->30 in ~16 s", near(r.capacity, 30, 1.5), tostring(r.capacity))
	check(
		"capacity never negative",
		(function()
			local z = ChugMath.newState()
			chug(z, 0, 60)
			return z.capacity == 0
		end)()
	)
end

print("pop")
do
	local s = ChugMath.newState()
	s.capacity = 95
	s.unbanked = 42
	s.chugging = true
	local coins, banked, lost, popped = chug(s, 8, 5)
	check("mashing at 95% pops", popped)
	check("pop reports lost streak", lost >= 42, tostring(lost))
	check("pop banks nothing", banked == 0)
	check("capacity resets", s.capacity == 0)
	check("unbanked cleared", s.unbanked == 0)
	check("base coins before pop kept", coins > 0)
end

print("banking")
do
	local s = ChugMath.newState()
	s.pace = 55
	local coins = chug(s, 2.5, 12)
	check("base coins ~= mL drunk (1 coin/mL)", near(coins, 60, 4), tostring(coins))
	check("streak built up", s.unbanked > 0, tostring(s.unbanked))
	local held = s.unbanked
	local _, banked = chug(s, 0, 6)
	check("stopping banks the streak", banked >= held - 1e-6 and banked > 0, tostring(banked))
	check("pool empty after bank", s.unbanked == 0)
	check("chug ended", not s.chugging)
end

print("gulping is a trap")
do
	-- Over 3 s from empty: intake = capacity + 1 mL/s digested.
	local smooth = ChugMath.newState()
	smooth.pace = 55
	local smoothCoins = chug(smooth, 2.5, 3)
	local gulp = ChugMath.newState()
	gulp.pace = 100
	local gulpCoins = chug(gulp, 8, 3)
	local smoothIntake = smooth.capacity + 3
	local gulpIntake = gulp.capacity + 3
	check("gulp fills faster", gulp.capacity > smooth.capacity, `{gulp.capacity} vs {smooth.capacity}`)
	check("gulp pays less per mL", gulpCoins / gulpIntake < smoothCoins / smoothIntake)
end

print("inflation")
do
	local s = ChugMath.newState()
	s.capacity = 74
	check("no inflation below 75%", ChugMath.inflationStep(s) == 0)
	s.capacity = 75
	check("step 1 at 75%", ChugMath.inflationStep(s) == 1)
	s.capacity = 100
	check("max step at 100%", ChugMath.inflationStep(s) == ChugConfig.InflateSteps)
end

if failures > 0 then
	error(`{failures} test(s) failed`)
end
print("all passed")
