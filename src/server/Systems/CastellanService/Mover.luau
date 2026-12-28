--!strict
-- Moves the Castellan. He floats, so nothing here uses a Humanoid's walking:
-- the server works out where he should be each step, and an AlignPosition
-- and AlignOrientation hold his (unanchored, server-owned) root there. That
-- way his motion goes over the network as physics and looks smooth.
--
-- Positions are points on the arena's floor; the root rides `rootHeight`
-- above them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Castellan = require(ReplicatedStorage.Shared.Combat.Castellan)

export type Mover = {
	position: () -> Vector3, -- where he is on the floor (right under him in a leap)
	facing: () -> Vector3,
	place: (at: Vector3, facing: Vector3) -> (), -- at once, no travel
	walkTo: (to: Vector3, speed: number) -> (),
	slideTo: (to: Vector3, startsIn: number, seconds: number) -> (),
	leapTo: (to: Vector3, startsIn: number, seconds: number, height: number) -> (),
	turnTo: (facing: Vector3, degreesPerSecond: number) -> (),
	stop: () -> (), -- stays here, and stops turning
	step: (dt: number) -> (), -- call once a Heartbeat
}

type Travel = {
	from: Vector3,
	to: Vector3,
	wait: number,
	elapsed: number,
	seconds: number,
	height: number,
}

local Mover = {}

local function smooth(alpha: number): number
	return alpha * alpha * (3 - 2 * alpha)
end

function Mover.new(root: BasePart, rootHeight: number, at: Vector3, startFacing: Vector3): Mover
	local position = at
	local facing = startFacing
	local lift = 0
	local walkGoal: Vector3? = nil
	local walkSpeed = 0
	local travel: Travel? = nil
	local turnGoal: Vector3? = nil
	local turnSpeed = 0

	local attachment = Instance.new("Attachment")
	attachment.Name = "MoverAttachment"
	attachment.Parent = root
	local alignPosition = Instance.new("AlignPosition")
	alignPosition.Mode = Enum.PositionAlignmentMode.OneAttachment
	alignPosition.Attachment0 = attachment
	alignPosition.ApplyAtCenterOfMass = true
	alignPosition.MaxForce = math.huge
	alignPosition.MaxVelocity = math.huge
	alignPosition.Responsiveness = 200
	local alignOrientation = Instance.new("AlignOrientation")
	alignOrientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
	alignOrientation.Attachment0 = attachment
	alignOrientation.MaxTorque = math.huge
	alignOrientation.MaxAngularVelocity = math.huge
	alignOrientation.Responsiveness = 200

	local function rootFrame(): CFrame
		local spot = position + Vector3.new(0, rootHeight + lift, 0)
		return CFrame.lookAt(spot, spot + facing)
	end

	local function apply()
		local frame = rootFrame()
		alignPosition.Position = frame.Position
		alignOrientation.CFrame = frame.Rotation
	end

	apply()
	alignPosition.Parent = root
	alignOrientation.Parent = root

	local mover = {}

	function mover.position(): Vector3
		return position
	end

	function mover.facing(): Vector3
		return facing
	end

	function mover.place(to: Vector3, newFacing: Vector3)
		position, facing, lift = to, newFacing, 0
		walkGoal, travel, turnGoal = nil, nil, nil
		root.CFrame = rootFrame()
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		apply()
	end

	function mover.walkTo(to: Vector3, speed: number)
		walkGoal, walkSpeed = to, speed
	end

	function mover.leapTo(to: Vector3, startsIn: number, seconds: number, height: number)
		walkGoal = nil
		travel = {
			from = position,
			to = to,
			wait = startsIn,
			elapsed = 0,
			seconds = math.max(seconds, 0.05),
			height = height,
		}
	end

	function mover.slideTo(to: Vector3, startsIn: number, seconds: number)
		mover.leapTo(to, startsIn, seconds, 0)
	end

	function mover.turnTo(newFacing: Vector3, degreesPerSecond: number)
		turnGoal, turnSpeed = newFacing, math.rad(degreesPerSecond)
	end

	function mover.stop()
		walkGoal, travel, turnGoal = nil, nil, nil
		lift = 0
		apply()
	end

	function mover.step(dt: number)
		local trip = travel
		if trip then
			trip.elapsed += dt
			local alpha = math.clamp((trip.elapsed - trip.wait) / trip.seconds, 0, 1)
			if trip.height > 0 then
				-- A leap: even across the ground, up slowly and down hard.
				position = trip.from:Lerp(trip.to, alpha)
				local arc = alpha ^ 1.35
				lift = 4 * trip.height * arc * (1 - arc)
			else
				position = trip.from:Lerp(trip.to, smooth(alpha))
			end
			if alpha >= 1 then
				position, lift, travel = trip.to, 0, nil
			end
		elseif walkGoal then
			local offset = Castellan.flat(walkGoal - position)
			local distance = offset.Magnitude
			local step = walkSpeed * dt
			if distance <= step then
				position = Vector3.new(walkGoal.X, position.Y, walkGoal.Z)
				walkGoal = nil
			else
				position += offset.Unit * step
			end
		end

		local goal = turnGoal
		if goal then
			local angle = math.acos(math.clamp(facing:Dot(goal), -1, 1))
			local step = turnSpeed * dt
			if angle <= step then
				facing, turnGoal = goal, nil
			else
				local side = if facing:Cross(goal).Y >= 0 then 1 else -1
				facing = (CFrame.Angles(0, side * step, 0) * facing).Unit
			end
		end
		apply()
	end

	return mover
end

return Mover
