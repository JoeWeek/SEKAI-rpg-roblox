--!strict
-- StoreController: the General Store window. It opens when you ask the
-- storekeeper to trade (StoreEvent "open"; the server side is StoreService).
--
-- Buy: food and potions, what they do and what they cost. Sell: every raw
-- material in your bag and what the storekeeper pays for it. Pick one, pick
-- how many, press the button. Prices: Shared/Items/StoreStock.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Bag = require(ReplicatedStorage.Shared.Items.Bag)
local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)
local StoreStock = require(ReplicatedStorage.Shared.Items.StoreStock)
local uiFolder = script.Parent.Parent:WaitForChild("UI")
for _, name in
	{ "Device", "ItemPanes", "ItemText", "Items", "Popup", "Theme", "UiSounds", "Widgets" }
do
	uiFolder:WaitForChild(name)
end
local Device = require(script.Parent.Parent.UI.Device)
local ItemPanes = require(script.Parent.Parent.UI.ItemPanes)
local Items = require(script.Parent.Parent.UI.Items)
local Popup = require(script.Parent.Parent.UI.Popup)
local Theme = require(script.Parent.Parent.UI.Theme)
local UiSounds = require(script.Parent.Parent.UI.UiSounds)
local Widgets = require(script.Parent.Parent.UI.Widgets)
local WindowParts = require(script.Parent.Parent.UI.Windows.WindowParts)
script.Parent.Parent:WaitForChild("Audio"):WaitForChild("Sfx")
local Sfx = require(script.Parent.Parent.Audio.Sfx)

type Mode = "buy" | "sell"

local WIDTH = 680
local HEIGHT = 540
local TABS_HEIGHT = WindowParts.HEADER_HEIGHT

local player = Players.LocalPlayer

local StoreController = {}

local popup: Popup.Popup
local request: RemoteEvent
local list: ScrollingFrame
local detail: Frame
local tabs: WindowParts.Tabs
local heading: ItemPanes.Heading
local note: TextLabel
local stepper: ItemPanes.Stepper
local setButton: (ready: boolean, text: string?) -> ()
local empty: TextLabel

local mode: Mode = "buy"
local selected: string? = nil
local amount = 1
local rows: { [string]: ItemPanes.Row } = {}
local rowsKey = "" -- which rows are built

local function coins(): number
	local value = player:GetAttribute("Coins")
	return if typeof(value) == "number" then value else 0
end

local function priceOf(itemId: string): number
	local price = if mode == "buy" then StoreStock.costOf(itemId) else StoreStock.payFor(itemId)
	return price or 0
end

-- What the open tab lists: his shelf, or what you have that he wants (the
-- best paid first).
local function listed(): { string }
	local ids: { string } = {}
	if mode == "buy" then
		for _, offer in StoreStock.SELLS do
			table.insert(ids, offer.item)
		end
		return ids
	end
	for _, def in ItemDefs.all() do
		if StoreStock.payFor(def.id) and Items.count(def.id) > 0 then
			table.insert(ids, def.id)
		end
	end
	table.sort(ids, function(a, b)
		local priceA, priceB = priceOf(a), priceOf(b)
		return if priceA ~= priceB then priceA > priceB else a < b
	end)
	return ids
end

-- The most of `itemId` you could trade right now.
local function mostOf(itemId: string): number
	if mode == "sell" then
		return Items.count(itemId)
	end
	return math.min(
		StoreStock.MAX_BUY,
		coins() // math.max(1, priceOf(itemId)),
		Bag.spaceFor(Items.data(), itemId)
	)
end

local function refresh()
	local ids = listed()
	-- Sold the last one: move on to the next in the list.
	if selected == nil or table.find(ids, selected) == nil then
		selected = ids[1]
		amount = 1
	end

	local key = `{mode}:{table.concat(ids, ",")}`
	if key ~= rowsKey then
		rowsKey = key
		for _, row in rows do
			row.frame:Destroy()
		end
		table.clear(rows)
		for index, id in ids do
			rows[id] = ItemPanes.row(list, id, index, function()
				if selected ~= id then
					selected = id
					amount = 1
				end
				refresh()
			end)
		end
	end
	for id, row in rows do
		local have = Items.count(id)
		local price = priceOf(id)
		local affordable = mode == "sell" or coins() >= price
		row.set(
			if have > 0 then `{have} in your bag` else "",
			`{Widgets.commas(price)} coins`,
			if affordable then Theme.TITLE else Theme.BAD
		)
		row.choose(id == selected)
	end

	local id = selected
	detail.Visible = id ~= nil
	empty.Visible = id == nil
	if id == nil then
		return
	end
	local price = priceOf(id)
	local most = mostOf(id)
	amount = math.clamp(amount, 1, math.max(1, most))
	stepper.set(amount)
	heading.set(id, `{Widgets.commas(price)} coins each`)
	local def = ItemDefs.get(id)
	note.Text = if def then def.note else ""
	setButton(
		most >= 1,
		`{if mode == "buy" then "Buy" else "Sell"} for {Widgets.commas(price * amount)}`
	)
