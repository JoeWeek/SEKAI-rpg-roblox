--!strict
-- Keybinds: the keys for each action (Menu -> Controls). Every action has a
-- main key and a second one, and either can be a mouse button. The actions,
-- their defaults and the keys Roblox keeps are in Shared/PlayerSettings;
-- SettingsController loads and saves the player's.
--
--   Keybinds.first("Interact")               -> Enum.KeyCode.G (or nil)
--   Keybinds.inputs("Dodge", "Jump")         every key of these actions, the
--                                            way ContextActionService takes them
--   Keybinds.matches("Dodge", input)         was this input one of its keys?
--   Keybinds.set("Dodge", 1, Enum.KeyCode.H) -> true (swaps keys if another
--                                               action had H)
--   Keybinds.changed:connect(function() ... end)   fires after any change
--   Keybinds.text(Enum.KeyCode.LeftShift)    -> "Shift"
--   Keybinds.label(keycap, "Interact")       keeps a keycap's text in step,
--                                            and hides it for touch players
--                                            (or says a third argument, the
--                                            name of their button)
--
-- Gamepad buttons stay fixed: whatever binds an action adds its own.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local PlayerSettings = require(ReplicatedStorage.Shared.PlayerSettings)
local Signal = require(ReplicatedStorage.Shared.Signal)
local Types = require(ReplicatedStorage.Shared.Types)
local Device = require(script.Parent.Device)

export type Action = PlayerSettings.Action

local NONE = PlayerSettings.NONE
local SLOTS = PlayerSettings.KEY_SLOTS

-- What each action is called on the Controls page.
local NAMES_OF_ACTIONS: { [Action]: string } = {
	Attack = "Attack",
	Throw = "Sword Throw",
	Skill = "Ground Slam",
	Ultimate = "Whirlwind",
	Dodge = "Dodge",
	Sword = "Draw / sheathe",
	Forward = "Walk forward",
	Back = "Walk back",
	Left = "Walk left",
	Right = "Walk right",
	Jump = "Jump",
	Sprint = "Sprint",
	CameraLock = "Camera lock",
	Interact = "Interact / pick up",
	Hotbar1 = "Slot 1 (weapon)",
	Hotbar2 = "Slot 2",
	Hotbar3 = "Slot 3",
	Hotbar4 = "Slot 4",
	Hotbar5 = "Slot 5",
	Hotbar6 = "Slot 6",
	Hotbar7 = "Slot 7",
	Hotbar8 = "Slot 8",
	Hotbar9 = "Slot 9",
	Hotbar10 = "Slot 10",
	Inventory = "Inventory",
	Profile = "Profile",
	Skills = "Skills",
	Quests = "Quests",
	Map = "Map",
	Menu = "Menu",
	AcceptInvite = "Join a party",
	DeclineInvite = "Turn down a party",
}

-- Names for keys whose character isn't a good label.
local KEY_NAMES: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.MouseLeftButton] = "LMB",
	[Enum.KeyCode.MouseRightButton] = "RMB",
	[Enum.KeyCode.MouseMiddleButton] = "MMB",
	[Enum.KeyCode.Space] = "Space",
	[Enum.KeyCode.Up] = "↑",
	[Enum.KeyCode.Down] = "↓",
	[Enum.KeyCode.Left] = "←",
	[Enum.KeyCode.Right] = "→",
	[Enum.KeyCode.LeftShift] = "Shift",
	[Enum.KeyCode.RightShift] = "R-Shift",
	[Enum.KeyCode.LeftAlt] = "Alt",
	[Enum.KeyCode.RightAlt] = "R-Alt",
	[Enum.KeyCode.LeftControl] = "Ctrl",
	[Enum.KeyCode.RightControl] = "R-Ctrl",
	[Enum.KeyCode.Tab] = "Tab",
	[Enum.KeyCode.CapsLock] = "Caps",
	[Enum.KeyCode.Backquote] = "`",
	[Enum.KeyCode.Insert] = "Ins",
	[Enum.KeyCode.Delete] = "Del",
	[Enum.KeyCode.Home] = "Home",
	[Enum.KeyCode.End] = "End",
	[Enum.KeyCode.PageUp] = "PgUp",
	[Enum.KeyCode.PageDown] = "PgDn",
	[Enum.KeyCode.KeypadZero] = "Num 0",
	[Enum.KeyCode.KeypadOne] = "Num 1",
	[Enum.KeyCode.KeypadTwo] = "Num 2",
	[Enum.KeyCode.KeypadThree] = "Num 3",
	[Enum.KeyCode.KeypadFour] = "Num 4",
	[Enum.KeyCode.KeypadFive] = "Num 5",
	[Enum.KeyCode.KeypadSix] = "Num 6",
	[Enum.KeyCode.KeypadSeven] = "Num 7",
	[Enum.KeyCode.KeypadEight] = "Num 8",
	[Enum.KeyCode.KeypadNine] = "Num 9",
	[Enum.KeyCode.KeypadPeriod] = "Num .",
	[Enum.KeyCode.KeypadDivide] = "Num /",
	[Enum.KeyCode.KeypadMultiply] = "Num *",
	[Enum.KeyCode.KeypadMinus] = "Num -",
	[Enum.KeyCode.KeypadPlus] = "Num +",
	[Enum.KeyCode.KeypadEnter] = "Num Ent",
	[Enum.KeyCode.KeypadEquals] = "Num =",
}

