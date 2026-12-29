--!strict
-- AvatarLook: gives every player the same body. Whatever their own avatar
-- is built from (a bundle, the body type and size sliders, a head that isn't
-- there), in SEKAI they stand in Roblox's standard blocky R15 body at its
-- normal size: the body the NPCs have and the animations and worn armour
-- (Items/WornArmor) were made on.
--
-- What stays theirs: skin colours, face, hair, hats, glasses, shirt and
-- pants. What's left off is anything that changes the body's outline or
-- would stick out through armour: things on the back, shoulders, neck,
-- front and waist, and 3D clothes. A giant hat is shrunk to a normal size.
--
--   AvatarLook.idOf(player)          whose avatar a player looks like
--   AvatarLook.describeAsync(userId) that avatar on the standard body, or
--                                    nil if Roblox couldn't say (yields)
--   AvatarLook.plain()               someone plain, for when it couldn't
--   AvatarLook.isStandard(model)     whether a character has that body
--
-- Used by SpawnService for everyone's character, and by the main menu's
-- stage (Client/UI/MainMenu/Stage).

local Players = game:GetService("Players")

local AvatarLook = {}

-- The standard body: no body type, normal size.
local SCALES = {
	BodyTypeScale = 0,
	ProportionScale = 0,
	HeightScale = 1,
	WidthScale = 1,
	DepthScale = 1,
	HeadScale = 1,
}
local LIMBS = { "Torso", "LeftArm", "RightArm", "LeftLeg", "RightLeg" }

-- Everyone's face goes on the standard head. Faces that come with a head of
-- their own that can't be reshaped keep it if it's about the standard size;
-- otherwise the player gets the standard head and its smile.
local HEAD_SHAPE = "Default"
local HEAD_SIZE = Vector3.new(1.2, 1.2, 1.2)
local HEAD_SLACK = 0.12 -- studs either way, on each axis

-- Accessories that stay on.
local KEPT: { [Enum.AccessoryType]: true } = {
	[Enum.AccessoryType.Hat] = true,
	[Enum.AccessoryType.Hair] = true,
	[Enum.AccessoryType.Face] = true,
	[Enum.AccessoryType.Eyebrow] = true,
	[Enum.AccessoryType.Eyelash] = true,
}
-- How far they may reach past the body before they're shrunk to fit, in % of
-- its 4 x 5.2 x 1.2 studs, on each side.
local ACCESSORY_BOUNDS = Vector3.new(0, 25, 130)

local PLAIN_SKIN = Color3.fromHex("#c99a78")
local PLAIN_CLOTHES = Color3.fromHex("#4a3f36")

-- Sizes any description leaves this module with.
local function standardise(look: HumanoidDescription)
	for name, value in SCALES do
		(look :: any)[name] = value
	end
	for _, name in LIMBS do
		(look :: any)[name] = 0
	end
end

-- Roblox's own avatar rules, for what a description can't say: always R15,
-- and nothing giant on the head.
local function addRules(look: HumanoidDescription)
	local rules = Instance.new("AvatarRules")
	local body = Instance.new("AvatarBodyRules")
	body.AvatarType = Enum.GameAvatarType.R15
	body.Parent = rules
	local accessories = Instance.new("AvatarAccessoryRules")
	accessories.AccessoryMode = Enum.AvatarSettingsAccessoryMode.CustomLimit
	accessories.LimitMethod = Enum.AvatarSettingsAccessoryLimitMethod.Scale
	accessories.LimitBounds = ACCESSORY_BOUNDS
	accessories.Parent = rules
	rules.Parent = look
	look.UseAvatarSettings = true
end

local function headPart(look: HumanoidDescription): BodyPartDescription?
	for _, child in look:GetChildren() do
		if child:IsA("BodyPartDescription") and child.BodyPart == Enum.BodyPart.Head then
			return child
		end
	end
	return nil
end

