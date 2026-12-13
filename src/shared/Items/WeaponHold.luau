--!strict
-- Whether a character's weapon is drawn (in the right hand) or put away (in
-- the sheath on the left hip), and moving it between the two.
--
-- The server has the final say: the character attribute "WeaponDrawn"
-- (missing = put away, so every new character starts sheathed). Your own
-- client moves your sword itself on the exact animation frame, so it lands
-- in the hand on time, and the server then does the same for everyone.
--
-- Moving it just switches which weld holds the weapon's Handle: HandWeld
-- (to the grip part in the hand) or SheathWeld (to the LowerTorso).

local SwordThrow = require(script.Parent.Parent.Combat.SwordThrow)
local Weapons = require(script.Parent.Weapons)

local WeaponHold = {}

WeaponHold.ATTRIBUTE = "WeaponDrawn"

-- What the server says (no client guesses).
function WeaponHold.isDrawn(character: Model): boolean
	return character:GetAttribute(WeaponHold.ATTRIBUTE) == true
end

local function findWeld(character: Model, name: string): Weld?
	local model = character:FindFirstChild(Weapons.MODEL_NAME)
	local handle = if model then model:FindFirstChild(Weapons.ROOT_PART) else nil
	local weld = if handle then handle:FindFirstChild(name) else nil
	return if weld and weld:IsA("Weld") then weld else nil
end

-- Puts the weapon in the hand (true) or the sheath (false). Doesn't change
-- the attribute. A character with no sheath (no LowerTorso) always holds it.
function WeaponHold.place(character: Model, drawn: boolean)
	local hand = findWeld(character, Weapons.HAND_WELD)
	local sheath = findWeld(character, Weapons.SHEATH_WELD)
	if hand == nil then
		return
	end
	-- Not in the air any more either (see SwordThrow).
	local thrown = findWeld(character, SwordThrow.WELD)
	if thrown then
		thrown.Enabled = false
	end
	if sheath == nil then
		hand.Enabled = true
		return
	end
	-- Switch one off before the other on, so they never pull against each other.
	if drawn then
		sheath.Enabled = false
		hand.Enabled = true
	else
		hand.Enabled = false
		sheath.Enabled = true
	end
end

return WeaponHold
