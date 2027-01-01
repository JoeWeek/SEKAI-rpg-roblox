--!strict
-- CombatController: Warrior controls, instant feedback, and the skill key
-- list (bottom right of the HUD).
--
-- Controls (keyboard+mouse / gamepad / touch buttons, UI/TouchButtons; the
-- keyboard keys are the defaults, players can change them in Menu ->
-- Controls, UI/Keybinds):
--   Light attack  Left click (hold to keep swinging) / X / "Attack"
--   Sword throw   Hold right click or F / Y / "Throw" to aim, let go to throw
--   Skill         E / R1 / "Slam"
--   Ultimate      R / L1 / "Ult" (needs a full charge from landing hits)
--   Dodge         Q / B / "Dodge" (costs stamina). Which way you hold
--                 picks the animation: forward, left, right or a back
--                 roll, diagonals always roll (see Shared/Combat/Dodge)
--   Draw/sheathe  Z / D-pad up / hotbar slot 1 (press 1 or tap it)
--
-- You spawn with the sword in its sheath. Any attack (not dodge) while it's
-- sheathed draws it first: the draw animation plays and you can't act until
-- it ends (keep holding left click to go straight into the combo).
--
-- The three swings and the throw are Joseph's animations (MoveTracks).
-- Jumping or dodging cancels a swing, and cancels aiming a throw (then
-- letting go of the button doesn't throw). While aiming you can't walk or
-- attack; once thrown you stay put until the sword is back in your hand.
--
-- Dodging also gets you out of the end of two moves (Joseph, Dec 28): the
-- Ground Slam from the moment it hits the ground, and the throw from the
-- moment the sword is furthest out. The sword then flies back to wherever
-- you've got to (Combat/ThrowGrip), and you can attack once it's there. A
-- dodge pressed just before either moment happens right on it.
--
-- The lunge (Joseph's spec, Dec 2026): you can't walk while an attack
-- plays. Each swing and the Whirlwind lunge you at the nearest mob within
-- 16 studs, or else step you forward (as far as a swing's legs travel;
-- Combat/SwingStep). The Ground Slam turns to that mob and leaps just far
-- enough to land on it (RootMotion.setNextReach). The Sword Throw is aimed
-- with the camera instead, so it doesn't lunge.
--
-- The sword combo:
-- When a swing ends, its last pose is held for WarriorKit.COMBO_WINDOW
-- seconds: swing again in that time and the combo carries on, otherwise
-- you ease back to idle and the next swing starts the combo over. Walking,
-- jumping or any other move ends the held pose early (a swing before the
-- window closes still continues the combo).
--
-- On press we check cooldowns locally, play the swing, face the camera and
-- show hit flashes right away, then tell the server which action it was.
-- The server re-checks everything and decides the real damage; its hit
-- events bring the damage numbers.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local AnimEvents = require(ReplicatedStorage.Shared.Combat.AnimEvents)
local CombatMath = require(ReplicatedStorage.Shared.Combat.CombatMath)
local Config = require(ReplicatedStorage.Shared.Config)
local Dodge = require(ReplicatedStorage.Shared.Combat.Dodge)
local GroundSlam = require(ReplicatedStorage.Shared.Combat.GroundSlam)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SwordThrow = require(ReplicatedStorage.Shared.Combat.SwordThrow)
local WarriorKit = require(ReplicatedStorage.Shared.Combat.WarriorKit)
local combatFolder = script.Parent.Parent:WaitForChild("Combat")
for _, name in
	{
		"AnimationWatch",
		"Fx",
		"MoveAnimator",
		"MoveTracks",
		"RootMotion",
		"SlamFx",
		"SwingFx",
		"SwingStep",
		"SwordSheath",
		"ThrowGrip",
		"VfxPack",
		"WhirlFx",
		"WhirlPose",
	}
do
	combatFolder:WaitForChild(name)
end
local Fx = require(script.Parent.Parent.Combat.Fx)
local MoveAnimator = require(script.Parent.Parent.Combat.MoveAnimator)
local MoveTracks = require(script.Parent.Parent.Combat.MoveTracks)
local RootMotion = require(script.Parent.Parent.Combat.RootMotion)
local SlamFx = require(script.Parent.Parent.Combat.SlamFx)
local SwingFx = require(script.Parent.Parent.Combat.SwingFx)
local SwingStep = require(script.Parent.Parent.Combat.SwingStep)
local SwordSheath = require(script.Parent.Parent.Combat.SwordSheath)
local ThrowGrip = require(script.Parent.Parent.Combat.ThrowGrip)
local WhirlFx = require(script.Parent.Parent.Combat.WhirlFx)
local WhirlPose = require(script.Parent.Parent.Combat.WhirlPose)
script.Parent.Parent:WaitForChild("Movement"):WaitForChild("MoveSpeed")
local MoveSpeed = require(script.Parent.Parent.Movement.MoveSpeed)
local uiFolder = script.Parent.Parent:WaitForChild("UI")
for _, name in { "Device", "HudEvents", "Keybinds", "Theme", "TouchButtons", "Widgets" } do
	uiFolder:WaitForChild(name)
end
local Device = require(script.Parent.Parent.UI.Device)
local HudEvents = require(script.Parent.Parent.UI.HudEvents)
local Keybinds = require(script.Parent.Parent.UI.Keybinds)
local Theme = require(script.Parent.Parent.UI.Theme)
local TouchButtons = require(script.Parent.Parent.UI.TouchButtons)
local Widgets = require(script.Parent.Parent.UI.Widgets)
script.Parent:WaitForChild("GatherController")
local GatherController = require(script.Parent.GatherController)

type ActionName = WarriorKit.ActionName
type Move = WarriorKit.Move

type Slot = {
	name: TextLabel,
	status: TextLabel,
	key: TextLabel,
	keyStroke: UIStroke,
}

local player = Players.LocalPlayer

-- Moves that slow you down while they play (multiplier on walk speed; see
-- Movement/MoveSpeed, which stacks it with sprint). 0 holds you in place:
-- the swings and the Whirlwind move you themselves (Combat/SwingStep), and
-- so does the Ground Slam's animation (Combat/RootMotion).
local MOVE_SLOW: { [string]: number } = {
	Light1 = 0,
	Light2 = 0,
	Light3 = 0,
	Skill = 0,
	Ultimate = 0,
}
-- Moves that lunge at a mob or step forward like the swings do.
local LUNGES: { [string]: boolean } = {
	Light1 = true,
	Light2 = true,
	Light3 = true,
	Ultimate = true,
}
-- The Ground Slam's leap can stretch to at most this many times the
-- animation's own (GroundSlam.TRAVEL), to land on a mob in lunge range.
local SLAM_MAX_REACH = 1.8
-- Moves you can't jump during.
local NO_JUMP: { [string]: boolean } = {
	Skill = true,
}
local BUFFER_WINDOW = 0.3 -- a press this close to the end of a move queues up
-- If the slam's landing event hasn't come this long after it was due, a
-- dodge may cut the slam short anyway.
local LAND_GRACE = 0.1
-- The dodge animations end a little off their rest pose (the front roll
-- still leaning in): fade them out over their last this-many seconds.
local DODGE_FADE = 0.12
local ULT_SPIN_SPEED = math.rad(1000) -- degrees per second while whirlwinding
-- A held swing pose eases back to idle over this many seconds, and into
-- the next move over NEXT_MOVE_FADE.
local HOLD_RETURN_FADE = 0.3
local NEXT_MOVE_FADE = 0.05
-- A swing stops this close to its end to hold the pose (a track that
-- reaches its end stops and drops the pose).
local HOLD_END_MARGIN = 1 / 240
local MOVE_INPUT = 0.1 -- MoveDirection length that counts as trying to walk

local DAMAGE_COLOR = Color3.fromRGB(255, 255, 255)
local BIG_DAMAGE_COLOR = Color3.fromRGB(255, 205, 80)
local TAKEN_COLOR = Color3.fromRGB(255, 80, 80)
local DODGE_COLOR = Color3.fromRGB(140, 210, 255)
local CRIT_COLOR = Color3.fromRGB(255, 140, 60)

local CombatController = {}

local requestRemote: RemoteEvent
local mobsFolder: Instance?

local busyUntil = 0
local readyAt: { [string]: number } = {}
local comboStep = 0
local comboExpiresAt = 0
local lightHeld = false
local buffered: ActionName? = nil
local bufferedAt = 0
local currentMove: Move? = nil -- the move playing until busyUntil
local dodgeFrom = math.huge -- from then on a dodge cuts that move short
local hitWatch: { RBXScriptConnection } = {} -- current swing's hit marker
-- The last combo swing's track: it stops on its last frame and holds that
-- pose until the combo window closes (or you walk, jump or do something
-- else).
local holdTrack: AnimationTrack? = nil

-- Sword throw: holding the button aims (the wind-up waits at its cocked-back
-- frame and you turn with the camera); letting go throws.
local aiming = false
local aimStartedAt = 0
local throwTrack: AnimationTrack? = nil
local rootedUntil = 0 -- sword in the air: no walking or jumping until then
local swordBackAt = 0 -- dodged out of a throw: the sword is back in hand then
local throwStruck: { [Model]: true } = {} -- enemies already flashed this throw

-- Movement effects of the move currently playing.
local slowUntil = 0
local lockFacingUntil = 0
local spinUntil = 0
local noJumpUntil = 0

local slots: { [ActionName]: Slot } = {}
local touchButtons: { [string]: TouchButtons.Button } = {}

local function getAlive(): (Model?, Humanoid?, BasePart?)
	local character = player.Character
	if character == nil then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if humanoid == nil or humanoid.Health <= 0 or root == nil or not root:IsA("BasePart") then
		return nil, nil, nil
	end
	return character, humanoid, root
end

-- Turns the character to where the camera looks (plus `turn` degrees to
-- the left).
local function faceCamera(root: BasePart, turn: number?)
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end
	local look = camera.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude > 0.01 then
		root.CFrame = CFrame.lookAt(root.Position, root.Position + flat.Unit)
			* CFrame.Angles(0, math.rad(turn or 0), 0)
	end
end

-- The Ground Slam's lunge: with a mob in lunge range, turn to it and make
-- the leap just long enough to come down at its body (the landing circle
-- is centred where you land). Call before the slam's animation starts.
local function slamLunge(root: BasePart)
	local body, direction, gap = SwingStep.findTarget(root, mobsFolder)
	if body == nil then
		RootMotion.setNextReach(1)
		return
	end
	root.CFrame = CFrame.lookAt(root.Position, root.Position + direction)
	RootMotion.setNextReach(math.clamp(gap / GroundSlam.TRAVEL, 0, SLAM_MAX_REACH))
end

-- Pushes the character along `direction` (flat, unit) for `duration`
-- seconds, at DODGE_SPEED easing off (Dodge.speedAt).
local function dash(root: BasePart, direction: Vector3, duration: number)
	local attachment = root:FindFirstChild("RootAttachment")
	if attachment == nil or not attachment:IsA("Attachment") then
		local created = Instance.new("Attachment")
		created.Name = "RootAttachment"
		created.Parent = root
		attachment = created
	end
	local velocity = Instance.new("LinearVelocity")
	velocity.Attachment0 = attachment :: Attachment
	velocity.RelativeTo = Enum.ActuatorRelativeTo.World
	velocity.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	velocity.MaxAxesForce = Vector3.new(1e5, 0, 1e5)
	velocity.VectorVelocity = direction * WarriorKit.DODGE_SPEED
	velocity.Parent = root
	local started = os.clock()
	local connection: RBXScriptConnection? = nil
	connection = RunService.Heartbeat:Connect(function()
		local alpha = (os.clock() - started) / duration
		if alpha >= 1 or velocity.Parent == nil then
			velocity:Destroy()
			if connection then
				connection:Disconnect()
			end
			return
		end
		velocity.VectorVelocity = direction * WarriorKit.DODGE_SPEED * Dodge.speedAt(alpha)
	end)
end

-- Sounds ---------------------------------------------------------------------

-- The whoosh of a move, from the one swinging. The Ground Slam makes its
-- own sounds (Combat/SlamFx), and so does the throw (Combat/ThrowGrip).
local function swingSound(moveId: string, root: Instance)
	if moveId == "Light1" or moveId == "Light2" then
		Fx.sound("Swing", root)
	elseif moveId == "Light3" then
		Fx.sound("SwingHeavy", root)
	elseif moveId == "Ultimate" then
		-- Whirlwind: the spin, and a blade whoosh with each of its hits.
		Fx.sound("SpinWhoosh", root)
		local move = WarriorKit.moveFor("Ultimate", 1)
		for _, hitTime in move.hitTimes do
			task.delay(math.max(0, hitTime - 0.08), function()
				if root.Parent then
					Fx.sound("Swing", root, 0.8, 1.08)
				end
			end)
		end
	end
end

-- Mobs we've played a death sound for (until they're back up).
local deathPlayed: { [Model]: boolean } = setmetatable({}, { __mode = "k" }) :: any

-- Mobs of stone or plate: hits ring on them, and they crumble.
local HARD_MOBS: { [string]: boolean } = {
	StoneBrute = true,
	ShackleAnchor = true,
	CastellanMorvane = true,
	EliteGhost = true, -- (its plate; the ghost inside goes quietly)
}
-- Mobs whose own effects make a sound when they die (GhostFx).
local OWN_DEATH: { [string]: boolean } = {
	Ghost = true,
	EliteGhost = true,
}

-- A hit landing on `target`: your own hurt, or the blade meeting what the
-- target is made of. `big` is a heavy hit.
local function hitSound(target: Model, big: boolean)
	local at = target:FindFirstChild("HumanoidRootPart") or target.PrimaryPart
	if at == nil then
		return
	end
	if target == player.Character then
		Fx.sound("Hurt", at)
		return
	end
	local mobType = target:GetAttribute("MobType")
	local name = if HARD_MOBS[mobType :: any]
		then "HitStone"
		elseif mobType == "TrainingDummy" then "HitDummy"
		elseif mobType == "Ghost" then "GhostHit"
		else "HitFlesh"
	Fx.sound(name, at, if big then 1.2 else 1, if big then 0.92 else 1)
end

-- After the server's hit on a mob: knocked down, the dummy topples and the
-- brute crumbles (once, until it's back up).
local function deathSound(target: Model)
	local at = target:FindFirstChild("HumanoidRootPart") or target.PrimaryPart
	local mobType = target:GetAttribute("MobType")
	if at and mobType ~= nil and not OWN_DEATH[mobType :: any] then
		task.delay(0.05, function()
			local humanoid = target:FindFirstChildOfClass("Humanoid")
			if humanoid == nil or target.Parent == nil then
				return
			end
			if humanoid.Health > 0 then
				deathPlayed[target] = nil
			elseif not deathPlayed[target] then
				deathPlayed[target] = true
				Fx.sound(if HARD_MOBS[mobType :: any] then "DeathStone" else "DeathDummy", at)
			end
		end)
	end
end

-- Instant (predicted) hit feedback; the server sends the real damage.
local function predictHit(character: Model, move: Move)
	local _, _, root = getAlive()
	if root == nil or player.Character ~= character then
		return
	end
	-- (The Ground Slam's landing effects and the Whirlwind's wind come from
	-- Combat/SlamFx and Combat/WhirlFx, which show every player's.)
	local folder = mobsFolder
	if folder == nil then
		return
	end
	local targets = CombatMath.findTargets(root.CFrame, move, 0, folder)
	for _, target in targets do
		Fx.hitFlash(target)
		hitSound(target, move.multiplier >= WarriorKit.BIG_HIT)
		local part = target.PrimaryPart
		if part then
			Fx.sparks(part.Position + (root.Position - part.Position).Unit * 1.2)
		end
	end
	if #targets > 0 and move.multiplier >= WarriorKit.BIG_HIT then
		Fx.shake(0.35)
	end
end

local function clearHitWatch()
	for _, connection in hitWatch do
		connection:Disconnect()
	end
	table.clear(hitWatch)
end

-- Stops the move playing now if jumping or dodging may cancel it (the
-- swings). Its hit won't land if it hasn't yet. Attacking again needs a
-- fresh click. Returns true if it stopped one.
local function cancelMove(character: Model): boolean
	local move = currentMove
	local now = os.clock()
	if move == nil or not move.cancelable or now >= busyUntil then
		return false
	end
	currentMove = nil
	busyUntil = now
	lockFacingUntil = 0
	if slowUntil > 0 then
		slowUntil = 0
		MoveSpeed.set("Combat", nil)
	end
	buffered = nil
	lightHeld = false
	holdTrack = nil
	clearHitWatch()
	SwingStep.stop()
	MoveTracks.stop(character)
	MoveAnimator.stop(character)
	return true
end

-- Ends a held swing pose: it eases back to idle (or into the next move,
-- with a shorter `fade`).
local function releaseHold(character: Model, fade: number?)
	local track = holdTrack
	if track == nil then
		return
	end
	holdTrack = nil
	if MoveTracks.current(character) == track then
		MoveTracks.stop(character, fade or HOLD_RETURN_FADE)
	end
end

-- Stops aiming a throw (jump, dodge, or the window losing focus): walking
-- comes back, and letting go of the button won't throw. Returns true if
-- you were aiming.
local function cancelAim(character: Model): boolean
	if not aiming then
		return false
	end
	aiming = false
	currentMove = nil
	busyUntil = os.clock()
	lockFacingUntil = 0
	MoveSpeed.set("Combat", nil)
	throwTrack = nil
	MoveTracks.stop(character)
	return true
end

-- A dodge out of the end of a move: the Ground Slam once it has hit, or a
-- throw once the sword is on its way back (it finds you by itself).
local function dodgeOut(character: Model, humanoid: Humanoid)
	local now = os.clock()
	if currentMove == nil or now >= busyUntil or now < dodgeFrom then
		return
	end
	if rootedUntil > 0 then
		swordBackAt = rootedUntil
		rootedUntil = 0
		throwTrack = nil
	end
	currentMove = nil
	dodgeFrom = math.huge
	busyUntil = now
	lockFacingUntil = 0
	slowUntil = 0
	MoveSpeed.set("Combat", nil)
	noJumpUntil = 0
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
	buffered = nil
	lightHeld = false
	clearHitWatch()
	MoveTracks.stop(character)
	MoveAnimator.stop(character)
end

-- Your character just jumped: that cancels a swing, or aiming a throw.
local function onJumped(character: Model)
	if player.Character ~= character then
		return
	end
	if cancelMove(character) or cancelAim(character) then
		requestRemote:FireServer("Cancel")
	end
	releaseHold(character)
end

-- Instant hit flashes while your thrown sword flies (the server decides the
-- real hits the same way, along the animation's path).
local function predictThrowHits(character: Model)
	local folder = mobsFolder
	local weapon, handle = ThrowGrip.inAir(character)
	if folder == nil or weapon == nil or handle == nil then
		return
	end
	local line = CombatMath.swordLine(weapon, handle)
	local from, to = handle.CFrame * line.from, handle.CFrame * line.to
	local reach = SwordThrow.HIT_RANGE + line.radius
	for _, target in CombatMath.targetsNearLine(from, to, reach, folder) do
		if not throwStruck[target] then
			throwStruck[target] = true
			Fx.hitFlash(target)
			hitSound(target, false)
			local body = target.PrimaryPart
			if body then
				Fx.sparks(body.Position + (handle.Position - body.Position).Unit * 1.2)
			end
		end
	end
end

local function hasDodgeStamina(): boolean
	local stamina = player:GetAttribute("Stamina")
	return typeof(stamina) ~= "number" or stamina >= Config.VITALS.DODGE_STAMINA_COST
end

local function hasMana(action: ActionName): boolean
	local mana = player:GetAttribute("Mana")
	return typeof(mana) ~= "number" or mana >= WarriorKit.moveFor(action, 1).manaCost
end

-- Off cooldown (and charged, for the ultimate): only stamina or mana could
-- still be missing.
local function isReady(action: ActionName, now: number): boolean
	if now < (readyAt[action] or 0) then
		return false
	end
	if action == "Ultimate" then
		local charge = player:GetAttribute("UltCharge")
		return typeof(charge) == "number" and charge >= WarriorKit.ULT_COST
	end
	return true
end

local function canUse(action: ActionName, now: number): boolean
	return isReady(action, now) and hasMana(action) and (action ~= "Dodge" or hasDodgeStamina())
end

-- Flashes the bar that's too low, if that's all that stopped `action`.
local function showNotEnough(action: ActionName, now: number)
	if not isReady(action, now) then
		return
	end
	if action == "Dodge" then
		HudEvents.notEnough:fire("Stamina")
	elseif not hasMana(action) then
		HudEvents.notEnough:fire("Mana")
	end
end

-- A gathering tool in hand (attribute "HeldItem", set by InventoryService):
-- sword moves are off until it's put away (key 1 or the tool's key).
local function holdingTool(): boolean
	return player:GetAttribute("HeldItem") ~= nil
end

-- Nothing equipped in the weapon slot: nothing to draw or swing.
local function hasWeapon(): boolean
	return player:GetAttribute("Weapon") ~= nil
end

-- Plays the draw animation; you're busy until it ends.
local function startDraw(character: Model)
	local length = SwordSheath.draw(character, requestRemote)
	if length then
		busyUntil = os.clock() + length
		buffered = nil
	end
end

-- Draw / sheathe key: draws the sword if it's put away, otherwise puts it
-- away. Not in the middle of a move.
local function toggleSword()
	local character = getAlive()
	if character == nil or player:GetAttribute("CharacterClass") ~= "Warrior" then
		return
	end
	if os.clock() < math.max(busyUntil, swordBackAt) or not hasWeapon() then
		return
	end
	releaseHold(character)
	if SwordSheath.isDrawn(character) then
		SwordSheath.sheathe(character, requestRemote)
	else
		startDraw(character)
	end
end

-- The dodge: turn for the direction held (Shared/Combat/Dodge), play that
-- dodge's animation and dash. You keep facing that way until the
-- animation ends, so a side-step stays a side-step.
local function dodge(character: Model, humanoid: Humanoid, root: BasePart, move: Move, now: number)
	local camera = Workspace.CurrentCamera
	local look = root.CFrame.LookVector
	local plan =
		Dodge.plan(humanoid.MoveDirection, if camera then camera.CFrame.LookVector else look, look)
	root.CFrame = CFrame.lookAt(root.Position, root.Position + plan.facing)
	-- A tool swing in progress stops (its hit won't land).
	GatherController.cancelSwing()
	local track = MoveTracks.playKey(character, MoveTracks.dodgeKey(plan.kind))
	local length = if track and track.Length > 0 then track.Length else move.duration
	lockFacingUntil = now + math.max(move.duration, length)
	if track and track.Length > DODGE_FADE then
		task.delay(track.Length - DODGE_FADE, function()
			if MoveTracks.current(character) == track then
				track:Stop(DODGE_FADE)
			end
		end)
	end
	dash(root, plan.direction, move.duration)
	Fx.sound("Dodge", root)
	Fx.afterimage(character)
	task.delay(0.1, Fx.afterimage, character)
end

-- When `action` can start (os.clock()): once the current move is over, or
-- lets a dodge out. Attacks also wait for a thrown sword to come back.
local function freeAt(action: ActionName): number
	if action == "Dodge" then
		return math.min(busyUntil, dodgeFrom)
	end
	return math.max(busyUntil, swordBackAt)
end

local function tryAction(action: ActionName)
	if HudEvents.openWindow ~= nil then
		return -- clicking around in a window shouldn't swing the sword
	end
	local character, humanoid, root = getAlive()
	if character == nil or humanoid == nil or root == nil then
		return
	end
	if player:GetAttribute("CharacterClass") ~= "Warrior" then
		return
	end
	if action ~= "Dodge" and (holdingTool() or not hasWeapon()) then
		return
	end
	local now = os.clock()
	-- Dodging cuts a swing (or aiming a throw, or the end of a slam or a
	-- throw) short; the server does the same when the dodge reaches it.
	if action == "Dodge" and now < busyUntil and canUse(action, now) then
		if not cancelMove(character) and not cancelAim(character) then
			dodgeOut(character, humanoid)
		end
		now = os.clock()
	end
	local free = freeAt(action)
	if now < free then
		-- Mid-move: remember the press if the move is nearly over.
		if free - now <= BUFFER_WINDOW then
			buffered = action
			bufferedAt = now
		end
		return
	end
	-- Sword still in its sheath: this press draws it instead.
	if action ~= "Dodge" and not SwordSheath.isDrawn(character) then
		startDraw(character)
		return
	end
	if not canUse(action, now) then
		showNotEnough(action, now)
		return
	end

	local step = 1
	if action == "Light" and now <= comboExpiresAt then
		step = comboStep % #WarriorKit.LIGHT_COMBO + 1
	end
	local move = WarriorKit.moveFor(action, step)

	-- A held swing pose gives way to this move.
	releaseHold(character, NEXT_MOVE_FADE)
	SwingStep.stop()

	busyUntil = now + move.duration
	readyAt[action] = now + move.cooldown
	currentMove = move
	dodgeFrom = math.huge
	clearHitWatch()
	if action == "Light" then
		comboStep = step
		comboExpiresAt = busyUntil + WarriorKit.COMBO_WINDOW
	end

	requestRemote:FireServer(action)

	if action == "Dodge" then
		dodge(character, humanoid, root, move, now)
		return
	end

	-- The lunging moves pick their own facing (towards a mob, the camera or
	-- straight ahead; Combat/SwingStep). Everything else faces the camera,
	-- and the Ground Slam then turns to a mob in lunge range.
	if not LUNGES[move.id] then
		faceCamera(root)
	end
	if move.id == "Skill" then
		slamLunge(root)
	end
	lockFacingUntil = busyUntil
	local slow = MOVE_SLOW[move.id]
	if slow then
		slowUntil = busyUntil
		MoveSpeed.set("Combat", slow)
	end
	if move.id == "Ultimate" then
		spinUntil = busyUntil - 0.15
	end
	if NO_JUMP[move.id] then
		noJumpUntil = busyUntil
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
	end

	swingSound(move.id, root)

	-- A move with a real animation shows its hit when the animation reaches
	-- the hit marker; the code-made ones (and an animation that failed to
	-- load) go by the move's hit times.
	local track = if move.animation then MoveTracks.play(character, move) else nil
	if action == "Light" then
		holdTrack = track
	end
	if LUNGES[move.id] then
		SwingStep.start(character, humanoid, root, move, track, mobsFolder)
	end
	MoveAnimator.showTrail(character, move.duration, move.id)
	if move.id == "Ultimate" then
		WhirlPose.play(character, move.duration)
		WhirlFx.play(character, move)
	end
	if track and track.Length > 0 and move.hitEvent then
		if move.dodgeAfterHit then
			-- The hit event below brings it forward to the exact moment.
			dodgeFrom = now
				+ (AnimEvents.timeOnTrack(track, move.hitEvent) or move.hitTimes[#move.hitTimes])
				+ LAND_GRACE
		end
		hitWatch = AnimEvents.onEvent(track, move.hitEvent, function()
			predictHit(character, move)
			if move.dodgeAfterHit and currentMove == move then
				dodgeFrom = os.clock()
			end
		end)
	else
		if move.dodgeAfterHit then
			dodgeFrom = now + move.hitTimes[#move.hitTimes]
		end
		for _, hitTime in move.hitTimes do
			task.delay(hitTime, function()
				if currentMove == move or not move.cancelable then
					predictHit(character, move)
				end
			end)
		end
	end
end

-- Throw button down: start aiming. The wind-up plays and waits at its
-- cocked-back frame; you can't walk or attack, and you turn with the
-- camera. Jump or dodge cancels it.
local function startAim()
	if HudEvents.openWindow ~= nil then
		return -- talking to someone or in a window
	end
	local character, _, root = getAlive()
	if character == nil or root == nil then
		return
	end
	if player:GetAttribute("CharacterClass") ~= "Warrior" then
		return
	end
	if holdingTool() or not hasWeapon() then
		return
	end
	local now = os.clock()
	if aiming or now < math.max(busyUntil, swordBackAt) then
		return
	end
	if not SwordSheath.isDrawn(character) then
		startDraw(character)
		return
	end
	if not canUse("Throw", now) then
		showNotEnough("Throw", now)
		return
	end

	local move = WarriorKit.moveFor("Throw", 1)
	releaseHold(character, NEXT_MOVE_FADE)
	aiming = true
	aimStartedAt = now
	busyUntil = math.huge
	lockFacingUntil = math.huge
	currentMove = move
	dodgeFrom = math.huge
	buffered = nil
	clearHitWatch()
	MoveSpeed.set("Combat", 0)
	faceCamera(root, SwordThrow.AIM_TURN)
	throwTrack = MoveTracks.play(character, move)
	requestRemote:FireServer("Throw")
end

-- Throw button up: throw. The rest of the animation plays, the sword flies
-- out and back, and you stay put until it's back in your hand.
local function releaseAim()
	if not aiming then
		return
	end
	aiming = false
	local now = os.clock()
	local character, humanoid, root = getAlive()
	if character == nil or humanoid == nil or root == nil then
		busyUntil, lockFacingUntil = now, 0
		return
	end
	local move = WarriorKit.moveFor("Throw", 1)
	local track = throwTrack
	local catch = SwordThrow.CATCH_TIME
	-- How far the wind-up got (it waits at AIM_TIME while held).
	local wound = math.clamp(now - aimStartedAt, 0, SwordThrow.AIM_TIME)
	if track and track.IsPlaying and track.Length > 0 then
		wound = math.min(track.TimePosition, SwordThrow.AIM_TIME)
		track:AdjustSpeed(1)
	end

	local backAt = now + (catch - wound)
	-- The cooldown starts once the sword is back in your hand.
	readyAt.Throw = backAt + move.cooldown
	busyUntil = backAt
	dodgeFrom = now + (SwordThrow.TURN_TIME - wound)
	lockFacingUntil = backAt
	rootedUntil = backAt
	MoveSpeed.set("Combat", 0)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
	table.clear(throwStruck)
	requestRemote:FireServer("ThrowRelease")
end

-- Every frame while aiming or while the sword is in the air.
local function updateThrow(character: Model, humanoid: Humanoid, root: BasePart, now: number)
	if aiming then
		faceCamera(root, SwordThrow.AIM_TURN)
		-- Wait at the end of the wind-up until the button is let go.
		local track = throwTrack
		if
			track
			and track.IsPlaying
			and track.Speed > 0
			and track.TimePosition >= SwordThrow.AIM_TIME
		then
			track:AdjustSpeed(0)
			track.TimePosition = SwordThrow.AIM_TIME
		end
	elseif rootedUntil > 0 then
		if now >= rootedUntil then
			rootedUntil = 0
			throwTrack = nil
			MoveSpeed.set("Combat", nil)
			humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
		else
			predictThrowHits(character)
		end
	elseif now < swordBackAt then
		predictThrowHits(character) -- on its way back to you after a dodge
	end
end

-- Before each animation step: the last combo swing, about to finish,
-- stops on its last frame instead and holds that pose.
local function holdLastFrame(dt: number)
	local track = holdTrack
	if track == nil or not track.IsPlaying or track.Speed <= 0 or track.Length <= 0 then
		return
	end
	local last = track.Length - HOLD_END_MARGIN
	if track.TimePosition + dt * track.Speed >= last then
		track:AdjustSpeed(0)
		track.TimePosition = last
	end
end

-- After the swing: the held pose eases back to idle once the combo window
-- closes, or as soon as you walk or take out a tool.
local function updateHold(character: Model, humanoid: Humanoid, now: number)
	local track = holdTrack
	if track == nil or now < busyUntil then
		return
	end
	if not track.IsPlaying then
		holdTrack = nil
	elseif
		now >= comboExpiresAt
		or humanoid.MoveDirection.Magnitude > MOVE_INPUT
		or holdingTool()
	then
		releaseHold(character)
	end
end

-- Runs every frame: held attack, buffered presses, movement effects.
local function onHeartbeat(dt: number)
	local character, humanoid, root = getAlive()
	local now = os.clock()
	if character == nil or humanoid == nil or root == nil then
		return
	end
	updateThrow(character, humanoid, root, now)
	updateHold(character, humanoid, now)

	-- Restore movement once the move ends.
	if slowUntil > 0 and now >= slowUntil then
		slowUntil = 0
		MoveSpeed.set("Combat", nil)
	end
	if noJumpUntil > 0 and now >= noJumpUntil then
		noJumpUntil = 0
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
	end
	if now < lockFacingUntil then
		humanoid.AutoRotate = false
	elseif not humanoid.AutoRotate then
		humanoid.AutoRotate = true
	end
	if now < spinUntil then
		root.CFrame *= CFrame.Angles(0, ULT_SPIN_SPEED * dt, 0)
	end

	if now >= freeAt(buffered or "Light") then
		if buffered and now - bufferedAt <= BUFFER_WINDOW * 2 then
			local action: ActionName = buffered
			buffered = nil
			tryAction(action)
		elseif lightHeld then
			buffered = nil
			tryAction("Light")
		else
			buffered = nil
		end
	end
end

-- Action bar ---------------------------------------------------------------

-- `bind`: the Keybinds action whose key the keycap shows.
local SLOT_INFO: { { action: ActionName, bind: Keybinds.Action } } = {
	{ action = "Light", bind = "Attack" },
	{ action = "Throw", bind = "Throw" },
	{ action = "Skill", bind = "Skill" },
	{ action = "Ultimate", bind = "Ultimate" },
	{ action = "Dodge", bind = "Dodge" },
}
local ROW_HEIGHT = 24
local ROW_GAP = 4
local KEY_COLUMN = 44
local LIST_WIDTH = 230
-- The mana bar's blue, light enough to read as text.
local MANA_TEXT = Theme.MANA[1]:Lerp(Color3.new(1, 1, 1), 0.4)

-- The skill keys in the bottom right: just each key and the skill's name,
-- one per line, with no box behind them. An ability's mana cost follows its
-- name in the mana bar's blue. A skill on cooldown, or that you haven't the
-- mana for, greys out; a cooldown counts down, and the ultimate shows its
-- charge until it's ready.
local function buildActionBar()
	local gui = Widgets.make("ScreenGui", {
		Name = "SekaiActionBar",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})

	local count = #SLOT_INFO
	local list = Widgets.make("Frame", {
		Name = "SkillKeys",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -20, 1, -16),
		Size = UDim2.fromOffset(LIST_WIDTH, count * ROW_HEIGHT + (count - 1) * ROW_GAP),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	Widgets.autoScale(list, Widgets.HUD_DESIGN_HEIGHT, Widgets.HUD_MIN_SCALE)
	Widgets.list(list, Enum.FillDirection.Vertical, ROW_GAP)

	for index, info in SLOT_INFO do
		local row = Widgets.make("Frame", {
			Name = info.action,
			Size = UDim2.new(1, 0, 0, ROW_HEIGHT),
			BackgroundTransparency = 1,
			LayoutOrder = index,
			Parent = list,
		})
		-- Keys line up on their right edge, so the names start together.
		local key = Widgets.keycap(row, "")
		Keybinds.label(key, info.bind)
		key.AnchorPoint = Vector2.new(1, 0.5)
		key.Position = UDim2.new(0, KEY_COLUMN - 10, 0.5, 0)
		key.Size = UDim2.fromOffset(18, 20)
		key.TextSize = 13
		local keyStroke = key:FindFirstChildOfClass("UIStroke") :: UIStroke

		-- Name, then the countdown or charge right after it.
		local text = Widgets.make("Frame", {
			Name = "Text",
			Position = UDim2.fromOffset(KEY_COLUMN, 0),
			Size = UDim2.new(1, -KEY_COLUMN, 1, 0),
			BackgroundTransparency = 1,
			Parent = row,
		})
		Widgets.list(text, Enum.FillDirection.Horizontal, 8, nil, Enum.VerticalAlignment.Center)
		local move = WarriorKit.moveFor(info.action, 1)
		local title = if info.action == "Light" then "Sword Combo" else move.displayName
		local name = Widgets.label(text, title, 16, Theme.TEXT, Theme.FONT_BOLD)
		name.AutomaticSize = Enum.AutomaticSize.X
		name.Size = UDim2.fromOffset(0, ROW_HEIGHT)
		name.TextStrokeTransparency = 0.55
		name.LayoutOrder = 1

		if move.manaCost > 0 then
			local cost =
				Widgets.label(text, tostring(move.manaCost), 14, MANA_TEXT, Theme.FONT_BOLD)
			cost.Name = "ManaCost"
			cost.AutomaticSize = Enum.AutomaticSize.X
			cost.Size = UDim2.fromOffset(0, ROW_HEIGHT)
			cost.TextStrokeTransparency = 0.55
			cost.LayoutOrder = 2
		end

		local status = Widgets.label(text, "", 14, Theme.MUTED, Theme.FONT_BOLD)
		status.AutomaticSize = Enum.AutomaticSize.X
		status.Size = UDim2.fromOffset(0, ROW_HEIGHT)
		status.TextStrokeTransparency = 0.55
		status.LayoutOrder = 3

		slots[info.action] = { name = name, status = status, key = key, keyStroke = keyStroke }
	end

	gui.Parent = player:WaitForChild("PlayerGui")
	return gui
end

-- Keeps the list in step, or on phones and tablets the round buttons.
local function updateActionBar(gui: ScreenGui)
	local fighting = player:GetAttribute("CharacterClass") == "Warrior"
		and HudEvents.openWindow == nil
	local byTouch = Device.byTouch()
	gui.Enabled = fighting and not byTouch
	if not fighting then
		return
	end
	local now = os.clock()
	local charge = player:GetAttribute("UltCharge")
	local ult = if typeof(charge) == "number"
		then math.clamp(charge / WarriorKit.ULT_MAX, 0, 1)
		else 0

	for action: ActionName, slot in slots do
		local move = WarriorKit.moveFor(action, 1)
		local remaining = math.max(0, (readyAt[action] or 0) - now)
		local cooling = remaining > 0.05 and move.cooldown >= 1
		local ready = not cooling
		local statusText = if cooling then string.format("%.1fs", remaining) else ""

		if action == "Ultimate" and not cooling then
			ready = ult >= 1
			statusText = if ready then "" else `{math.floor(ult * 100)}%`
		end
		ready = ready and hasMana(action)
		if byTouch then
			local button = touchButtons[action]
			if button then
				button.set(
					ready,
					if cooling
						then remaining / move.cooldown
						elseif action == "Ultimate" then 1 - ult
						else 0,
					if cooling then tostring(math.ceil(remaining)) else nil
				)
				button.light(action == "Ultimate" and ready)
			end
			continue
		end
		slot.status.Text = statusText
		slot.name.TextColor3 = if ready then Theme.TEXT else Theme.DIM
		slot.key.TextColor3 = if ready then Theme.TEXT else Theme.DIM

		if action == "Ultimate" then
			-- A full charge glows on the key.
			local full = ready and ult >= 1
			slot.keyStroke.Color = if full then Theme.ACCENT else Theme.SILVER
			slot.keyStroke.Transparency = if full then 0 else 0.5
			slot.keyStroke.Thickness = if full then 1.5 + math.sin(now * 6) * 0.5 else 1
			slot.name.TextColor3 = if full then Theme.TITLE else slot.name.TextColor3
		end
	end
end

-- Input --------------------------------------------------------------------

local function bindAction(
	name: string,
	action: ActionName,
	bind: Keybinds.Action,
	gamepad: Enum.KeyCode
)
	ContextActionService:BindAction(
		name,
		function(_, state: Enum.UserInputState, input: InputObject)
			if state == Enum.UserInputState.Begin then
				tryAction(action)
			end
			return Keybinds.sink(input)
		end,
		false,
		gamepad,
		table.unpack(Keybinds.inputs(bind))
	)
end

local function attackDown()
	if GatherController.isHolding() then
		-- A pickaxe or sickle in hand: swing that instead.
		GatherController.press(true)
	else
		lightHeld = true
		tryAction("Light")
	end
end

local function attackUp()
	lightHeld = false
	GatherController.press(false)
end

-- The same actions as round buttons, for phones and tablets.
local function addTouchButtons()
	local function press(action: ActionName): TouchButtons.Actions
		return {
			press = function()
				tryAction(action)
			end,
		}
	end
	touchButtons.Light = TouchButtons.add("Attack", { press = attackDown, release = attackUp })
	touchButtons.Throw = TouchButtons.add("Throw", { press = startAim, release = releaseAim })
	touchButtons.Skill = TouchButtons.add("Slam", press("Skill"))
	touchButtons.Ultimate = TouchButtons.add("Ult", press("Ultimate"))
	touchButtons.Dodge = TouchButtons.add("Dodge", press("Dodge"))
end

-- The keys are the player's (Menu -> Controls). Bound again whenever
-- Keybinds change; binding a name again replaces its old keys.
local function bindKeyActions()
	-- Light attack: hold to keep swinging.
	ContextActionService:BindAction(
		"SekaiLight",
		function(_, state: Enum.UserInputState, input: InputObject)
			if state == Enum.UserInputState.Begin then
				attackDown()
			elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
				attackUp()
			end
			return Keybinds.sink(input)
		end,
		false,
		Enum.KeyCode.ButtonX,
		table.unpack(Keybinds.inputs("Attack"))
	)

	-- Sword throw: hold to aim, let go to throw. Right click still turns the
	-- camera while it's held, which is how you aim.
	ContextActionService:BindAction(
		"SekaiThrow",
		function(_, state: Enum.UserInputState, input: InputObject)
			if state == Enum.UserInputState.Begin then
				startAim()
			elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
				releaseAim()
			end
			return Keybinds.sink(input)
		end,
		false,
		Enum.KeyCode.ButtonY,
		table.unpack(Keybinds.inputs("Throw"))
	)

	bindAction("SekaiSkill", "Skill", "Skill", Enum.KeyCode.ButtonR1)
	bindAction("SekaiUlt", "Ultimate", "Ultimate", Enum.KeyCode.ButtonL1)
	bindAction("SekaiDodge", "Dodge", "Dodge", Enum.KeyCode.ButtonB)

	-- Draw / put away the sword.
	ContextActionService:BindAction(
		"SekaiSword",
		function(_, state: Enum.UserInputState, input: InputObject)
			if state == Enum.UserInputState.Begin then
				toggleSword()
			end
			return Keybinds.sink(input)
		end,
		false,
		Enum.KeyCode.DPadUp,
		table.unpack(Keybinds.inputs("Sword"))
	)
end

-- Server events ------------------------------------------------------------

local function onCombatEvent(
	kind: unknown,
	a: unknown,
	b: unknown,
	c: unknown,
	d: unknown,
	e: unknown
)
	if kind == "Hit" then
		if typeof(a) ~= "Instance" or not a:IsA("Model") or typeof(b) ~= "number" then
			return
		end
		local target = a
		local attacker = if typeof(c) == "Instance" then c else nil
		local big = d == true
		if target == player.Character then
			Fx.floatText(target, tostring(b), TAKEN_COLOR, false)
			Fx.hitFlash(target)
			Fx.shake(0.4)
			hitSound(target, big)
		else
			if e == true then
				-- A critical hit (the attacker's Crit Chance).
				Fx.floatText(target, `{b}!`, CRIT_COLOR, true)
				local at = target:FindFirstChild("HumanoidRootPart") or target.PrimaryPart
				if at then
					Fx.sound("HitCrit", at)
				end
			else
				Fx.floatText(
					target,
					tostring(b),
					if big then BIG_DAMAGE_COLOR else DAMAGE_COLOR,
					big
				)
			end
			if attacker ~= player then
				Fx.hitFlash(target)
				hitSound(target, big) -- your own hits sounded when you swung
			end
			deathSound(target)
		end
	elseif kind == "Dodged" then
		if typeof(a) == "Instance" and a:IsA("Model") then
			Fx.floatText(a, "DODGE", DODGE_COLOR, false)
		end
	elseif kind == "Missed" then
		-- A mob's swing went wide.
		if typeof(a) == "Instance" and a:IsA("Model") then
			Fx.floatText(a, "MISS", DODGE_COLOR, false)
		end
	elseif kind == "Telegraph" then
		if typeof(a) == "Vector3" and typeof(b) == "number" and typeof(c) == "number" then
			Fx.telegraph(a, math.clamp(b, 0, 60), math.clamp(c, 0, 5))
			-- The brute's ground pound: a rumble as it winds up, then the blow.
			local center: Vector3 = a
			Fx.sound("MobWindup", center)
			task.delay(math.clamp(c, 0, 5), Fx.sound, "MobSlam", center)
		end
	elseif kind == "Action" then
		-- Another player's move: play it on their character.
		if
			typeof(a) ~= "Instance"
			or not a:IsA("Player")
			or typeof(b) ~= "string"
			or a == player
		then
			return
		end
		local character = a.Character
		if character == nil then
			return
		end
		if b == "Dodge" then
			Fx.afterimage(character)
			local root = character:FindFirstChild("HumanoidRootPart")
			if root then
				Fx.sound("Dodge", root)
			end
		elseif b == "Cancel" then
			-- They jumped or dodged out of a swing.
			MoveAnimator.stop(character)
		else
			-- Real animations reach us from Roblox on their own; code-made
			-- ones are played here.
			local move = WarriorKit.MOVES[b :: any]
			if move then
				MoveAnimator.showTrail(character, move.duration, move.id)
				if move.id == "Ultimate" then
					WhirlPose.play(character, move.duration)
					WhirlFx.play(character, move)
				end
			end
			local root = character:FindFirstChild("HumanoidRootPart")
			if root then
				swingSound(b, root)
			end
		end
	end
end

function CombatController.start()
	requestRemote = Remotes.get("CombatRequest")
	Remotes.get("CombatEvent").OnClientEvent:Connect(onCombatEvent)
	mobsFolder = Workspace:WaitForChild("Mobs", 30)

	ThrowGrip.start()
	RootMotion.start()
	SlamFx.start()
	SwingFx.start()
	SwingStep.init()
	RunService.PreAnimation:Connect(holdLastFrame)
	local gui = buildActionBar()
	addTouchButtons()
	bindKeyActions()
	Keybinds.changed:connect(bindKeyActions)
	-- Hotbar slot 1 is the primary weapon: its key draws or sheathes it.
	HudEvents.hotbarUsed:connect(function(slot)
		if slot == 1 then
			toggleSword()
		end
	end)
	RunService.Heartbeat:Connect(function(dt)
		onHeartbeat(dt)
		updateActionBar(gui)
	end)

	local function setUpCharacter(character: Model)
		SwordSheath.prepare(character)
		MoveTracks.prepare(character)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid and humanoid:IsA("Humanoid") then
			humanoid.StateChanged:Connect(function(_, new)
				if new == Enum.HumanoidStateType.Jumping then
					onJumped(character)
				end
			end)
		end
	end
	player.CharacterAdded:Connect(function(character)
		busyUntil, slowUntil, lockFacingUntil, spinUntil, noJumpUntil = 0, 0, 0, 0, 0
		buffered = nil
		lightHeld = false
		currentMove = nil
		holdTrack = nil
		SwingStep.stop()
		aiming = false
		throwTrack = nil
		rootedUntil = 0
		swordBackAt = 0
		dodgeFrom = math.huge
		MoveSpeed.set("Combat", nil)
		clearHitWatch()
		setUpCharacter(character)
	end)
	if player.Character then
		task.spawn(setUpCharacter, player.Character)
	end

	-- Don't swing (or throw) when the window loses focus mid-hold.
	UserInputService.WindowFocusReleased:Connect(function()
		lightHeld = false
		local character = getAlive()
		if character and cancelAim(character) then
			requestRemote:FireServer("Cancel")
		end
	end)
end

return CombatController
