--!strict
-- Where each kind of tool sits in the right hand (Server/Systems/
-- InventoryService/HeldTool). Joseph animated the mining, tree-cutting
-- and harvesting swings without a tool in the hand, so these were fitted
-- to his animations: the handle runs through the fist, and at the "hit"
-- frame the striking end (pick point, axe edge, sickle blade) meets the
-- ore, the trunk or the crop.
--
-- Each grip is the ToolGrip joint's C0: from the RightHand to the point on
-- the Handle the hand holds (HeldTool's GRIP_FROM_CENTRE, a little below
-- the Handle's centre). The Handle's +Y points to the tool's head.

local Weapons = require(script.Parent.Weapons)

local ToolGrips = {}

-- Tools without their own grip: held like the sword (Weapons.HOLD), head
-- pointing out of the front of the fist.
ToolGrips.DEFAULT = Weapons.HOLD

local function grip(x: number, y: number, z: number, rx: number, ry: number, rz: number): CFrame
	return CFrame.new(x, y, z) * CFrame.fromOrientation(math.rad(rx), math.rad(ry), math.rad(rz))
end

local GRIPS: { [string]: CFrame } = {
	-- Mining, two hands: the handle passes between both fists, pointing
	-- straight ahead and 30 degrees down at the hit, the lower point
	-- reaching the ground 3 studs ahead. Standing, it hangs low by the
	-- right foot.
	Pickaxe = grip(-0.105, -0.173, -0.072, -47.7, 66.5, -177.8),
	-- Cutting trees, two hands (right hand up the handle, left by the
	-- knob): at the hit the edge leads the right-to-left swing at waist to
	-- chest height, about 4 studs ahead.
	Axe = grip(-0.253, 0.278, 0.871, 4.7, 72.4, -107.1),
	-- Harvesting, right hand only: the blade lies flat and its hook wraps
	-- the stalks the left hand holds, at the top of the wheat. Standing,
	-- it points back along the arm.
	Sickle = grip(0.059, 0, -0.138, -36.3, -113.0, -90.0),
}
table.freeze(GRIPS)

-- The grip for a tool kind ("Pickaxe", "Axe"... the item's `tool`).
function ToolGrips.get(tool: string?): CFrame
	return if tool then GRIPS[tool] or ToolGrips.DEFAULT else ToolGrips.DEFAULT
end

return ToolGrips
