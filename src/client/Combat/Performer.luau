--!strict
-- Performer: brings a big jointed creature (Motor6Ds) to life with motions
-- written in code. RigPoser is its simple brother, for the castle ghosts;
-- this one is for a boss, whose body everyone looks at.
--
-- A motion is a list of key poses. What makes it move like something alive
-- is added here, for every motion alike:
--   arcs           joints pass through a key without stopping, on a curve,
--                  unless the key says how it's reached (Ease)
--   overlap        each joint runs a little behind or ahead of the others
--                  (`lag`): hips first, then shoulders, elbows, the weapon
--   follow-through cloth, mist and chains aren't posed at all: they hang,
--                  drag through the air and swing on after he has stopped
--   momentum       going from one motion into the next keeps the speed every
--                  joint had, so nothing snaps or starts over
--   reach          hands go where they're told, and the arms follow: a pose
--                  says where a hand is and which way its weapon points
--   weight         he gathers speed and brakes, and turns with his head
--                  first, even though the server moves him at an even pace
--   stretch        "Stretch" in a pose draws him out long (1) or presses him
--                  together (-1)
--   life           what he does all the time: breathing, hanging in the air
--
-- Each client poses the model for itself, timed by the server's clock, so
-- everyone sees a swing land when it does.

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

-- Degrees: pitch (raises a hanging arm forward, tips a body back), yaw
-- (turns to its left), roll (lifts the right arm out to the side, tips a
-- body to its left). Then studs: x right, y up, z back. Trailing zeros can be
-- left off.
export type Turn = { number }
-- A pose turns joints by name. Besides those it can say:
--   Stretch            { how far drawn out }, see above
--   each arm's hand    { x, y, z, elbow }: where it holds on, in studs, seen
--                      from the floor under him (x to his right, y up, -z
--                      ahead of him), and degrees his elbow is turned out
--   each arm's aim     { pitch, yaw, roll }: which way what he holds points
--                      (0: ahead of him and level; pitch up, yaw to his
--                      left), and its twist
export type Pose = { [string]: Turn }

-- How a key is reached from the one before:
--   Arc     on a smooth curve through the keys around it (the default)
--   Hit     slowly, then all at once, and stops dead: a blow landing
--   Settle  at once, then slower and slower: the swing after the blow
--   Over    like Settle, but goes too far first and comes back
--   Ease    from rest to rest
--   Even    at one speed
export type Ease = "Arc" | "Hit" | "Settle" | "Over" | "Ease" | "Even"

export type Key = {
	at: number, -- seconds into the motion
	pose: Pose, -- joints it leaves out are at rest (0)
	ease: Ease?,
}

export type Motion = {
	keys: { Key },
	loop: boolean?, -- its last key is its first again
	hold: boolean?, -- stays in the last key until another motion plays
	lag: { [string]: number }?, -- seconds behind (or ahead of) the keys
	life: number?, -- how much of `life` shows meanwhile, 0 to 1 (0.3)
	look: number?, -- how much his head follows who he's after, 0 to 1 (0.7)
	grips: { [string]: boolean }?, -- hanging things (Hang) held in a pose here
	-- Hands (and aims) that stay put on the floor while he moves: a planted
	-- blade, a ledge he pulls himself up by. Others move with his chest.
	planted: { [string]: boolean }?,
}

-- An arm that reaches: its joints from the shoulder down, and what a pose
-- calls its hand and what it holds (nil: that joint is posed by itself).
export type Arm = {
	shoulder: string,
	elbow: string,
	grip: string,
	hand: string,
	aim: string?,
	side: number, -- 1 right, -1 left
}

-- Something that hangs from him.
export type Hang = {
	joint: string,
	length: number, -- studs, from the joint to where it catches the air
	pull: number, -- how hard it wants to hang straight down
	drag: number, -- how much the air holds it back
	heft: number, -- how much it's thrown about when he speeds up or stops
	quick: number, -- how fast it swings (radians a second)
	damp: number, -- 1 stops without swinging back, 0 never stops
	trail: number?, -- drifts back by itself this hard (cloth on his back)
	sway: number?, -- degrees it stirs by itself
	pitch: { number }, -- how far it can go, degrees: { back, forward }
	roll: number, -- and to the sides
}

-- How he moves right now, for `life`.
export type Going = {
	now: number,
	forward: number, -- studs a second, as shown
	side: number, -- to his right
	up: number,
	speedingUp: number, -- studs a second, a second, forward
	turning: number, -- degrees a second to his left
}

