--!strict
-- CombatController: Warrior controls, instant feedback, and the action bar.
--
-- Controls (keyboard+mouse / gamepad / touch buttons):
--   Light attack  Left click (hold to keep swinging) / X / "Attack"
--   Heavy attack  Right click (quick click) or F / Y / "Heavy"
--   Skill         E / R1 / "Slam"
--   Ultimate      R / L1 / "Ult" (needs a full charge from landing hits)
--   Dodge         Q / B / "Dodge"
--   Draw/sheathe  Z / D-pad up / "Sword"
--
-- You spawn with the sword in its sheath. Any attack (not dodge) while it's
-- sheathed draws it first: the draw animation plays and you can't act until
-- it ends (keep holding left click to go straight into the combo).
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

local CombatMath = require(ReplicatedStorage.Shared.Combat.CombatMath)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local WarriorKit = require(ReplicatedStorage.Shared.Combat.WarriorKit)
local combatFolder = script.Parent.Parent:WaitForChild("Combat")
combatFolder:WaitForChild("Fx")
combatFolder:WaitForChild("MoveAnimator")
combatFolder:WaitForChild("SwordSheath")
local Fx = require(script.Parent.Parent.Combat.Fx)
local MoveAnimator = require(script.Parent.Parent.Combat.MoveAnimator)
local SwordSheath = require(script.Parent.Parent.Combat.SwordSheath)

type ActionName = WarriorKit.ActionName
type Move = WarriorKit.Move

type Slot = {
	frame: Frame,
	cooldownShade: Frame,
	cooldownText: TextLabel,
	chargeFill: Frame?,
	stroke: UIStroke,
}

local player = Players.LocalPlayer

-- Moves that slow you down while they play (multiplier on WalkSpeed).
local MOVE_SLOW: { [string]: number } = {
	Light3 = 0.6,
	Heavy = 0.35,
	Skill = 0.3,
	Ultimate = 0.65,
}
local BUFFER_WINDOW = 0.3 -- a press this close to the end of a move queues up
local HEAVY_CLICK_TIME = 0.25 -- right click shorter than this = heavy (longer = camera drag)
local ULT_SPIN_SPEED = math.rad(1000) -- degrees per second while whirlwinding

local DAMAGE_COLOR = Color3.fromRGB(255, 255, 255)
local BIG_DAMAGE_COLOR = Color3.fromRGB(255, 205, 80)
local TAKEN_COLOR = Color3.fromRGB(255, 80, 80)
local DODGE_COLOR = Color3.fromRGB(140, 210, 255)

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
local rightDownAt = 0

-- Movement effects of the move currently playing.
local slowUntil = 0
local lockFacingUntil = 0
local spinUntil = 0

local slots: { [ActionName]: Slot } = {}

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

local function baseWalkSpeed(): number
	local speed = player:GetAttribute("Stat_Speed")
	return if typeof(speed) == "number" then speed else 16
end

local function faceCamera(root: BasePart)
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end
	local look = camera.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude > 0.01 then
		root.CFrame = CFrame.lookAt(root.Position, root.Position + flat.Unit)
	end
end

local function dash(humanoid: Humanoid, root: BasePart, duration: number)
	local direction = humanoid.MoveDirection
	if direction.Magnitude < 0.1 then
		direction = -root.CFrame.LookVector -- standing still: hop backwards
	end
	direction = Vector3.new(direction.X, 0, direction.Z).Unit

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
	task.delay(duration, function()
		velocity:Destroy()
	end)
end

-- Instant (predicted) hit feedback; the server sends the real damage.
local function predictHit(character: Model, move: Move)
	local _, _, root = getAlive()
	if root == nil or player.Character ~= character then
		return
	end
	if move.id == "Skill" then
		local ground = root.Position
			- Vector3.new(0, 3, 0)
			+ root.CFrame.LookVector * move.forwardOffset
		Fx.shockwave(ground, move.range, Color3.fromRGB(255, 220, 150), 0.4)
		Fx.sparks(ground, Color3.fromRGB(200, 180, 140), 24)
		Fx.shake(0.7)
	elseif move.id == "Ultimate" then
		Fx.shockwave(
			root.Position - Vector3.new(0, 3, 0),
			move.range,
			Color3.fromRGB(150, 200, 255),
			0.25
		)
	end

	local folder = mobsFolder
	if folder == nil then
		return
	end
	local targets = CombatMath.findTargets(root.CFrame, move, 0, folder)
	for _, target in targets do
		Fx.hitFlash(target)
		local part = target.PrimaryPart
		if part then
			Fx.sparks(part.Position + (root.Position - part.Position).Unit * 1.2)
		end
	end
	if #targets > 0 and move.multiplier >= 2.5 then
		Fx.shake(0.35)
	end
