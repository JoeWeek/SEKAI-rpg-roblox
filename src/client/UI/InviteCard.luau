--!strict
-- InviteCard: someone asks you into their dungeon party. Who, how many are
-- in, and two buttons that also have keys (Menu -> Controls), so you can
-- answer in the middle of a fight. It goes away when its time runs out.
--
-- With several invitations at once, the last one shows first.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Keep = require(ReplicatedStorage.Shared.Dungeon.Keep)
local PartyRules = require(ReplicatedStorage.Shared.Dungeon.PartyRules)
local Device = require(script.Parent.Device)
local Keybinds = require(script.Parent.Keybinds)
local PartyParts = require(script.Parent.PartyParts)
local Popup = require(script.Parent.Popup)
local Theme = require(script.Parent.Theme)
local UiSounds = require(script.Parent.UiSounds)
local Widgets = require(script.Parent.Widgets)

export type InviteCard = {
	add: (invitation: PartyRules.Invitation) -> (),
	remove: (from: number) -> (), -- it was taken back
	clear: () -> (),
}

local WIDTH = 380
local BUTTON_HEIGHT = if Device.TOUCH then 46 else 32
local HEIGHT = 104 + BUTTON_HEIGHT
local TOP = if Device.PHONE then 100 else 140 -- below the short notes at the top of the screen
local FACE = 64
local ACTION = "SekaiPartyInvite"
local SLIDE = TweenInfo.new(0.35, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)

local make = Widgets.make

local InviteCard = {}

local function keyButton(parent: Instance, text: string, action: Keybinds.Action, accent: boolean)
	local button = Popup.button(parent, text, accent)
	button.Text = ""
	button.Size = UDim2.new(0.5, -5, 1, 0)
	Widgets.list(
		button,
		Enum.FillDirection.Horizontal,
		9,
		Enum.HorizontalAlignment.Center,
		Enum.VerticalAlignment.Center
	)
	local label = Widgets.label(button, text, 15, Theme.TITLE, Theme.FONT_BOLD)
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromOffset(0, 20)
	label.LayoutOrder = 1
	local cap = Widgets.keycap(button, "")
	Keybinds.label(cap, action)
	cap.LayoutOrder = 2
	return button
end

function InviteCard.new(level: () -> number, answer: (from: number, yes: boolean) -> ()): InviteCard
	local gui = make("ScreenGui", {
		Name = "PartyInvite",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 20, -- over the windows
		Enabled = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
	local holder = make("Frame", {
		Name = "Holder",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, TOP),
		Size = UDim2.fromOffset(WIDTH, HEIGHT),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	Widgets.autoScale(holder, Widgets.HUD_DESIGN_HEIGHT, Widgets.HUD_MIN_SCALE)
	local box, content = Widgets.panel(holder, "Box", true)
	box.Size = UDim2.fromScale(1, 1)
	box.Active = true
	box.BackgroundTransparency = 0

	local face = PartyParts.face(content, FACE)
	face.Position = UDim2.fromOffset(14, 14)
	local name = Widgets.label(content, "", 18, Theme.TITLE, Theme.FONT_TITLE)
	name.Position = UDim2.fromOffset(FACE + 28, 14)
	name.Size = UDim2.new(1, -(FACE + 42), 0, 24)
	name.TextTruncate = Enum.TextTruncate.AtEnd
	local where = Widgets.label(content, "", 15, Theme.TEXT, Theme.FONT_BOLD)
	where.RichText = true
	where.Position = UDim2.fromOffset(FACE + 28, 38)
	where.Size = UDim2.new(1, -(FACE + 42), 0, 20)

	-- A diamond for each seat, the taken ones lit.
	local pips: { Frame } = {}
	for index = 1, Keep.SEATS do
		local pip = Widgets.diamond(content, 8, Theme.TRACK, Theme.SILVER)
		pip.Position = UDim2.fromOffset(FACE + 30 + (index - 1) * 18, 64)
		pips[index] = pip
	end

	local buttons = make("Frame", {
		Name = "Buttons",
		Position = UDim2.fromOffset(14, 88),
		Size = UDim2.new(1, -28, 0, BUTTON_HEIGHT),
		BackgroundTransparency = 1,
		Parent = content,
	})
	local join = keyButton(buttons, "Join", "AcceptInvite", true)
	local decline = keyButton(buttons, "Not now", "DeclineInvite", false)
	decline.AnchorPoint = Vector2.new(1, 0)
	decline.Position = UDim2.fromScale(1, 0)

	local track, setTime = PartyParts.timeLine(content)
	track.AnchorPoint = Vector2.new(0.5, 1)
	track.Position = UDim2.new(0.5, 0, 1, -7)
	track.Size = UDim2.new(1, -28, 0, 4)

	local waiting: { PartyRules.Invitation } = {}
	local running: RBXScriptConnection? = nil
	local shown: PartyRules.Invitation? = nil

	local show: () -> ()

	local function drop(from: number)
		for index = #waiting, 1, -1 do
			if waiting[index].from == from then
				table.remove(waiting, index)
			end
		end
		show()
	end

	local function say(yes: boolean)
		local now = shown
		if now then
			UiSounds.play(if yes then "Confirm" else "Close")
			answer(now.from, yes)
			drop(now.from)
		end
	end
	join.Activated:Connect(function()
		say(true)
	end)
	decline.Activated:Connect(function()
		say(false)
	end)

	local function bind()
		ContextActionService:UnbindAction(ACTION)
		if shown == nil then
			return
		end
		ContextActionService:BindActionAtPriority(
			ACTION,
			function(_, state, input: InputObject)
				if state == Enum.UserInputState.Begin then
					say(Keybinds.matches("AcceptInvite", input))
				end
				return Keybinds.sink(input)
			end,
			false,
			Enum.ContextActionPriority.High.Value + 2,
			table.unpack(Keybinds.inputs("AcceptInvite", "DeclineInvite"))
		)
	end
	Keybinds.changed:connect(bind)

	-- Shows the newest invitation, or nothing.
	show = function()
		local now = waiting[#waiting]
		if now == shown then
			return
		end
		shown = now
		bind()
		gui.Enabled = now ~= nil
		if now == nil then
			if running then
				running:Disconnect()
				running = nil
			end
			return
		end
		face.Image = PartyParts.head(now.from)
		name.Text = now.name
		local color = if level() < Keep.LEVEL then Theme.BAD else Theme.MUTED
		where.Text = `{Keep.NAME}  <font color="#{color:ToHex()}">Lv {Keep.LEVEL}</font>`
		for index, pip in pips do
			pip.BackgroundColor3 = if index <= now.size then Theme.ACCENT else Theme.TRACK
		end
		holder.Position = UDim2.new(0.5, 0, 0, TOP - 40)
		TweenService:Create(holder, SLIDE, { Position = UDim2.new(0.5, 0, 0, TOP) }):Play()
		if running == nil then
			running = RunService.PreRender:Connect(function()
				local current = shown
				if current then
					local left = current.endsAt - Workspace:GetServerTimeNow()
					setTime(left / PartyRules.INVITE_TIME)
					if left <= 0 then
						drop(current.from)
					end
				end
			end)
		end
	end

	return {
		add = function(invitation)
			for index = #waiting, 1, -1 do
				if waiting[index].from == invitation.from then
					table.remove(waiting, index)
				end
			end
			table.insert(waiting, invitation)
			UiSounds.play("Notice")
			show()
		end,
		remove = drop,
		clear = function()
			table.clear(waiting)
			show()
		end,
	}
end

return InviteCard