end

local function setMode(newMode: Mode)
	mode = newMode
	selected = nil
	amount = 1
	tabs.select(newMode)
	refresh()
end

local function trade()
	local id = selected
	if id == nil then
		return
	end
	if mostOf(id) < 1 then
		UiSounds.play("Error")
		return
	end
	request:FireServer(mode, id, amount)
end

local function build()
	popup = Popup.new("Store", Vector2.new(WIDTH, HEIGHT), "General Store")
	popup.reach = StoreStock.REACH
	-- Your coins, across from the close button. (On a phone Roblox's buttons
	-- are there, so they go beside it.)
	local purseBox, purse = Widgets.panel(popup.root, "Purse")
	local side = if Device.PHONE then 1 else 0
	purseBox.AnchorPoint = Vector2.new(side, 0.5)
	purseBox.Position = UDim2.new(side, -64 * side, 0, WindowParts.HEADER_HEIGHT / 2)
	purseBox.Size = UDim2.fromOffset(0, 44)
	purseBox.AutomaticSize = Enum.AutomaticSize.X
	purse.Size = UDim2.fromScale(0, 1)
	purse.AutomaticSize = Enum.AutomaticSize.X
	Widgets.padding(purse, 8, 0)
	Widgets.list(purse, Enum.FillDirection.Horizontal, 0, nil, Enum.VerticalAlignment.Center)
	WindowParts.purse(purse)

	local tabRow = Widgets.make("Frame", {
		Name = "TabRow",
		Position = UDim2.fromOffset(0, 14),
		Size = UDim2.new(1, 0, 0, TABS_HEIGHT),
		BackgroundTransparency = 1,
		Parent = popup.body,
	})
	tabs = WindowParts.tabs(tabRow, {
		{ id = "buy", label = "Buy" },
		{ id = "sell", label = "Sell" },
	}, function(id)
		UiSounds.play("Tab")
		setMode(if id == "sell" then "sell" else "buy")
	end)

	local panes = Widgets.make("Frame", {
		Name = "Panes",
		Position = UDim2.fromOffset(0, TABS_HEIGHT + 14),
		Size = UDim2.new(1, 0, 1, -(TABS_HEIGHT + 14)),
		BackgroundTransparency = 1,
		Parent = popup.body,
	})
	list, detail = ItemPanes.split(panes)
	heading = ItemPanes.heading(detail)
	note = Widgets.label(detail, "", 14, Theme.MUTED)
	note.Name = "Note"
	note.Position = UDim2.fromOffset(0, 92)
	note.Size = UDim2.new(1, 0, 0, 60)
	note.TextWrapped = true
	note.TextYAlignment = Enum.TextYAlignment.Top

	stepper = ItemPanes.stepper(detail, "Max", function(step)
		local id = selected
		if id then
			amount = if step == "Most" then mostOf(id) else amount + step :: number
			refresh()
		end
	end)
	stepper.frame.AnchorPoint = Vector2.new(0, 1)
	stepper.frame.Position = UDim2.new(0, 0, 1, -60)
	local _
	_, setButton = ItemPanes.action(detail, "Buy", trade)

	empty = Widgets.label(panes, "Nothing to sell", 16, Theme.DIM, Theme.FONT_TITLE)
	empty.Size = UDim2.fromScale(1, 1)
	empty.TextXAlignment = Enum.TextXAlignment.Center
	empty.Visible = false
end

local function onEvent(kind: unknown, ...: any)
	if kind == "open" then
		local keeper = ...
		if typeof(keeper) == "Instance" and keeper:IsA("BasePart") then
			-- Something to sell usually comes first.
			setMode("sell")
			if selected == nil then
				setMode("buy")
			end
			popup.openWhenClear(keeper)
		end
	elseif kind == "done" then
		Sfx.play("Coins")
	end
end

function StoreController.start()
	Items.start()
	build()
	request = Remotes.get("StoreRequest")
	Remotes.get("StoreEvent").OnClientEvent:Connect(onEvent)
	local function refreshOpen()
		if popup.isOpen() then
			refresh()
		end
	end
	Items.changed:connect(refreshOpen)
	player:GetAttributeChangedSignal("Coins"):Connect(refreshOpen)
	player.CharacterRemoving:Connect(popup.close)
end

return StoreController
