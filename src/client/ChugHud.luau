--!strict
-- ChugHud: mobile-first HUD and input for the core chug loop.
--
-- Layout (portrait or landscape phone first, same on desktop):
--   top-left     coins
--   top-centre   stomach (capacity) meter with 75% / 90% marks
--   bottom-centre big CHUG button, pace meter right above it
-- The thumbstick (bottom-left) and jump button (bottom-right) stay clear.
--
-- Input: tap/click the CHUG button, or press E (keyboard) / R2 (gamepad).
-- The server owns all state; the client only predicts the pace meter so it
-- reacts instantly to taps, then eases toward the server's value.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local ChugConfig = require(ReplicatedStorage.Shared.Chug.ChugConfig)
local ChugMath = require(ReplicatedStorage.Shared.Chug.ChugMath)
local ChugRemotes = require(ReplicatedStorage.Shared.Chug.ChugRemotes)

local Attr = ChugRemotes.Attributes

local COLORS = {
	Panel = Color3.fromRGB(20, 24, 38),
	Track = Color3.fromRGB(45, 50, 70),
	Safe = Color3.fromRGB(80, 200, 255),
	Swollen = Color3.fromRGB(255, 170, 40),
	Bursting = Color3.fromRGB(255, 60, 60),
	Smooth = Color3.fromRGB(70, 220, 110),
	Gulp = Color3.fromRGB(255, 70, 70),
	Button = Color3.fromRGB(40, 170, 255),
	Text = Color3.fromRGB(255, 255, 255),
	Gold = Color3.fromRGB(255, 210, 60),
}

local ChugHud = {}

local function corner(parent: Instance, radius: UDim)
	local c = Instance.new("UICorner")
	c.CornerRadius = radius
	c.Parent = parent
end

local function stroke(parent: Instance, thickness: number, color: Color3?)
	local s = Instance.new("UIStroke")
	s.Thickness = thickness
	s.Color = color or Color3.new(0, 0, 0)
	s.Transparency = 0.3
	s.Parent = parent
	return s
end

local function label(parent: Instance, name: string, size: UDim2, pos: UDim2, textSize: number): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.Size = size
	l.Position = pos
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.FredokaOne
	l.TextSize = textSize
	l.TextColor3 = COLORS.Text
	l.Text = ""
	stroke(l, 2)
	l.Parent = parent
	return l
end

local function bar(parent: Instance, name: string, size: UDim2, pos: UDim2): (Frame, Frame)
	local track = Instance.new("Frame")
	track.Name = name
	track.AnchorPoint = Vector2.new(0.5, 0)
	track.Size = size
	track.Position = pos
	track.BackgroundColor3 = COLORS.Track
	track.ClipsDescendants = true
	corner(track, UDim.new(0, 8))
	stroke(track, 2)
	track.Parent = parent

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BorderSizePixel = 0
	fill.ZIndex = 2
	fill.Parent = track
	return track, fill
end

local function band(track: Frame, fromFrac: number, toFrac: number, color: Color3, transparency: number)
	local b = Instance.new("Frame")
	b.Size = UDim2.fromScale(toFrac - fromFrac, 1)
	b.Position = UDim2.fromScale(fromFrac, 0)
	b.BackgroundColor3 = color
	b.BackgroundTransparency = transparency
	b.BorderSizePixel = 0
	b.ZIndex = 1
	b.Parent = track
end

local function tickMark(track: Frame, frac: number)
	local t = Instance.new("Frame")
	t.AnchorPoint = Vector2.new(0.5, 0)
	t.Size = UDim2.new(0, 2, 1, 0)
	t.Position = UDim2.fromScale(frac, 0)
	t.BackgroundColor3 = COLORS.Text
	t.BackgroundTransparency = 0.3
	t.BorderSizePixel = 0
	t.ZIndex = 3
	t.Parent = track
end

local function formatCoins(n: number): string
	local s = tostring(math.floor(n))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (formatted:gsub("^,", ""))
end

