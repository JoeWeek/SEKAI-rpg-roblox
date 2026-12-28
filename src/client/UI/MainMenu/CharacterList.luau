--!strict
-- CharacterList: the main menu's cards, one per character slot: your
-- characters, "New character" for each free slot, and a locked one for the
-- slots that will be sold later.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)
local Types = require(ReplicatedStorage.Shared.Types)
local ItemIcon = require(script.Parent.Parent.ItemIcon)
local Parts = require(script.Parent.Parts)
local PartyParts = require(script.Parent.Parent.PartyParts)
local Theme = require(script.Parent.Parent.Theme)
local Widgets = require(script.Parent.Parent.Widgets)

export type CharacterList = {
	frame: Frame,
	set: (account: Types.AccountSummary) -> (),
	-- The character picked, or nil if there are none.
	picked: () -> Types.CharacterSummary?,
}

local make = Widgets.make

local GAP = 10
local DAY = 24 * 60 * 60

local CharacterList = {}

-- "Today", "Yesterday", "5 days ago"
local function lastPlayed(at: number): string
	local function dayOf(time: number): number
		local date = os.date("*t", time)
		return math.floor(os.time({
			year = date.year,
			month = date.month,
			day = date.day,
			hour = 12,
		}) / DAY)
	end
	local days = dayOf(os.time()) - dayOf(at)
	if days <= 0 then
		return "Today"
	elseif days == 1 then
		return "Yesterday"
	end
	return `{days} days ago`
end

-- "Warrior · Level 12"
function CharacterList.describe(character: Types.CharacterSummary): string
	return `{character.class}  ·  Level {character.level}`
end

-- Draws the weapon `id` in a card's slot.
function CharacterList.picture(slot: Frame, id: string?)
	local def = if id then ItemDefs.get(id) else nil
	if def == nil then
		return
	end
	local view = make("ViewportFrame", {
		Name = "Weapon",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(170, 165, 160),
		LightColor = Color3.new(1, 1, 1),
		Parent = slot,
	})
	ItemIcon.item(view, def)
end

function CharacterList.new(
	parent: Instance,
	onPick: (character: Types.CharacterSummary) -> (),
	onNew: () -> (),
	onDelete: () -> () -- the one picked
): CharacterList
	local frame = make("Frame", {
		Name = "Characters",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = parent,
	})
	Widgets.list(frame, Enum.FillDirection.Vertical, GAP)

	local cards: { GuiObject } = {}
	local now: Types.CharacterSummary? = nil

	local function characterCard(
		character: Types.CharacterSummary,
		pick: (character: Types.CharacterSummary) -> ()
	): (Parts.Card, TextButton)
		local card = Parts.card(frame, character.name)
		card.name.Text = character.name
		card.note.Text = CharacterList.describe(character)
		CharacterList.picture(card.slot, character.weapon)
		local when = Widgets.label(card.button, lastPlayed(character.lastPlayedAt), 14, Theme.DIM)
		when.Name = "LastPlayed"
		when.AnchorPoint = Vector2.new(1, 0)
		when.Position = UDim2.new(1, -16, 0, 49)
		when.Size = UDim2.fromOffset(120, 18)
		when.TextXAlignment = Enum.TextXAlignment.Right

		local bin = make("TextButton", {
			Name = "Delete",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -9, 0, 10),
			Size = UDim2.fromOffset(32, 32),
			BackgroundColor3 = Theme.TRACK,
			BackgroundTransparency = 0.3,
			AutoButtonColor = false,
			Text = "",
			Visible = false,
			ZIndex = 3,
			Parent = card.button,
		})
		Widgets.corner(bin, 5)
		local binEdge = Widgets.stroke(bin, Theme.SILVER, 1, 0.65)
		local drawing = Parts.bin(bin, 18)
		drawing.AnchorPoint = Vector2.new(0.5, 0.5)
		drawing.Position = UDim2.fromScale(0.5, 0.5)
		bin.MouseEnter:Connect(function()
			binEdge.Transparency = 0
			bin.BackgroundColor3 = Theme.ACCENT
		end)
		bin.MouseLeave:Connect(function()
			binEdge.Transparency = 0.65
			bin.BackgroundColor3 = Theme.TRACK
		end)
		bin.Activated:Connect(onDelete)
		card.button.Activated:Connect(function()
			pick(character)
		end)
		return card, bin
	end

	local function emptyCard(): GuiObject
		local card = Parts.card(frame, "New character")
		card.name.Text = "New character"
		card.name.Position = UDim2.fromOffset(92, 30)
		card.note.Visible = false
		local plus = PartyParts.plus(card.slot, 24)
		plus.AnchorPoint = Vector2.new(0.5, 0.5)
		plus.Position = UDim2.fromScale(0.5, 0.5)
		card.button.Activated:Connect(onNew)
		return card.button
	end

	local function lockedCard(): GuiObject
		local card = make("Frame", {
			Name = "Locked",
			Size = UDim2.new(1, 0, 0, Parts.CARD_HEIGHT),
			BackgroundColor3 = Theme.PANEL_BOTTOM,
			BackgroundTransparency = 0.45,
			Parent = frame,
		})
		Widgets.corner(card, Theme.RADIUS)
		Widgets.stroke(card, Theme.SILVER, 1, 0.82)
		local lock = Parts.lock(card, 28)
		lock.AnchorPoint = Vector2.new(0.5, 0.5)
		lock.Position = UDim2.fromScale(0.5, 0.5)
		for _, line in lock:GetChildren() do
			if line:IsA("Path2D") then
				line.Color3 = Theme.DIM
			end
		end
		return card
	end

	local function set(account: Types.AccountSummary)
		for _, card in cards do
			card:Destroy()
		end
		table.clear(cards)
		now = nil

		local parts: { [string]: { card: Parts.Card, bin: TextButton } } = {}
		local function pick(character: Types.CharacterSummary)
			now = character
			for id, part in parts do
				part.card.pick(id == character.id)
				part.bin.Visible = id == character.id
			end
			onPick(character)
		end
		local first: Types.CharacterSummary? = nil
		for _, character in account.characters do
			local card, bin = characterCard(character, pick)
			parts[character.id] = { card = card, bin = bin }
			table.insert(cards, card.button)
			if first == nil or character.id == account.selected then
				first = character
			end
		end
		for _ = #account.characters + 1, account.slots do
			table.insert(cards, emptyCard())
		end
		table.insert(cards, lockedCard())
		for order, card in cards do
			card.LayoutOrder = order
		end
		if first then
			pick(first)
		end
	end

	return {
		frame = frame,
		set = set,
		picked = function()
			return now
		end,
	}
end

return CharacterList