local function isStandardHead(head: Instance?): boolean
	if head == nil or not head:IsA("BasePart") then
		return false
	end
	local off = head.Size - HEAD_SIZE
	return math.max(math.abs(off.X), math.abs(off.Y), math.abs(off.Z)) <= HEAD_SLACK
end

-- Puts the face on the standard head. Which heads can't be reshaped only
-- shows once one is built, so this builds one and measures it.
local function fixHead(look: HumanoidDescription)
	local head = headPart(look)
	if head == nil or head.AssetId == 0 then
		look.Head = 0
		return
	end
	head.HeadShape = HEAD_SHAPE
	local bare = Instance.new("HumanoidDescription")
	standardise(bare)
	local copy = head:Clone()
	local own = headPart(bare)
	if own then
		own:Destroy()
	end
	copy.Parent = bare
	local ok, model = pcall(function(): Model
		return Players:CreateHumanoidModelFromDescriptionAsync(bare, Enum.HumanoidRigType.R15)
	end)
	bare:Destroy()
	local fits = ok and isStandardHead(model:FindFirstChild("Head"))
	if ok then
		model:Destroy()
	end
	if not fits then
		head.HeadShape = ""
		look.Head = 0
	end
end

-- (Studio's test players look like whoever is signed in, so it isn't always
-- their own id.)
function AvatarLook.idOf(player: Player): number
	return if player.CharacterAppearanceId > 0 then player.CharacterAppearanceId else player.UserId
end

function AvatarLook.describeAsync(userId: number): HumanoidDescription?
	local ok, result = pcall(function(): HumanoidDescription
		local look = Players:GetHumanoidDescriptionFromUserIdAsync(userId)
		standardise(look)
		local kept = {}
		for _, accessory in look:GetAccessories(true) do
			if KEPT[accessory.AccessoryType] then
				table.insert(kept, accessory)
			end
		end
		look:SetAccessories(kept, true)
		fixHead(look)
		addRules(look)
		return look
	end)
	return if ok then result else nil
end

function AvatarLook.plain(): HumanoidDescription
	local look = Instance.new("HumanoidDescription")
	standardise(look)
	for _, part in { "Head", "LeftArm", "RightArm" } do
		(look :: any)[`{part}Color`] = PLAIN_SKIN
	end
	for _, part in { "Torso", "LeftLeg", "RightLeg" } do
		(look :: any)[`{part}Color`] = PLAIN_CLOTHES
	end
	addRules(look)
	return look
end

-- The standard body's parts, to check a character against (and what
-- Items/WornArmor is fitted to).
local PART_SIZES: { [string]: Vector3 } = {
	UpperTorso = Vector3.new(2, 1.6, 1),
	LowerTorso = Vector3.new(2, 0.4, 1),
	LeftUpperArm = Vector3.new(1, 1.169, 1),
	RightUpperArm = Vector3.new(1, 1.169, 1),
	LeftLowerArm = Vector3.new(1, 1.052, 1),
	RightLowerArm = Vector3.new(1, 1.052, 1),
	LeftHand = Vector3.new(1, 0.3, 1),
	RightHand = Vector3.new(1, 0.3, 1),
	LeftUpperLeg = Vector3.new(1, 1.217, 1),
	RightUpperLeg = Vector3.new(1, 1.217, 1),
	LeftLowerLeg = Vector3.new(1, 1.193, 1),
	RightLowerLeg = Vector3.new(1, 1.193, 1),
	LeftFoot = Vector3.new(1, 0.3, 1),
	RightFoot = Vector3.new(1, 0.3, 1),
}
table.freeze(PART_SIZES)
AvatarLook.PART_SIZES = PART_SIZES

-- Used by the tests and the /body chat command.
function AvatarLook.isStandard(model: Model): boolean
	for name, size in PART_SIZES do
		local part = model:FindFirstChild(name)
		if part == nil or not part:IsA("BasePart") or not part.Size:FuzzyEq(size, 0.02) then
			return false
		end
	end
	return isStandardHead(model:FindFirstChild("Head"))
end

return AvatarLook