function ChugHud.start()
	local player = Players.LocalPlayer
	local remotes = ReplicatedStorage:WaitForChild(ChugRemotes.FolderName)
	local tapEvent = remotes:WaitForChild(ChugRemotes.Tap) :: RemoteEvent
	local bankedEvent = remotes:WaitForChild(ChugRemotes.Banked) :: RemoteEvent
	local poppedEvent = remotes:WaitForChild(ChugRemotes.Popped) :: RemoteEvent

	-- Root -----------------------------------------------------------------
	local gui = Instance.new("ScreenGui")
	gui.Name = "ChugHud"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local uiScale = Instance.new("UIScale")
	uiScale.Parent = gui
	local function rescale()
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local vp = camera.ViewportSize
		-- Designed at ~500 px on the short side; never shrink below 70%.
		uiScale.Scale = math.clamp(math.min(vp.X, vp.Y) / 500, 0.7, 1.4)
	end

	-- "About to pop" vignette: a thick red stroke around the screen edge.
	local vignetteGui = Instance.new("ScreenGui")
	vignetteGui.Name = "ChugVignette"
	vignetteGui.ResetOnSpawn = false
	vignetteGui.IgnoreGuiInset = true
	vignetteGui.DisplayOrder = -1
	local vignette = Instance.new("Frame")
	vignette.Size = UDim2.fromScale(1, 1)
	vignette.BackgroundTransparency = 1
	local vignetteStroke = Instance.new("UIStroke")
	vignetteStroke.Thickness = 36
	vignetteStroke.Color = COLORS.Bursting
	vignetteStroke.Transparency = 1
	vignetteStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	vignetteStroke.Parent = vignette
	vignette.Parent = vignetteGui

	-- Coins (top-left) -----------------------------------------------------
	local coinsLabel = label(gui, "Coins", UDim2.fromOffset(200, 36), UDim2.fromOffset(12, 8), 28)
	coinsLabel.TextXAlignment = Enum.TextXAlignment.Left
	coinsLabel.TextColor3 = COLORS.Gold
	coinsLabel.Text = "🪙 0"

	-- Stomach meter (top-centre) -------------------------------------------
	local stomachLabel = label(gui, "StomachLabel", UDim2.fromOffset(340, 24), UDim2.new(0.5, -170, 0, 6), 20)
	local stomachTrack, stomachFill = bar(gui, "Stomach", UDim2.fromOffset(340, 22), UDim2.new(0.5, 0, 0, 32))
	tickMark(stomachTrack, ChugConfig.SwollenAt)
	tickMark(stomachTrack, ChugConfig.BurstingAt)

	-- Bottom cluster: streak, zone, pace meter, CHUG button -----------------
	local button = Instance.new("TextButton")
	button.Name = "ChugButton"
	button.AnchorPoint = Vector2.new(0.5, 1)
	button.Size = UDim2.fromOffset(150, 150)
	button.Position = UDim2.new(0.5, 0, 1, -16)
	button.BackgroundColor3 = COLORS.Button
	button.AutoButtonColor = false
	button.Font = Enum.Font.FredokaOne
	button.TextSize = 40
	button.TextColor3 = COLORS.Text
	button.Text = "CHUG"
	corner(button, UDim.new(0.5, 0))
	stroke(button, 4, Color3.new(1, 1, 1))
	local buttonScale = Instance.new("UIScale")
	buttonScale.Parent = button
	button.Parent = gui

	local paceTrack, paceFill = bar(gui, "Pace", UDim2.fromOffset(280, 18), UDim2.new(0.5, 0, 1, -196))
	band(
		paceTrack,
		ChugConfig.SmoothMin / ChugConfig.PaceMax,
		ChugConfig.SmoothMax / ChugConfig.PaceMax,
		COLORS.Smooth,
		0.35
	)
	band(paceTrack, ChugConfig.SmoothMax / ChugConfig.PaceMax, 1, COLORS.Gulp, 0.55)
	paceFill.BackgroundTransparency = 1
	-- Pace is shown as a marker rather than a fill so the green band stays visible.
	local marker = Instance.new("Frame")
	marker.Name = "Marker"
	marker.AnchorPoint = Vector2.new(0.5, 0.5)
	marker.Size = UDim2.new(0, 6, 1, 8)
	marker.Position = UDim2.fromScale(0, 0.5)
	marker.BackgroundColor3 = COLORS.Text
	marker.ZIndex = 4
	corner(marker, UDim.new(0, 3))
	stroke(marker, 2)
	marker.Parent = paceTrack
	paceTrack.ClipsDescendants = false

	local zoneLabel = label(gui, "Zone", UDim2.fromOffset(280, 26), UDim2.new(0.5, -140, 1, -226), 22)
	local streakLabel = label(gui, "Streak", UDim2.fromOffset(320, 22), UDim2.new(0.5, -160, 1, -252), 18)
	streakLabel.TextColor3 = COLORS.Gold

	-- Toasts (centre) ------------------------------------------------------
	local toast = label(gui, "Toast", UDim2.fromOffset(420, 40), UDim2.new(0.5, -210, 0.32, 0), 30)
	toast.TextTransparency = 1
	local toastToken = 0
	local function showToast(text: string, color: Color3)
		toastToken += 1
		local myToken = toastToken
		toast.Text = text
		toast.TextColor3 = color
		toast.TextTransparency = 0
		task.delay(1.6, function()
			if toastToken == myToken then
				TweenService:Create(toast, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
			end
		end)
	end

	-- Tapping --------------------------------------------------------------
	-- Predicted pace, matching the server's rules, for instant feedback.
	local localPace = 0
	-- Same rate limit as the server so prediction doesn't run ahead.
	local tokens = ChugConfig.MaxTapsPerSecond
	local lastRefill = os.clock()

	local function tap()
		if not ChugHud.isAlive(player) then
			return
		end
		local now = os.clock()
		tokens = math.min(ChugConfig.MaxTapsPerSecond, tokens + (now - lastRefill) * ChugConfig.MaxTapsPerSecond)
		lastRefill = now
		if tokens < 1 then
			return
		end
		tokens -= 1

		localPace = math.min(ChugConfig.PaceMax, localPace + ChugConfig.PacePerTap)
		tapEvent:FireServer()

		buttonScale.Scale = 0.88
		TweenService:Create(buttonScale, TweenInfo.new(0.12, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	end

	button.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			tap()
		end
	end)

	ContextActionService:BindAction("Chug", function(_, state)
		if state == Enum.UserInputState.Begin then
			tap()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.E, Enum.KeyCode.ButtonR2)

	player:GetAttributeChangedSignal(Attr.Pace):Connect(function()
		local serverPace = player:GetAttribute(Attr.Pace)
		if typeof(serverPace) == "number" then
			-- Ease toward the server rather than snapping, to hide latency.
			localPace += (serverPace - localPace) * 0.5
		end
	end)

	-- Server events --------------------------------------------------------
	bankedEvent.OnClientEvent:Connect(function(amount: number)
		showToast(`+{formatCoins(amount)} streak banked!`, COLORS.Gold)
	end)

	poppedEvent.OnClientEvent:Connect(function(who: Player, lost: number)
		if who == player then
			local text = if lost > 0 then `POP! Lost {formatCoins(lost)} unbanked` else "POP!"
			showToast(text, COLORS.Bursting)
		else
			showToast(`{who.DisplayName} popped!`, COLORS.Swollen)
		end
	end)

	-- Per-frame HUD update -------------------------------------------------
	local shownFill = 0
	local zoneText = {
		Rest = "TAP TO CHUG",
		Sip = "sip... tap faster",
		Smooth = "SMOOTH!",
		Gulp = "GULPING! slow down",
	}
	local zoneColor = {
		Rest = COLORS.Text,
		Sip = COLORS.Text,
		Smooth = COLORS.Smooth,
		Gulp = COLORS.Gulp,
	}

	RunService.RenderStepped:Connect(function(dt)
		-- Pace (predicted)
		localPace = math.max(0, localPace - ChugConfig.PaceDecayPerSecond * dt)
		marker.Position = UDim2.fromScale(localPace / ChugConfig.PaceMax, 0.5)
		local zone = ChugMath.zone(localPace)
		zoneLabel.Text = zoneText[zone]
		zoneLabel.TextColor3 = zoneColor[zone]

		-- Stomach
		local capacity = player:GetAttribute(Attr.Capacity)
		local stomach = player:GetAttribute(Attr.Stomach)
		local cap = if typeof(capacity) == "number" then capacity else 0
		local max = if typeof(stomach) == "number" and stomach > 0 then stomach else ChugConfig.StartingStomach
		local fill = math.clamp(cap / max, 0, 1)
		shownFill += (fill - shownFill) * math.min(1, dt * 12)
		stomachFill.Size = UDim2.fromScale(shownFill, 1)

		local fillColor = COLORS.Safe
		local danger = ""
		if fill >= ChugConfig.BurstingAt then
			fillColor = COLORS.Bursting
			danger = "  ABOUT TO POP!"
		elseif fill >= ChugConfig.SwollenAt then
			fillColor = COLORS.Swollen
			danger = "  swelling..."
		end
		stomachFill.BackgroundColor3 = fillColor
		stomachLabel.Text = `STOMACH {math.floor(cap)} / {math.floor(max)} mL{danger}`
		stomachLabel.TextColor3 = if danger ~= "" then fillColor else COLORS.Text

		-- Vignette pulses while bursting
		if fill >= ChugConfig.BurstingAt then
			vignetteStroke.Transparency = 0.45 + 0.25 * math.sin(os.clock() * 10)
		else
			vignetteStroke.Transparency = 1
		end

		-- Streak
		local unbanked = player:GetAttribute(Attr.Unbanked)
		local streak = player:GetAttribute(Attr.Streak)
		local u = if typeof(unbanked) == "number" then unbanked else 0
		local st = if typeof(streak) == "number" then streak else 1
		if u > 0 or st > 1 then
			streakLabel.Text = string.format("Streak %.1fx   +%s unbanked (stop to bank)", st, formatCoins(u))
		else
			streakLabel.Text = ""
		end

		-- Coins
		local leaderstats = player:FindFirstChild("leaderstats")
		local coins = leaderstats and leaderstats:FindFirstChild("Coins")
		if coins and coins:IsA("IntValue") then
			coinsLabel.Text = `🪙 {formatCoins(coins.Value)}`
		end
	end)

	rescale()
	local function watchCamera()
		local camera = workspace.CurrentCamera
		if camera then
			camera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
			rescale()
		end
	end
	watchCamera()
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchCamera)

	local playerGui = player:WaitForChild("PlayerGui")
	vignetteGui.Parent = playerGui
	gui.Parent = playerGui
end

function ChugHud.isAlive(player: Player): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

return ChugHud
