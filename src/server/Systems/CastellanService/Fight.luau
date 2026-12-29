--!strict
-- One boss fight: the Castellan in his arena, from the moment someone walks
-- in until he dies (or everyone does, and he starts over).
--
-- The fight runs as one thread (`script`) that plays an attack at a time,
-- plus a Heartbeat step that moves him and updates what lingers: the slam's
-- ring, the whirling chain, the fire. The step also watches for everyone
-- being down; it then cancels the thread and starts a fresh one.
--
-- Every hit is decided here, from where the server sees each player, a
-- moment (GRACE) after the warning on their screen ends.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Castellan = require(ReplicatedStorage.Shared.Combat.Castellan)
local CombatService = require(script.Parent.Parent.CombatService)
local MobService = require(script.Parent.Parent.MobService)
local Arena = require(script.Parent.Arena)
local Brain = require(script.Parent.Brain)
local Mover = require(script.Parent.Mover)
local Rig = require(script.Parent.Rig)
local Timeline = require(script.Parent.Timeline)

type AttackId = Castellan.AttackId
type Send = (kind: string, ...any) -> ()

export type Fight = {
	model: Model,
	isOver: () -> boolean, -- he died
	setHealthShare: (share: number) -> (), -- testing
	force: (id: AttackId) -> (), -- testing: his next attack
	skip: (player: Player) -> (), -- a vote to skip his opening
	replay: () -> (), -- testing: starts over from his opening
	died: () -> (), -- MobService says he's dead
	destroy: () -> (),
}

-- A player who can be hit: alive and in the arena.
type Target = {
	player: Player,
	root: BasePart,
	position: Vector3, -- flat, on the arena's floor
	feet: number, -- how high above the floor their feet are
}

-- Something that keeps going on its own. Returns false once it's done.
type Hazard = (now: number, dt: number) -> boolean

local GROUP = "CastellanFight"

local GRACE = 0.05 -- seconds between a warning ending and the hit
-- A ring or chain that reaches you has to keep touching you this long: a
-- jump that's a hair late (or still on its way over the network) counts.
local GRAZE_TIME = 0.12

local OPENING_LEAD = 0.25 -- seconds for everyone to hear of his opening
local RECOVER_TIME = 1.2
local RECOVER_TIME_LAST = 1 -- in the last phase
local COMBO_TIME = 0.15 -- before an attack that follows on from the last
local START_WITHIN = 40 -- he wakes when someone comes this close to the middle
local EMPTY_TIME = 3 -- seconds with nobody up before he starts over
local WALK_SPEED = 18
local WALK_SPEED_LAST = 21
local KEEP_DISTANCE = 9 -- he walks up to this close
local CLEAVE_FROM = 13 -- he walks closer than this before a cleave...
local CHASE_TIME = 1.2 -- ...for at most this long
local TURN_SPEED = 260 -- degrees a second, walking
local SNAP_SPEED = 720 -- turning into an attack
local TALLEST_HIT = 9 -- feet higher than this are out of a cleave's or slam's reach
local WALL_MARGIN = 7
local LEAP_TIME = 0.8 -- a leap that isn't an attack
local HOOK_ROOM = 14 -- he makes at least this much room before the hook

local Fight = {}

