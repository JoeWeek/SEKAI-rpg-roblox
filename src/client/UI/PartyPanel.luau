--!strict
-- PartyPanel: your dungeon party on the left of the screen while its window
-- is closed. Press it to open the window again.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Keep = require(ReplicatedStorage.Shared.Dungeon.Keep)
local PartyRules = require(ReplicatedStorage.Shared.Dungeon.PartyRules)
local Device = require(script.Parent.Device)
local PartyParts = require(script.Parent.PartyParts)
local Theme = require(script.Parent.Theme)
local UiSounds = require(script.Parent.UiSounds)
local Widgets = require(script.Parent.Widgets)

export type PartyPanel = {
	show: (party: PartyRules.Party) -> (),
	hide: () -> (),
}

local WIDTH = 176
local ROW = 44
local FACE = 32
local PAD = 8
local LEFT = 14
-- Halfway down the screen; on a phone under the bars, off the thumbstick.
local AT = if Device.PHONE then UDim2.fromOffset(LEFT, 26) else UDim2.new(0, LEFT, 0.5, 0)
local SLIDE = TweenInfo.new(0.3, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)

local make = Widgets.make

type Row = { frame: Frame, face: ImageLabel, name: TextLabel, note: TextLabel, crown: Frame }

local PartyPanel = {}

function PartyPanel.new(onPress: () -> ()): PartyPanel
	local gui = make("ScreenGui", {
		Name = "PartyPanel",
		ResetOnSpawn = false,
		DisplayOrder = 3,
		Enabled = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
	local holder = make("Frame", {
		Name = "Holder",
		AnchorPoint = Vector2.new(0, AT.Y.Scale),
		Position = AT,
		Size = UDim2.fromOffset(WIDTH, ROW),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	Widgets.autoScale(holder, Widgets.HUD_DESIGN_HEIGHT, Widgets.HUD_MIN_SCALE)
	local box, content = Widgets.panel(holder, "Box", false, false)
	box.Size = UDim2.fromScale(1, 1)
	local edge = box:FindFirstChildOfClass("UIStroke")
	Widgets.padding(content, PAD, PAD)

	local rows: { Row } = {}
	for index = 1, Keep.SEATS do
		local frame = make("Frame", {
			Name = `Row{index}`,
			Position = UDim2.fromOffset(0, (index - 1) * ROW),
			Size = UDim2.new(1, 0, 0, ROW - PAD),
			BackgroundTransparency = 1,
			Visible = false,
			Parent = content,
		})
		local face = PartyParts.face(frame, FACE)
		face.AnchorPoint = Vector2.new(0, 0.5)
		face.Position = UDim2.fromScale(0, 0.5)
		local name = Widgets.label(frame, "", 14, Theme.TITLE, Theme.FONT_BOLD)
		name.Position = UDim2.fromOffset(FACE + 10, 0)
		name.Size = UDim2.new(1, -(FACE + 30), 0, 18)
		name.TextTruncate = Enum.TextTruncate.AtEnd
		local note = Widgets.label(frame, "", 12, Theme.MUTED)
		note.Position = UDim2.fromOffset(FACE + 10, 18)
		note.Size = UDim2.new(1, -(FACE + 10), 0, 16)
		local crown = PartyParts.crown(frame, 16)
		crown.AnchorPoint = Vector2.new(1, 0)
		crown.Position = UDim2.fromScale(1, 0)
		rows[index] = { frame = frame, face = face, name = name, note = note, crown = crown }
	end

	local button = make("TextButton", {
		Name = "Open",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 5,
		Parent = box,
	})
	button.MouseEnter:Connect(function()
		if edge then
			edge.Transparency = 0.1
		end
		UiSounds.play("Hover")
	end)
	button.MouseLeave:Connect(function()
		if edge then
			edge.Transparency = 0.55
		end
	end)
	button.Activated:Connect(onPress)

	return {
		show = function(party)
			for index, row in rows do
				local member = party.members[index]
				row.frame.Visible = member ~= nil
				if member then
					row.face.Image = PartyParts.head(member.id)
					row.name.Text = member.name
					row.note.Text = if member.coming
						then "On the way"
						else `Lv {PartyParts.levelOf(member.id) or member.level}`
					row.crown.Visible = member.id == party.leader
				end
			end
			local count = math.max(1, #party.members)
			holder.Size = UDim2.fromOffset(WIDTH, count * ROW + PAD)
			if not gui.Enabled then
				gui.Enabled = true
				holder.Position = AT - UDim2.fromOffset(LEFT + WIDTH, 0)
				TweenService:Create(holder, SLIDE, { Position = AT }):Play()
			end
		end,
		hide = function()
			gui.Enabled = false
		end,
	}
end

return PartyPanel
