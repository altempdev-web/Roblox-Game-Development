--!strict
-- Client entry point. HUD and input controllers are required and started from here.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ChugHud = require(script.Parent.ChugHud)
local Config = require(ReplicatedStorage.Shared.Config)

ChugHud.start()

print(`[Client] {Players.LocalPlayer.Name} joined {Config.GameName}`)
