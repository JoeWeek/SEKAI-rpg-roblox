--!strict
-- Client-only combat effects: damage numbers, hit flashes, sparks, ground
-- rings, enemy attack warnings, dodge afterimages and camera shake.
-- Nothing here affects gameplay; it only draws.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

script.Parent.Parent:WaitForChild("UI"):WaitForChild("Settings")
script.Parent.Parent:WaitForChild("Audio"):WaitForChild("Sfx")
script.Parent:WaitForChild("EffectLevel")
local Settings = require(script.Parent.Parent.UI.Settings)
local Sfx = require(script.Parent.Parent.Audio.Sfx)
local EffectLevel = require(script.Parent.EffectLevel)
local WornArmor = require(ReplicatedStorage.Shared.Items.WornArmor)

local Fx = {}

local player = Players.LocalPlayer
local folder: Folder? = nil
local shakeStrength = 0
local random = Random.new()
local AFTERIMAGE_REACH = 15 -- studs from the middle of the body

local function getFolder(): Folder
	local current = folder
	if current and current.Parent then
		return current
	end
	local created = Instance.new("Folder")
	created.Name = "ClientFx"
	created.Parent = Workspace
	folder = created
	return created
end

-- The workspace folder every client effect goes in (raycasts skip it).
Fx.folder = getFolder

local function effectPart(size: Vector3, cframe: CFrame, color: Color3, transparency: number): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Size = size
	p.CFrame = cframe
	p.Transparency = transparency
	p.Parent = getFolder()
	return p
end

-- A flat disc on the ground (Cylinder parts point along X, so tip it up).
local function disc(center: Vector3, diameter: number, color: Color3, transparency: number): Part
	local p = effectPart(
		Vector3.new(0.15, diameter, diameter),
		CFrame.new(center + Vector3.new(0, 0.08, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		color,
		transparency
	)
	p.Shape = Enum.PartType.Cylinder
	return p
end

-- Plays the sound `name` (Audio/SoundList) at `at` (a part, attachment or
-- point), or flat if `at` is nil. `volume` and `pitch` scale its own.
function Fx.sound(name: string, at: Sfx.Where?, volume: number?, pitch: number?)
	local options: Sfx.Options = { volume = volume, pitch = pitch }
	if at == nil then
		Sfx.play(name, options)
	else
		Sfx.playAt(name, at, options)
	end
end

-- Floating text above a model (damage numbers, "DODGE"). Off when the
-- player turns off "Show damage numbers" in the Menu.
function Fx.floatText(target: Model, text: string, color: Color3, big: boolean)
	if not Settings.get().showDamageNumbers then
		return
	end
	local adornee = target:FindFirstChild("Head") or target.PrimaryPart
	if adornee == nil or not adornee:IsA("BasePart") then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Adornee = adornee
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 150
	gui.Size = UDim2.fromOffset(140, 44)
	local startOffset = Vector3.new(random:NextNumber(-1.2, 1.2), 1.5, 0)
	gui.StudsOffset = startOffset

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Text = text
	label.TextScaled = true
	label.FontFace = Font.fromEnum(Enum.Font.GothamBlack)
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.3
	label.Parent = gui

	local scale = Instance.new("UIScale")
	scale.Scale = if big then 0.6 else 0.4
	scale.Parent = label

	gui.Parent = player:FindFirstChildOfClass("PlayerGui")

	local popTarget = if big then 1.25 else 0.85
	TweenService
		:Create(scale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Scale = popTarget,
		})
		:Play()
	TweenService:Create(gui, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		StudsOffset = startOffset + Vector3.new(0, 2.5, 0),
	}):Play()
	task.delay(0.5, function()
		local fade = TweenService:Create(
			label,
			TweenInfo.new(0.4),
			{ TextTransparency = 1, TextStrokeTransparency = 1 }
		)
		fade:Play()
		fade.Completed:Wait()
		gui:Destroy()
	end)
end

-- Brief white flash over a model.
function Fx.hitFlash(target: Model)
	local highlight = Instance.new("Highlight")
	highlight.Adornee = target
	highlight.FillColor = Color3.new(1, 1, 1)
	highlight.FillTransparency = 0.15
	highlight.OutlineTransparency = 1
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Parent = getFolder()
	local tween = TweenService:Create(highlight, TweenInfo.new(0.16), { FillTransparency = 1 })
	tween:Play()
	tween.Completed:Once(function()
		highlight:Destroy()
	end)
