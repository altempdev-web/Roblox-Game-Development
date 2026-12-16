--!strict
-- ChugMath: pure, side-effect-free rules for the chugging loop.
-- The server runs step() as the source of truth. Keeping it pure means it can
-- be unit tested outside Roblox (see tests/) and reused by the client to
-- predict the pace meter between server updates.

local ChugConfig = require(script.Parent.ChugConfig)

export type Config = typeof(ChugConfig)

export type ChugState = {
	capacity: number, -- mL currently held
	stomach: number, -- max mL before popping
	pace: number, -- 0..PaceMax
	chugging: boolean, -- a chug is in progress (streak can build)
	smoothSeconds: number, -- time in the Smooth zone this chug (drives streak)
	idleSeconds: number, -- time with pace at 0
	unbanked: number, -- streak coins waiting to bank
}

export type Zone = "Rest" | "Sip" | "Smooth" | "Gulp"

export type StepResult = {
	coins: number, -- base coins earned this tick (always safe)
	banked: number, -- streak coins banked this tick (chug ended)
	lost: number, -- streak coins lost this tick (popped)
	popped: boolean,
	zone: Zone,
}

local ChugMath = {}

function ChugMath.newState(stomach: number?): ChugState
	return {
		capacity = 0,
		stomach = stomach or ChugConfig.StartingStomach,
		pace = 0,
		chugging = false,
		smoothSeconds = 0,
		idleSeconds = 0,
		unbanked = 0,
	}
end

function ChugMath.zone(pace: number, cfg: Config?): Zone
	local c = cfg or ChugConfig
	if pace <= 0 then
		return "Rest"
	elseif pace < c.SmoothMin then
		return "Sip"
	elseif pace <= c.SmoothMax then
		return "Smooth"
	end
	return "Gulp"
end

-- Fraction of straw flow drunk at this pace.
function ChugMath.flowFactor(pace: number, cfg: Config?): number
	local c = cfg or ChugConfig
	local z = ChugMath.zone(pace, c)
	if z == "Sip" then
		return pace / c.SipDivisor
	elseif z == "Smooth" then
		return 1
	elseif z == "Gulp" then
		return c.GulpFlowMultiplier
	end
	return 0
end

function ChugMath.coinFactor(zone: Zone, cfg: Config?): number
	local c = cfg or ChugConfig
	return if zone == "Gulp" then c.GulpCoinMultiplier else 1
end

function ChugMath.streakMultiplier(smoothSeconds: number, cfg: Config?): number
	local c = cfg or ChugConfig
	local steps = math.floor(smoothSeconds / c.StreakStepSeconds + 1e-9)
	return math.min(c.StreakMax, 1 + steps * c.StreakStep)
end

-- Pace after dt seconds with no taps. Exact solution of
-- dp/dt = -(linear + proportional * p), clamped at 0, so the result doesn't
-- depend on the tick rate (server ticks and client frames agree).
function ChugMath.decayPace(pace: number, dt: number, cfg: Config?): number
	local c = cfg or ChugConfig
	local k = c.PaceDecayProportional
	local floor = c.PaceDecayLinear / k
	return math.max(0, (pace + floor) * math.exp(-k * dt) - floor)
end

-- Steady pace reached by tapping at a constant rate (for tuning and tests).
function ChugMath.steadyPace(tapsPerSecond: number, cfg: Config?): number
	local c = cfg or ChugConfig
	local p = (tapsPerSecond * c.PacePerTap - c.PaceDecayLinear) / c.PaceDecayProportional
	return math.clamp(p, 0, c.PaceMax)
end

-- Apply one tap. Starts a chug if one isn't running.
function ChugMath.applyTap(state: ChugState, cfg: Config?)
	local c = cfg or ChugConfig
	state.pace = math.min(c.PaceMax, state.pace + c.PacePerTap)
	state.chugging = true
	state.idleSeconds = 0
end

function ChugMath.fill(state: ChugState): number
	return state.capacity / state.stomach
end

-- 0 below SwollenAt, rising to 1 at PopAt.
function ChugMath.inflation(state: ChugState, cfg: Config?): number
	local c = cfg or ChugConfig
	local t = (ChugMath.fill(state) - c.SwollenAt) / (c.PopAt - c.SwollenAt)
	return math.clamp(t, 0, 1)
end

-- Inflation quantised to 0..InflateSteps. 1 means "just started to swell".
function ChugMath.inflationStep(state: ChugState, cfg: Config?): number
	local c = cfg or ChugConfig
	if ChugMath.fill(state) < c.SwollenAt then
		return 0
	end
	return math.clamp(1 + math.floor(ChugMath.inflation(state, c) * c.InflateSteps), 1, c.InflateSteps)
end

-- Advance the state by dt seconds.
-- Order: intake at the current pace, digestion, pop check, coins and streak,
-- then pace decay (so every tap counts for at least one tick).
function ChugMath.step(
	state: ChugState,
	dt: number,
	strawFlow: number,
	strawMultiplier: number,
	coinsPerMl: number,
	cfg: Config?
): StepResult
	local c = cfg or ChugConfig
	local zone = ChugMath.zone(state.pace, c)

	local intake = strawFlow * ChugMath.flowFactor(state.pace, c) * dt
	local digestRate = if zone == "Rest" then c.DigestWhileResting else c.DigestWhileChugging
	state.capacity = math.max(0, state.capacity + intake - state.stomach * digestRate * dt)

	if state.capacity > state.stomach * c.PopAt then
		local lost = state.unbanked
		state.capacity = 0
		state.pace = 0
		state.chugging = false
		state.smoothSeconds = 0
		state.idleSeconds = 0
		state.unbanked = 0
		return { coins = 0, banked = 0, lost = lost, popped = true, zone = zone }
	end

	local base = intake * coinsPerMl * strawMultiplier * ChugMath.coinFactor(zone, c)
	local streak = ChugMath.streakMultiplier(state.smoothSeconds, c)
	state.unbanked += base * (streak - 1)

	if zone == "Smooth" then
		state.smoothSeconds += dt
	end

	local banked = 0
	if zone == "Rest" and state.chugging then
		state.idleSeconds += dt
		if state.idleSeconds >= c.StopAfterIdleSeconds - 1e-9 then
			banked = state.unbanked
			state.unbanked = 0
			state.chugging = false
			state.smoothSeconds = 0
			state.idleSeconds = 0
		end
	end

	state.pace = ChugMath.decayPace(state.pace, dt, c)

	return { coins = base, banked = banked, lost = 0, popped = false, zone = zone }
end

return ChugMath