-- Mouse buttons as KeyCodes (what's saved, and what InputBindings take) and
-- as input types (what ContextActionService takes).
local MOUSE_INPUTS: { [Enum.KeyCode]: Enum.UserInputType } = {
	[Enum.KeyCode.MouseLeftButton] = Enum.UserInputType.MouseButton1,
	[Enum.KeyCode.MouseRightButton] = Enum.UserInputType.MouseButton2,
	[Enum.KeyCode.MouseMiddleButton] = Enum.UserInputType.MouseButton3,
}
local MOUSE_KEYS: { [Enum.UserInputType]: Enum.KeyCode } = {}
for key, inputType in MOUSE_INPUTS do
	MOUSE_KEYS[inputType] = key
end

local function defaults(): { [Action]: { Enum.KeyCode } }
	local copy: { [Action]: { Enum.KeyCode } } = {}
	for action: Action, list in PlayerSettings.DEFAULT_KEYS do
		copy[action] = table.clone(list)
	end
	return copy
end

local keys = defaults()

local Keybinds = {}

Keybinds.NONE = NONE
Keybinds.SLOTS = SLOTS

-- Fires after any key changes.
Keybinds.changed = Signal.new() :: Signal.Signal<>

-- Reading ---------------------------------------------------------------------

-- The key in one spot (1 the main key, 2 the second); NONE if it's empty.
function Keybinds.key(action: Action, slot: number): Enum.KeyCode
	return keys[action][slot]
end

-- The key to show for an action: its main one, or its second if that's empty.
function Keybinds.first(action: Action): Enum.KeyCode?
	for _, key in keys[action] do
		if key ~= NONE then
			return key
		end
	end
	return nil
end

-- Every key of these actions, for ContextActionService:BindAction.
function Keybinds.inputs(...: Action): { Enum.KeyCode | Enum.UserInputType }
	local list: { Enum.KeyCode | Enum.UserInputType } = {}
	local actions: { Action } = { ... }
	for _, action: Action in actions do
		for _, key in keys[action] do
			if key ~= NONE then
				table.insert(list, MOUSE_INPUTS[key] or key)
			end
		end
	end
	return list
end

function Keybinds.isMouse(key: Enum.KeyCode): boolean
	return MOUSE_INPUTS[key] ~= nil
end

-- The key or mouse button behind an input.
function Keybinds.keyOf(input: InputObject): Enum.KeyCode
	return MOUSE_KEYS[input.UserInputType] or input.KeyCode
end

function Keybinds.matches(action: Action, input: InputObject): boolean
	local key = Keybinds.keyOf(input)
	return key ~= NONE and table.find(keys[action], key) ~= nil
end

-- What a bound action should return: keys stop here, but mouse buttons go
-- on, so the camera still turns and click detectors still work.
function Keybinds.sink(input: InputObject): Enum.ContextActionResult
	return if MOUSE_KEYS[input.UserInputType]
		then Enum.ContextActionResult.Pass
		else Enum.ContextActionResult.Sink
end

-- The action a key belongs to, if any.
function Keybinds.owner(key: Enum.KeyCode): (Action?, number)
	if key ~= NONE then
		for action: Action, list in keys do
			local slot = table.find(list, key)
			if slot then
				return action, slot
			end
		end
	end
	return nil, 0
end

function Keybinds.name(action: Action): string
	return NAMES_OF_ACTIONS[action]
end

-- Changing --------------------------------------------------------------------

-- Puts `key` in a spot. If another action had it, that action gets what was
-- in this spot. Returns false for a key that's kept for something else.
-- The text says anything the player should know ("Swapped with Dodge.").
function Keybinds.set(action: Action, slot: number, key: Enum.KeyCode): (boolean, string?)
	local reason = PlayerSettings.reserved(key)
	if reason then
		return false, `{Keybinds.text(key)} is kept for {reason}.`
	end
	local old = keys[action][slot]
	if old == key then
		return true, nil
	end
	local note: string? = nil
	local owner, ownerSlot = Keybinds.owner(key)
	keys[action][slot] = key
	if owner then
		local other: Action = owner :: any
		keys[other][ownerSlot] = old
		if other ~= action then
			local name = NAMES_OF_ACTIONS[other]
			note = if Keybinds.first(other) == nil
				then `{name} has no key now.`
				elseif old ~= NONE then `Swapped with {name}.`
				else `Taken from {name}.`
		end
	end
	Keybinds.changed:fire()
	return true, note
end

function Keybinds.clear(action: Action, slot: number)
	if keys[action][slot] ~= NONE then
		keys[action][slot] = NONE
		Keybinds.changed:fire()
	end
end

function Keybinds.reset()
	keys = defaults()
	Keybinds.changed:fire()
end

-- Saving ----------------------------------------------------------------------

-- Takes over saved keys. A default that the player has given to something
-- else (or that a new action would take from them) stays empty.
function Keybinds.load(saved: { [string]: string })
	local loaded = defaults()
	local taken: { [Enum.KeyCode]: boolean } = {}
	local chosen: { [string]: boolean } = {}
	for action, list in loaded do
		for slot = 1, SLOTS do
			local spot = PlayerSettings.keySpot(action, slot)
			local name = saved[spot]
			local key = if name then PlayerSettings.keyNamed(name) else nil
			if key then
				chosen[spot] = true
				list[slot] = if taken[key] then NONE else key
				if key ~= NONE then
					taken[key] = true
				end
			end
		end
	end
	for action, list in loaded do
		for slot = 1, SLOTS do
			if not chosen[PlayerSettings.keySpot(action, slot)] and taken[list[slot]] then
				list[slot] = NONE
			end
		end
	end
	keys = loaded
	Keybinds.changed:fire()
end

-- Writes the keys that differ from the defaults into `saved`.
function Keybinds.save(saved: Types.SavedSettings)
	for action: Action, list in keys do
		for slot = 1, SLOTS do
			if list[slot] ~= PlayerSettings.DEFAULT_KEYS[action][slot] then
				saved.keys[PlayerSettings.keySpot(action, slot)] = list[slot].Name
			end
		end
	end
end

-- Showing ---------------------------------------------------------------------

-- What a key is called on a keycap.
function Keybinds.text(key: Enum.KeyCode): string
	if key == NONE then
		return "–"
	end
	local name = KEY_NAMES[key]
	if name then
		return name
	end
	local char = UserInputService:GetStringForKeyCode(key)
	if char ~= "" and char:match("^%S+$") then
		return char:upper()
	end
	return key.Name
end

-- What an action's keycap says.
function Keybinds.textFor(action: Action): string
	return Keybinds.text(Keybinds.first(action) or NONE)
end

-- Keeps `cap.Text` showing the action's key until the label is destroyed.
-- There are no keys to show while someone plays by touch.
function Keybinds.label(cap: TextLabel, action: Action, touchName: string?)
	local function update()
		local byTouch = Device.byTouch()
		cap.Text = if byTouch and touchName then touchName else Keybinds.textFor(action)
		cap.Visible = touchName ~= nil or not byTouch
	end
	update()
	cap.Destroying:Connect(Keybinds.changed:connect(update))
	cap.Destroying:Connect(Device.changed:connect(update))
end

return Keybinds
