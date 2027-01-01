--!strict
-- DialogueController: talking to an NPC.
--
-- The server opens a talk (DialogueEvent "open", npcId, segments, npc
-- model), and Shared/Npc/Talk turns its segments into steps. Then:
--   * the camera glides to a close-up of the NPC, the HUD hides and you
--     stand still, facing them;
--   * their lines type out in the box at the bottom (UI/DialogueBox);
--     the Jump key (Space), right click, the gamepad's A or the Next button
--     goes on (the first press finishes a line that's still typing);
--   * answer buttons show where a line has them (the hotbar's keys, 1-9,
--     pick too);
--   * a line or answer with an action tells the server (DialogueRequest
--     "action"), which checks it and does it (the starter-tool gift, taking
--     or handing in a quest, opening the forge or the store);
--   * after the last line the box slides away, the camera glides back and
--     the server hears "close".

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local PlayerSettings = require(ReplicatedStorage.Shared.PlayerSettings)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local NpcDefs = require(ReplicatedStorage.Shared.Npc.NpcDefs)
local Talk = require(ReplicatedStorage.Shared.Npc.Talk)
local uiFolder = script.Parent.Parent:WaitForChild("UI")
for _, name in
	{ "Device", "DialogueBox", "Hotbar", "HudEvents", "Keybinds", "Settings", "UiSounds" }
do
	uiFolder:WaitForChild(name)
end
local Device = require(script.Parent.Parent.UI.Device)
local DialogueBox = require(script.Parent.Parent.UI.DialogueBox)
local Hotbar = require(script.Parent.Parent.UI.Hotbar)
local HudEvents = require(script.Parent.Parent.UI.HudEvents)
local Keybinds = require(script.Parent.Parent.UI.Keybinds)
local Settings = require(script.Parent.Parent.UI.Settings)
local UiSounds = require(script.Parent.Parent.UI.UiSounds)

local WINDOW = "Dialogue"
local ACTION_NEXT = "SekaiDialogueNext"
local ACTION_PICK = "SekaiDialoguePick"
local CAMERA_TIME = 0.6
local CLOSE_UP_FOV = 45
-- Where the camera sits: this far in front of the NPC's face, a little to
-- one side, looking at a point just below their eyes (so the face sits
-- above the box).
local CAMERA_DISTANCE = 5.5
local CAMERA_SIDE = 1.7
local CAMERA_RISE = 0.35
local LOOK_DROP = 0.55

local player = Players.LocalPlayer

local DialogueController = {}

type Open = {
	npcId: string,
	steps: { Talk.Step },
	index: number,
	model: Model,
	savedCamera: CFrame,
	savedFov: number,
	savedType: Enum.CameraType,
	rootWasAnchored: boolean,
	fadeParts: { BasePart },
	closing: boolean,
}

local box: DialogueBox.DialogueBox
local requestRemote: RemoteEvent
local talk: Open? = nil
local cameraTween: Tween? = nil
local fovTween: Tween? = nil

local function headOf(model: Model): BasePart?
	local head = model:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		return head
	end
	local root = model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function localRoot(): BasePart?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

-- The close-up: in front of the NPC on your side of them, a little off to
-- the side, like an over-the-shoulder shot without the shoulder.
local function closeUp(model: Model): CFrame?
	local head = headOf(model)
	if head == nil then
		return nil
	end
	local face = head.Position
	local root = localRoot()
	local toward = if root then root.Position - face else head.CFrame.LookVector
	toward = Vector3.new(toward.X, 0, toward.Z)
	if toward.Magnitude < 0.1 then
		toward = Vector3.new(head.CFrame.LookVector.X, 0, head.CFrame.LookVector.Z)
	end
	toward = toward.Unit
	local side = toward:Cross(Vector3.yAxis).Unit
	local position = face
		+ toward * CAMERA_DISTANCE
		+ side * CAMERA_SIDE
		+ Vector3.new(0, CAMERA_RISE, 0)
	local look = face - Vector3.new(0, LOOK_DROP, 0) + side * 0.6
	return CFrame.lookAt(position, look)
end

local function tweenCamera(target: CFrame, fov: number, onDone: (() -> ())?)
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end
	if cameraTween then
		cameraTween:Cancel()
	end
	if fovTween then
		fovTween:Cancel()
	end
	local info = TweenInfo.new(CAMERA_TIME, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	local tween = TweenService:Create(camera, info, { CFrame = target })
	cameraTween = tween
	fovTween = TweenService:Create(camera, info, { FieldOfView = fov })
	if onDone then
		tween.Completed:Connect(function(state)
			if state == Enum.PlaybackState.Completed then
				onDone()
			end
		end)
	end
	tween:Play()
	local f = fovTween :: Tween
	f:Play()
end

local function setWindow(open: boolean)
	HudEvents.openWindow = if open then WINDOW else nil
	HudEvents.windowChanged:fire(HudEvents.openWindow)
end

-- Your own character fades out if it's between the camera and the NPC.
local function fadeSelf(current: Open)
	local camera = Workspace.CurrentCamera
	local root = localRoot()
	if camera == nil or root == nil then
		return
	end
	local toRoot = root.Position - camera.CFrame.Position
	local inView = toRoot:Dot(camera.CFrame.LookVector) > -1 and toRoot.Magnitude < 9
	local target = if inView then 1 else 0
	for _, part in current.fadeParts do
		part.LocalTransparencyModifier = target
	end
end

local showLine: (index: number) -> ()

local function finishTalk()
	local current = talk
	if current == nil or current.closing then
		return
	end
	current.closing = true
	box.hide()
	UiSounds.play("Close")
	ContextActionService:UnbindAction(ACTION_NEXT)
	ContextActionService:UnbindAction(ACTION_PICK)
	requestRemote:FireServer("close")
	tweenCamera(current.savedCamera, current.savedFov, function()
		local camera = Workspace.CurrentCamera
		if camera then
			camera.CameraType = current.savedType
		end
		for _, part in current.fadeParts do
			part.LocalTransparencyModifier = 0
		end
		local root = localRoot()
		if root and not current.rootWasAnchored then
			root.Anchored = false
		end
		if talk == current then
			talk = nil
			setWindow(false)
		end
	end)
end

-- "<Dodge>" in a line -> the player's key for it.
local function withKeys(text: string): string
	local byTouch = Device.byTouch()
	text = text:gsub("%[(.-)|(.-)%]", if byTouch then "%2" else "%1")
	local shown = text:gsub("<(%a+)>", function(action: string): string
		if byTouch or PlayerSettings.DEFAULT_KEYS[action :: Keybinds.Action] == nil then
			return action -- what its button on the screen says
		end
		return Keybinds.textFor(action :: Keybinds.Action)
	end)
	return shown
end

local function advance()
	local current = talk
	if current == nil or current.closing or current.index == 0 then
		return
	end
	if box.isTyping() then
		box.finish()
		return
	end
	local step = current.steps[current.index]
	if step and step.answers and #step.answers > 0 then
		return -- pick an answer
	end
	if step == nil or step.to == 0 then
		finishTalk()
		return
	end
	UiSounds.play("Tab")
	showLine(step.to)
end

local function pick(answerIndex: number)
	local current = talk
	if current == nil or current.closing then
		return
	end
	if box.isTyping() then
		box.finish()
		return
	end
	local step = current.steps[current.index]
	local answer = if step and step.answers then step.answers[answerIndex] else nil
	if answer == nil then
		return
	end
	if answer.action then
		requestRemote:FireServer("action", answer.action)
	end
	if answer.to == 0 then
		finishTalk()
	else
		showLine(answer.to)
	end
end

showLine = function(index: number)
	local current = talk
	if current == nil then
		return
	end
	current.index = index
	local step = current.steps[index]
	if step == nil then
		finishTalk()
		return
	end
	box.say(withKeys(step.text))
	local options = {}
	if step.answers then
		for _, answer in step.answers do
			table.insert(options, answer.text)
		end
	end
	box.choices(options)
	if step.action then
		requestRemote:FireServer("action", step.action)
	end
end

local function onNextInput(
	_: string,
	state: Enum.UserInputState,
	_input: InputObject
): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin then
		advance()
	end
	return Enum.ContextActionResult.Sink
end

local function onPickInput(
	_: string,
	state: Enum.UserInputState,
	input: InputObject
): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin then
		local index = Hotbar.slotFor(input)
		if index then
			pick(index)
		end
	end
	return Enum.ContextActionResult.Sink
end

local function open(npcId: string, segments: any, model: Model)
	local npc = NpcDefs.get(npcId)
	local steps = Talk.steps(npcId, segments)
	local camera = Workspace.CurrentCamera
	local root = localRoot()
	if npc == nil or #steps == 0 or camera == nil or root == nil then
		requestRemote:FireServer("close")
		return
	end
	if talk then
		return
	end

	-- Face them and stand still.
	local head = headOf(model)
	if head then
		local flat = Vector3.new(head.Position.X, root.Position.Y, head.Position.Z)
		if (flat - root.Position).Magnitude > 0.5 then
			root.CFrame = CFrame.lookAt(root.Position, flat)
		end
	end
	root.AssemblyLinearVelocity = Vector3.zero
	local wasAnchored = root.Anchored
	root.Anchored = true

	local fadeParts = {}
	local character = player.Character
	if character then
		for _, d in character:GetDescendants() do
			if d:IsA("BasePart") then
				table.insert(fadeParts, d)
			end
		end
	end

	local current: Open = {
		npcId = npcId,
		steps = steps,
		index = 0,
		model = model,
		savedCamera = camera.CFrame,
		savedFov = Settings.fieldOfView(), -- not a sprint's wider one
		savedType = camera.CameraType,
		rootWasAnchored = wasAnchored,
		fadeParts = fadeParts,
		closing = false,
	}
	talk = current
	setWindow(true)

	camera.CameraType = Enum.CameraType.Scriptable
	local target = closeUp(model)
	if target then
		tweenCamera(target, CLOSE_UP_FOV)
	end

	ContextActionService:BindActionAtPriority(
		ACTION_NEXT,
		onNextInput,
		false,
		Enum.ContextActionPriority.High.Value + 50,
		Enum.UserInputType.MouseButton2,
		Enum.KeyCode.ButtonA,
		table.unpack(Keybinds.inputs("Jump"))
	)
	ContextActionService:BindActionAtPriority(
		ACTION_PICK,
		onPickInput,
		false,
		Enum.ContextActionPriority.High.Value + 50,
		table.unpack(Hotbar.inputs())
	)

	box.show(npc.name, npc.title)
	UiSounds.play("OpenMenu")
	task.delay(CAMERA_TIME * 0.5, function()
		if talk == current and not current.closing then
			showLine(1)
		end
	end)
end

local function onDialogueEvent(kind: unknown, a: unknown, b: unknown, c: unknown)
	if kind == "open" then
		if
			typeof(a) ~= "string"
			or typeof(b) ~= "table"
			or typeof(c) ~= "Instance"
			or not c:IsA("Model")
		then
			requestRemote:FireServer("close")
			return
		end
		open(a, b, c)
	elseif kind == "close" then
		finishTalk()
	end
end

function DialogueController.start()
	requestRemote = Remotes.get("DialogueRequest")
	box = DialogueBox.new()
	box.next:connect(advance)
	box.chose:connect(pick)
	Remotes.get("DialogueEvent").OnClientEvent:Connect(onDialogueEvent)

	RunService:BindToRenderStep("SekaiDialogue", Enum.RenderPriority.Camera.Value + 1, function()
		local current = talk
		if current == nil then
			return
		end
		-- The mouse stays free to click the buttons, even in camera lock.
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		if not current.closing then
			fadeSelf(current)
		end
	end)

	-- Dying or respawning mid-talk ends it.
	player.CharacterRemoving:Connect(function()
		local current = talk
		if current then
			finishTalk()
		end
	end)
end

return DialogueController
