--!strict
-- Puts a tool (pickaxe, sickle, hammer...) in a character's right hand,
-- built on the server so everyone sees it.
--
-- Inside the character:
--   HeldTool (Model)   the tool's model (see ItemModels), every part welded
--                      to its first part, "Handle"
--     Handle
--       ToolGrip       Motor6D from RightHand to the Handle. Animations
--                      can move the tool through this joint.
--
-- Each tool kind sits in the hand its own way, fitted to its swing
-- animation (Shared/Items/ToolGrips); others are held like the sword, the
-- Handle's +Y (the head of the tool) out of the front of the fist.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ItemModels = require(ReplicatedStorage.Shared.Items.ItemModels)
local ItemTypes = require(ReplicatedStorage.Shared.Items.ItemTypes)
local ToolGrips = require(ReplicatedStorage.Shared.Items.ToolGrips)

local HeldTool = {}

HeldTool.MODEL_NAME = "HeldTool"
HeldTool.JOINT_NAME = "ToolGrip"

-- Where the hand grabs the Handle: this far down from its centre.
local GRIP_FROM_CENTRE = CFrame.new(0, -0.45, 0)

local function findHand(character: Model): BasePart?
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	return if hand and hand:IsA("BasePart") then hand else nil
end

function HeldTool.remove(character: Model)
	local model = character:FindFirstChild(HeldTool.MODEL_NAME)
	while model do
		model:Destroy()
		model = character:FindFirstChild(HeldTool.MODEL_NAME)
	end
end

-- True if the character holds this tool, still joined to its hand.
function HeldTool.isHeld(character: Model, itemId: string): boolean
	local model = character:FindFirstChild(HeldTool.MODEL_NAME)
	if model == nil or model:GetAttribute("ItemId") ~= itemId then
		return false
	end
	local joint = model:FindFirstChild(HeldTool.JOINT_NAME, true)
	return joint ~= nil and joint:IsA("Motor6D") and joint.Part0 == findHand(character)
end

-- Puts the tool in the character's hand, replacing any other. Returns
-- false if it has no hand or the tool has no model.
function HeldTool.attach(character: Model, def: ItemTypes.ItemDef): boolean
	local hand = findHand(character)
	if hand == nil then
		return false
	end
	HeldTool.remove(character)
	local model = ItemModels.build(def)
	local handle = if model then model.PrimaryPart else nil
	if model == nil or handle == nil then
		if model then
			model:Destroy()
		end
		return false
	end
	model.Name = HeldTool.MODEL_NAME
	ItemModels.weldTogether(model)

	local grip = ToolGrips.get(def.tool)
	local joint = Instance.new("Motor6D")
	joint.Name = HeldTool.JOINT_NAME
	joint.Part0 = hand
	joint.Part1 = handle
	joint.C0 = grip
	joint.C1 = GRIP_FROM_CENTRE
	joint.Parent = handle
	-- Start the model where the joint will hold it, so nothing jumps.
	local target = hand.CFrame * grip * GRIP_FROM_CENTRE:Inverse()
	model:PivotTo(target * handle.CFrame:ToObjectSpace(model:GetPivot()))
	model.Parent = character
	return true
end

return HeldTool
