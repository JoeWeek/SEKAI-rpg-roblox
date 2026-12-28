--!strict
-- RobloxKeys: puts the player's keys (Menu -> Controls) on the actions that
-- Roblox's own player scripts handle: walking, jumping and camera lock.
--
-- Those scripts listen through InputBindings in PlayerModule.InputContexts,
-- so changing a binding's key is all it takes. Roblox's gamepad, touch and
-- thumbstick bindings are left alone. A few of Roblox's keys do something
-- else (I and O zoom, the left and right arrows turn the camera): those are
-- switched off for as long as the player uses that key for one of ours.
--
--   RobloxKeys.find()                    the PlayerModule (waits for it)
--   RobloxKeys.waitForPath(root, {...})  root.a.b.c, or nil
--   RobloxKeys.start(playerModule)       from CameraController

local Players = game:GetService("Players")
local StarterPlayer = game:GetService("StarterPlayer")

script.Parent.Parent:WaitForChild("UI"):WaitForChild("Keybinds")
local Keybinds = require(script.Parent.Parent.UI.Keybinds)

local FIND_TIMEOUT = 15 -- seconds to wait for Roblox's player scripts

-- Which side of a "walk" binding each action is.
local WALK: { [string]: Keybinds.Action } = {
	Up = "Forward",
	Down = "Back",
	Left = "Left",
	Right = "Right",
}

local RobloxKeys = {}

-- Waits for `root`.a.b.c..., giving up after FIND_TIMEOUT.
function RobloxKeys.waitForPath(root: Instance, path: { string }): Instance?
	local current: Instance? = root
	for _, name in path do
		if current == nil then
			return nil
		end
		current = current:WaitForChild(name, FIND_TIMEOUT)
	end
	return current
end

-- Roblox's default player scripts live in PlayerScripts or, newer, in
-- StarterPlayer on the client.
function RobloxKeys.find(): Instance?
	local deadline = os.clock() + FIND_TIMEOUT
	repeat
		local playerScripts = Players.LocalPlayer:FindFirstChild("PlayerScripts")
		local found = (if playerScripts then playerScripts:FindFirstChild("PlayerModule") else nil)
			or StarterPlayer:FindFirstChild("PlayerModule")
		if found then
			return found
		end
		task.wait(0.2)
	until os.clock() > deadline
	return nil
end

-- The two keyboard bindings of an action, made if Roblox has only one.
local function keyboardBindings(action: Instance): { InputBinding }
	local list: { InputBinding } = {}
	for _, name in { "KeyboardPrimaryBinding", "KeyboardBinding", "KeyboardSecondaryBinding" } do
		local binding = action:FindFirstChild(name)
		if binding and binding:IsA("InputBinding") then
			table.insert(list, binding)
		end
	end
	while #list < Keybinds.SLOTS do
		local made = Instance.new("InputBinding")
		made.Name = "SekaiKeyboardBinding"
		made.Parent = action
		table.insert(list, made)
	end
	return list
end

function RobloxKeys.start(playerModule: Instance)
	local function find(context: string, action: string): Instance?
		local found = RobloxKeys.waitForPath(playerModule, { "InputContexts", context, action })
		if found == nil then
			warn(`[SEKAI] Roblox's {action} not found; its keys stay as they are`)
		end
		return found
	end

	-- What to do on every change of keys.
	local updates: { () -> () } = {}

	local move = find("CharacterContext", "MoveAction")
	if move then
		local bindings = keyboardBindings(move)
		table.insert(updates, function()
			for slot, binding in bindings do
				for side, action: Keybinds.Action in WALK do
					(binding :: any)[side] = Keybinds.key(action, slot)
				end
			end
		end)
	end

	local function simple(context: string, name: string, action: Keybinds.Action)
		local target = find(context, name)
		if target then
			local bindings = keyboardBindings(target)
			table.insert(updates, function()
				for slot, binding in bindings do
					binding.KeyCode = Keybinds.key(action, slot)
				end
			end)
		end
	end
	simple("CharacterContext", "JumpAction", "Jump")
	-- Roblox's Shift Lock, which sits on Shift by default.
	simple("CameraContext", "MouseLockSwitchAction", "CameraLock")

	-- Roblox's extra camera keys give way to the player's.
	local extras: { [string]: { string } } = {
		CameraZoomAction = { "Up", "Down" },
		CameraRotationAction = { "Left", "Right" },
	}
	for name, sides in extras do
		local target = find("CameraContext", name)
		local binding: any = if target then target:FindFirstChild("KeyboardBinding") else nil
		if binding == nil or not binding:IsA("InputBinding") then
			continue
		end
		for _, side in sides do
			local own: Enum.KeyCode = binding[side]
			table.insert(updates, function()
				binding[side] = if Keybinds.owner(own) then Keybinds.NONE else own
			end)
		end
	end

	local function update()
		for _, run in updates do
			run()
		end
	end
	update()
	Keybinds.changed:connect(update)
end

return RobloxKeys
