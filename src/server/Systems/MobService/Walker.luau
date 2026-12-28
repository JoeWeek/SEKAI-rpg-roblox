--!strict
-- Walker: the brain of a mob that moves (the ghosts).
--
--   Roam    drifts between spots near its home and looks out for players
--           within `detect` studs that it can see.
--   Chase   goes after one, straight there when nothing is in the way and
--           round walls when something is (PathfindingService), and strikes
--           when close enough. Hitting it gets its attention from any range.
--   Return  the player got away (`lose`), it's too far from home (`leash`),
--           or one of them reached a safe zone (SafeZones): it goes home and
--           heals to full there.
--
-- It moves with its Humanoid, so walls stop it like they stop a player.
-- The server owns its physics; clients only see the result.

local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local MobTypes = require(script.Parent.MobTypes)
local SafeZones = require(script.Parent.SafeZones)

export type Options = {
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	walk: MobTypes.Walk,
	home: CFrame, -- on the ground
	leash: number,
	wakesAt: number, -- os.clock() from when it notices players
	-- Attacks towards `facing`. Returns how long that keeps it busy and how
	-- long until it may attack again. Nil if it has no attack.
	strike: ((facing: Vector3) -> (number, number))?,
	cameHome: () -> (), -- it's back: heal it
}

export type Walker = {
	step: (now: number) -> (),
	hurtBy: (player: Player) -> (),
	freeze: () -> (), -- it died: stay right here
}

