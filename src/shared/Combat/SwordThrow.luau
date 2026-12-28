--!strict
-- The Warrior's sword throw: an animation made in Moon Animator 2, used
-- exactly as uploaded. The animation itself flies the sword: at the
-- "SwordThrowStart" keyframe the sword leaves the hand, it travels about
-- 120 studs out, and at "SwordThrowHandEnd" it is back in the hand.
--
-- In Joseph's rig the flying sword is a part called "Sword" on an Easy Weld
-- "Animatable" joint from RightHand, so the weapon has a second invisible
-- grip part by that name (see WeaponRig). While the sword is in the air,
-- every client holds the weapon by that grip instead of the hand grip (see
-- Client/Combat/ThrowGrip), and the server follows the same path to find
-- hits (see Server/Systems/CombatService/ThrowPath).

local SwordThrow = {}

SwordThrow.ANIMATION_ID = "rbxassetid://78680682962712"

-- Keyframes in the animation (Moon saved them as keyframe names).
SwordThrow.RELEASE_EVENT = "SwordThrowStart" -- sword leaves the hand
SwordThrow.CATCH_EVENT = "SwordThrowHandEnd" -- sword is back in the hand

-- Times of those keyframes and the animation's length, used until the
-- animation has loaded.
SwordThrow.RELEASE_TIME = 0.5
SwordThrow.CATCH_TIME = 85 / 60
SwordThrow.LENGTH = 2

-- The sword is furthest out here. It hovers a moment, then from RETURN_TIME
-- it comes back faster and faster until CATCH_TIME. (The server warns if a
-- re-uploaded animation turns somewhere else.)
SwordThrow.TURN_TIME = 59 / 60
SwordThrow.RETURN_TIME = 66 / 60
local RETURN_POWER = 3 -- the animation's own way back, very nearly

-- While the button is held, the animation stops here: the end of the
-- wind-up, with the arm cocked back. Letting go plays the rest.
SwordThrow.AIM_TIME = 21 / 60

-- Damage only lands on enemies whose hitbox comes within this many studs of
-- the flying sword.
SwordThrow.HIT_RANGE = 2

-- While aiming you face where the camera looks, turned this many degrees
-- more to the left (the animation throws a little to the right of where
-- the character faces).
SwordThrow.AIM_TURN = 0

-- The flying grip part, the same name as the sword part in Joseph's rig.
SwordThrow.GRIP_PART = "Sword"
SwordThrow.JOINT_NAME = "ThrowGrip"
-- Weld that holds the weapon's Handle to the flying grip.
SwordThrow.WELD = "ThrowWeld"

-- Where the "Sword" part sits against the hand in the animation while the
-- sword is still held (the pose at SwordThrowStart). The weapon hangs off
-- the flying grip so that, in this pose, it's exactly where the hand grip
-- holds it, so switching grips can't be seen.
SwordThrow.HELD_POSE =
	CFrame.new(0, -0.0083, -1.6806, 0.0017, 0, 1, -1, -0.0049, 0.0017, 0.0049, -1, 0)

-- How much of its way back the sword has covered (0 to 1) `time` seconds
-- into the animation.
local function shareHome(time: number): number
	local span = SwordThrow.CATCH_TIME - SwordThrow.RETURN_TIME
	return math.clamp((time - SwordThrow.RETURN_TIME) / span, 0, 1) ^ RETURN_POWER
end

-- From TURN_TIME on, a dodge cuts the animation short and the sword finds its
-- own way back: to the hand wherever that is by now, still landing in it at
-- CATCH_TIME. Where the Handle is at `time`, if the dodge came at `leftAt`
-- with the Handle at `from`; `hand` is where it sits when it's held.
function SwordThrow.homeward(from: CFrame, leftAt: number, hand: CFrame, time: number): CFrame
	local covered = shareHome(leftAt)
	if covered >= 1 then
		return hand
	end
	return from:Lerp(hand, (shareHome(math.max(time, leftAt)) - covered) / (1 - covered))
end

return SwordThrow
