--!strict
-- Dropped items: they land on the ground in front of the player as their
-- 3D model, with a soft glow in their rarity colour and a "Pick up" prompt
-- (the interact key, G unless the player changed it; Config.INTERACT).
--
-- For the first Config.ITEMS.DROP_PRIVATE_TIME seconds only the player who
-- dropped it can pick it up (other players don't even see it; see
-- Client/Controllers/InventoryController). After that anyone can, and it
-- disappears after Config.ITEMS.DROP_LIFETIME seconds.
--
-- A character's drops are never for the same player's other characters
-- (nothing is shared between them).
--
-- Drops aren't saved: they're gone when the server closes.
--
-- Workspace
--   ItemDrops (Folder)
--     <item id> (Model)   attributes ItemId, Count, OwnerId, PublicAt
--                         (Workspace:GetServerTimeNow() when it opens to all)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local Enhance = require(ReplicatedStorage.Shared.Items.Enhance)
local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)
local ItemModels = require(ReplicatedStorage.Shared.Items.ItemModels)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local PlayerDataService = require(script.Parent.Parent.PlayerDataService)

type Stack = Types.ItemStack

-- Called when someone triggers a drop's prompt. Returns how many of the
-- stack went into their bag.
export type PickUp = (player: Player, stack: Stack) -> number

type Drop = {
	model: Model,
	prompt: ProximityPrompt,
	stack: Stack,
	ownerId: number,
	characterId: string?, -- the owner's character it came from
	publicAt: number,
	gone: boolean,
}

local RARITY_COLORS: { [string]: Color3 } = {
	Common = Color3.fromRGB(230, 222, 210),
	Uncommon = Color3.fromRGB(74, 222, 128),
	Rare = Color3.fromRGB(96, 165, 250),
	Epic = Color3.fromRGB(192, 132, 252),
	Legendary = Color3.fromRGB(245, 158, 11),
}
local MAX_SIZE = 2.2 -- studs; bigger models are scaled down to this
local FOLDER_NAME = "ItemDrops"

local WorldDrops = {}

local folder: Folder? = nil
local drops: { [Model]: Drop } = {}
local pickUp: PickUp? = nil

local function getFolder(): Folder
	local existing = folder
	if existing and existing.Parent == Workspace then
		return existing
	end
	local made = Workspace:FindFirstChild(FOLDER_NAME)
	if made == nil or not made:IsA("Folder") then
		made = Instance.new("Folder")
		made.Name = FOLDER_NAME
		made.Parent = Workspace
	end
	folder = made :: Folder
	return made :: Folder
end

local function label(def: ItemDefs.ItemDef?, stack: Stack): string
	local name = if def then Enhance.name(def, stack.plus) else stack.id
	return if stack.n > 1 then `{name} x{stack.n}` else name
end

local function remove(drop: Drop)
	if drop.gone then
		return
	end
	drop.gone = true
	drops[drop.model] = nil
	drop.model:Destroy()
end

-- A plain sack for items with no look.
local function sack(): Model
	local model = Instance.new("Model")
	local body = Instance.new("Part")
	body.Name = ItemModels.ROOT_PART
	body.Shape = Enum.PartType.Ball
	body.Size = Vector3.one * 1.1
	body.Color = Color3.fromRGB(150, 118, 80)
	body.Material = Enum.Material.Fabric
	body.Parent = model
	local tie = Instance.new("Part")
	tie.Size = Vector3.new(0.4, 0.3, 0.4)
	tie.CFrame = CFrame.new(0, 0.6, 0)
	tie.Color = Color3.fromRGB(90, 66, 44)
	tie.Material = Enum.Material.Fabric
	tie.Parent = model
	model.PrimaryPart = body
	return model
end

-- Where the item lands: in front of `origin`, on whatever is below it.
local function groundBelow(origin: Vector3, ignore: { Instance }): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = false
	local hit = Workspace:Raycast(origin + Vector3.new(0, 3, 0), Vector3.new(0, -40, 0), params)
	return if hit then hit.Position else origin - Vector3.new(0, 3, 0)
end

local function characterIdOf(player: Player): string?
	local character = PlayerDataService.getActiveCharacter(player)
	return if character then character.id else nil
end

local function onTriggered(drop: Drop, player: Player)
	if drop.gone or pickUp == nil then
		return
	end
	if player.UserId ~= drop.ownerId and Workspace:GetServerTimeNow() < drop.publicAt then
		return
	end
	if player.UserId == drop.ownerId and characterIdOf(player) ~= drop.characterId then
		Remotes.get("Notice"):FireClient(player, "That belongs to another of your characters.")
		return
	end
	-- The prompt's own range is checked on the client only.
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	local pivot = drop.model:GetPivot().Position
	if
		root == nil
		or not root:IsA("BasePart")
		or (root.Position - pivot).Magnitude > Config.ITEMS.DROP_PICKUP_DISTANCE + 4
	then
		return
	end
	local taken = (pickUp :: PickUp)(player, table.clone(drop.stack))
	if taken <= 0 then
		return
	end
	drop.stack.n -= taken
	if drop.stack.n <= 0 then
		remove(drop)
		return
	end
	drop.model:SetAttribute("Count", drop.stack.n)
	drop.prompt.ObjectText = label(ItemDefs.get(drop.stack.id), drop.stack)
