--!strict
-- Stage: what the main menu shows behind its buttons: the village plaza
-- (Shared/MenuView) with your own avatar standing in it, holding the
-- selected character's weapon. Only you see it; there's no body on the
-- server while the menu is open.
--
--   Stage.show()          takes the camera; the avatar appears once it and
--                         the ground under it have loaded (Stage.isReady)
--   Stage.hold(weaponId)  puts that weapon in its hand (nil: nothing)
--   Stage.hide()          gives the camera back

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local ItemModels = require(ReplicatedStorage.Shared.Items.ItemModels)
local Weapons = require(ReplicatedStorage.Shared.Items.Weapons)
local MenuView = require(ReplicatedStorage.Shared.MenuView)
script.Parent.Parent:WaitForChild("Settings")
local Settings = require(script.Parent.Parent.Settings)

local player = Players.LocalPlayer

-- The camera drifts a little: studs each way, and seconds per round.
local SWAY = Vector3.new(0.5, 0.22, 0)
local SWAY_TIME = Vector3.new(17, 11, 1)
local BIND = "SekaiMenuCamera"

local TURN = math.rad(-14) -- the avatar's turn away from the camera
local GROUND_REACH = 24 -- studs below MenuView.STAND to look for the ground
local BREATHE_ID = "rbxassetid://507766388" -- Roblox's own idle
local PLAIN_SKIN = Color3.fromHex("#c99a78")
local PLAIN_CLOTHES = Color3.fromHex("#4a3f36")

local LIGHT_AT = Vector3.new(-2.5, 3.5, -6) -- up and to the side, in front of the avatar

-- Players who walk through the shot are hidden for you: within this many
-- studs of the point between the camera and the avatar.
local CLEAR_RADIUS = 13
local CLEAR_EVERY = 0.2

local Stage = {}

local shown = false
local avatar: Model? = nil -- kept for the next visit; `rig` is a copy
local rig: Model? = nil
local ready = false
local weaponId: string? = nil
local held: Model? = nil
local hidden: { [Model]: true } = {}
local nextClear = 0

-- The avatar -----------------------------------------------------------------

local function newRig(): Model?
	-- (Studio's test players look like whoever is signed in, so it isn't
	-- always their own id.)
	local lookId = if player.CharacterAppearanceId > 0
		then player.CharacterAppearanceId
		else player.UserId
	local ok, result = pcall(function(): Model
		local look = Players:GetHumanoidDescriptionFromUserIdAsync(lookId)
		return Players:CreateHumanoidModelFromDescriptionAsync(look, Enum.HumanoidRigType.R15)
	end)
	if not ok then
		-- Roblox couldn't say what they look like: someone plain.
		ok, result = pcall(function(): Model
			local plain = Instance.new("HumanoidDescription")
			for _, part in { "Head", "LeftArm", "RightArm" } do
				(plain :: any)[`{part}Color`] = PLAIN_SKIN
			end
			for _, part in { "Torso", "LeftLeg", "RightLeg" } do
				(plain :: any)[`{part}Color`] = PLAIN_CLOTHES
			end
			return Players:CreateHumanoidModelFromDescriptionAsync(plain, Enum.HumanoidRigType.R15)
		end)
	end
	return if ok then result else nil
end

local function playPose(model: Model)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid == nil then
		return
	end
	local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	animator.Parent = humanoid
	-- Breathing underneath, the sword pose over it (it only keys some
	-- joints).
	for id, priority in
		{
			[BREATHE_ID] = Enum.AnimationPriority.Core,
			[Config.LOCOMOTION_ANIMATIONS.SWORD_IDLE_ID] = Enum.AnimationPriority.Idle,
		}
	do
		local animation = Instance.new("Animation")
		animation.AnimationId = id
		local ok, track = pcall(function()
			return animator:LoadAnimation(animation)
		end)
		if ok then
			track.Priority = priority
			track.Looped = true
			track:Play(0)
		end
	end
end

-- The ground under MenuView.STAND, or nil while it hasn't streamed in.
local function groundY(): number?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
	local hit = Workspace:Raycast(MenuView.STAND, Vector3.new(0, -GROUND_REACH, 0), params)
	return if hit then hit.Position.Y else nil
end

