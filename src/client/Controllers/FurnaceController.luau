--!strict
-- FurnaceController: the Furnace window, and the furnace's glow while
-- someone smelts.
--
-- The server opens the window (FurnaceEvent "open") when you use the
-- furnace by the mine: every bar it can make, and how many (UI/CraftWindow;
-- the server side is SmeltingService).
--
-- Every furnace part with a "Smelting" attribute above 0 glows brighter
-- and throws sparks, for everyone.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local uiFolder = script.Parent.Parent:WaitForChild("UI")
for _, name in { "CraftWindow", "Items", "Widgets" } do
	uiFolder:WaitForChild(name)
end
local CraftWindow = require(script.Parent.Parent.UI.CraftWindow)
local Items = require(script.Parent.Parent.UI.Items)
local Widgets = require(script.Parent.Parent.UI.Widgets)
script.Parent.Parent:WaitForChild("Audio"):WaitForChild("Sfx")
local Sfx = require(script.Parent.Parent.Audio.Sfx)

local make = Widgets.make

local FurnaceController = {}

-- Furnace glow ----------------------------------------------------------------

type Glow = {
	light: PointLight?,
	baseBrightness: number,
	sparks: ParticleEmitter,
	fire: Sfx.Loop?, -- its crackle, while the camera is near
	smelting: boolean,
}

-- The fire's crackle: within FIRE_HEAR studs of the camera, louder while
-- smelting.
local FIRE_HEAR = 70
local FIRE_IDLE = 0.45

local glows: { [BasePart]: Glow } = {}

local function watchFurnace(part: BasePart)
	if glows[part] then
		return
	end
	local light = part:FindFirstChildOfClass("PointLight")
	local sparks = make("ParticleEmitter", {
		Name = "SmeltSparks",
		Enabled = false,
		Rate = 14,
		Lifetime = NumberRange.new(0.5, 1.1),
		Speed = NumberRange.new(4, 9),
		SpreadAngle = Vector2.new(25, 25),
		Acceleration = Vector3.new(0, -12, 0),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.18),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Color = ColorSequence.new(Color3.fromRGB(255, 200, 110), Color3.fromRGB(255, 90, 30)),
		LightEmission = 1,
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		EmissionDirection = Enum.NormalId.Front,
		Parent = part,
	})
	glows[part] = {
		light = light,
		baseBrightness = if light then light.Brightness else 1,
		sparks = sparks,
		fire = nil,
		smelting = ((part:GetAttribute("Smelting") or 0) :: number) > 0,
	}
end

local function updateGlows()
	local t = os.clock()
	local camera = Workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else nil
	for part, glow in glows do
		local smelting = (part:GetAttribute("Smelting") or 0) :: number > 0
		if smelting ~= glow.smelting then
			glow.smelting = smelting
			if smelting then
				Sfx.playAt("FireIgnite", part)
			end
			local fire = glow.fire
			if fire then
				fire.setVolume(if smelting then 1 else FIRE_IDLE, 0.8)
			end
		end
		local near = eye ~= nil and (part.Position - eye).Magnitude < FIRE_HEAR
		if near and glow.fire == nil then
			local fire = Sfx.loop("FurnaceFire", part, { volume = 0 })
			fire.setVolume(if smelting then 1 else FIRE_IDLE, 1)
			glow.fire = fire
		elseif not near and glow.fire then
			(glow.fire :: Sfx.Loop).stop(1)
			glow.fire = nil
		end
		glow.sparks.Enabled = smelting
		local light = glow.light
		if light then
			light.Brightness = if smelting
				then glow.baseBrightness * (1.8 + math.noise(t * 3, 0.5) * 0.8)
				else glow.baseBrightness
		end
	end
end

function FurnaceController.start()
	Items.start()
	local request = Remotes.get("FurnaceRequest")
	local window = CraftWindow.new({
		name = "Furnace",
		height = 440,
		recipes = Config.SMELTING,
		reach = Config.FURNACE.REACH,
		verb = "Smelt",
		doing = "Smelting",
		missing = "Missing ore",
		maxBatch = Config.FURNACE.MAX_BATCH,
		make = function(furnace, itemId, count)
			request:FireServer("smelt", furnace, itemId, count)
		end,
		stop = function()
			request:FireServer("stop")
		end,
		made = function(furnace)
			Sfx.playAt("SmeltDone", furnace)
		end,
	})
	Remotes.get("FurnaceEvent").OnClientEvent:Connect(window.onEvent)

	local buildings = Workspace:WaitForChild("Buildings", 10)
	local smelter = if buildings then buildings:FindFirstChild("Smelter") else nil
	local mouth = if smelter then smelter:FindFirstChild("FurnaceMouth", true) else nil
	if mouth and mouth:IsA("BasePart") then
		watchFurnace(mouth)
	end
	for _, tagged in CollectionService:GetTagged("Furnace") do
		if tagged:IsA("BasePart") then
			watchFurnace(tagged)
		end
	end

	RunService.RenderStepped:Connect(updateGlows)
end

return FurnaceController
