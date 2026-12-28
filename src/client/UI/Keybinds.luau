--!strict
-- Keybinds: the keyboard key for each action a player can change (Menu ->
-- Controls). Kept for this session only for now, like Settings; saving them
-- comes later.
--
--   Keybinds.get("Interact")                 -> Enum.KeyCode.G
--   Keybinds.set("Interact", Enum.KeyCode.H) -> true (swaps keys if another
--                                               action had H)
--   Keybinds.reset()
--   Keybinds.changed:connect(function() ... end)   fires after any change
--   Keybinds.text(Enum.KeyCode.LeftShift)    -> "Shift"
--   Keybinds.label(keycap, "Interact")       keeps a keycap's text in step
--
-- Mouse buttons, the hotbar numbers and gamepad buttons stay fixed.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Signal = require(ReplicatedStorage.Shared.Signal)

export type Action =
	"Interact"
	| "Throw"
	| "Skill"
	| "Ultimate"
	| "Dodge"
	| "Sword"
	| "Sprint"
	| "CameraLock"
	| "Inventory"
	| "Profile"
	| "Skills"
	| "Map"
	| "Menu"
	| "AcceptInvite"
	| "DeclineInvite"

local DEFAULTS: { [Action]: Enum.KeyCode } = {
	-- Interact talks to NPCs, uses the furnace and the quest board, picks
	-- things up and closes the small windows those open.
	Interact = Config.INTERACT.KEY,
	Throw = Enum.KeyCode.F,
	Skill = Enum.KeyCode.E,
	Ultimate = Enum.KeyCode.R,
	Dodge = Enum.KeyCode.Q,
	Sword = Enum.KeyCode.Z,
	Sprint = Enum.KeyCode.LeftShift,
	CameraLock = Enum.KeyCode.LeftAlt,
	Inventory = Enum.KeyCode.I,
	Profile = Enum.KeyCode.C,
	Skills = Enum.KeyCode.K,
	Map = Enum.KeyCode.M,
	Menu = Enum.KeyCode.Tab,
	-- Only while someone's invitation to a party is on screen.
	AcceptInvite = Enum.KeyCode.Y,
	DeclineInvite = Enum.KeyCode.N,
}
table.freeze(DEFAULTS)

-- Keys the game or Roblox already uses for something you can't move:
-- walking and jumping, the hotbar, chat, closing windows and Roblox's menu.
local RESERVED: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.W] = "walking",
	[Enum.KeyCode.A] = "walking",
	[Enum.KeyCode.S] = "walking",
	[Enum.KeyCode.D] = "walking",
	[Enum.KeyCode.Up] = "walking",
	[Enum.KeyCode.Down] = "walking",
	[Enum.KeyCode.Left] = "walking",
	[Enum.KeyCode.Right] = "walking",
	[Enum.KeyCode.Space] = "jumping",
	[Enum.KeyCode.One] = "the hotbar",
	[Enum.KeyCode.Two] = "the hotbar",
	[Enum.KeyCode.Three] = "the hotbar",
	[Enum.KeyCode.Four] = "the hotbar",
	[Enum.KeyCode.Five] = "the hotbar",
	[Enum.KeyCode.Six] = "the hotbar",
	[Enum.KeyCode.Seven] = "the hotbar",
	[Enum.KeyCode.Eight] = "the hotbar",
	[Enum.KeyCode.Nine] = "the hotbar",
	[Enum.KeyCode.Zero] = "the hotbar",
	[Enum.KeyCode.Slash] = "chat",
	[Enum.KeyCode.Return] = "chat",
	[Enum.KeyCode.Backspace] = "closing windows",
	[Enum.KeyCode.Escape] = "Roblox's menu",
	[Enum.KeyCode.F9] = "Roblox's console",
	[Enum.KeyCode.F11] = "full screen",
	[Enum.KeyCode.None] = "nothing",
}

-- Names for keys whose character isn't a good label.
local NAMES: { [Enum.KeyCode]: string } = {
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
}

local keys: { [Action]: Enum.KeyCode } = table.clone(DEFAULTS)

local Keybinds = {}

-- Every action, in the order the Controls page lists them.
Keybinds.ACTIONS = table.freeze({
	"Throw",
	"Skill",
	"Ultimate",
	"Dodge",
	"Interact",
	"Sprint",
	"Sword",
	"CameraLock",
	"Inventory",
	"Profile",
	"Skills",
	"Map",
	"Menu",
	"AcceptInvite",
	"DeclineInvite",
} :: { Action })

-- Fires after any key changes.
Keybinds.changed = Signal.new() :: Signal.Signal<>

function Keybinds.get(action: Action): Enum.KeyCode
	return keys[action]
end

function Keybinds.isAction(name: string): boolean
	return DEFAULTS[name :: Action] ~= nil
end

-- Why `key` can't be bound, or nil if it can.
function Keybinds.reserved(key: Enum.KeyCode): string?
	return RESERVED[key]
end

-- Binds `key` to `action`. If another action had that key, the two swap.
-- Returns false (and the reason) for a key the game keeps for itself.
function Keybinds.set(action: Action, key: Enum.KeyCode): (boolean, string?)
	local reason = RESERVED[key]
	if reason then
		return false, reason
	end
	local old = keys[action]
	if old == key then
		return true, nil
	end
	for other, otherKey in keys do
		if otherKey == key then
			keys[other :: Action] = old
		end
	end
	keys[action] = key
	Keybinds.changed:fire()
	return true, nil
end

function Keybinds.reset()
	keys = table.clone(DEFAULTS)
	Keybinds.changed:fire()
end

-- What a key is called on a keycap.
function Keybinds.text(key: Enum.KeyCode): string
	local name = NAMES[key]
	if name then
		return name
	end
	local char = UserInputService:GetStringForKeyCode(key)
	if char ~= "" and char:match("^%S+$") then
		return char:upper()
	end
	return key.Name
end

-- Keeps `cap.Text` showing the action's key (through `format`, e.g.
-- "%s / RMB"), until the label is destroyed. Returns the function that
-- writes the text, for putting it back after showing something else.
function Keybinds.label(cap: TextLabel, action: Action, format: string?): () -> ()
	local function update()
		local text = Keybinds.text(keys[action])
		cap.Text = if format then string.format(format, text) else text
	end
	update()
	local disconnect = Keybinds.changed:connect(update)
	cap.Destroying:Connect(disconnect)
	return update
end

return Keybinds