end

-- Burst of sparks at a point.
function Fx.sparks(position: Vector3, color: Color3?, count: number?)
	local holder = effectPart(Vector3.one * 0.2, CFrame.new(position), Color3.new(), 1)
	local attachment = Instance.new("Attachment")
	attachment.Parent = holder
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(color or Color3.fromRGB(255, 230, 160))
	emitter.LightEmission = 1
	emitter.Size = NumberSequence.new(0.35, 0)
	emitter.Lifetime = NumberRange.new(0.15, 0.3)
	emitter.Speed = NumberRange.new(14, 24)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Drag = 6
	emitter.Enabled = false
	emitter.Parent = attachment
	emitter:Emit(EffectLevel.count(count or 12))
	task.delay(1, function()
		holder:Destroy()
	end)
end

-- An expanding, fading ring on the ground (shockwaves).
function Fx.shockwave(center: Vector3, radius: number, color: Color3, duration: number?)
	local time = duration or 0.35
	local ring = disc(center, 1, color, 0.25)
	TweenService
		:Create(ring, TweenInfo.new(time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(0.15, radius * 2, radius * 2),
			Transparency = 1,
		})
		:Play()
	task.delay(time, function()
		ring:Destroy()
	end)
end

-- Warning circle for an enemy attack: the inner disc fills up until it lands.
function Fx.telegraph(center: Vector3, radius: number, windup: number)
	local red = Color3.fromRGB(255, 60, 50)
	local outline = disc(center, radius * 2, red, 0.75)
	local fill = disc(center + Vector3.new(0, 0.02, 0), 0.5, red, 0.45)
	TweenService:Create(fill, TweenInfo.new(windup, Enum.EasingStyle.Linear), {
		Size = Vector3.new(0.15, radius * 2, radius * 2),
	}):Play()
	task.delay(windup, function()
		outline:Destroy()
		fill:Destroy()
		Fx.shockwave(center, radius * 1.15, Color3.fromRGB(255, 120, 80), 0.3)
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if root and root:IsA("BasePart") and (root.Position - center).Magnitude < radius * 2.5 then
			Fx.shake(0.6)
		end
	end)
end

-- Ghostly copies of a character's body that fade out (dodge). A sword that's
-- in the air (Combat/ThrowGrip) isn't part of it, and neither is armour: it's
-- a hundred small parts lying on the body, which is copied already.
function Fx.afterimage(character: Model)
	local color = Color3.fromRGB(140, 200, 255)
	local middle = character:GetPivot().Position
	for _, descendant in character:GetDescendants() do
		if
			descendant:IsA("BasePart")
			and descendant.Name ~= "HumanoidRootPart"
			and descendant.Transparency < 1
			and descendant.LocalTransparencyModifier < 1
			and (descendant.Position - middle).Magnitude < AFTERIMAGE_REACH
			and descendant.Parent
			and descendant.Parent:IsA("Model")
			and not WornArmor.isPart(descendant)
		then
			local ghost = effectPart(descendant.Size, descendant.CFrame, color, 0.55)
			local tween = TweenService:Create(ghost, TweenInfo.new(0.3), { Transparency = 1 })
			tween:Play()
			tween.Completed:Once(function()
				ghost:Destroy()
			end)
		end
	end
end

-- Camera shake, strength roughly 0-1. Stacks and decays quickly. The player
-- can turn it down (Menu -> Graphics).
function Fx.shake(strength: number)
	shakeStrength = math.min(shakeStrength + strength * Settings.get().cameraShake, 1.5)
end

RunService:BindToRenderStep(
	"SekaiCameraShake",
	Enum.RenderPriority.Camera.Value + 1,
	function(dt: number)
		if shakeStrength <= 0.001 then
			shakeStrength = 0
			return
		end
		local camera = Workspace.CurrentCamera
		if camera then
			local angle = math.rad(1.2) * shakeStrength
			camera.CFrame *= CFrame.Angles(
				random:NextNumber(-angle, angle),
				random:NextNumber(-angle, angle),
				random:NextNumber(-angle, angle) * 0.5
			)
		end
		shakeStrength = math.max(0, shakeStrength - dt * 4)
	end
)

return Fx
