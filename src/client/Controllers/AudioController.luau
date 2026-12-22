--!strict
-- AudioController: starts SEKAI's sound (Audio/Sfx), the characters'
-- movement sounds (Audio/Footsteps), the world's background sound
-- (Audio/Ambience) and the music (Audio/Music), and plays a few small sounds nothing else owns: taking
-- a tool out or putting it away, and other players drawing and sheathing
-- their swords (your own are played as you do it, by Combat/SwordSheath).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WeaponHold = require(ReplicatedStorage.Shared.Items.WeaponHold)
script.Parent.Parent:WaitForChild("Audio")
local Ambience = require(script.Parent.Parent.Audio.Ambience)
local Footsteps = require(script.Parent.Parent.Audio.Footsteps)
local Music = require(script.Parent.Parent.Audio.Music)
local Sfx = require(script.Parent.Parent.Audio.Sfx)

local AudioController = {}

local localPlayer = Players.LocalPlayer

local function watchSword(character: Model)
	character:GetAttributeChangedSignal(WeaponHold.ATTRIBUTE):Connect(function()
		local root = character:FindFirstChild("HumanoidRootPart")
		if root then
			Sfx.playAt(if WeaponHold.isDrawn(character) then "SwordDraw" else "SwordSheath", root)
		end
	end)
end

local function watchPlayer(player: Player)
	if player == localPlayer then
		return
	end
	player.CharacterAdded:Connect(watchSword)
	if player.Character then
		watchSword(player.Character)
	end
end

function AudioController.init()
	Sfx.init()
end

function AudioController.start()
	Footsteps.start()
	Ambience.start()
	Music.start()

	-- A tool (pickaxe, axe, sickle, rod) taken out or put away.
	local held = localPlayer:GetAttribute("HeldItem")
	localPlayer:GetAttributeChangedSignal("HeldItem"):Connect(function()
		local now = localPlayer:GetAttribute("HeldItem")
		if now == held then
			return
		end
		Sfx.play(if now ~= nil and now ~= "" then "UiEquip" else "UiUnequip")
		held = now
	end)

	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
end

return AudioController