end

-- Sets who can pick drops up and how (InventoryService does).
function WorldDrops.init(callback: PickUp)
	pickUp = callback
end

-- Drops `stack` for `owner` on the ground around `near`. `ignore` is looked
-- through when finding the ground.
local function place(owner: Player, stack: Stack, near: Vector3, ignore: { Instance })
	local def = ItemDefs.get(stack.id)
	local model = (if def then ItemModels.build(def) else nil) or sack()
	model.Name = stack.id
	ItemModels.weldTogether(model)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
		end
	end

	-- Big things (swords) shrink and lie flat; small things stand up.
	local _, size = model:GetBoundingBox()
	local longest = math.max(size.X, size.Y, size.Z)
	if longest > MAX_SIZE then
		model:ScaleTo(MAX_SIZE / longest)
	end
	local lieFlat = def ~= nil and def.weapon ~= nil
	local spread = Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 1.6
	table.insert(ignore, getFolder())
	local ground = groundBelow(near + spread, ignore)
	local turn = CFrame.Angles(0, math.random() * math.pi * 2, 0)
	if lieFlat then
		turn *= CFrame.Angles(0, 0, math.rad(90))
	end
	model:PivotTo(CFrame.new(ground) * turn)
	local box, boxSize = model:GetBoundingBox()
	local lift = ground.Y - (box.Position.Y - boxSize.Y / 2) + 0.08
	model:PivotTo(model:GetPivot() + Vector3.new(0, lift, 0))

	local main = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true) :: BasePart
	local rarity = if def then def.rarity else "Common"
	local glow = Instance.new("PointLight")
	glow.Name = "Glow"
	glow.Color = RARITY_COLORS[rarity] or RARITY_COLORS.Common
	glow.Brightness = if rarity == "Common" then 0.4 else 1
	glow.Range = 6
	glow.Shadows = false
	glow.Parent = main

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "PickUp"
	prompt.ActionText = "Pick up"
	prompt.ObjectText = label(def, stack)
	prompt.KeyboardKeyCode = Config.INTERACT.KEY
	prompt:AddTag(Config.INTERACT.TAG)
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = Config.ITEMS.DROP_PICKUP_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Parent = main

	local now = Workspace:GetServerTimeNow()
	local dropped: Drop = {
		model = model,
		prompt = prompt,
		stack = table.clone(stack),
		ownerId = owner.UserId,
		characterId = characterIdOf(owner),
		publicAt = now + Config.ITEMS.DROP_PRIVATE_TIME,
		gone = false,
	}
	model:SetAttribute("ItemId", stack.id)
	model:SetAttribute("Count", stack.n)
	model:SetAttribute("OwnerId", owner.UserId)
	model:SetAttribute("PublicAt", dropped.publicAt)
	model:SetAttribute("Rarity", rarity)
	prompt.Triggered:Connect(function(player)
		onTriggered(dropped, player)
	end)
	drops[model] = dropped
	model.Parent = getFolder()

	task.delay(Config.ITEMS.DROP_LIFETIME, remove, dropped)
end

-- Drops `stack` in front of `character` for `owner`. Returns false if the
-- character isn't standing anywhere.
function WorldDrops.spawn(owner: Player, stack: Stack, character: Model): boolean
	local root = character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return false
	end
	place(owner, stack, (root.CFrame * CFrame.new(0, 0, -2.5)).Position, { character })
	return true
end

-- Drops `stack` for `owner` at `at`, a point on the ground (what a mob
-- leaves behind). Players and mobs standing there don't get in the way.
function WorldDrops.spawnAt(owner: Player, stack: Stack, at: Vector3)
	local ignore: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	local mobs = Workspace:FindFirstChild("Mobs")
	if mobs then
		table.insert(ignore, mobs)
	end
	place(owner, stack, at + Vector3.new(0, 1, 0), ignore)
end

-- Removes every drop (dev command /cleardrops).
function WorldDrops.clear(): number
	local count = 0
	for _, drop in table.clone(drops) do
		remove(drop)
		count += 1
	end
	return count
end

Players.PlayerRemoving:Connect(function(player)
	-- Their private drops open to everyone straight away.
	for _, drop in drops do
		if drop.ownerId == player.UserId and not drop.gone then
			drop.publicAt = Workspace:GetServerTimeNow()
			drop.model:SetAttribute("PublicAt", drop.publicAt)
		end
	end
end)

return WorldDrops
