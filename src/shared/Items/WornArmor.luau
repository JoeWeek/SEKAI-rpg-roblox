--!strict
-- WornArmor: puts the armour a character wears on their body, for everyone
-- to see. What each piece looks like is in WornLooks.
--
--   WornArmor.wear(character, worn)  shows exactly these pieces (slot ->
--                                    item id), changing only what differs
--
-- Inside the character, one model per slot:
--   WornHelmet (Model, attribute ItemId)
--     HeadPlate1, HeadPlate2...  each part is fixed to the body part it's
--                named after, so it moves with every animation. Never name one
--                exactly like a body part: Roblox's animations look for
--                those by name and complain about finding several.
--
-- They're fixed with RigidConstraints, like Roblox does with hats. Welds
-- would hold them too, but Roblox breaks every weld in a character that dies,
-- and the armour would drop through the floor. Each constraint runs from the
-- part to one attachment in the middle of the body part, which all the armour
-- on it shares.
--
-- A helmet hides the player's own hats and hair while it's on. The
-- character attribute WornArmor names what's showing, so anything drawing
-- the character (the Inventory) knows when to look again.
--
-- The server does this for characters in the world (Systems/ArmorService),
-- the main menu for the one it shows (Client/UI/MainMenu/Stage).

local Types = require(script.Parent.Parent.Types)
local ItemDefs = require(script.Parent.ItemDefs)
local ItemModels = require(script.Parent.ItemModels)
local WornLooks = require(script.Parent.WornLooks)

export type Worn = { [string]: string }

local WornArmor = {}

WornArmor.ATTRIBUTE = "WornArmor"

-- The slots that show, in the order they're put on.
WornArmor.SLOTS = { "Legs", "Boots", "Chest", "Helmet", "OffHand" }

local MODEL_PREFIX = "Worn"
local FIX = "WornFix"
local MIDDLE = "WornMiddle"
local COVERED_BY_HELMET: { [Enum.AccessoryType]: true } = {
	[Enum.AccessoryType.Hat] = true,
	[Enum.AccessoryType.Hair] = true,
}
-- On a hidden hat's parts: how see-through they were.
local UNCOVERED = "UncoveredTransparency"

local function lookOf(id: string?): WornLooks.WornLook?
	local def = if id then ItemDefs.get(id) else nil
	return if def then WornLooks.get(def) else nil
end

-- True for a part of a piece of armour that's being worn.
function WornArmor.isPart(part: BasePart): boolean
	return part:FindFirstChild(FIX) ~= nil
end

-- True if `model` is all of `look`, still fixed to the body the character
-- has right now (Roblox can swap body parts while a character loads).
local function isOn(model: Model, look: WornLooks.WornLook, character: Model): boolean
	local parts = model:GetChildren()
	if #parts ~= #look then
		return false
	end
	for _, part in parts do
		local fix = part:FindFirstChild(FIX)
		local middle = if fix and fix:IsA("RigidConstraint") then fix.Attachment0 else nil
		local body = if middle then middle.Parent else nil
		if body == nil or body.Parent ~= character then
			return false
		end
	end
	return true
end

local function middleOf(body: BasePart): Attachment
	local middle = body:FindFirstChild(MIDDLE)
	if middle and middle:IsA("Attachment") then
		return middle
	end
	local new = Instance.new("Attachment")
	new.Name = MIDDLE
	new.Parent = body
	return new
end

local function putOn(character: Model, slot: string, id: string, look: WornLooks.WornLook)
	local model = Instance.new("Model")
	model.Name = MODEL_PREFIX .. slot
	model:SetAttribute("ItemId", id)
	for index, spec in look do
		local body = character:FindFirstChild(spec.on)
		if body == nil or not body:IsA("BasePart") then
			continue
		end
		local part = ItemModels.part(spec)
		part.Name = `{spec.on}Plate{index}`
		part.CFrame = body.CFrame * spec.offset
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Massless = true
		part.CastShadow = false -- the body under it does
		local place = Instance.new("Attachment")
		place.CFrame = spec.offset:Inverse()
		place.Parent = part
		local fix = Instance.new("RigidConstraint")
		fix.Name = FIX
		fix.Attachment0 = middleOf(body)
		fix.Attachment1 = place
		fix.Parent = part
		part.Parent = model
	end
	model.Parent = character
end

local function coverHair(character: Model, covered: boolean)
	for _, accessory in character:GetChildren() do
		if not accessory:IsA("Accessory") or not COVERED_BY_HELMET[accessory.AccessoryType] then
			continue
		end
		for _, part in accessory:GetDescendants() do
			if not part:IsA("BasePart") then
				continue
			end
			local before = part:GetAttribute(UNCOVERED)
			if covered and before == nil then
				part:SetAttribute(UNCOVERED, part.Transparency)
				part.Transparency = 1
			elseif not covered and typeof(before) == "number" then
				part.Transparency = before
				part:SetAttribute(UNCOVERED, nil)
			end
		end
	end
end

function WornArmor.wear(character: Model, worn: Worn)
	local showing: { string } = {}
	local helmet = false
	for _, slot in WornArmor.SLOTS do
		local id = worn[slot]
		local look = lookOf(id)
		local model = character:FindFirstChild(MODEL_PREFIX .. slot)
		if look then
			table.insert(showing, id)
			helmet = helmet or slot == "Helmet"
			if
				model
				and model:IsA("Model")
				and model:GetAttribute("ItemId") == id
				and isOn(model, look, character)
			then
				continue
			end
		end
		if model then
			model:Destroy()
		end
		if look then
			putOn(character, slot, id, look)
		end
	end
	coverHair(character, helmet)
	character:SetAttribute(WornArmor.ATTRIBUTE, table.concat(showing, ","))
end

-- The pieces that show, out of everything a character has equipped.
function WornArmor.fromEquipped(equipped: { [string]: Types.ItemStack }): Worn
	local worn: Worn = {}
	for _, slot in WornArmor.SLOTS do
		local stack = equipped[slot]
		if stack then
			worn[slot] = stack.id
		end
	end
	return worn
end

return WornArmor
