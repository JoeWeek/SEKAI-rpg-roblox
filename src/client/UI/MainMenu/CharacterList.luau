--!strict
-- CharacterList: the main menu's cards, one per character slot: your
-- characters, "New character" for each free slot, and last a slot to buy with
-- Robux (just a lock while there's no price to show: not on sale yet, or
-- Roblox hasn't said). More than fit scroll.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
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
	-- The same characters with a slot more: keeps the one picked, and shows
	-- the new slot.
	addSlot: (account: Types.AccountSummary) -> (),
	-- What a slot costs in Robux.
	setPrice: (robux: number) -> (),
	-- How high it may be before it scrolls.
	setRoom: (height: number) -> (),
	-- The character picked, or nil if there are none.
	picked: () -> Types.CharacterSummary?,
}

local make = Widgets.make

local GAP = 10
local MAX_SHOWN = 4.35 -- cards at once, when there's room
local EDGE = 8 -- around the cards, for a picked one's edge
local RIGHT = 18 -- the same on the right, where a card under the mouse grows and the scroll bar is
local ROBUX = utf8.char(0xE002) -- Roblox's own sign for it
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
	onDelete: () -> (), -- the one picked
	onBuy: () -> () -- a slot
): CharacterList
	local holder = make("Frame", {
		Name = "Characters",
		Size = UDim2.fromScale(1, 0),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	local frame = make("ScrollingFrame", {
		Name = "Cards",
		Position = UDim2.fromOffset(-EDGE, -EDGE),
		Size = UDim2.new(1, EDGE + RIGHT, 1, EDGE * 2),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Theme.SILVER,
		ScrollBarImageTransparency = 0.4,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		CanvasSize = UDim2.new(),
		Parent = holder,
	})
	make("UIPadding", {
		PaddingLeft = UDim.new(0, EDGE),
		PaddingRight = UDim.new(0, RIGHT),
		PaddingTop = UDim.new(0, EDGE),
		PaddingBottom = UDim.new(0, EDGE),
		Parent = frame,
	})
	Widgets.list(frame, Enum.FillDirection.Vertical, GAP)

	local cards: { GuiObject } = {}
	-- The last card: a slot to buy, or a lock. Not in `cards`.
	local extra: GuiObject? = nil
	local now: Types.CharacterSummary? = nil
	local slots = 0
	local price: number? = nil
	local room = math.huge

	local function layOut()
		local count = #cards + (if extra then 1 else 0)
		local all = count * Parts.CARD_HEIGHT + math.max(0, count - 1) * GAP
		local most = math.min(room, MAX_SHOWN * (Parts.CARD_HEIGHT + GAP))
		holder.Size = UDim2.new(1, 0, 0, math.min(all, most))
		frame.CanvasSize = UDim2.fromOffset(0, all + EDGE * 2)
		frame.ScrollingEnabled = all > most
	end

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
		local lock = Parts.lock(card, 28, Theme.DIM)
		lock.AnchorPoint = Vector2.new(0.5, 0.5)
		lock.Position = UDim2.fromScale(0.5, 0.5)
		return card
	end

	-- Scrolls down as far as it takes to see card number `index`.
	local function reveal(index: number)
		-- (The new sizes count from the next frame on.)
		task.defer(function()
			local height = holder.Size.Y.Offset + EDGE * 2
			local bottom = index * (Parts.CARD_HEIGHT + GAP) - GAP + EDGE * 2
			local scale = frame.AbsoluteSize.Y / math.max(height, 1)
			frame.CanvasPosition = Vector2.new(0, math.max(0, bottom - height) * scale)
		end)
	end

	local function buyCard(robux: number): GuiObject
		local card = Parts.card(frame, "BuySlot")
		card.name.Text = "Unlock a slot"
		card.note.Text = `{ROBUX} {Widgets.commas(robux)}`
		local lock = Parts.lock(card.slot, 28, Theme.TITLE)
		lock.AnchorPoint = Vector2.new(0.5, 0.5)
		lock.Position = UDim2.fromScale(0.5, 0.5)
		card.button.Activated:Connect(onBuy)
		return card.button
	end

	local function setExtra()
		if extra then
			extra:Destroy()
			extra = nil
		end
		if slots < Config.MAX_CHARACTER_SLOTS then
			local card = if price then buyCard(price) else lockedCard()
			card.LayoutOrder = #cards + 1
			extra = card
		end
		layOut()
	end

	local function set(account: Types.AccountSummary, selected: string?)
		for _, card in cards do
			card:Destroy()
		end
		table.clear(cards)
		now = nil
		slots = account.slots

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
		local place = 1
		for index, character in account.characters do
			local card, bin = characterCard(character, pick)
			parts[character.id] = { card = card, bin = bin }
			table.insert(cards, card.button)
			if first == nil or character.id == selected then
				first = character
				place = index
			end
		end
		for _ = #account.characters + 1, account.slots do
			table.insert(cards, emptyCard())
		end
		for order, card in cards do
			card.LayoutOrder = order
		end
		setExtra()
		reveal(place)
		if first then
			pick(first)
		end
	end

	return {
		frame = holder,
		set = function(account)
			set(account, account.selected)
		end,
		addSlot = function(account)
			set(account, if now then now.id else nil)
			local new = cards[#cards]
			if new then
				Widgets.pop(new)
				reveal(#cards)
			end
		end,
		setPrice = function(robux)
			price = robux
			if extra then
				setExtra()
			end
		end,
		setRoom = function(height)
			room = height
			layOut()
		end,
		picked = function()
			return now
		end,
	}
end

return CharacterList
