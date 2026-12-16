--!strict
-- Server entry point. Gameplay services are required and started from here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ChugService = require(script.Parent.ChugService)
local Config = require(ReplicatedStorage.Shared.Config)

ChugService.start()

print(`[Server] {Config.GameName} started`)