export type Spec = {
	stance: Pose, -- how he stands between motions
	life: (going: Going) -> Pose, -- added on top, all the time
	hangs: { Hang }, -- from the body outwards
	head: string, -- the joint that looks
	arms: { Arm },
	height: number, -- of his root above the floor
	stretch: Pose, -- studs each joint moves at Stretch 1
}

export type Performer = {
	play: (motion: Motion, startedAt: number, speed: number) -> (), -- os.clock time
	stop: () -> (),
	-- Leaves the joints to the model's Animator while it's playing something.
	release: () -> (),
	-- Knocks him: a jolt that swings out. `from` is where it came from.
	flinch: (from: Vector3, strength: number) -> (),
	-- Who he looks at (nil: straight ahead).
	watch: (target: (() -> Vector3?)?) -> (),
	-- Where a joint's part is, as posed this frame.
	frame: (partName: string) -> CFrame?,
	destroy: () -> (),
}

local VALUES = 6
local STRETCH = "Stretch"
local ROOT = "RootJoint"
local RELEASE_WAIT = 0.6 -- seconds to wait for a released model's animation
local BLEND_SPEED = 15 -- how quickly one motion gives way to the next
local LIFE = 0.3
local LOOK = 0.7
local STEP = 1 / 120 -- swinging things are worked out in steps this small
local JUMP = 12 -- studs in a frame: he was put there, he didn't go there

-- His looks: how far his head turns, and how quickly.
local LOOK_YAW, LOOK_UP, LOOK_DOWN = 64, 22, 34
local LOOK_QUICK, LOOK_DAMP = 11, 0.85
-- His weight: how quickly the body shown catches up with a change of speed
-- or heading.
local GO_QUICK, GO_DAMP = 7.5, 1
local TURN_QUICK, TURN_DAMP = 10, 0.72
-- Flinches.
local JOLT_QUICK, JOLT_DAMP = 15, 0.34

local ZERO = table.freeze({ 0, 0, 0, 0, 0, 0 }) :: { number }

local STYLES: { [string]: { Enum.EasingStyle | Enum.EasingDirection } } = {
	Hit = { Enum.EasingStyle.Quart, Enum.EasingDirection.In },
	Settle = { Enum.EasingStyle.Quart, Enum.EasingDirection.Out },
	Over = { Enum.EasingStyle.Back, Enum.EasingDirection.Out },
	Ease = { Enum.EasingStyle.Sine, Enum.EasingDirection.InOut },
	Even = { Enum.EasingStyle.Linear, Enum.EasingDirection.InOut },
}

-- Something on a spring: where it is and how fast it goes.
type Spring = { at: number, speed: number }

local function spring(): Spring
	return { at = 0, speed = 0 }
end

local function pullTo(it: Spring, goal: number, quick: number, damp: number, dt: number)
	it.speed += (quick * quick * (goal - it.at) - 2 * damp * quick * it.speed) * dt
	it.at += it.speed * dt
end

local function toCFrame(values: { number }): CFrame
	return CFrame.new(values[4], values[5], values[6])
		* CFrame.fromEulerAnglesYXZ(math.rad(values[1]), math.rad(values[2]), math.rad(values[3]))
end

-- Motions, worked out once ----------------------------------------------------------

type Track = {
	values: { { number } }, -- by key
	slopes: { { number } }, -- how fast it goes through each key, on an Arc
}
type Compiled = { [string]: Track }

-- What a channel's numbers are.
type Kind = "Turn" | "Hand" | "Aim"

local compiled: { [Motion]: Compiled } = setmetatable({}, { __mode = "k" }) :: any

local function quaternion(cframe: CFrame): { number }
	local axis, angle = cframe:ToAxisAngle()
	local half = math.sin(angle / 2)
	return { axis.X * half, axis.Y * half, axis.Z * half, math.cos(angle / 2), 0, 0 }
end

local function fromQuaternion(q: { number }): CFrame
	local size = math.sqrt(q[1] * q[1] + q[2] * q[2] + q[3] * q[3] + q[4] * q[4])
	if size < 1e-4 then
		return CFrame.identity
	end
	return CFrame.new(0, 0, 0, q[1] / size, q[2] / size, q[3] / size, q[4] / size)
end