end

local function canUse(action: ActionName, now: number): boolean
	if now < (readyAt[action] or 0) then
		return false
	end
	if action == "Ultimate" then
		local charge = player:GetAttribute("UltCharge")
		return typeof(charge) == "number" and charge >= WarriorKit.ULT_COST
	end
	return true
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
	if os.clock() < busyUntil then
		return
	end
	if SwordSheath.isDrawn(character) then
		SwordSheath.sheathe(character, requestRemote)
	else
		startDraw(character)
	end
end

local function tryAction(action: ActionName)
	local character, humanoid, root = getAlive()
	if character == nil or humanoid == nil or root == nil then
		return
	end
	if player:GetAttribute("CharacterClass") ~= "Warrior" then
		return
	end
	local now = os.clock()
	if now < busyUntil then
		-- Mid-move: remember the press if the move is nearly over.
		if busyUntil - now <= BUFFER_WINDOW then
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
		return
	end

	local step = 1
	if action == "Light" and now <= comboExpiresAt then
		step = comboStep % #WarriorKit.LIGHT_COMBO + 1
	end
	local move = WarriorKit.moveFor(action, step)

	busyUntil = now + move.duration
	readyAt[action] = now + move.cooldown
	if action == "Light" then
		comboStep = step
		comboExpiresAt = busyUntil + WarriorKit.COMBO_WINDOW
	end

	requestRemote:FireServer(action)

	if action == "Dodge" then
		dash(humanoid, root, move.duration)
		Fx.afterimage(character)
		task.delay(0.1, Fx.afterimage, character)
		return
	end

	faceCamera(root)
	lockFacingUntil = busyUntil
	local slow = MOVE_SLOW[move.id]
	if slow then
		slowUntil = busyUntil
		humanoid.WalkSpeed = baseWalkSpeed() * slow
	end
	if move.id == "Ultimate" then
		spinUntil = busyUntil - 0.15
	end

	MoveAnimator.play(character, move.id)
	local heavyHit = move.multiplier >= 2.5
	Fx.sound(
		if heavyHit then Fx.SOUNDS.lunge else Fx.SOUNDS.slash,
		root,
		if heavyHit then 0.7 else 0.5
	)
	for _, hitTime in move.hitTimes do
		task.delay(hitTime, predictHit, character, move)
	end
end

-- Runs every frame: held attack, buffered presses, movement effects.
local function onHeartbeat(dt: number)
	local _, humanoid, root = getAlive()
	local now = os.clock()
	if humanoid == nil or root == nil then
		return
	end

	-- Restore movement once the move ends.
	if slowUntil > 0 and now >= slowUntil then
		slowUntil = 0
		humanoid.WalkSpeed = baseWalkSpeed()
	end
	if now < lockFacingUntil then
		humanoid.AutoRotate = false
	elseif not humanoid.AutoRotate then
		humanoid.AutoRotate = true
	end
	if now < spinUntil then
		root.CFrame *= CFrame.Angles(0, ULT_SPIN_SPEED * dt, 0)
	end

	if now >= busyUntil then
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

local SLOT_INFO: { { action: ActionName, title: string, keys: string } } = {
	{ action = "Light", title = "Attack", keys = "LMB" },
	{ action = "Heavy", title = "Cleave", keys = "RMB / F" },
	{ action = "Skill", title = "Slam", keys = "E" },
	{ action = "Ultimate", title = "Whirlwind", keys = "R" },
	{ action = "Dodge", title = "Dodge", keys = "Q" },
}