local function drawWeapon()
	local old = held
	if old then
		old:Destroy()
		held = nil
	end
	local model = rig
	local weapon = if weaponId then Weapons.get(weaponId) else nil
	local hand = if model then model:FindFirstChild("RightHand") else nil
	if weapon == nil or hand == nil or not hand:IsA("BasePart") then
		return
	end
	-- Held the way the server's WeaponRig does it, so the sword pose moves
	-- it the same: an invisible grip part on the hand's Motor6D.
	local sword = ItemModels.weapon(weapon)
	local handle = sword.PrimaryPart
	if handle == nil then
		sword:Destroy()
		return
	end
	for _, part in sword:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = false
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Massless = true
		end
	end
	ItemModels.weldTogether(sword)
	local grip = Instance.new("Part")
	grip.Name = Weapons.GRIP_PART
	grip.Size = Vector3.new(1, 0.25, 0.25)
	grip.Transparency = 1
	grip.CanCollide = false
	grip.CanQuery = false
	grip.CanTouch = false
	grip.Massless = true
	local weld = Instance.new("Weld")
	weld.Part0 = grip
	weld.Part1 = handle
	weld.C0 = weapon.grip or Weapons.HOLD
	weld.Parent = handle
	local joint = Instance.new("Motor6D")
	joint.Name = Weapons.JOINT_NAME
	joint.Part0 = hand
	joint.Part1 = grip
	joint.Parent = grip
	grip.Parent = sword
	sword.Name = Weapons.MODEL_NAME
	sword.Parent = model
	held = sword
end

local function prepare(model: Model)
	model.Name = "MenuAvatar"
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.Anchored = true
		-- The sunset is behind it, so it gets a warm light of its own.
		local at = Instance.new("Attachment")
		at.Name = "MenuLight"
		at.Position = LIGHT_AT
		at.Parent = root
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 214, 170)
		light.Brightness = 0.55
		light.Range = 13
		light.Shadows = false
		light.Parent = at
	end
end

-- Stands `model` on the ground at MenuView.STAND, facing the camera.
local function stand(model: Model, y: number)
	local root = model:FindFirstChild("HumanoidRootPart")
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if root == nil or humanoid == nil or not root:IsA("BasePart") then
		return
	end
	local at =
		Vector3.new(MenuView.STAND.X, y + humanoid.HipHeight + root.Size.Y / 2, MenuView.STAND.Z)
	local camera = Vector3.new(MenuView.CAMERA.X, at.Y, MenuView.CAMERA.Z)
	model:PivotTo(CFrame.lookAt(at, camera) * CFrame.Angles(0, TURN, 0))
end

local function setUp()
	local source = avatar or newRig()
	if source == nil then
		ready = true -- the menu works without it
		return
	end
	if avatar == nil then
		prepare(source)
		avatar = source
	end
	local y = groundY()
	while shown and y == nil do
		task.wait(0.1)
		y = groundY()
	end
	if not shown or y == nil then
		return
	end
	local model = source:Clone()
	stand(model, y)
	model.Parent = Workspace
	rig = model
	playPose(model)
	drawWeapon()
	task.wait(0.3) -- the pose and the sword are in place by then
	ready = true
end

-- Other players --------------------------------------------------------------

local function setSeen(body: Model, seen: boolean)
	for _, d in body:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") then
			(d :: any).LocalTransparencyModifier = if seen then 0 else 1
		end
	end
end

local function clearView()
	local middle = MenuView.CAMERA:Lerp(MenuView.STAND, 0.5)
	for _, other in Players:GetPlayers() do
		local body = other.Character
		local root = if body then body:FindFirstChild("HumanoidRootPart") else nil
		if body and root and root:IsA("BasePart") then
			if (root.Position - middle).Magnitude < CLEAR_RADIUS then
				hidden[body] = true
				setSeen(body, false)
			elseif hidden[body] then
				hidden[body] = nil
				setSeen(body, true)
			end
		end
	end
end

-- The camera -----------------------------------------------------------------

local function onFrame()
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end
	local now = os.clock()
	local sway = Vector3.new(
		math.sin(now * math.pi * 2 / SWAY_TIME.X) * SWAY.X,
		math.sin(now * math.pi * 2 / SWAY_TIME.Y) * SWAY.Y,
		0
	)
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = MenuView.FIELD_OF_VIEW
	camera.CFrame = CFrame.lookAt(MenuView.CAMERA + sway, MenuView.LOOK_AT)
	if now >= nextClear then
		nextClear = now + CLEAR_EVERY
		clearView()
	end
end

function Stage.show()
	if shown then
		return
	end
	shown = true
	ready = false
	RunService:BindToRenderStep(BIND, Enum.RenderPriority.Camera.Value + 1, onFrame)
	task.spawn(setUp)
end

-- True once the avatar stands there (or can't be had).
function Stage.isReady(): boolean
	return ready
end

function Stage.hold(id: string?)
	if id == weaponId then
		return
	end
	weaponId = id
	drawWeapon()
end

function Stage.hide()
	if not shown then
		return
	end
	shown = false
	RunService:UnbindFromRenderStep(BIND)
	if rig then
		rig:Destroy()
		rig = nil
		held = nil
	end
	for body in hidden do
		setSeen(body, true)
	end
	table.clear(hidden)
	local camera = Workspace.CurrentCamera
	if camera then
		camera.FieldOfView = Settings.fieldOfView()
		camera.CameraType = Enum.CameraType.Custom
		local character = player.Character
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		if humanoid then
			camera.CameraSubject = humanoid
		end
	end
end

return Stage
