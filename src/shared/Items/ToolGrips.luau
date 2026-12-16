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

local GRIPS: { [string]: CFrame } = {
	Pickaxe = Weapons.HOLD,
	Axe = Weapons.HOLD,
	Sickle = Weapons.HOLD,
}
table.freeze(GRIPS)

-- The grip for a tool kind ("Pickaxe", "Axe"... the item's `tool`).
function ToolGrips.get(tool: string?): CFrame
	return if tool then GRIPS[tool] or ToolGrips.DEFAULT else ToolGrips.DEFAULT
end

return ToolGrips