-- With nobody this close it stands still and costs next to nothing.
local SLEEP_RANGE = 170
local MAX_HEIGHT_GAP = 9 -- a player further above or below isn't noticed
local ROAM_PAUSE = NumberRange.new(2, 6)
local ROAM_TIMEOUT = 7 -- gives up on a spot it can't get to
local RETURN_SPEED = 1.3 -- times its chase speed
local RETURN_TIMEOUT = 12 -- then it's put back home
local ANGRY_TIME = 5 -- seconds a hit keeps it chasing past `lose`
local ARRIVED = 2
-- It swings from this much further out than where it means to stand (a
-- Humanoid stops up to a stud short of where it's sent).
local STAND_SLACK = 1.75
local PATH_EVERY = 0.7 -- seconds between path searches, at least
local PATH_STALE = 5 -- studs the goal may move before the path is redone
local MAX_PATH_FAILS = 3
local MAX_STEP = 4 -- a drop or rise bigger than this between two spots is an edge
local GROUND_EVERY = 4
local ZONE_CHECKS = 8 -- points along the way to a new spot

local random = Random.new()

local Walker = {}

local function flat(offset: Vector3): Vector3
	return Vector3.new(offset.X, 0, offset.Z)
end

-- What a mob can't walk or see through: solid things, but not players, mobs
-- or dropped items.
local function solidParams(): RaycastParams
	local ignore: { Instance } = {}
	for _, name in { "Mobs", "ItemDrops" } do
		local folder = Workspace:FindFirstChild(name)
		if folder then
			table.insert(ignore, folder)
		end
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	return params
end

-- The ground right below `point` (or nil over a big drop).
local function groundBelow(point: Vector3, params: RaycastParams): Vector3?
	local hit =
		Workspace:Raycast(point + Vector3.new(0, 1, 0), Vector3.new(0, -MAX_STEP * 3, 0), params)
	return if hit then hit.Position else nil
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

function Walker.new(options: Options): Walker
	local humanoid = options.humanoid
	local root = options.root
	local walk = options.walk
	local home = options.home.Position
	local rootHeight = root.Position.Y - home.Y
	-- Its body, for checking whether it fits past something.
	local girth = 1.2
	local hitbox = options.model:FindFirstChild("Hitbox")
	if hitbox and hitbox:IsA("BasePart") then
		girth = hitbox.Size.X / 2 - 0.1 -- (a hair less than its Collider)
	end

	local mode: "Roam" | "Chase" | "Return" = "Roam"
	local target: Player? = nil
	local angryUntil = 0
	local frozen = false
	local asleep = false
	local busyUntil = 0
	local nextStrikeAt = 0
	local returnBy = 0
	-- Each one comes in from a slightly different side, so a group spreads
	-- round you instead of stacking up.
	local side = math.rad(random:NextNumber(-55, 55))

	local roamTo: Vector3? = nil
	local roamAt = os.clock() + random:NextNumber(0, ROAM_PAUSE.Max)
	local roamBy = 0

	local waypoints: { Vector3 } = {}
	local waypoint = 1
	local pathGoal: Vector3? = nil
	local pathFails = 0
	local searching = false
	local nextSearchAt = 0

	-- Turns it on the spot (walking turns it by itself).
	local attachment = Instance.new("Attachment")
	attachment.Name = "TurnAttachment"
	attachment.Parent = root
	local turn = Instance.new("AlignOrientation")
	turn.Name = "Turn"
	turn.Mode = Enum.OrientationAlignmentMode.OneAttachment
	turn.Attachment0 = attachment
	turn.MaxTorque = math.huge
	turn.Responsiveness = 20
	turn.Enabled = false
	turn.Parent = root

	local function face(direction: Vector3)
		if direction.Magnitude < 1e-3 then
			return
		end
		humanoid.AutoRotate = false
		turn.CFrame = CFrame.lookAlong(Vector3.zero, direction)
		turn.Enabled = true
	end

	local function halt()
		humanoid:MoveTo(root.Position)
	end

	local function forgetPath()
		table.clear(waypoints)
		waypoint = 1
		pathGoal = nil
		pathFails = 0
	end

	-- Whether it can go straight to `to` (a point on the ground): nothing
	-- solid in between, and no edge to fall off.
	local function clearWay(to: Vector3, params: RaycastParams): boolean
		local from = root.Position
		local offset = to + Vector3.new(0, rootHeight, 0) - from
		if offset.Magnitude < 0.5 then
			return true
		end
		if Workspace:Spherecast(from, girth, offset, params) then
			return false
		end
		local steps = math.floor(flat(offset).Magnitude / GROUND_EVERY)
		local last = from.Y - rootHeight
		for index = 1, steps do
			local ground = groundBelow(from + offset * (index / (steps + 1)), params)
			if ground == nil or math.abs(ground.Y - last) > MAX_STEP then
				return false
			end
			last = ground.Y
		end
		return true
	end

	local function search(goal: Vector3)
		local now = os.clock()
		if searching or now < nextSearchAt then
			return
		end
		searching = true
		nextSearchAt = now + PATH_EVERY
		task.spawn(function()
			local path = PathfindingService:CreatePath({
				AgentRadius = math.max(2, girth),
				AgentHeight = 6,
				AgentCanJump = false,
				WaypointSpacing = 6,
				Costs = { Water = math.huge },
			})
			local from = root.Position - Vector3.new(0, rootHeight - 0.5, 0)
			local ok = pcall(function()
				path:ComputeAsync(from, goal)
			end)
			searching = false
			if frozen then
				return
			end
			if ok and path.Status == Enum.PathStatus.Success then
				table.clear(waypoints)
				for _, point in path:GetWaypoints() do
					table.insert(waypoints, point.Position)
				end
				waypoint = math.min(2, #waypoints)
				pathGoal = goal
				pathFails = 0
			else
				pathFails += 1
			end
		end)
	end

	-- One step towards `goal` (on the ground). False: there's no way there.
	local function goTo(goal: Vector3, speed: number, params: RaycastParams): boolean
		turn.Enabled = false
		humanoid.AutoRotate = true
		humanoid.WalkSpeed = speed
		if clearWay(goal, params) then
			forgetPath()
			humanoid:MoveTo(goal)
			return true
		end
		local planned = pathGoal
		if planned == nil or (planned - goal).Magnitude > PATH_STALE then
			search(goal)
		end
		while
			waypoint < #waypoints
			and flat(waypoints[waypoint] - root.Position).Magnitude < ARRIVED
		do
			waypoint += 1
		end
		local nextPoint = waypoints[waypoint]
		if nextPoint then
			humanoid:MoveTo(nextPoint)
		else
			halt()
		end
		return pathFails < MAX_PATH_FAILS
	end

	-- Whether it can drift to `to` without passing through a safe zone.
	local function keepsOut(to: Vector3): boolean
		local from = root.Position
		if SafeZones.contains(from) then
			return not SafeZones.contains(to) -- just get out
		end
		local offset = to + Vector3.new(0, rootHeight, 0) - from
		for index = 1, ZONE_CHECKS do
			if SafeZones.contains(from + offset * (index / ZONE_CHECKS)) then
				return false
			end
		end
		return true
	end

	local function canSee(point: Vector3, params: RaycastParams): boolean
		return Workspace:Raycast(root.Position, point - root.Position, params) == nil
	end

	-- The nearest player close enough to notice, and how far the nearest one
	-- of all is.
	local function lookOut(params: RaycastParams): (Player?, number)
		local found: Player? = nil
		local best = walk.detect
		local nearest = math.huge
		for _, player in Players:GetPlayers() do
			local theirs = rootOf(player)
			if theirs then
				local offset = theirs.Position - root.Position
				local distance = flat(offset).Magnitude
				nearest = math.min(nearest, distance)
				if
					distance <= best
					and math.abs(offset.Y) <= MAX_HEIGHT_GAP
					and not SafeZones.contains(theirs.Position)
					and canSee(theirs.Position, params)
				then
					found, best = player, distance
				end
			end
		end
		return found, nearest
	end

	local function chase(player: Player)
		mode = "Chase"
		options.model:SetAttribute("Chasing", true) -- (GhostController shows it)
		target = player
		roamTo = nil
		forgetPath()
	end

	local function goHome(now: number)
		mode = "Return"
		options.model:SetAttribute("Chasing", nil)
		target = nil
		returnBy = now + RETURN_TIMEOUT
		forgetPath()
	end

	local function arrive(now: number)
		mode = "Roam"
		options.model:SetAttribute("Chasing", nil)
		roamTo = nil
		roamAt = now + random:NextNumber(ROAM_PAUSE.Min, ROAM_PAUSE.Max)
		forgetPath()
		halt()
		options.cameHome()
	end

	local function putHome(now: number)
		options.model:PivotTo(
			options.home
				* CFrame.new(0, rootHeight, 0)
				* root.CFrame:ToObjectSpace(options.model:GetPivot())
		)
		arrive(now)
	end

	local function roam(now: number, params: RaycastParams)
		local to = roamTo
		if to then
			if flat(to - root.Position).Magnitude < ARRIVED or now > roamBy then
				roamTo = nil
				roamAt = now + random:NextNumber(ROAM_PAUSE.Min, ROAM_PAUSE.Max)
				halt()
			end
			return
		end
		if now < roamAt then
			return
		end
		-- Somewhere near home that it can drift straight to.
		local angle = random:NextNumber(0, math.pi * 2)
		local distance = walk.roamRadius * math.sqrt(random:NextNumber())
		local spot = home + Vector3.new(math.cos(angle), 0, math.sin(angle)) * distance
		local ground = groundBelow(spot + Vector3.new(0, MAX_STEP, 0), params)
		if
			ground
			and math.abs(ground.Y - home.Y) <= MAX_STEP
			and keepsOut(ground)
			and clearWay(ground, params)
		then
			roamTo = ground
			roamBy = now + ROAM_TIMEOUT
			turn.Enabled = false
			humanoid.AutoRotate = true
			humanoid.WalkSpeed = walk.roamSpeed
			humanoid:MoveTo(ground)
		else
			roamAt = now + 0.5
		end
	end

	local function pursue(now: number, params: RaycastParams)
		local prey = target
		local theirs = if prey then rootOf(prey) else nil
		if
			theirs == nil
			or SafeZones.contains(theirs.Position)
			or SafeZones.contains(root.Position)
			or flat(root.Position - home).Magnitude > options.leash
			or (flat(theirs.Position - root.Position).Magnitude > walk.lose and now > angryUntil)
		then
			goHome(now)
			return
		end
		local offset = flat(theirs.Position - root.Position)
		local distance = offset.Magnitude
		local heightGap = math.abs(theirs.Position.Y - root.Position.Y)
		if
			distance <= walk.stand + STAND_SLACK
			and heightGap <= MAX_HEIGHT_GAP
			and canSee(theirs.Position, params)
		then
			halt()
			face(offset)
			local strike = options.strike
			if strike and now >= nextStrikeAt and distance > 1e-3 then
				local busy, rest = strike(offset.Unit)
				busyUntil = now + busy
				nextStrikeAt = now + busy + rest
			end
			return
		end
		-- Head for a spot beside them rather than right on top of them.
		local away = if distance > 1e-3 then -offset.Unit else Vector3.zAxis
		local bend = side * math.clamp((distance - walk.stand) / walk.stand, 0, 1)
		local spot = theirs.Position
			+ CFrame.Angles(0, bend, 0):VectorToWorldSpace(away) * walk.stand
		local goal = groundBelow(spot, params) or groundBelow(theirs.Position, params)
		if goal == nil then
			halt() -- they're in the air or over an edge
			return
		end
		if not goTo(goal, walk.chaseSpeed, params) then
			goHome(now)
		end
	end

	local walker = {}

	function walker.step(now: number)
		if frozen or now < busyUntil or now < options.wakesAt then
			return
		end
		local params = solidParams()
		local seen, nearest = lookOut(params)
		if nearest > SLEEP_RANGE then
			if not asleep then
				asleep = true
				if mode ~= "Roam" then
					putHome(now)
				else
					halt()
				end
			end
			return
		end
		asleep = false

		if mode == "Roam" then
			if seen then
				chase(seen)
			else
				roam(now, params)
			end
		end
		if mode == "Chase" then
			pursue(now, params)
		elseif mode == "Return" then
			if flat(root.Position - home).Magnitude < ARRIVED then
				arrive(now)
			elseif now > returnBy or not goTo(home, walk.chaseSpeed * RETURN_SPEED, params) then
				putHome(now)
			end
		end
	end

	-- A hit gets its attention, unless the one who threw it is out of bounds.
	function walker.hurtBy(player: Player)
		local theirs = rootOf(player)
		if frozen or theirs == nil then
			return
		end
		angryUntil = os.clock() + ANGRY_TIME
		if
			mode ~= "Chase"
			and flat(theirs.Position - home).Magnitude <= options.leash
			and not SafeZones.contains(theirs.Position)
		then
			chase(player)
		end
	end

	function walker.freeze()
		frozen = true
		turn.Enabled = false
		root.Anchored = true
	end

	return walker
end

return Walker