local function buildActionBar()
	local gui = Instance.new("ScreenGui")
	gui.Name = "SekaiActionBar"
	gui.ResetOnSpawn = false

	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Position = UDim2.new(0.5, 0, 1, -14)
	bar.Size = UDim2.fromOffset(0, 70)
	bar.AutomaticSize = Enum.AutomaticSize.X
	bar.BackgroundTransparency = 1
	bar.Parent = gui

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = bar

	local scale = Instance.new("UIScale")
	scale.Parent = bar
	local function rescale()
		local camera = Workspace.CurrentCamera
		local height = if camera then camera.ViewportSize.Y else 900
		scale.Scale = math.clamp(height / 900, 0.6, 1)
	end
	rescale()
	if Workspace.CurrentCamera then
		Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	end

	for index, info in SLOT_INFO do
		local frame = Instance.new("Frame")
		frame.Name = info.action
		frame.Size = UDim2.fromOffset(64, 64)
		frame.BackgroundColor3 = Color3.fromRGB(18, 20, 28)
		frame.BackgroundTransparency = 0.15
		frame.LayoutOrder = index
		frame.ClipsDescendants = true
		frame.Parent = bar
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 10)
		corner.Parent = frame
		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(70, 74, 95)
		stroke.Thickness = 1.5
		stroke.Parent = frame

		local chargeFill: Frame? = nil
		if info.action == "Ultimate" then
			local fill = Instance.new("Frame")
			fill.Name = "Charge"
			fill.AnchorPoint = Vector2.new(0, 1)
			fill.Position = UDim2.fromScale(0, 1)
			fill.Size = UDim2.fromScale(1, 0)
			fill.BackgroundColor3 = Color3.fromRGB(255, 190, 70)
			fill.BackgroundTransparency = 0.55
			fill.BorderSizePixel = 0
			fill.Parent = frame
			chargeFill = fill
		end

		local title = Instance.new("TextLabel")
		title.BackgroundTransparency = 1
		title.Size = UDim2.new(1, -6, 0, 18)
		title.Position = UDim2.fromOffset(3, 14)
		title.Text = info.title
		title.TextScaled = true
		title.FontFace = Font.fromEnum(Enum.Font.GothamBold)
		title.TextColor3 = Color3.fromRGB(235, 237, 245)
		title.ZIndex = 3
		title.Parent = frame

		local keys = Instance.new("TextLabel")
		keys.BackgroundTransparency = 1
		keys.Size = UDim2.new(1, 0, 0, 14)
		keys.Position = UDim2.new(0, 0, 1, -20)
		keys.Text = info.keys
		keys.TextSize = 12
		keys.FontFace = Font.fromEnum(Enum.Font.GothamMedium)
		keys.TextColor3 = Color3.fromRGB(150, 156, 175)
		keys.ZIndex = 3
		keys.Parent = frame

		local shade = Instance.new("Frame")
		shade.Name = "Cooldown"
		shade.AnchorPoint = Vector2.new(0, 1)
		shade.Position = UDim2.fromScale(0, 1)
		shade.Size = UDim2.fromScale(1, 0)
		shade.BackgroundColor3 = Color3.new(0, 0, 0)
		shade.BackgroundTransparency = 0.35
		shade.BorderSizePixel = 0
		shade.ZIndex = 4
		shade.Parent = frame

		local cooldownText = Instance.new("TextLabel")
		cooldownText.BackgroundTransparency = 1
		cooldownText.Size = UDim2.fromScale(1, 1)
		cooldownText.Text = ""
		cooldownText.TextSize = 22
		cooldownText.FontFace = Font.fromEnum(Enum.Font.GothamBlack)
		cooldownText.TextColor3 = Color3.new(1, 1, 1)
		cooldownText.ZIndex = 5
		cooldownText.Parent = frame

		slots[info.action] = {
			frame = frame,
			cooldownShade = shade,
			cooldownText = cooldownText,
			chargeFill = chargeFill,
			stroke = stroke,
		}
	end

	gui.Parent = player:WaitForChild("PlayerGui")
	return gui
end

local function updateActionBar(gui: ScreenGui)
	gui.Enabled = player:GetAttribute("CharacterClass") == "Warrior"
	local now = os.clock()
	local charge = player:GetAttribute("UltCharge")
	local ult = if typeof(charge) == "number" then charge / WarriorKit.ULT_MAX else 0

	for action: ActionName, slot in slots do
		local move = WarriorKit.moveFor(action, 1)
		local remaining = math.max(0, (readyAt[action] or 0) - now)
		local fraction = if move.cooldown > 0
			then math.clamp(remaining / move.cooldown, 0, 1)
			else 0
		slot.cooldownShade.Size = UDim2.fromScale(1, fraction)
		slot.cooldownText.Text = if remaining > 0.05 and move.cooldown >= 1
			then string.format("%.1f", remaining)
			else ""

		local fill = slot.chargeFill
		if fill then
			fill.Size = UDim2.fromScale(1, ult)
			local full = ult >= 1
			slot.stroke.Color = if full
				then Color3.fromRGB(255, 200, 80)
				else Color3.fromRGB(70, 74, 95)
			slot.stroke.Thickness = if full then 2.5 + math.sin(now * 6) else 1.5
		end
	end
end

-- Input --------------------------------------------------------------------

local function bindAction(
	name: string,
	action: ActionName,
	touchTitle: string,
	position: UDim2,
	...: any
)
	ContextActionService:BindAction(
		name,
		function(_, state: Enum.UserInputState, input: InputObject)
			if state == Enum.UserInputState.Begin then
				tryAction(action)
			end
			-- Let mouse clicks through so the camera and click detectors still work.
			if input.UserInputType == Enum.UserInputType.MouseButton1 then
				return Enum.ContextActionResult.Pass
			end
			return Enum.ContextActionResult.Sink
		end,
		true,
		...
	)
	ContextActionService:SetTitle(name, touchTitle)
	ContextActionService:SetPosition(name, position)