-- The two ways to say one turn: the one nearer `other`.
local function sameSide(q: { number }, other: { number }): { number }
	if q[1] * other[1] + q[2] * other[2] + q[3] * other[3] + q[4] * other[4] < 0 then
		for value = 1, 4 do
			q[value] = -q[value]
		end
	end
	return q
end

-- A key's numbers for one channel. Hands and aims are given from the floor;
-- unless they're planted there, they're kept as seen from his chest.
local function numbersOf(
	pose: Pose,
	name: string,
	kind: Kind,
	planted: boolean,
	height: number
): { number }
	local turn = pose[name] or ZERO
	local full = table.create(VALUES, 0)
	for value = 1, VALUES do
		full[value] = turn[value] or 0
	end
	if kind == "Turn" then
		return full
	end
	local root = table.create(VALUES, 0)
	for value, number in pose[ROOT] or ZERO do
		root[value] = number
	end
	local chest = if planted then CFrame.identity else CFrame.new(0, height, 0) * toCFrame(root)
	if kind == "Hand" then
		local at = chest:PointToObjectSpace(Vector3.new(full[1], full[2], full[3]))
		return { at.X, at.Y, at.Z, full[4], 0, 0 }
	end
	return quaternion(chest.Rotation:Inverse() * toCFrame({ full[1], full[2], full[3], 0, 0, 0 }))
end

