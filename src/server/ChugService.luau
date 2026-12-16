--!strict
-- ChugService: server-authoritative core chugging loop.
--
-- The client only ever says "I tapped". The server owns pace, capacity,
-- digestion, coins, streaks, inflation and popping, so none of it can be
-- spoofed. State is mirrored to the HUD through player attributes.
--
-- Not in this prototype: saving coins (DataStore), straws/upgrades,
-- liquid sources, permanent capacity growth, group bonuses, sounds.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ChugConfig = require(ReplicatedStorage.Shared.Chug.ChugConfig)
local ChugMath = require(ReplicatedStorage.Shared.Chug.ChugMath)
local ChugRemotes = require(ReplicatedStorage.Shared.Chug.ChugRemotes)

local Attr = ChugRemotes.Attributes
local BASE_WALK_SPEED = 16

type PlayerData = {
	state: ChugMath.ChugState,
	coins: number, -- exact total; leaderstats shows the floor
	coinsValue: IntValue,
	tapTokens: number, -- token bucket for tap rate limiting
	lastTapRefill: number,
	inflateStep: number,
	baseWidth: number?,
	baseDepth: number?,
	alive: boolean,
}

local ChugService = {}

local data: { [Player]: PlayerData } = {}
local remotes: Folder
local bankedEvent: RemoteEvent
local poppedEvent: RemoteEvent

local function getHumanoid(player: Player): Humanoid?
	local character = player.Character
	return if character then character:FindFirstChildOfClass("Humanoid") else nil
end

local function getScaleValue(humanoid: Humanoid, name: string): NumberValue?
	local v = humanoid:FindFirstChild(name)
	return if v and v:IsA("NumberValue") then v else nil
end

-- Inflate the avatar. Uses R15 body width/depth scales so the character gets
-- rounder without getting taller. R6 avatars just slow down (no scaling).
local function applyInflation(player: Player, d: PlayerData, step: number)
	if step == d.inflateStep then
		return
	end
	d.inflateStep = step

	local humanoid = getHumanoid(player)
	if not humanoid then
		return
	end

	local t = step / ChugConfig.InflateSteps
	local widthFactor = 1 + (ChugConfig.MaxInflateWidth - 1) * t

	local width = getScaleValue(humanoid, "BodyWidthScale")
	local depth = getScaleValue(humanoid, "BodyDepthScale")
	if width and d.baseWidth then
		width.Value = d.baseWidth * widthFactor
	end
	if depth and d.baseDepth then
		depth.Value = d.baseDepth * widthFactor
	end

	local speedFactor = 1 - (1 - ChugConfig.MinWalkSpeedFactor) * t
	humanoid.WalkSpeed = BASE_WALK_SPEED * speedFactor
end

local function publish(player: Player, d: PlayerData, zone: string)
	local s = d.state
	-- Rounded so attributes only replicate when the HUD would visibly change.
	player:SetAttribute(Attr.Capacity, math.floor(s.capacity * 10 + 0.5) / 10)
	player:SetAttribute(Attr.Stomach, s.stomach)
	player:SetAttribute(Attr.Pace, math.floor(s.pace + 0.5))
	player:SetAttribute(Attr.Unbanked, math.floor(s.unbanked))
	player:SetAttribute(Attr.Streak, if s.chugging then ChugMath.streakMultiplier(s.smoothSeconds) else 1)
	player:SetAttribute(Attr.Zone, zone)
end

local function addCoins(d: PlayerData, amount: number)
	if amount <= 0 then
		return
	end
	d.coins += amount
	d.coinsValue.Value = math.floor(d.coins)
end

local function pop(player: Player, d: PlayerData, lost: number)
	d.alive = false
	poppedEvent:FireAllClients(player, math.floor(lost))

	local character = player.Character
	local humanoid = getHumanoid(player)
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		-- Visual only: no knockback and no joint breaking on anyone nearby.
		local boom = Instance.new("Explosion")
		boom.ExplosionType = Enum.ExplosionType.NoCraters
		boom.Position = root.Position
		boom.BlastPressure = 0
		boom.BlastRadius = 4
		boom.DestroyJointRadiusPercent = 0
		boom.Parent = workspace
	end
	if humanoid then
		humanoid.Health = 0
	end