function Fight.new(
	arena: Arena.Arena,
	sendTo: (player: Player?, kind: string, ...any) -> ()
): Fight?
	local center = arena.center
	local home = CFrame.lookAt(center, center + Vector3.zAxis) -- facing the entrance
	local spawned = MobService.spawn(Castellan.MOB_TYPE, home, GROUP, { respawn = false })
	if spawned == nil then
		return nil
	end
	local model: Model = spawned
	local foundHumanoid = model:FindFirstChildOfClass("Humanoid")
	local foundRoot = model.PrimaryPart
	assert(foundHumanoid and foundRoot, "the boss model needs a Humanoid and PrimaryPart")
	local humanoid: Humanoid = foundHumanoid
	local root: BasePart = foundRoot
	root.Anchored = false
	root:SetNetworkOwner(nil)

	local animator = Instance.new("Animator")
	animator.Parent = humanoid
	local tracks: { [string]: AnimationTrack } = {}
	local playingTrack: AnimationTrack? = nil

	local names = Castellan.ATTRIBUTES
	local mover = Mover.new(root, Rig.ROOT_HEIGHT, center, home.LookVector)
	local random = Random.new()
	local memory = Brain.new()
	local hazards: { Hazard } = {}
	local fightScript: thread? = nil
	local step: RBXScriptConnection? = nil
	local over = false
	local risen = false -- he's out of the ground: his opening has been seen
	local skips: { [Player]: true }? = nil -- while it plays: who wants to skip it
	local fighting = false
	local emptySince: number? = nil
	local burnAt: { [Player]: number } = {}

	-- os.clock times as the server time clients share.
	local function shared(clock: number): number
		return clock + (Workspace:GetServerTimeNow() - os.clock())
	end

	local send: Send = function(kind, ...)
		sendTo(nil, kind, model, ...)
	end

	-- Who's here -----------------------------------------------------------------

	local function targets(): { Target }
		local found: { Target } = {}
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local body = if character then character:FindFirstChildOfClass("Humanoid") else nil
			local part = if character then character:FindFirstChild("HumanoidRootPart") else nil
			if body == nil or body.Health <= 0 or part == nil or not part:IsA("BasePart") then
				continue
			end
			local offset = part.Position - center
			if
				Castellan.flat(offset).Magnitude > Castellan.ARENA.RADIUS + 4
				or math.abs(offset.Y) > 60
			then
				continue
			end
			-- Standing, the root's middle is this far above the ground.
			local stands = if body.RigType == Enum.HumanoidRigType.R6
				then 3
				else body.HipHeight + part.Size.Y / 2
			table.insert(found, {
				player = player,
				root = part,
				position = Vector3.new(part.Position.X, center.Y, part.Position.Z),
				feet = offset.Y - stands,
			})
		end
		return found
	end

	-- The player he goes for: usually the nearest, sometimes anyone.
	local function pickTarget(): Target?
		local everyone = targets()
		if #everyone == 0 then
			return nil
		end
		if random:NextNumber() < 0.35 then
			return everyone[random:NextInteger(1, #everyone)]
		end
		local from = mover.position()
		table.sort(everyone, function(a, b)
			return (a.position - from).Magnitude < (b.position - from).Magnitude
		end)
		return everyone[1]
	end

	-- Timing -----------------------------------------------------------------------

	local function waitUntil(clock: number)
		while os.clock() < clock do
			RunService.Heartbeat:Wait()
		end
	end

	-- Waits for `player` to come back down for GRAZE_TIME; if they never leave
	-- the ground (or dodge) in that time, they're hit.
	local function graze(player: Player, height: number, damage: number)
		if CombatService.isDodging(player) then
			CombatService.damagePlayer(player, damage, model) -- shows the dodge
			return
		end
		local untilClock = os.clock() + GRAZE_TIME
		table.insert(hazards, function(now)
			for _, target in targets() do
				if target.player == player then
					if target.feet > height then
						return false -- over it
					end
					if now >= untilClock then
						CombatService.damagePlayer(player, damage, model)
						return false
					end
					return true
				end
			end
			return false -- gone
		end)
	end

	-- Attacks ----------------------------------------------------------------------

	-- Plays an attack's uploaded animation, if it has one (clients pose him
	-- in code otherwise). The Animator shows it to everyone.
	local function animate(name: string, speed: number)
		if playingTrack then
			playingTrack:Stop(0.1)
			playingTrack = nil
		end
		local id = Castellan.animationOf(name)
		if id == nil then
			return
		end
		if not tracks[name] then
			local animation = Instance.new("Animation")
			animation.AnimationId = id
			local loaded = animator:LoadAnimation(animation)
			loaded.Looped = false
			loaded.Priority = Enum.AnimationPriority.Action
			tracks[name] = loaded
		end
		local track = tracks[name]
		track:Play(0.1, 1, speed)
		playingTrack = track
	end

	local function pose(name: string, startedAt: number, speed: number)
		animate(name, speed)
		send("Pose", name, shared(startedAt), speed)
	end

	local function warnOf(warning: Castellan.Warning)
		send("Warn", warning)
	end

	local function twinCleave(speed: number)
		local startedAt = os.clock()
		pose("TwinCleave", startedAt, speed)
		for index, event in { "Hit1", "Hit2" } do
			local from = os.clock()
			local target = pickTarget()
			local hitAt = startedAt + Timeline.at("TwinCleave", event, speed)
			local position = mover.position()
			local facing = mover.facing()
			local stepBy = 0
			if target then
				facing = Castellan.direction(position, target.position, facing)
				-- Step in, but not past them.
				local gap = (target.position - position).Magnitude
				stepBy = math.clamp(gap - 6, 0, Castellan.CLEAVE.STEP)
			end
			local origin = Castellan.insideArena(center, position + facing * stepBy, WALL_MARGIN)
			local windup = hitAt - from
			mover.turnTo(facing, SNAP_SPEED)
			mover.slideTo(origin, windup * 0.55, windup * 0.45)
			warnOf({
				shape = "Arc",
				at = origin,
				facing = facing,
				reach = Castellan.CLEAVE.REACH,
				halfAngle = Castellan.CLEAVE.HALF_ANGLE,
				from = shared(from),
				hits = shared(hitAt),
				effect = if index == 1 then "Cleave1" else "Cleave2",
				speed = speed,
			})
			waitUntil(hitAt + GRACE)
			for _, hit in targets() do
				if hit.feet < TALLEST_HIT and Castellan.inCleave(origin, facing, hit.position) then
					CombatService.damagePlayer(hit.player, Castellan.CLEAVE.DAMAGE, model)
				end
			end
		end
		waitUntil(startedAt + Timeline.length("TwinCleave", speed))
	end

	-- The hook is in a pillar: he's stuck, and taking more damage, until he
	-- tears it out and the pillar comes down.
	local function stuckIn(index: number, pillar: Vector3)
		local untilClock = os.clock() + Castellan.HOOK.STUCK_TIME
		MobService.setDamageTaken(model, Castellan.HOOK.STUCK_DAMAGE)
		pose("Stuck", os.clock(), 1)
		send("Stuck", pillar, shared(untilClock))
		waitUntil(untilClock)
		MobService.setDamageTaken(model, 1)
		arena.breakPillar(index)
		pose("TearOut", os.clock(), 1)
		send("Freed", pillar)
		waitUntil(os.clock() + 0.7)
	end

	-- Where he comes down when he leaps at `spot`: inside the walls, not in a pillar.
	local function landingAt(spot: Vector3): Vector3
		local landing = Castellan.insideArena(center, spot, WALL_MARGIN)
		local clearance = Castellan.ARENA.PILLAR_RADIUS + 3.5
		for _, pillar in arena.standing() do
			local offset = Castellan.flat(landing - pillar)
			if offset.Magnitude < clearance then
				landing = pillar + Castellan.direction(pillar, landing, Vector3.zAxis) * clearance
			end
		end
		return Castellan.insideArena(center, landing, WALL_MARGIN)
	end

	-- A quick leap to `spot`, no hit.
	local function leap(spot: Vector3)
		local startedAt = os.clock()
		pose("Leap", startedAt, 1)
		mover.turnTo(Castellan.direction(mover.position(), spot, mover.facing()), SNAP_SPEED)
		mover.leapTo(spot, 0.2, LEAP_TIME - 0.2, 10)
		waitUntil(startedAt + LEAP_TIME + 0.15)
	end

	-- Leaps away if someone is too close for the hook to have room.
	local function makeRoom()
		local from = mover.position()
		local near: Target? = nil
		for _, target in targets() do
			if (target.position - from).Magnitude < HOOK_ROOM then
				near = target
			end
		end
		if near == nil then
			return
		end
		local crowd = near.position
		local away = Castellan.direction(crowd, from, -mover.facing())
		local best, bestGap = from, 0
		for _, angle in { 0, 40, -40, 80, -80, 120, -120, 180 } do
			local turned = CFrame.Angles(0, math.rad(angle), 0):VectorToWorldSpace(away)
			local spot = landingAt(crowd + turned * HOOK_ROOM * 1.4)
			local gap = (spot - crowd).Magnitude
			if gap > bestGap + 2 then
				best, bestGap = spot, gap
			end
		end
		leap(best)
	end

	local function chainHook(speed: number)
		makeRoom()
		local startedAt = os.clock()
		local target = pickTarget()
		local origin = mover.position()
		local facing = if target
			then Castellan.direction(origin, target.position, mover.facing())
			else mover.facing()
		local standing = arena.standing()
		local distance, pillar = Castellan.hookStop(origin, facing, standing)
		local throwAt = startedAt + Timeline.at("ChainHook", "Throw", speed)
		pose("ChainHook", startedAt, speed)
		mover.stop()
		mover.turnTo(facing, SNAP_SPEED)
		warnOf({
			shape = "Line",
			at = origin,
			facing = facing,
			reach = distance,
			halfWidth = Castellan.HOOK.HALF_WIDTH,
			from = shared(startedAt),
			hits = shared(throwAt),
			effect = "Hook",
			speed = speed,
		})
		send(
			"Hook",
			{
				from = origin,
				facing = facing,
				distance = distance,
				at = shared(throwAt),
				pillar = pillar ~= nil,
			} :: Castellan.HookThrow
		)
		waitUntil(throwAt + GRACE)

		-- Out it flies. It catches the first player it touches.
		local reached = 0
		local missed: { [Player]: true } = {}
		while reached < distance do
			local out = math.min((os.clock() - throwAt - GRACE) * Castellan.HOOK.SPEED, distance)
			for _, hit in targets() do
				local along, side = Castellan.alongLine(origin, facing, hit.position)
				if
					not missed[hit.player]
					and hit.feet < TALLEST_HIT
					and side <= Castellan.HOOK.HALF_WIDTH
					and along > 0
					and along >= reached - 2
					and along <= out + 1
				then
					local taken =
						CombatService.damagePlayer(hit.player, Castellan.HOOK.DAMAGE, model)
					if taken <= 0 then
						missed[hit.player] = true -- dodged it
						continue
					end
					send("Hooked", hit.player, along)
					memory.next = "TwinCleave"
					waitUntil(os.clock() + Castellan.HOOK.PULL_TIME + 0.1)
					return
				end
			end
			reached = out
			RunService.Heartbeat:Wait()
		end

		if pillar then
			stuckIn(pillar, standing[pillar])
		else
			waitUntil(startedAt + Timeline.length("ChainHook", speed))
		end
	end

	-- The ring that runs out from a slam. Jump it.
	local function sendRing(origin: Vector3, startedAt: number, spared: { [Player]: true })
		local slam = Castellan.SLAM
		local reached: { [Player]: true } = table.clone(spared)
		table.insert(hazards, function(now)
			local radius = slam.RADIUS + (now - startedAt) * slam.RING_SPEED
			for _, hit in targets() do
				local distance = (hit.position - origin).Magnitude
				-- Once per player, as the ring first gets to them.
				if not reached[hit.player] and distance <= radius then
					reached[hit.player] = true
					if distance <= slam.RING_REACH and distance >= slam.RADIUS - 1 then
						graze(hit.player, slam.RING_HEIGHT, slam.RING_DAMAGE)
					end
				end
			end
			return radius < slam.RING_REACH
		end)
	end

	local function graveSlam(speed: number)
		local startedAt = os.clock()
		local target = pickTarget()
		local origin = mover.position()
		local landing = landingAt(if target then target.position else origin)
		local facing = Castellan.direction(origin, landing, mover.facing())
		local jumpAt = Timeline.at("GraveSlam", "Jump", speed)
		local landAt = Timeline.at("GraveSlam", "Land", speed)
		pose("GraveSlam", startedAt, speed)
		mover.turnTo(facing, SNAP_SPEED)
		mover.leapTo(landing, jumpAt, landAt - jumpAt, Castellan.SLAM.HEIGHT)
		warnOf({
			shape = "Circle",
			at = landing,
			facing = facing,
			reach = Castellan.SLAM.RADIUS,
			from = shared(startedAt),
			hits = shared(startedAt + landAt),
			effect = "Slam",
			speed = speed,
		})
		waitUntil(startedAt + landAt + GRACE)
		local struck: { [Player]: true } = {}
		for _, hit in targets() do
			if
				hit.feet < TALLEST_HIT
				and (hit.position - landing).Magnitude <= Castellan.SLAM.RADIUS
			then
				struck[hit.player] = true
				if CombatService.damagePlayer(hit.player, Castellan.SLAM.DAMAGE, model) > 0 then
					send("Knocked", hit.player, landing)
				end
			end
		end
		sendRing(landing, startedAt + landAt, struck)
		waitUntil(startedAt + Timeline.length("GraveSlam", speed))
	end

	local function chainWhirl(speed: number)
		local startedAt = os.clock()
		local origin = mover.position()
		local facing = mover.facing()
		mover.stop()
		pose("ChainWhirl", startedAt, speed)

		local turns: { number } = {}
		for index = 1, Castellan.WHIRL.PASSES do
			table.insert(turns, startedAt + Timeline.at("ChainWhirl", `Sweep{index}`, speed))
		end
		table.insert(turns, turns[#turns] + (turns[#turns] - turns[#turns - 1]))
		local sharedTurns: { number } = {}
		for _, turn in turns do
			table.insert(sharedTurns, shared(turn))
		end
		warnOf({
			shape = "Circle",
			at = origin,
			facing = facing,
			reach = Castellan.WHIRL.REACH,
			from = shared(startedAt),
			hits = shared(turns[1]),
			lasts = shared(turns[#turns]),
			effect = "Whirl",
			speed = speed,
		})
		send(
			"Whirl",
			{
				at = origin,
				facing = facing,
				turns = sharedTurns,
			} :: Castellan.WhirlSpin
		)
		waitUntil(turns[1])

		for index = 1, #turns - 1 do
			local from, to = turns[index], turns[index + 1]
			local passed = 0
			while passed < 1 do
				local share = math.min((os.clock() - from) / (to - from), 1)
				for _, hit in targets() do
					if (hit.position - origin).Magnitude <= Castellan.WHIRL.REACH then
						local place = Castellan.sweepShare(origin, facing, hit.position)
						if place >= passed and place < share then
							graze(hit.player, Castellan.WHIRL.HEIGHT, Castellan.WHIRL.DAMAGE)
						end
					end
				end
				passed = share
				RunService.Heartbeat:Wait()
			end
		end
		waitUntil(startedAt + Timeline.length("ChainWhirl", speed))
	end

	-- Back to the middle of the arena in one leap.
	local function leapHome()
		if (mover.position() - center).Magnitude >= 3 then
			leap(center)
		end
	end

	local function shackleWard()
		-- Nothing gets through from the moment he heads for the middle, so a
		-- big hit can't skip the ward.
		MobService.setDamageTaken(model, 0)
		leapHome()
		local startedAt = os.clock()
		local kneelAt = startedAt + Timeline.at("ShackleWard", "Kneel", 1)
		pose("ShackleWard", startedAt, 1)
		mover.stop()
		waitUntil(kneelAt)
		model:SetAttribute(names.PHASE, 2)
		model:SetAttribute(names.WARDED, true)

		local everyone = math.max(1, #targets())
		local scale = Castellan.healthFor(everyone) / Castellan.HEALTH
		local group = `{GROUP}Ward`
		local shade = if MobService.hasType("Ghost") then "Ghost" else Castellan.SHADE_TYPE
		local anchors: { Model } = {}
		for _, offset in Castellan.anchorOffsets() do
			local at = center + offset
			local anchor = MobService.spawn(
				Castellan.ANCHOR_TYPE,
				CFrame.lookAt(at, center),
				group,
				{ respawn = false, healthScale = scale }
			)
			if anchor then
				table.insert(anchors, anchor)
			end
			local outward = offset.Unit
			local guard = at + outward:Cross(Vector3.yAxis) * 6
			MobService.spawn(
				shade,
				CFrame.lookAt(guard, guard + outward),
				group,
				{ respawn = false }
			)
		end

		local left = #anchors
		while left > 0 do
			RunService.Heartbeat:Wait()
			left = 0
			for _, anchor in anchors do
				if MobService.isAlive(anchor) then
					left += 1
				end
			end
		end

		MobService.despawnGroup(group)
		model:SetAttribute(names.WARDED, false)
		MobService.setDamageTaken(model, 1)
		local untilClock = os.clock() + Castellan.WARD.STUN_TIME
		pose("Stunned", os.clock(), 1)
		send("Stunned", shared(untilClock))
		waitUntil(untilClock)
	end

	-- The outer floor burns from now until the fight ends.
	local function burn()
		table.insert(hazards, function(now)
			for _, hit in targets() do
				local distance = (hit.position - center).Magnitude
				if distance < Castellan.ARENA.FIRE_FROM or hit.feet > 6 then
					burnAt[hit.player] = nil
					continue
				end
				local due = burnAt[hit.player]
				if due == nil then
					-- A moment to step back out before the first tick.
					burnAt[hit.player] = now + 0.3
				elseif now >= due then
					burnAt[hit.player] = now + 1
					CombatService.damagePlayer(hit.player, Castellan.FIRE.DAMAGE_PER_SECOND, model)
				end
			end
			return true
		end)
	end

	local function gravefire()
		leapHome()
		local startedAt = os.clock()
		local igniteAt = startedAt + Timeline.at("Gravefire", "Ignite", 1)
		pose("Gravefire", startedAt, 1)
		mover.stop()
		warnOf({
			shape = "Ring",
			at = center,
			facing = mover.facing(),
			reach = Castellan.ARENA.RADIUS,
			inner = Castellan.ARENA.FIRE_FROM,
			from = shared(startedAt),
			hits = shared(igniteAt),
			effect = "Gravefire",
			speed = 1,
		})
		waitUntil(igniteAt)
		model:SetAttribute(names.PHASE, 3)
		model:SetAttribute(names.FIRE, shared(igniteAt))
		burn()
		waitUntil(startedAt + Timeline.length("Gravefire", 1))
	end

	-- The fight ----------------------------------------------------------------------

	local function healthShare(): number
		return humanoid.Health / math.max(humanoid.MaxHealth, 1)
	end

	-- Walks after a player for up to `seconds`, stopping early once they're
	-- `within` studs (never, if nil). Always facing them.
	local function approach(seconds: number, within: number?)
		local untilClock = os.clock() + seconds
		local speed = if memory.burning then WALK_SPEED_LAST else WALK_SPEED
		local after = pickTarget()
		while os.clock() < untilClock do
			local target: Target? = nil
			for _, other in targets() do
				if after and other.player == after.player then
					target = other
				end
			end
			if target == nil then
				after = pickTarget() -- they left or went down
				target = after
			end
			if target then
				local position = mover.position()
				local gap = (target.position - position).Magnitude
				if within and gap <= within then
					break
				end
				local facing = Castellan.direction(position, target.position, mover.facing())
				mover.turnTo(facing, TURN_SPEED)
				if gap > KEEP_DISTANCE then
					mover.walkTo(
						Castellan.insideArena(
							center,
							target.position - facing * KEEP_DISTANCE,
							WALL_MARGIN
						),
						speed
					)
				end
			end
			waitUntil(math.min(os.clock() + 0.15, untilClock))
		end
		mover.stop()
	end

	local function attack(id: AttackId)
		Brain.used(memory, id)
		local speed = Castellan.speedIn(if memory.burning then 3 else 1)
		if id == "TwinCleave" then
			approach(CHASE_TIME, CLEAVE_FROM)
			twinCleave(speed)
		elseif id == "ChainHook" then
			chainHook(speed)
		elseif id == "GraveSlam" then
			for _ = 1, if memory.burning then Castellan.SLAM.IN_A_ROW else 1 do
				graveSlam(speed)
			end
		elseif id == "ChainWhirl" then
			chainWhirl(speed)
		elseif id == "ShackleWard" then
			shackleWard()
		else
			gravefire()
		end
	end

	local function view(): Brain.View
		local position = mover.position()
		local nearest = math.huge
		local close = 0
		for _, target in targets() do
			local distance = (target.position - position).Magnitude
			nearest = math.min(nearest, distance)
			if distance <= Castellan.WHIRL.REACH - 3 then
				close += 1
			end
		end
		return { health = healthShare(), distance = nearest, close = close }
	end

	local function waitForSomeone()
		while true do
			task.wait(0.2)
			for _, target in targets() do
				if (target.position - center).Magnitude <= START_WITHIN then
					return
				end
			end
		end
	end

	-- How many want to skip the opening, of how many who are here.
	local function votes(): (number, number)
		local count, needed = 0, 0
		for _, target in targets() do
			needed += 1
			if skips and skips[target.player] then
				count += 1
			end
		end
		return count, needed
	end

	-- He climbs out of the ground (clients play it, from this attribute).
	-- False if they voted it off.
	local function opening(): boolean
		local from = os.clock() + OPENING_LEAD
		skips = {}
		model:SetAttribute(names.OPENING, shared(from))
		local seen = true
		while os.clock() < from + Castellan.OPENING.LENGTH do
			task.wait(0.1)
			local count, needed = votes()
			if needed > 0 and count >= needed then
				seen = false
				break
			end
		end
		skips = nil
		risen = true
		model:SetAttribute(names.RISEN, true)
		model:SetAttribute(names.OPENING, nil)
		return seen
	end

	local function runFight()
		-- Under the floor the first time, then kneeling in the middle, until
		-- someone comes in.
		if risen then
			pose("Dormant", os.clock(), 1)
		end
		waitForSomeone()
		if risen or not opening() then
			pose("Roar", os.clock(), 1)
			waitUntil(os.clock() + Castellan.OPENING.SHORT)
		end
		fighting = true
		emptySince = nil
		model:SetAttribute(names.FIGHTING, true)
		-- Everyone who came in counts.
		humanoid.MaxHealth = Castellan.healthFor(#targets())
		humanoid.Health = humanoid.MaxHealth
		MobService.setDamageTaken(model, 1)

		while true do
			attack(Brain.choose(memory, view(), random:NextNumber()))
			if memory.next then
				approach(COMBO_TIME) -- straight into it
			else
				approach(if memory.burning then RECOVER_TIME_LAST else RECOVER_TIME)
			end
		end
	end

	local function stopScript()
		if fightScript then
			task.cancel(fightScript)
			fightScript = nil
		end
		table.clear(hazards)
		table.clear(burnAt)
		fighting = false
		emptySince = nil
		skips = nil
		MobService.despawnGroup(`{GROUP}Ward`)
	end

	-- Ready for the next try: full health, pillars back, fire out.
	local function restart()
		stopScript()
		memory = Brain.new()
		arena.restore()
		mover.place(center, home.LookVector)
		MobService.setDamageTaken(model, 0) -- until he's up
		humanoid.MaxHealth = Castellan.HEALTH
		humanoid.Health = Castellan.HEALTH
		model:SetAttribute(names.CENTER, center)
		model:SetAttribute(names.PHASE, 1)
		model:SetAttribute(names.WARDED, false)
		model:SetAttribute(names.FIRE, nil)
		model:SetAttribute(names.FIGHTING, false)
		model:SetAttribute(names.OPENING, nil)
		model:SetAttribute(names.RISEN, risen)
		send("Clear")
		fightScript = task.spawn(runFight)
	end

	local function onStep(dt: number)
		if over then
			return
		end
		mover.step(dt)
		local now = os.clock()
		for index = #hazards, 1, -1 do
			-- (One that adds another adds it at the end, so `index` still holds.)
			if not hazards[index](now, dt) then
				table.remove(hazards, index)
			end
		end
		if fighting then
			if #targets() > 0 then
				emptySince = nil
			else
				local since = emptySince or now
				emptySince = since
				if now - since >= EMPTY_TIME then
					restart()
				end
			end
		end
	end

	local blocked = MobService.damageBlocked:connect(function(target, attacker)
		if target == model and attacker and fighting then
			sendTo(attacker, "Blocked", model)
		end
	end)

	CollectionService:AddTag(model, Castellan.TAG)
	restart()
	step = RunService.Heartbeat:Connect(onStep)

	local function finish()
		over = true
		stopScript()
		if step then
			step:Disconnect()
			step = nil
		end
		blocked()
	end

	return {
		model = model,
		isOver = function()
			return over
		end,
		setHealthShare = function(share: number)
			if not over then
				humanoid.Health = math.max(1, humanoid.MaxHealth * math.clamp(share, 0, 1))
			end
		end,
		force = function(id: AttackId)
			memory.next = id
		end,
		skip = function(player: Player)
			local current = skips
			if current and not over and not current[player] then
				current[player] = true
				local count, needed = votes()
				send("Skips", count, needed)
			end
		end,
		replay = function()
			if not over then
				risen = false
				restart()
			end
		end,
		died = function()
			finish()
			model:SetAttribute(names.OPENING, nil)
			model:SetAttribute(names.RISEN, true)
			mover.stop()
			model:SetAttribute(names.FIRE, nil)
			model:SetAttribute(names.WARDED, false)
			model:SetAttribute(names.FIGHTING, false)
			send("Died")
		end,
		destroy = function()
			finish()
			MobService.despawnGroup(GROUP)
		end,
	}
end

return Fight