end

local function bindInputs()
	-- Light attack: hold to keep swinging.
	ContextActionService:BindAction(
		"SekaiLight",
		function(_, state: Enum.UserInputState, input: InputObject)
			if state == Enum.UserInputState.Begin then
				lightHeld = true
				tryAction("Light")
			elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
				lightHeld = false
			end
			if input.UserInputType == Enum.UserInputType.MouseButton1 then
				return Enum.ContextActionResult.Pass
			end
			return Enum.ContextActionResult.Sink
		end,
		true,
		Enum.UserInputType.MouseButton1,
		Enum.KeyCode.ButtonX
	)
	ContextActionService:SetTitle("SekaiLight", "Attack")
	ContextActionService:SetPosition("SekaiLight", UDim2.new(1, -190, 1, -110))

	-- Right click: a quick click is a heavy attack; holding it still turns the camera.
	ContextActionService:BindAction("SekaiHeavyMouse", function(_, state: Enum.UserInputState)
		if state == Enum.UserInputState.Begin then
			rightDownAt = os.clock()
		elseif
			state == Enum.UserInputState.End and os.clock() - rightDownAt <= HEAVY_CLICK_TIME
		then
			tryAction("Heavy")
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.UserInputType.MouseButton2)

	bindAction(
		"SekaiHeavy",
		"Heavy",
		"Heavy",
		UDim2.new(1, -270, 1, -90),
		Enum.KeyCode.F,
		Enum.KeyCode.ButtonY
	)
	bindAction(
		"SekaiSkill",
		"Skill",
		"Slam",
		UDim2.new(1, -260, 1, -175),
		Enum.KeyCode.E,
		Enum.KeyCode.ButtonR1
	)
	bindAction(
		"SekaiUlt",
		"Ultimate",
		"Ult",
		UDim2.new(1, -185, 1, -200),
		Enum.KeyCode.R,
		Enum.KeyCode.ButtonL1
	)
	bindAction(
		"SekaiDodge",
		"Dodge",
		"Dodge",
		UDim2.new(1, -110, 1, -200),
		Enum.KeyCode.Q,
		Enum.KeyCode.ButtonB
	)

	-- Draw / put away the sword.
	ContextActionService:BindAction("SekaiSword", function(_, state: Enum.UserInputState)
		if state == Enum.UserInputState.Begin then
			toggleSword()
		end
		return Enum.ContextActionResult.Sink
	end, true, Enum.KeyCode.Z, Enum.KeyCode.DPadUp)
	ContextActionService:SetTitle("SekaiSword", "Sword")
	ContextActionService:SetPosition("SekaiSword", UDim2.new(1, -110, 1, -275))
end

-- Server events ------------------------------------------------------------

local function onCombatEvent(kind: unknown, a: unknown, b: unknown, c: unknown, d: unknown)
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
		else
			Fx.floatText(target, tostring(b), if big then BIG_DAMAGE_COLOR else DAMAGE_COLOR, big)
			if attacker ~= player then
				Fx.hitFlash(target)
			end
		end
	elseif kind == "Dodged" then
		if typeof(a) == "Instance" and a:IsA("Model") then
			Fx.floatText(a, "DODGE", DODGE_COLOR, false)
		end
	elseif kind == "Telegraph" then
		if typeof(a) == "Vector3" and typeof(b) == "number" and typeof(c) == "number" then
			Fx.telegraph(a, math.clamp(b, 0, 60), math.clamp(c, 0, 5))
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
		else
			MoveAnimator.play(character, b)
			local root = character:FindFirstChild("HumanoidRootPart")
			if root then
				Fx.sound(Fx.SOUNDS.slash, root, 0.35)
			end
		end
	end
end

function CombatController.start()
	requestRemote = Remotes.get("CombatRequest")
	Remotes.get("CombatEvent").OnClientEvent:Connect(onCombatEvent)
	mobsFolder = Workspace:WaitForChild("Mobs", 30)

	local gui = buildActionBar()
	bindInputs()
	RunService.Heartbeat:Connect(function(dt)
		onHeartbeat(dt)
		updateActionBar(gui)
	end)

	player.CharacterAdded:Connect(function(character)
		busyUntil, slowUntil, lockFacingUntil, spinUntil = 0, 0, 0, 0
		buffered = nil
		lightHeld = false
		SwordSheath.prepare(character)
	end)
	if player.Character then
		SwordSheath.prepare(player.Character)
	end

	-- Don't swing when the window loses focus mid-hold.
	UserInputService.WindowFocusReleased:Connect(function()
		lightHeld = false
	end)
end

return CombatController
