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

return SwordThrow