end

local function onCharacterAdded(player: Player, character: Model)
	local d = data[player]
	if not d then
		return
	end
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not humanoid then
		return
	end

	-- Fresh stomach on every spawn. Banked coins are kept; an unbanked
	-- streak is lost on any death (pop or otherwise).
	d.state = ChugMath.newState(d.state.stomach)
	d.inflateStep = -1

	local width = getScaleValue(humanoid, "BodyWidthScale")
	local depth = getScaleValue(humanoid, "BodyDepthScale")
	d.baseWidth = width and width.Value
	d.baseDepth = depth and depth.Value
	applyInflation(player, d, 0)

	d.alive = true
	humanoid.Died:Connect(function()
		d.alive = false
	end)

	publish(player, d, "Rest")
end

local function onPlayerAdded(player: Player)
	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	local coinsValue = Instance.new("IntValue")
	coinsValue.Name = "Coins"
	coinsValue.Parent = leaderstats
	leaderstats.Parent = player

	data[player] = {
		state = ChugMath.newState(),
		coins = 0,
		coinsValue = coinsValue,
		tapTokens = ChugConfig.MaxTapsPerSecond,
		lastTapRefill = os.clock(),
		inflateStep = -1,
		alive = false,
	}

	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
	if player.Character then
		task.spawn(onCharacterAdded, player, player.Character)
	end
end

local function onTap(player: Player)
	local d = data[player]
	if not d or not d.alive then
		return
	end

	-- Token bucket: refill at MaxTapsPerSecond, burst up to the same amount.
	local now = os.clock()
	local rate = ChugConfig.MaxTapsPerSecond
	d.tapTokens = math.min(rate, d.tapTokens + (now - d.lastTapRefill) * rate)
	d.lastTapRefill = now
	if d.tapTokens < 1 then
		return
	end
	d.tapTokens -= 1

	ChugMath.applyTap(d.state)
end

local function update(dt: number)
	for player, d in data do
		if not d.alive then
			continue
		end
		-- Straws and liquid sources don't exist yet: everyone has the free
		-- straw at a Puddle.
		local straw = ChugConfig.DefaultStraw
		local result = ChugMath.step(d.state, dt, straw.Flow, straw.CoinMultiplier, ChugConfig.DefaultLiquid.CoinsPerMl)

		if result.popped then
			applyInflation(player, d, 0)
			publish(player, d, "Rest")
			pop(player, d, result.lost)
			continue
		end

		addCoins(d, result.coins)
		if result.banked > 0 then
			addCoins(d, result.banked)
			bankedEvent:FireClient(player, math.floor(result.banked))
		end

		applyInflation(player, d, ChugMath.inflationStep(d.state))
		publish(player, d, result.zone)
	end
end

function ChugService.start()
	Players.RespawnTime = ChugConfig.RespawnSeconds

	remotes = Instance.new("Folder")
	remotes.Name = ChugRemotes.FolderName
	local tapEvent = Instance.new("RemoteEvent")
	tapEvent.Name = ChugRemotes.Tap
	tapEvent.Parent = remotes
	bankedEvent = Instance.new("RemoteEvent")
	bankedEvent.Name = ChugRemotes.Banked
	bankedEvent.Parent = remotes
	poppedEvent = Instance.new("RemoteEvent")
	poppedEvent.Name = ChugRemotes.Popped
	poppedEvent.Parent = remotes
	remotes.Parent = ReplicatedStorage

	tapEvent.OnServerEvent:Connect(onTap)

	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		data[player] = nil
	end)

	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(ChugConfig.TickSeconds)
			local now = os.clock()
			-- Clamp so a server hitch can't dump a huge step (and an instant pop).
			local dt = math.min(now - last, ChugConfig.TickSeconds * 2)
			last = now
			update(dt)
		end
	end)
end

return ChugService
