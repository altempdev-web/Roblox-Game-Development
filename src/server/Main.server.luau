--!strict
-- Server entry point. Gameplay services will be required from here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

print(`[Server] {Config.GameName} started`)
