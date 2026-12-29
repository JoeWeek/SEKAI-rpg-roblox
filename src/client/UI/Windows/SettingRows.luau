--!strict
-- SettingRows: the rows on the Menu's Settings and Graphics pages. Each one
-- changes a setting (UI/Settings) and follows it, so a preset or a save that
-- arrives late shows up straight away.
--
--   SettingRows.slider(page, order, "Music", "musicVolume")
--   SettingRows.toggle(page, order, "Moving leaves", "leaves")
--   SettingRows.choice(page, order, "Effects", "effects", { "Low", "High" })

local Device = require(script.Parent.Parent.Device)
local Settings = require(script.Parent.Parent.Settings)
local Theme = require(script.Parent.Parent.Theme)
local Widgets = require(script.Parent.Parent.Widgets)
local WindowParts = require(script.Parent.WindowParts)

local PHONE = Device.PHONE
local ROW_HEIGHT = if PHONE then 42 else 32
local LABEL_WIDTH = if PHONE then 190 else 170
local AMOUNT_WIDTH = 60
local CHOICE_WIDTH = if PHONE then 330 else 270
local CHOICE_HEIGHT = if PHONE then 38 else 28

local SettingRows = {}

-- An empty row with its name on the left.
function SettingRows.row(parent: Instance, order: number, label: string): Frame
	local row = Widgets.make("Frame", {
		Name = label,
		Size = UDim2.new(1, 0, 0, ROW_HEIGHT),
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Parent = parent,
	})
	local name = Widgets.label(row, label, 14, Theme.TEXT, Theme.FONT_BOLD)
	name.AnchorPoint = Vector2.new(0, 0.5)
	name.Position = UDim2.fromScale(0, 0.5)
	name.Size = UDim2.fromOffset(LABEL_WIDTH, 18)
	return row
end

-- Runs `update` now and whenever `key` changes.
local function follow(key: Settings.Key, update: () -> ())
	update()
	Settings.changed:connect(function(changed)
		if changed == key then
			update()
		end
	end)
end

local function percent(value: number): string
	return `{math.round(value * 100)}%`
end

-- `text` says the value (default: a percentage).
function SettingRows.slider(
	parent: Instance,
	order: number,
	label: string,
	key: Settings.Key,
	text: ((number) -> string)?
)
	local row = SettingRows.row(parent, order, label)
	local amount = Widgets.label(row, "", 13, Theme.MUTED)
	amount.AnchorPoint = Vector2.new(1, 0.5)
	amount.Position = UDim2.fromScale(1, 0.5)
	amount.Size = UDim2.fromOffset(AMOUNT_WIDTH, 18)
	amount.TextXAlignment = Enum.TextXAlignment.Right
	local holder = Widgets.make("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, LABEL_WIDTH, 0.5, 0),
		Size = UDim2.new(1, -LABEL_WIDTH - AMOUNT_WIDTH, 0, 10),
		BackgroundTransparency = 1,
		Parent = row,
	})
	local say = text or percent
	local _, set = WindowParts.slider(holder, 0, function(fraction)
		Settings.set(key, fraction)
	end)
	follow(key, function()
		local value: number = (Settings.get() :: any)[key]
		set(value)
		amount.Text = say(value)
	end)
end

function SettingRows.toggle(parent: Instance, order: number, label: string, key: Settings.Key)
	local row = SettingRows.row(parent, order, label)
	local toggle, set = WindowParts.toggle(row, false, function(state)
		Settings.set(key, state)
	end)
	toggle.AnchorPoint = Vector2.new(1, 0.5)
	toggle.Position = UDim2.fromScale(1, 0.5)
	follow(key, function()
		set((Settings.get() :: any)[key] == true)
	end)
end

-- Choices along the right of a row. Returns the function that marks one.
function SettingRows.choices(
	parent: Instance,
	order: number,
	label: string,
	options: { string },
	onPick: (string) -> ()
): (string?) -> ()
	local row = SettingRows.row(parent, order, label)
	local holder = Widgets.make("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(CHOICE_WIDTH, CHOICE_HEIGHT),
		BackgroundTransparency = 1,
		Parent = row,
	})
	local list = {}
	for _, option in options do
		table.insert(list, { id = option, label = option })
	end
	local _, set = WindowParts.choice(holder, list, onPick)
	return set
end

function SettingRows.choice(
	parent: Instance,
	order: number,
	label: string,
	key: Settings.Key,
	options: { string }
)
	local set = SettingRows.choices(parent, order, label, options, function(id)
		Settings.set(key, id)
	end)
	follow(key, function()
		set((Settings.get() :: any)[key])
	end)
end

return SettingRows
