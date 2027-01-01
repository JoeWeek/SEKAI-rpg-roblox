--!strict
-- The Menu's Controls page: every action with its key and a second one.
-- Click a key, then press the new one. A mouse button works too: right or
-- middle click anywhere, or left click the same box again. Backspace leaves
-- the box empty, and a click somewhere else keeps what it was.
--
-- UI/Keybinds holds the keys, and says what happens when one was taken.

local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")

local Keybinds = require(script.Parent.Parent.Keybinds)
local Theme = require(script.Parent.Parent.Theme)
local Widgets = require(script.Parent.Parent.Widgets)
local WindowParts = require(script.Parent.WindowParts)

type Action = Keybinds.Action

local GROUPS: { { title: string, actions: { Action } } } = {
	{
		title = "Combat",
		actions = { "Attack", "Throw", "Skill", "Ultimate", "Dodge", "Sword" },
	},
	{
		title = "Moving",
		actions = { "Forward", "Back", "Left", "Right", "Jump", "Sprint", "CameraLock" },
	},
	{
		title = "World",
		actions = { "Interact", "AcceptInvite", "DeclineInvite" },
	},
	{
		title = "Hotbar",
		actions = {
			"Hotbar1",
			"Hotbar2",
			"Hotbar3",
			"Hotbar4",
			"Hotbar5",
			"Hotbar6",
			"Hotbar7",
			"Hotbar8",
			"Hotbar9",
			"Hotbar10",
		},
	},
	{
		title = "Windows",
		actions = { "Menu", "Inventory", "Profile", "Skills", "Quests", "Map" },
	},
}

local ROW_HEIGHT = 32
local ROW_GAP = 4
local BOX_WIDTH = 104
local BOX_HEIGHT = 26
local BOX_GAP = 8
local FOOTER_HEIGHT = 30
local CAPTURE = "SekaiRebind"

local ControlsPage = {}

