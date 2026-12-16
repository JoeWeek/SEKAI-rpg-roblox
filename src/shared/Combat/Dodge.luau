--!strict
-- Which of Joseph's four dodge animations plays, and which way the
-- character turns for it, from the direction the player is moving in.
--
-- Directions count from the camera, like the movement keys:
--   W          Front dodge, facing where you dodge
--   A / D      Left / Right dodge: a side-step, facing the camera's way
--   S          Back roll, facing the camera's way (you roll backwards)
--   diagonals  always a roll: forward diagonals (W+A, W+D) play the Front
--              dodge turned to face the diagonal, backward ones (S+A,
--              S+D) the Back roll with your back to the diagonal
--   no keys    Back roll away from where the character faces (no turn)
-- A thumbstick counts as straight within STRAIGHT_ANGLE degrees of one of
-- the four; anything between is a diagonal.

export type Kind = "Front" | "Back" | "Left" | "Right"

export type Plan = {
	kind: Kind,
	direction: Vector3, -- flat unit vector the dash goes
	facing: Vector3, -- flat unit vector the character looks during it
}

local UP = Vector3.yAxis
local MIN_INPUT = 0.1

local Dodge = {}

-- Joseph's Moon Animator 2 animations (uploaded Dec 16).
local ANIMATIONS: { [Kind]: string } = {
	Front = "rbxassetid://125625638850362",
	Back = "rbxassetid://110412364047011",
	Left = "rbxassetid://91318890511540",
	Right = "rbxassetid://117724948733510",
}
table.freeze(ANIMATIONS)
Dodge.ANIMATIONS = ANIMATIONS

local KINDS: { Kind } = { "Front", "Back", "Left", "Right" }
table.freeze(KINDS)
Dodge.KINDS = KINDS

Dodge.STRAIGHT_ANGLE = 22.5

local function flatUnit(v: Vector3): Vector3?
	local flat = Vector3.new(v.X, 0, v.Z)
	if flat.Magnitude < 1e-3 then
		return nil
	end
	return flat.Unit
end

-- `moveDirection`: Humanoid.MoveDirection (world space, already turned to
-- the camera). `cameraLook`, `characterLook`: their LookVectors.
function Dodge.plan(moveDirection: Vector3, cameraLook: Vector3, characterLook: Vector3): Plan
	local look = flatUnit(characterLook) or -Vector3.zAxis
	local input = Vector3.new(moveDirection.X, 0, moveDirection.Z)
	if input.Magnitude < MIN_INPUT then
		return { kind = "Back", direction = -look, facing = look }
	end
	local direction = input.Unit
	local forward = flatUnit(cameraLook) or look
	local right = forward:Cross(UP)

	-- 0 = straight ahead (W), 90 = right (D), -90 = left (A), 180 = back (S).
	local angle = math.deg(math.atan2(direction:Dot(right), direction:Dot(forward)))
	local side = math.abs(angle)
	local straight = Dodge.STRAIGHT_ANGLE

	if side <= straight then
		return { kind = "Front", direction = direction, facing = direction }
	elseif side >= 180 - straight then
		return { kind = "Back", direction = direction, facing = -direction }
	elseif math.abs(side - 90) <= straight then
		if angle > 0 then
			-- the character's right is `direction`
			return { kind = "Right", direction = direction, facing = UP:Cross(direction) }
		end
		return { kind = "Left", direction = direction, facing = direction:Cross(UP) }
	elseif direction:Dot(forward) > 0 then
		return { kind = "Front", direction = direction, facing = direction }
	end
	return { kind = "Back", direction = direction, facing = -direction }
end

-- The dash's speed, as a share of full speed, `alpha` (0..1) of the way
-- through it: full speed for the first half (the leap, or the roll going
-- over), then easing to a stop as the animation lands. Covers 2/3 of what
-- full speed all the way would.
function Dodge.speedAt(alpha: number): number
	if alpha < 0.5 then
		return 1
	end
	local rest = 1 - math.clamp((alpha - 0.5) / 0.5, 0, 1)
	return rest * rest
end

return Dodge
