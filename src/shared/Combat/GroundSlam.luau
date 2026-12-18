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
-- Joseph marks two moments in the animation: "Jump" (the feet leave the
-- ground) and "Land" (the body hits the ground). The server lands the hit
-- on "Land" (CombatService/MoveTimings) and SlamFx times the takeoff and
-- landing effects from both, so moving those moments and re-uploading to
-- the same ID needs no code change (a new total length still needs LENGTH
-- below). TAKEOFF_TIME and IMPACT_TIME are only used if an event is missing
-- or the animation hasn't loaded yet.

local GroundSlam = {}

GroundSlam.ANIMATION_ID = "rbxassetid://82730125546461"

-- Length of the animation (158 frames at 60 fps).
GroundSlam.LENGTH = 158 / 60

-- The events Joseph marked in Moon Animator (saved as keyframe names).
GroundSlam.JUMP_EVENT = "Jump"
GroundSlam.LAND_EVENT = "Land"

-- Fallbacks: where those events sit in the animation as uploaded.
-- The feet leave the ground (end of the crouch).
GroundSlam.TAKEOFF_TIME = 19 / 60

-- The body hits the ground at the end of the dive: the hit lands here.
GroundSlam.IMPACT_TIME = 88 / 60

-- Damage reaches every enemy within this many studs (across the ground)
-- of where the character lands.
GroundSlam.RADIUS = 16

-- How far forward the animation carries the body (studs, a standard
-- body). The slam's lunge scales this to land on a mob (CombatController).
GroundSlam.TRAVEL = 9.4

-- While in the air the camera rises with the character by this share of
-- its height, so the jump stays in view.
GroundSlam.CAMERA_FOLLOW = 0.85

return GroundSlam
