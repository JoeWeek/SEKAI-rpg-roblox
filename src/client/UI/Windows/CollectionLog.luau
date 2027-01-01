--!strict
-- The Profile window's Collections tab: every item worth finding, page by
-- page (Shared/Progression/CollectionLog). Found ones show in full, the
-- rest as dark shapes. It opens at the CollectionLog unlock level.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)
local Log = require(ReplicatedStorage.Shared.Progression.CollectionLog)
local Device = require(script.Parent.Parent.Device)
local Discoveries = require(script.Parent.Parent.Discoveries)
local ItemIcon = require(script.Parent.Parent.ItemIcon)
local Theme = require(script.Parent.Parent.Theme)
local UiSounds = require(script.Parent.Parent.UiSounds)
local Widgets = require(script.Parent.Parent.Widgets)

type Slot = {
	viewport: ViewportFrame,
	stroke: UIStroke,
	set: (found: boolean) -> (),
}

local PHONE = Device.PHONE
local SLOT = if PHONE then 44 else 58
local SLOT_GAP = if PHONE then 5 else 7
local PAGES_TOP = if PHONE then 32 else 40
local INSET = if PHONE then 12 else 18
local SHADE = Color3.new(0, 0, 0)
local FEATURE: Types.Feature = "CollectionLog"

local player = Players.LocalPlayer

local CollectionLog = {}

local function buildSlot(parent: Instance, itemId: string, order: number): Slot
	local def = ItemDefs.get(itemId)
	local button, stroke = Widgets.slot(parent, itemId, SLOT)
	button.LayoutOrder = order
	button:SetAttribute("SilentClick", true)
	local viewport = Widgets.make("ViewportFrame", {
		Name = "Icon",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.86, 0.86),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(170, 160, 150),
		LightColor = Color3.fromRGB(255, 244, 228),
		Parent = button,
	})
	if def then
		ItemIcon.item(viewport, def)
	end
	local color = if def
		then Theme.RARITY_COLORS[def.rarity] or Theme.RARITY_COLORS.Common
		else Theme.MUTED
	local plate = Widgets.namePlate(button)
	button.MouseEnter:Connect(function()
		plate.frame.Visible = true
		button.ZIndex = 5
		UiSounds.play("Hover")
	end)
	button.MouseLeave:Connect(function()
		plate.frame.Visible = false
		button.ZIndex = 1
	end)
	return {
		viewport = viewport,
		stroke = stroke,
		set = function(found: boolean)
			viewport.ImageColor3 = if found then Color3.new(1, 1, 1) else SHADE
			viewport.ImageTransparency = if found then 0 else 0.35
			stroke.Color = if found then color else Theme.SILVER
			stroke.Transparency = if found then 0.25 else 0.85
			plate.set(if found and def then def.name else "?", if found then color else Theme.DIM)
		end,
	}
end

-- Fills `content` (a panel's inside, padded). Returns the refresh function.
function CollectionLog.build(content: Frame): () -> ()
	local heading = Widgets.titleRule(content, "Collection Log")
	local tally = Widgets.label(heading, "", 16, Theme.MUTED, Theme.FONT_BOLD)
	tally.AutomaticSize = Enum.AutomaticSize.X
	tally.Size = UDim2.fromOffset(0, 20)
	tally.LayoutOrder = 4

	local locked = Widgets.label(
		content,
		`Opens at level {Config.UNLOCK_LEVELS[FEATURE]}`,
		22,
		Theme.MUTED,
		Theme.FONT_TITLE
	)
	locked.AnchorPoint = Vector2.new(0.5, 0.5)
	locked.Position = UDim2.fromScale(0.5, 0.5)
	locked.TextXAlignment = Enum.TextXAlignment.Center

	-- Two columns of pages (that scroll on a phone).
	local grid = Widgets.make(if PHONE then "ScrollingFrame" else "Frame", {
		Name = "Pages",
		Position = UDim2.fromOffset(0, PAGES_TOP),
		Size = UDim2.new(1, 0, 1, -PAGES_TOP),
		BackgroundTransparency = 1,
		Parent = content,
	})
	if grid:IsA("ScrollingFrame") then
		grid.BorderSizePixel = 0
		grid.ScrollBarThickness = 4
		grid.ScrollBarImageColor3 = Theme.SILVER
		grid.ScrollingDirection = Enum.ScrollingDirection.Y
		grid.AutomaticCanvasSize = Enum.AutomaticSize.Y
		grid.CanvasSize = UDim2.new()
		Widgets.make("UIPadding", {
			PaddingLeft = UDim.new(0, 1),
			PaddingRight = UDim.new(0, 9),
			PaddingTop = UDim.new(0, 1),
			PaddingBottom = UDim.new(0, 1),
			Parent = grid,
		})
	end
	Widgets.make("UIGridLayout", {
		CellPadding = if PHONE then UDim2.fromOffset(8, 8) else UDim2.fromOffset(16, 14),
		CellSize = if PHONE
			then UDim2.new(0.5, -4, 0, SLOT + 50)
			else UDim2.new(0.5, -8, 1 / math.ceil(#Log.PAGES / 2), -10),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = grid,
	})

	local slots: { [string]: Slot } = {}
	local counts: { [string]: TextLabel } = {}
	for index, page in Log.PAGES do
		local card = Widgets.make("Frame", {
			Name = page.id,
			BackgroundColor3 = Theme.ROW,
			LayoutOrder = index,
			Parent = grid,
		})
		Widgets.corner(card, 5)
		Widgets.stroke(card, Theme.ROW_EDGE, 1, 0)
		local name = Widgets.label(card, page.name, 17, Theme.TITLE, Theme.FONT_TITLE)
		name.Position = UDim2.fromOffset(INSET, if PHONE then 8 else 14)
		name.Size = UDim2.new(1, -120, 0, 22)
		local count = Widgets.label(card, "", 15, Theme.MUTED, Theme.FONT_BOLD)
		count.AnchorPoint = Vector2.new(1, 0)
		count.Position = UDim2.new(1, -INSET, 0, if PHONE then 9 else 15)
		count.Size = UDim2.fromOffset(80, 20)
		count.TextXAlignment = Enum.TextXAlignment.Right
		counts[page.id] = count
		local row = Widgets.make("Frame", {
			Name = "Items",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, INSET - 2, 1, if PHONE then -10 else -18),
			Size = UDim2.new(1, -2 * INSET, 0, SLOT),
			BackgroundTransparency = 1,
			Parent = card,
		})
		Widgets.list(row, Enum.FillDirection.Horizontal, SLOT_GAP)
		for order, itemId in page.items do
			slots[itemId] = buildSlot(row, itemId, order)
		end
	end

	local function refresh()
		local level = player:GetAttribute("CharLevel")
		local open = typeof(level) == "number" and level >= Config.UNLOCK_LEVELS[FEATURE]
		grid.Visible = open
		locked.Visible = not open
		local found = Discoveries.log()
		local total = 0
		for _, page in Log.PAGES do
			local have = Log.count(page, found)
			total += have
			counts[page.id].Text = `{have} / {#page.items}`
			counts[page.id].TextColor3 = if have == #page.items then Theme.GOOD else Theme.MUTED
			for _, itemId in page.items do
				slots[itemId].set(found[itemId] == true)
			end
		end
		tally.Text = if open then `{total} / {Log.TOTAL}` else ""
	end
	Discoveries.changed:connect(refresh)
	return refresh
end

return CollectionLog
