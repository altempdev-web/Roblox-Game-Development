--!strict
-- Client entry point. HUD and input controllers will be required from here.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

print(`[Client] {Players.LocalPlayer.Name} joined {Config.GameName}`)
