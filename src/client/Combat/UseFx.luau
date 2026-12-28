--!strict
-- UseFx: eating and drinking, seen by everyone. Health comes back in green,
-- mana in blue: rings of light climb round the body, motes rise off it and
-- it lights up for a moment. Food and drink that work over time keep a few
-- motes rising until they're done. Only draws.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)
local Fx = require(script.Parent.Fx)
local VfxPack = require(script.Parent.VfxPack)

type Look = { bright: Color3, deep: Color3 }

local LOOKS: { [string]: Look } = {
	Health = { bright = Color3.fromRGB(190, 255, 190), deep = Color3.fromRGB(64, 190, 92) },
	Mana = { bright = Color3.fromRGB(190, 224, 255), deep = Color3.fromRGB(62, 128, 236) },
}
local FEET = -2.6 -- studs under the middle of the body
local BURST_TIME = 0.5 -- the rings and motes keep starting for this long

local UseFx = {}

local function points(...: { number }): NumberSequence
	local keypoints = {}
	for _, point in { ... } do
		table.insert(keypoints, NumberSequenceKeypoint.new(point[1], point[2], point[3] or 0))
	end
	return NumberSequence.new(keypoints)
end

local function emitter(texture: string, parent: Instance): ParticleEmitter
	local new = Instance.new("ParticleEmitter")
	new.Texture = texture
	new.LightEmission = 1
	new.LightInfluence = 0
	new.EmissionDirection = Enum.NormalId.Top
	new.Enabled = false
	new.LockedToPart = true -- they climb with you while you run
	new.Parent = parent
	return new
end

local function motes(parent: Instance, look: Look): ParticleEmitter
	local new = emitter(VfxPack.GLOW, parent)
	new.Color = ColorSequence.new(look.bright, look.deep)
	new.Brightness = 2
	new.Shape = Enum.ParticleEmitterShape.Cylinder
	new.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	new.Size = points({ 0, 0 }, { 0.2, 0.34, 0.14 }, { 1, 0 })
	new.Transparency = points({ 0, 0.1 }, { 0.7, 0.35 }, { 1, 1 })
	new.Lifetime = NumberRange.new(0.7, 1.4)
	new.Speed = NumberRange.new(2.5, 6)
	new.Drag = 0.8
	return new
end

-- `itemId` was just used by `character`.
function UseFx.play(character: Model, itemId: string)
	local def = ItemDefs.get(itemId)
	local use = if def then def.use else nil
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if use == nil or humanoid == nil or root == nil or not root:IsA("BasePart") then
		return
	end
	local look = LOOKS[use.vital]

	-- An invisible column round the body for it all to come from.
	local column = Instance.new("Part")
	column.Name = "UseFx"
	column.Size = Vector3.new(3.2, 0.4, 3.2)
	column.Transparency = 1
	column.CanCollide = false
	column.CanQuery = false
	column.CanTouch = false
	column.Massless = true
	column.CFrame = CFrame.new(root.Position + Vector3.new(0, FEET, 0))
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = column
	weld.Parent = column
	column.Parent = Fx.folder()

	-- Rings of light climbing round the body.
	local burst: { ParticleEmitter } = {}
	for _, texture in VfxPack.WIND_RINGS do
		local ring = emitter(texture, column)
		ring.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
		ring.Color = ColorSequence.new(look.deep)
		ring.Brightness = 1.6
		ring.Size = points({ 0, 3.2 }, { 0.6, 4.4, 0.4 }, { 1, 2.6 })
		ring.Transparency = points({ 0, 1 }, { 0.18, 0.25 }, { 0.65, 0.5 }, { 1, 1 })
		ring.Lifetime = NumberRange.new(0.6, 0.8)
		ring.Speed = NumberRange.new(7, 9)
		ring.RotSpeed = NumberRange.new(260, 380)
		ring.Rotation = NumberRange.new(0, 360)
		ring.Rate = 7
		table.insert(burst, ring)
	end
	local rising = motes(column, look)
	rising.Rate = 46
	table.insert(burst, rising)
	for _, each in burst do
		each.Enabled = true
	end

	-- A soft flash of its colour, and light on everything close by.
	local flash = emitter(VfxPack.GLOW, column)
	flash.Color = ColorSequence.new(look.deep)
	flash.Size = points({ 0, 4 }, { 1, 9 })
	flash.Transparency = points({ 0, 0.45 }, { 1, 1 })
	flash.Lifetime = NumberRange.new(0.45)
	flash.Speed = NumberRange.new(5)
	flash:Emit(1)
	local light = Instance.new("PointLight")
	light.Color = look.deep
	light.Range = 13
	light.Brightness = 3.5
	light.Shadows = false
	light.Parent = root
	TweenService:Create(light, TweenInfo.new(0.9), { Brightness = 0 }):Play()
	task.delay(0.9, light.Destroy, light)

	task.delay(BURST_TIME, function()
		for _, each in burst do
			each.Enabled = false
		end
	end)

	local lasts = use.seconds or 0
	if lasts > 0 then
		local trickle = motes(column, look)
		trickle.Rate = 7
		task.delay(BURST_TIME, function()
			trickle.Enabled = true
		end)
		local hit: RBXScriptConnection? = nil
		local function finish()
			if hit then
				hit:Disconnect()
				hit = nil
			end
			trickle.Enabled = false
		end
		if use.stopsWhenHit then
			local last = humanoid.Health
			hit = humanoid.HealthChanged:Connect(function(health)
				if health < last - 0.01 then
					finish()
				end
				last = health
			end)
		end
		task.delay(lasts, finish)
	end
	task.delay(math.max(lasts, BURST_TIME) + 1.6, column.Destroy, column)
end

return UseFx