local function compile(motion: Motion, kinds: { [string]: Kind }, height: number): Compiled
	local known = compiled[motion]
	if known then
		return known
	end
	local keys = motion.keys
	local count = #keys
	local names: { [string]: boolean } = {}
	for _, key in keys do
		for name in key.pose do
			names[name] = true
		end
	end
	local function isArc(index: number): boolean
		local key = keys[index]
		return key ~= nil and (key.ease == nil or key.ease == "Arc")
	end
	local made: Compiled = {}
	for name in names do
		local values: { { number } } = {}
		local kind: Kind = kinds[name] or "Turn"
		local planted = motion.planted ~= nil and motion.planted[name] == true
		for index, key in keys do
			local full = numbersOf(key.pose, name, kind, planted, height)
			values[index] = if kind == "Aim" and index > 1
				then sameSide(full, values[index - 1])
				else full
		end
		local slopes: { { number } } = {}
		for index = 1, count do
			local slope = table.create(VALUES, 0)
			slopes[index] = slope
			-- The keys before and after it (a loop's last key is its first).
			local before, after = index - 1, index + 1
			local back, ahead = 0, 0
			if motion.loop and count > 2 then
				if index == 1 then
					before = count - 1
					back = keys[count].at - keys[count - 1].at
				elseif index == count then
					after = 2
					ahead = keys[2].at - keys[1].at
				end
			end
			if before < 1 or after > count then
				continue
			end
			if back == 0 then
				back = keys[index].at - keys[before].at
			end
			if ahead == 0 then
				ahead = keys[after].at - keys[index].at
			end
			-- Only where it's on a curve both in and out; anything else is
			-- reached from, or left at, rest.
			local arrives = if index == 1 then isArc(count) else isArc(index)
			local leaves = if index == count then isArc(2) else isArc(index + 1)
			if not (arrives and leaves) then
				continue
			end
			for value = 1, VALUES do
				local here = values[index][value]
				local coming = (here - values[before][value]) / back
				local going = (values[after][value] - here) / ahead
				-- At the far end of a movement it slows to a stop, so it never
				-- goes past a key.
				if coming * going > 0 then
					local even = (coming * ahead + going * back) / (back + ahead)
					local most = 3 * math.min(math.abs(coming), math.abs(going))
					slope[value] = math.clamp(even, -most, most)
				end
			end
		end
		made[name] = { values = values, slopes = slopes }
	end
	compiled[motion] = made
	return made
end

-- Where `track` is at `time`, into `out`.
local function sample(motion: Motion, track: Track, time: number, out: { number })
	local keys = motion.keys
	local count = #keys
	if motion.loop then
		time %= keys[count].at
	end
	if time <= keys[1].at then
		for value = 1, VALUES do
			out[value] = track.values[1][value]
		end
		return
	end
	for index = 2, count do
		local key = keys[index]
		if time < key.at then
			local before = keys[index - 1]
			local span = key.at - before.at
			local share = (time - before.at) / span
			local from, to = track.values[index - 1], track.values[index]
			local style = if key.ease then STYLES[key.ease] else nil
			if style then
				local alpha = TweenService:GetValue(
					share,
					style[1] :: Enum.EasingStyle,
					style[2] :: Enum.EasingDirection
				)
				for value = 1, VALUES do
					out[value] = from[value] + (to[value] - from[value]) * alpha
				end
			else
				local s2, s3 = share * share, share * share * share
				local leaving, arriving = track.slopes[index - 1], track.slopes[index]
				for value = 1, VALUES do
					out[value] = (2 * s3 - 3 * s2 + 1) * from[value]
						+ (s3 - 2 * s2 + share) * span * leaving[value]
						+ (3 * s2 - 2 * s3) * to[value]
						+ (s3 - s2) * span * arriving[value]
				end
			end
			return
		end
	end
	for value = 1, VALUES do
		out[value] = track.values[count][value]
	end
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- The same angle, the short way round.
local function wrapped(degrees: number): number
	return (degrees + 180) % 360 - 180
end

-- How a shoulder turns and an elbow bends for the hand to get to `goal` (from
-- the shoulder). `upper` and `lower` are the arm's two bones as it hangs; the
-- elbow points towards `pole`, turned `swivel` degrees round the arm.
local function bend(
	upper: Vector3,
	lower: Vector3,
	goal: Vector3,
	pole: Vector3,
	swivel: number
): (CFrame, number)
	local a, b = upper.Magnitude, lower.Magnitude
	local far = math.clamp(goal.Magnitude, math.abs(a - b) + 0.05, a + b - 0.01)
	local fold = (far * far - a * a - b * b) / (2 * upper.Y * lower.Y)
	local elbow = math.acos(math.clamp(fold, -0.95, 1))
	local arm = upper + CFrame.Angles(elbow, 0, 0) * lower
	local way = if goal.Magnitude > 1e-3 then goal.Unit else -Vector3.yAxis
	local hinge = pole:Cross(way)
	hinge = if hinge.Magnitude > 1e-3 then hinge.Unit else way:Cross(Vector3.zAxis).Unit
	hinge = CFrame.fromAxisAngle(way, math.rad(swivel)) * hinge
	-- Turn the bent arm's own line and hinge onto those.
	local along = arm.Unit
	local across = (Vector3.xAxis - along * along.X).Unit
	local hanging = CFrame.fromMatrix(Vector3.zero, along, across, along:Cross(across))
	local reaching = CFrame.fromMatrix(Vector3.zero, way, hinge, way:Cross(hinge))
	return reaching * hanging:Inverse(), elbow
end

-- A joint, with what never changes about it at hand.
type Link = {
	joint: Motor6D,
	name: string,
	part: string, -- the name of the part it moves
	parent: number, -- the link it hangs from; 0 is his root
	from: CFrame, -- C0 (from the part it hangs from), and C1 turned round
	to: CFrame,
	frame: CFrame, -- where its part is, as posed this frame
}

type Hanging = {
	hang: Hang,
	pitch: Spring,
	roll: Spring,
	last: Vector3?, -- where its end would be, last frame, if it didn't swing
	velocity: Vector3,
	push: Vector3, -- how hard he's speeding up, smoothed
	held: number, -- 0 hanging free, 1 held in a pose
}

local Performer = {}

-- Which way an elbow points, seen from his chest (for the right arm).
local POLE = Vector3.new(0.75, -0.3, 0.7)

-- Poses `model` from now on.
function Performer.attach(model: Model, spec: Spec): Performer
	-- His joints, each after the one it hangs from.
	local links: { Link } = {}
	local byName: { [string]: Link } = {}
	local stale = true
	local function sortJoints()
		stale = false
		table.clear(links)
		table.clear(byName)
		local waiting: { Motor6D } = {}
		local byPart: { [string]: number } = {}
		for _, descendant in model:GetDescendants() do
			if descendant:IsA("Motor6D") and descendant.Part0 and descendant.Part1 then
				table.insert(waiting, descendant)
			end
		end
		local root = model.PrimaryPart
		local before = -1
		while #links > before do
			before = #links
			for index = #waiting, 1, -1 do
				local joint = waiting[index]
				local parent, part = joint.Part0 :: BasePart, joint.Part1 :: BasePart
				local from = joint.C0
				-- (A fist is welded to its arm, and the cleaver joined to the fist.)
				local weld = parent:FindFirstChildOfClass("Weld")
				if weld and weld.Part1 == parent and weld.Part0 then
					parent = weld.Part0 :: BasePart
					from = weld.C0 * weld.C1:Inverse() * from
				end
				local hangsFrom = if parent == root then 0 else byPart[parent.Name]
				if hangsFrom then
					local link: Link = {
						joint = joint,
						name = joint.Name,
						part = part.Name,
						parent = hangsFrom,
						from = from,
						to = joint.C1:Inverse(),
						frame = part.CFrame,
					}
					table.insert(links, link)
					byPart[part.Name] = #links
					byName[link.name] = link
					table.remove(waiting, index)
				end
			end
		end
	end
	-- Parts of him may still be on their way.
	local added = model.DescendantAdded:Connect(function(instance)
		if instance:IsA("Motor6D") then
			stale = true
		end
	end)

	local kinds: { [string]: Kind } = {}
	local armOf: { [string]: Arm } = {} -- by each of its joints
	for _, arm in spec.arms do
		kinds[arm.hand] = "Hand"
		armOf[arm.shoulder], armOf[arm.elbow] = arm, arm
		if arm.aim then
			kinds[arm.aim :: string] = "Aim"
			armOf[arm.grip] = arm
		end
	end
	-- (A motion of one key, so the stance goes the same way as any other.)
	local standing: Motion = { keys = { { at = 0, pose = spec.stance } }, hold = true }

	local hanging: { [string]: Hanging } = {}
	for _, hang in spec.hangs do
		hanging[hang.joint] = {
			hang = hang,
			pitch = spring(),
			roll = spring(),
			last = nil,
			velocity = Vector3.zero,
			push = Vector3.zero,
			held = 0,
		}
	end

	local motion: Motion? = nil
	local startedAt = 0
	local speed = 1
	-- What was left of the motion before when this one started: how far off
	-- each joint is, and how fast it was going. It fades out.
	local rest: { [string]: { { number } } } = {}
	local blendFrom = 0
	-- The pose of the last two frames (without what hangs or sways).
	local current: { [string]: { number } } = {}
	local speeds: { [string]: { number } } = {}
	-- Released since then (nil: posing). An Animator writes the same joints.
	local releasedAt: number? = nil

	local watching: (() -> Vector3?)? = nil
	local lookYaw, lookPitch = spring(), spring()
	local lookShare = 0
	local lifeShare = 1

	-- The body shown, against where the server has him: studs and degrees.
	local lastRoot: CFrame? = nil
	local lastVelocity = Vector3.zero
	local lastTurn = 0
	local behind, behindSpeed = Vector3.zero, Vector3.zero
	local turned = spring()
	local going: Going = { now = 0, forward = 0, side = 0, up = 0, speedingUp = 0, turning = 0 }
	local joltPitch, joltRoll = spring(), spring()

	local swayFrom = math.random() * 100
	local scratch = table.create(VALUES, 0)

	local function animating(): boolean
		local animator = model:FindFirstChildWhichIsA("Animator", true)
		return animator ~= nil and #animator:GetPlayingAnimationTracks() > 0
	end

	-- The motion's (or the stance's) pose at `clock`, every channel in it.
	local function posed(motionNow: Motion?, clock: number): Pose
		local playing = motionNow or standing
		local time = (clock - startedAt) * speed
		local lag = playing.lag
		local pose: Pose = {}
		for name, track in compile(playing, kinds, spec.height) do
			local late = if lag then lag[name] or 0 else 0
			sample(playing, track, math.max(time - late, 0), scratch)
			pose[name] = table.clone(scratch)
		end
		return pose
	end

	-- Where the floor under him and his chest are, this frame.
	local floorNow, chestNow = CFrame.identity, CFrame.identity

	local function isPlanted(playing: Motion?, name: string): boolean
		return playing ~= nil and playing.planted ~= nil and playing.planted[name] == true
	end

	local function setMotion(new: Motion?, at: number, rate: number)
		-- A hand let go of the floor, or put on it: say where it is the new way.
		for name, kind in kinds do
			local values = current[name]
			local from, to = isPlanted(motion, name), isPlanted(new, name)
			if values and from ~= to then
				local change = if from
					then chestNow:Inverse() * floorNow
					else floorNow:Inverse() * chestNow
				if kind == "Hand" then
					local spot = change * Vector3.new(values[1], values[2], values[3])
					current[name] = { spot.X, spot.Y, spot.Z, values[4], 0, 0 }
				else
					current[name] = quaternion(change.Rotation * fromQuaternion(values))
				end
				speeds[name] = nil :: any
			end
		end
		motion, startedAt, speed = new, at, rate
		releasedAt = nil
		local clock = os.clock()
		blendFrom = clock
		rest = {}
		local first = posed(new, clock)
		for name, values in current do
			local goal = first[name] or ZERO
			local off = table.create(VALUES, 0)
			local pace = table.clone(speeds[name] or ZERO)
			local kind = kinds[name] or "Turn"
			if kind == "Aim" then
				values = sameSide(table.clone(values), goal)
				pace = table.create(VALUES, 0)
			end
			for index = 1, VALUES do
				off[index] = values[index] - (goal[index] or 0)
				if index <= 3 and kind == "Turn" then
					-- A full turn is no turn: don't spin back through it.
					off[index] = wrapped(off[index])
				end
			end
			rest[name] = { off, pace }
		end
	end

	-- Where he is and how he goes, smoothed: returns the frame to show him in.
	local function carry(root: BasePart, now: number, dt: number): CFrame
		local frame = root.CFrame
		local last = lastRoot
		lastRoot = frame
		if last == nil or (frame.Position - last.Position).Magnitude > JUMP then
			lastVelocity, lastTurn = Vector3.zero, 0
			behind, behindSpeed = Vector3.zero, Vector3.zero
			turned.at, turned.speed = 0, 0
			return frame
		end
		local velocity = (frame.Position - last.Position) / dt
		local look, was = frame.LookVector, last.LookVector
		local turn = wrapped(math.deg(math.atan2(-look.X, -look.Z) - math.atan2(-was.X, -was.Z)))
			/ dt

		-- A change of pace doesn't show at once: he goes on as he was, and is
		-- drawn after where he should be.
		behindSpeed -= flat(velocity - lastVelocity)
		turned.speed -= turn - lastTurn
		lastVelocity, lastTurn = velocity, turn
		local left = dt
		while left > 0 do
			local step = math.min(left, STEP)
			left -= step
			behindSpeed += (behind * -GO_QUICK * GO_QUICK - behindSpeed * 2 * GO_DAMP * GO_QUICK) * step
			behind += behindSpeed * step
			pullTo(turned, 0, TURN_QUICK, TURN_DAMP, step)
		end
		local shown = (frame + behind) * CFrame.Angles(0, math.rad(turned.at), 0)

		local along = shown:VectorToObjectSpace(velocity + behindSpeed)
		local ease = 1 - math.exp(-14 * dt)
		local forward = going.forward + (-along.Z - going.forward) * ease
		going.speedingUp += ((forward - going.forward) / dt - going.speedingUp) * ease
		going.forward = forward
		going.side += (along.X - going.side) * ease
		going.up += (along.Y - going.up) * ease
		going.turning += (turn + turned.speed - going.turning) * ease
		going.now = now
		return shown
	end

	-- How something that hangs from `parent` (its joint's frame) swings.
	local function swing(
		it: Hanging,
		parent: CFrame,
		posedAs: { number },
		held: boolean,
		dt: number
	): (number, number)
		local hang = it.hang
		local tip = parent * Vector3.new(0, -hang.length, 0)
		local last = it.last
		it.last = tip
		if last == nil or (tip - last).Magnitude > JUMP then
			it.velocity, it.push = Vector3.zero, Vector3.zero
		else
			local velocity = (tip - last) / dt
			local ease = 1 - math.exp(-18 * dt)
			local smoothed = it.velocity:Lerp(velocity, ease)
			local push = (smoothed - it.velocity) / dt
			if push.Magnitude > 300 then
				push = push.Unit * 300
			end
			it.push = it.push:Lerp(push, ease)
			it.velocity = smoothed
		end
		it.held += ((if held then 1 else 0) - it.held) * (1 - math.exp(-14 * dt))

		-- Which way it's pulled, seen from where it's fastened.
		local pull = parent:VectorToObjectSpace(
			Vector3.new(0, -hang.pull, 0) - it.velocity * hang.drag - it.push * hang.heft
		) + Vector3.new(0, 0, hang.trail or 0)
		local pitch = math.deg(math.atan2(-pull.Z, -pull.Y))
		local roll = math.deg(math.atan2(pull.X, math.sqrt(pull.Y * pull.Y + pull.Z * pull.Z)))
		local sway = hang.sway or 0
		local now = going.now + swayFrom + hang.length
		pitch += sway * (math.sin(now * 1.9) + 0.5 * math.sin(now * 3.7))
		roll += sway * 0.8 * math.sin(now * 1.3 + 1)
		local low, high = hang.pitch[1], hang.pitch[2]
		local free = 1 - it.held
		pitch = math.clamp(pitch, low, high) * free + posedAs[1]
		roll = math.clamp(roll, -hang.roll, hang.roll) * free + posedAs[3]
		-- Held, it's stiff; free, it swings.
		local quick = hang.quick + (30 - hang.quick) * it.held
		local damp = hang.damp + (1 - hang.damp) * it.held
		local left = dt
		while left > 0 do
			local step = math.min(left, STEP)
			left -= step
			pullTo(it.pitch, pitch, quick, damp, step)
			pullTo(it.roll, roll, quick, damp, step)
		end
		return it.pitch.at, it.roll.at
	end

	-- Turns his head towards who he watches. `neck` is where it's fastened.
	local function lookFrom(neck: CFrame, share: number, dt: number): (number, number)
		local target = if watching then watching() else nil
		local yaw, pitch = 0, 0
		if target then
			local way = neck:PointToObjectSpace(target)
			yaw = math.clamp(math.deg(math.atan2(-way.X, -way.Z)), -LOOK_YAW, LOOK_YAW)
			local across = math.sqrt(way.X * way.X + way.Z * way.Z)
			pitch = math.clamp(math.deg(math.atan2(way.Y, across)), -LOOK_DOWN, LOOK_UP)
		end
		lookShare += (share - lookShare) * (1 - math.exp(-9 * dt))
		local left = dt
		while left > 0 do
			local step = math.min(left, STEP)
			left -= step
			pullTo(lookYaw, yaw * lookShare, LOOK_QUICK, LOOK_DAMP, step)
			pullTo(lookPitch, pitch * lookShare, LOOK_QUICK, LOOK_DAMP, step)
		end
		return lookPitch.at, lookYaw.at
	end

	local connection = RunService.PreSimulation:Connect(function(delta: number)
		local root = model.PrimaryPart
		if model.Parent == nil or root == nil then
			return
		end
		if stale then
			sortJoints()
		end
		local dt = math.clamp(delta, 1 / 240, 1 / 15)
		local now = os.clock()
		if releasedAt then
			-- (It takes a moment for the animation to reach this client.)
			if now - releasedAt < RELEASE_WAIT or animating() then
				return
			end
			setMotion(nil, 0, 1)
		end
		local playing = motion
		if playing and not playing.loop and not playing.hold then
			if (now - startedAt) * speed >= playing.keys[#playing.keys].at then
				setMotion(nil, 0, 1)
				playing = nil
			end
		end

		local shown = carry(root, now, dt)
		local pose = posed(playing, now)
		local share = if playing then playing.life or LIFE else 1
		lifeShare += (share - lifeShare) * (1 - math.exp(-7 * dt))
		local life = spec.life(going)
		local since = now - blendFrom
		local fade = math.exp(-BLEND_SPEED * since)

		-- The pose as authored, with what's left of the one before.
		local function valuesOf(name: string): { number }
			local values = table.clone(pose[name] or ZERO)
			for index = #values + 1, VALUES do
				values[index] = 0
			end
			local left = rest[name]
			if left and fade > 1e-3 then
				local off, pace = left[1], left[2]
				for index = 1, VALUES do
					values[index] += (off[index] + (pace[index] + BLEND_SPEED * off[index]) * since) * fade
				end
			end
			local was = current[name]
			if was then
				local pace = speeds[name] or table.create(VALUES, 0)
				for index = 1, VALUES do
					local change = values[index] - was[index]
					if index <= 3 and kinds[name] == nil then
						change = wrapped(change)
					end
					pace[index] = math.clamp(change / dt, -900, 900)
				end
				speeds[name] = pace
			end
			current[name] = values
			return values
		end

		local stretch = valuesOf(STRETCH)[1] + ((life[STRETCH] or ZERO)[1] or 0) * lifeShare
		pullTo(joltPitch, 0, JOLT_QUICK, JOLT_DAMP, math.min(dt, 1 / 60))
		pullTo(joltRoll, 0, JOLT_QUICK, JOLT_DAMP, math.min(dt, 1 / 60))

		floorNow = shown * CFrame.new(0, -spec.height, 0)
		-- Where each reaching hand should be, and how what it holds is turned.
		local function handGoal(arm: Arm): (Vector3, number)
			local values = valuesOf(arm.hand)
			local spot = Vector3.new(values[1], values[2], values[3])
			local alive = life[arm.hand]
			local planted = isPlanted(playing, arm.hand)
			if alive and not planted then
				spot += Vector3.new(alive[1] or 0, alive[2] or 0, alive[3] or 0) * lifeShare
			end
			return (if planted then floorNow else chestNow) * spot, values[4]
		end
		local function aimOf(arm: Arm): CFrame
			local name = arm.aim :: string
			local turn = fromQuaternion(valuesOf(name))
			local alive = life[name]
			if isPlanted(playing, name) then
				return floorNow.Rotation * turn
			end
			if alive then
				local sway = table.create(VALUES, 0)
				for value = 1, 3 do
					sway[value] = (alive[value] or 0) * lifeShare
				end
				turn = toCFrame(sway) * turn
			end
			return chestNow.Rotation * turn
		end
		local bent: { [Arm]: number } = {}
		for index, link in links do
			local name = link.name
			local parent = if link.parent > 0 then links[link.parent].frame else root.CFrame
			local fastened = parent * link.from
			local at = fastened
			local arm = armOf[name]
			if arm then
				local turn: CFrame
				if name == arm.shoulder then
					local elbow, grip = byName[arm.elbow], byName[arm.grip]
					if elbow == nil or grip == nil then
						continue
					end
					local long = spec.stretch[name]
					if long then
						at *= CFrame.new(0, (long[5] or 0) * stretch, 0)
					end
					local goal, swivel = handGoal(arm)
					local shoulder, fold = bend(
						(link.to * elbow.from).Position,
						(elbow.to * grip.from).Position,
						at:PointToObjectSpace(goal),
						POLE * Vector3.new(arm.side, 1, 1),
						swivel * arm.side
					)
					bent[arm] = fold
					turn = shoulder
				elseif name == arm.elbow then
					turn = CFrame.Angles(bent[arm] or 0, 0, 0)
				else
					turn = at.Rotation:Inverse() * aimOf(arm)
				end
				local frame = at * turn
				link.joint.Transform = fastened:ToObjectSpace(frame)
				link.frame = frame * link.to
				continue
			end
			local values = table.clone(valuesOf(name))
			local alive = life[name]
			if alive then
				for value = 1, VALUES do
					values[value] += (alive[value] or 0) * lifeShare
				end
			end
			local long = spec.stretch[name]
			if long then
				for value = 4, VALUES do
					values[value] += (long[value] or 0) * stretch
				end
			end
			local hangs = hanging[name]
			if hangs then
				local held = playing ~= nil and playing.grips ~= nil and playing.grips[name] == true
				values[1], values[3] = swing(hangs, at, values, held, dt)
			elseif name == spec.head then
				local pitch, yaw = lookFrom(at, if playing then playing.look or LOOK else 1, dt)
				values[1] += pitch - joltPitch.at * 0.8
				values[2] += yaw
				values[3] += joltRoll.at * 0.8
			end
			local transform = toCFrame(values)
			if index == 1 then
				-- His weight and any jolt go in at the root.
				transform = at:ToObjectSpace(shown * root.CFrame:ToObjectSpace(at))
					* CFrame.Angles(math.rad(joltPitch.at), 0, math.rad(joltRoll.at))
					* transform
			end
			link.joint.Transform = transform
			local frame = at * transform
			if index == 1 then
				chestNow = frame
			end
			link.frame = frame * link.to
		end
	end)

	return {
		play = setMotion :: any,
		stop = function()
			setMotion(nil, 0, 1)
		end,
		release = function()
			setMotion(nil, 0, 1)
			releasedAt = os.clock()
		end,
		flinch = function(from: Vector3, strength: number)
			local root = model.PrimaryPart
			if root == nil then
				return
			end
			local way = root.CFrame:VectorToObjectSpace(flat(root.Position - from))
			if way.Magnitude < 0.01 then
				return
			end
			way = way.Unit * strength
			-- Struck from the front he rocks back, from the side he tips away.
			joltPitch.speed += way.Z * 60
			joltRoll.speed -= way.X * 60
		end,
		watch = function(target)
			watching = target
		end,
		frame = function(partName: string): CFrame?
			for _, link in links do
				if link.part == partName then
					return link.frame
				end
			end
			return nil
		end,
		destroy = function()
			connection:Disconnect()
			added:Disconnect()
		end,
	}
end

return Performer
