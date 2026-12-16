--!strict
-- The Warrior's Ground Slam: Joseph's Moon Animator 2 animation, used
-- exactly as uploaded. The character crouches, jumps about 29 studs up
-- with a spin, flips head-down and slams straight down into the ground,
-- then flips forward onto its feet.
--
-- The animation carries the body about 9.4 studs forward (most of it on the
-- way up, the rest in the flip after the slam). Roblox doesn't move the
-- HumanoidRootPart with an animation, so on its own the body would snap
-- back to where it started when the animation ends. Client/Combat/RootMotion
-- moves the character forward along with the animation instead, on every
-- client, so it stays where it landed.
--
-- The moments below come from the animation's keyframes. It has no
-- markers, so if the animation is changed and re-uploaded with different
-- timing, update them here.

local GroundSlam = {}

GroundSlam.ANIMATION_ID = "rbxassetid://82730125546461"

-- Length of the animation (158 frames at 60 fps).
GroundSlam.LENGTH = 158 / 60

-- The feet leave the ground (end of the crouch).
GroundSlam.TAKEOFF_TIME = 18 / 60

-- The body hits the ground at the end of the dive: the hit lands here.
GroundSlam.IMPACT_TIME = 88 / 60

-- Damage reaches every enemy within this many studs (across the ground)
-- of where the character lands.
GroundSlam.RADIUS = 16

-- While in the air the camera rises with the character by this share of
-- its height, so the jump stays in view.
GroundSlam.CAMERA_FOLLOW = 0.85

return GroundSlam