-- Fills `page`. Returns the function that gives up a change in progress.
function ControlsPage.build(page: GuiObject): () -> ()
	local list = Widgets.make("ScrollingFrame", {
		Name = "Keys",
		Size = UDim2.new(1, 0, 1, -(FOOTER_HEIGHT + 14)),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = Theme.SILVER,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		LayoutOrder = 1,
		Parent = page,
	})
	Widgets.list(list, Enum.FillDirection.Vertical, ROW_GAP)
	Widgets.make("UIPadding", {
		PaddingLeft = UDim.new(0, 1),
		PaddingRight = UDim.new(0, 14),
		PaddingBottom = UDim.new(0, 2),
		Parent = list,
	})

	local footer = Widgets.make("Frame", {
		Name = "Footer",
		Size = UDim2.new(1, 0, 0, FOOTER_HEIGHT),
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = page,
	})
	-- Says what's going on while a key is being changed; empty otherwise.
	local note = Widgets.label(footer, "", 13, Theme.MUTED)
	note.AnchorPoint = Vector2.new(0, 0.5)
	note.Position = UDim2.fromScale(0, 0.5)
	note.Size = UDim2.new(1, -160, 1, 0)
	note.TextWrapped = true
	local function say(text: string?, bad: boolean?)
		note.Text = text or ""
		note.TextColor3 = if bad then Theme.BAD else Theme.MUTED
	end

	-- Changing a key ----------------------------------------------------------

	type Box = {
		action: Action,
		slot: number,
		button: TextButton,
		stroke: UIStroke,
		draw: () -> (),
	}
	local listening: Box? = nil
	local clicks: RBXScriptConnection? = nil

	local function stop()
		local box = listening
		if box == nil then
			return
		end
		listening = nil
		ContextActionService:UnbindAction(CAPTURE)
		if clicks then
			clicks:Disconnect()
			clicks = nil
		end
		box.draw()
	end

	local function choose(key: Enum.KeyCode)
		local box = listening
		if box == nil then
			return
		end
		local ok, text = Keybinds.set(box.action, box.slot, key)
		if ok then
			stop()
		end
		say(text, not ok)
	end

	local function onKey(_: string, state: Enum.UserInputState, input: InputObject)
		local box = listening
		if box and state == Enum.UserInputState.Begin then
			if input.KeyCode == Enum.KeyCode.Backspace then
				Keybinds.clear(box.action, box.slot)
				stop()
				say(nil)
			elseif input.KeyCode ~= Keybinds.NONE then
				choose(input.KeyCode)
			end
		end
		return Enum.ContextActionResult.Sink
	end

	local function listen(box: Box)
		stop()
		listening = box
		box.draw()
		say(`Press a key or mouse button for {Keybinds.name(box.action)}. Backspace clears it.`)
		-- Above every other key binding (menus, combat), so the key only
		-- goes here.
		ContextActionService:BindActionAtPriority(
			CAPTURE,
			onKey,
			false,
			Enum.ContextActionPriority.High.Value + 100,
			Enum.UserInputType.Keyboard
		)
		clicks = UserInputService.InputBegan:Connect(function(input)
			local kind = input.UserInputType
			if
				kind == Enum.UserInputType.MouseButton2
				or kind == Enum.UserInputType.MouseButton3
			then
				choose(Keybinds.keyOf(input))
			elseif kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
				-- Left click on the box itself picks it (Activated, below).
				local screen = page:FindFirstAncestorOfClass("ScreenGui")
				if
					screen
					and not WindowParts.isOver(screen, box.button, WindowParts.pointer(input))
				then
					stop()
					say(nil)
				end
			end
		end)
	end

	-- The list ----------------------------------------------------------------

	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end

	local function makeBox(row: Frame, action: Action, slot: number)
		local button = Widgets.make("TextButton", {
			Name = `Key{slot}`,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -(Keybinds.SLOTS - slot) * (BOX_WIDTH + BOX_GAP) - 1, 0.5, 0),
			Size = UDim2.fromOffset(BOX_WIDTH, BOX_HEIGHT),
			BackgroundColor3 = Theme.TRACK,
			AutoButtonColor = false,
			TextSize = 13,
			FontFace = Theme.FONT_BOLD,
			Parent = row,
		})
		Widgets.corner(button, 4)
		local stroke = Widgets.stroke(button, Theme.SILVER, 1, 0.6)
		local box: Box
		local function draw()
			local active = listening == box
			local key = Keybinds.key(action, slot)
			button.Text = if active then "..." else Keybinds.text(key)
			button.TextColor3 = if key == Keybinds.NONE and not active
				then Theme.DIM
				else Theme.TEXT
			stroke.Color = if active then Theme.ACCENT else Theme.SILVER
			stroke.Transparency = if active then 0 else 0.6
		end
		box = { action = action, slot = slot, button = button, stroke = stroke, draw = draw }
		draw()
		Keybinds.changed:connect(draw)
		button.MouseEnter:Connect(function()
			if listening ~= box then
				stroke.Transparency = 0.15
			end
		end)
		button.MouseLeave:Connect(draw)
		button.Activated:Connect(function(input: InputObject?)
			if listening ~= box then
				listen(box)
			elseif input and input.UserInputType == Enum.UserInputType.MouseButton1 then
				choose(Enum.KeyCode.MouseLeftButton)
			else
				stop()
				say(nil)
			end
		end)
	end

	for _, group in GROUPS do
		Widgets.titleRule(list, group.title, nextOrder())
		for _, action: Action in group.actions do
			local row = Widgets.make("Frame", {
				Name = action,
				Size = UDim2.new(1, 0, 0, ROW_HEIGHT),
				BackgroundTransparency = 1,
				LayoutOrder = nextOrder(),
				Parent = list,
			})
			local name = Widgets.label(row, Keybinds.name(action), 14, Theme.TEXT, Theme.FONT_BOLD)
			name.AnchorPoint = Vector2.new(0, 0.5)
			name.Position = UDim2.fromScale(0, 0.5)
			name.Size = UDim2.new(1, -Keybinds.SLOTS * (BOX_WIDTH + BOX_GAP), 0, 18)
			for slot = 1, Keybinds.SLOTS do
				makeBox(row, action, slot)
			end
		end
	end

	local reset = Widgets.make("TextButton", {
		Name = "Reset",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -1, 0.5, 0),
		Size = UDim2.fromOffset(150, 28),
		BackgroundColor3 = Theme.TRACK,
		AutoButtonColor = false,
		Text = "Reset to defaults",
		TextSize = 13,
		FontFace = Theme.FONT_BOLD,
		TextColor3 = Theme.TEXT,
		Parent = footer,
	})
	Widgets.corner(reset, 4)
	local resetStroke = Widgets.stroke(reset, Theme.SILVER, 1, 0.5)
	reset.MouseEnter:Connect(function()
		resetStroke.Transparency = 0.15
	end)
	reset.MouseLeave:Connect(function()
		resetStroke.Transparency = 0.5
	end)
	reset.Activated:Connect(function()
		stop()
		Keybinds.reset()
		say(nil)
	end)

	return function()
		stop()
		say(nil)
	end
end

return ControlsPage
