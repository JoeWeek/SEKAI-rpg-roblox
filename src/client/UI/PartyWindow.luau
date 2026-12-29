--!strict
-- PartyWindow: what opens at the dungeon's door (server: DungeonService/
-- Party). The party's four seats, people to invite (PartyList), what the
-- dungeon is and pays, and the way in.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Castellan = require(ReplicatedStorage.Shared.Combat.Castellan)
local Keep = require(ReplicatedStorage.Shared.Dungeon.Keep)
local PartyRules = require(ReplicatedStorage.Shared.Dungeon.PartyRules)
local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)
local CharLevel = require(ReplicatedStorage.Shared.Progression.CharLevel)
local Device = require(script.Parent.Device)
local ItemIcon = require(script.Parent.ItemIcon)
local PartyList = require(script.Parent.PartyList)
local PartyParts = require(script.Parent.PartyParts)
local Popup = require(script.Parent.Popup)
local Theme = require(script.Parent.Theme)
local Widgets = require(script.Parent.Widgets)
local WindowParts = require(script.Parent.Windows.WindowParts)

local make = Widgets.make

export type PartyWindow = {
	open: (anchor: BasePart?) -> (),
	close: () -> (),
	isOpen: () -> boolean,
	setParty: (party: PartyRules.Party?) -> (),
	setOffer: (offer: PartyRules.Offer) -> (),
}

type Seat = {
	set: (member: PartyRules.Member?, leads: boolean, canRemove: boolean, canInvite: boolean) -> (),
	redraw: () -> (),
}

type Tile = { value: TextLabel }

local PHONE = Device.PHONE
local SIZE = if PHONE then WindowParts.PHONE_SIZE else Vector2.new(960, 664)
local PAD = if PHONE then 12 else 20
local SEAT_HEIGHT = if PHONE then 112 else 226
local SEAT_GAP = if PHONE then 8 else 14
local LOWER_TOP = PAD + SEAT_HEIGHT + (if PHONE then 8 else 18)
local LIST_WIDTH = if PHONE then 490 else 540
local SIDE_LEFT = PAD + LIST_WIDTH + (if PHONE then 14 else 24)
local PRIZE = if PHONE then 46 else 56
local TILE = if PHONE then 43 else 46
local TILE_GAP = if PHONE then 6 else 8
local TILES_TOP = PRIZE + (if PHONE then 25 else 28)
local BUTTON_HEIGHT = if PHONE then 46 else 48

local me = Players.LocalPlayer

local PartyWindow = {}

local function buildSeat(
	parent: Instance,
	index: number,
	width: number,
	onRemove: (id: number) -> (),
	onEmpty: () -> ()
): Seat
	local card = make("TextButton", {
		Name = `Seat{index}`,
		Position = UDim2.fromOffset(PAD + (index - 1) * (width + SEAT_GAP), PAD),
		Size = UDim2.fromOffset(width, SEAT_HEIGHT),
		BackgroundColor3 = Theme.SLOT,
		AutoButtonColor = false,
		Text = "",
		Parent = parent,
	})
	Widgets.corner(card, Theme.SLOT_RADIUS)
	local edge = Widgets.stroke(card, Theme.SILVER, 1, 0.7)
	local plus = PartyParts.plus(card, 26)
	plus.AnchorPoint = Vector2.new(0.5, 0.5)
	plus.Position = UDim2.fromScale(0.5, 0.5)

	local filled = make("Frame", {
		Name = "Filled",
		Position = UDim2.fromOffset(1, 1),
		Size = UDim2.new(1, -2, 1, -2),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Visible = false,
		Parent = card,
	})
	-- Their character as it is now if it's around, else Roblox's picture.
	local live = make("ViewportFrame", {
		Name = "Live",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(150, 140, 130),
		LightColor = Color3.fromRGB(255, 240, 220),
		LightDirection = Vector3.new(-1, -1, -1),
		Parent = filled,
	})
	local picture = make("ImageLabel", {
		Name = "Picture",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 6),
		Size = UDim2.fromOffset(SEAT_HEIGHT - 10, SEAT_HEIGHT - 10),
		BackgroundTransparency = 1,
		Parent = filled,
	})
	local shade = make("Frame", {
		Name = "Shade",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, if PHONE then 66 else 92),
		BackgroundColor3 = Theme.PANEL_BOTTOM,
		BorderSizePixel = 0,
		ZIndex = 2,
		Parent = filled,
	})
	Widgets.corner(shade, Theme.SLOT_RADIUS)
	make("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.55, 0.15),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Parent = shade,
	})
	local name = Widgets.label(filled, "", 16, Theme.TITLE, Theme.FONT_TITLE)
	name.AnchorPoint = Vector2.new(0, 1)
	name.Position = UDim2.new(0, 8, 1, -27)
	name.Size = UDim2.new(1, -16, 0, 20)
	name.TextXAlignment = Enum.TextXAlignment.Center
	name.TextTruncate = Enum.TextTruncate.AtEnd
	name.ZIndex = 3
	local note = Widgets.label(filled, "", 14, Theme.MUTED, Theme.FONT_BOLD)
	note.AnchorPoint = Vector2.new(0, 1)
	note.Position = UDim2.new(0, 8, 1, -9)
	note.Size = UDim2.new(1, -16, 0, 17)
	note.TextXAlignment = Enum.TextXAlignment.Center
	note.ZIndex = 3
	local crown = PartyParts.crown(filled, 22)
	crown.Position = UDim2.fromOffset(10, 8)
	crown.ZIndex = 3

	local remove = make("TextButton", {
		Name = "Remove",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -7, 0, 7),
		Size = if PHONE then UDim2.fromOffset(38, 38) else UDim2.fromOffset(26, 26),
		BackgroundColor3 = Theme.TRACK,
		BackgroundTransparency = 0.25,
		AutoButtonColor = false,
		Text = "",
		ZIndex = 4,
		Parent = filled,
	})
	Widgets.corner(remove, 5)
	local removeEdge = Widgets.stroke(remove, Theme.SILVER, 1, 0.65)
	local x = WindowParts.cross(remove, 9, Theme.TEXT)
	x.AnchorPoint = Vector2.new(0.5, 0.5)
	x.Position = UDim2.fromScale(0.5, 0.5)
	remove.MouseEnter:Connect(function()
		removeEdge.Transparency = 0
		remove.BackgroundColor3 = Theme.ACCENT
	end)
	remove.MouseLeave:Connect(function()
		removeEdge.Transparency = 0.65
		remove.BackgroundColor3 = Theme.TRACK
	end)

	local now: PartyRules.Member? = nil
	local invites = false
	remove.Activated:Connect(function()
		if now then
			onRemove(now.id)
		end
	end)
	card.MouseEnter:Connect(function()
		if now == nil and invites then
			edge.Transparency = 0.2
		end
	end)
	card.MouseLeave:Connect(function()
		edge.Transparency = if now then 0.35 else 0.7
	end)
	card.Activated:Connect(function()
		if now == nil and invites then
			onEmpty()
		end
	end)

	local function draw(id: number)
		local player = Players:GetPlayerByUserId(id)
		local character = if player then player.Character else nil
		local drawn = false
		if character and character:FindFirstChild("Head") then
			local ok, done = pcall(ItemIcon.avatar, live, character)
			drawn = ok and done
			local camera = live.CurrentCamera
			if drawn and camera then
				-- As big as the others' pictures.
				camera.CFrame *= CFrame.new(0, -0.15, -0.6)
			end
		end
		live.Visible = drawn
		picture.Visible = not drawn
		if not drawn then
			picture.Image = PartyParts.fullBody(id)
		end
	end

	return {
		set = function(member, leads, canRemove, canInvite)
			local before = now
			now = member
			invites = canInvite
			filled.Visible = member ~= nil
			plus.Visible = member == nil and canInvite
			card:SetAttribute("SilentClick", member ~= nil or not canInvite)
			edge.Transparency = if member then 0.35 else 0.7
			if member == nil then
				return
			end
			if before == nil or before.id ~= member.id then
				draw(member.id)
			end
			name.Text = member.name
			note.Text = if member.coming
				then "On the way"
				else `Lv {PartyParts.levelOf(member.id) or member.level}`
			picture.ImageTransparency = if member.coming then 0.55 else 0
			crown.Visible = leads
			remove.Visible = canRemove and member.coming ~= true
		end,
		redraw = function()
			if now then
				draw(now.id)
			end
		end,
	}
end

function PartyWindow.new(
	send: (kind: string, ...any) -> (),
	onOpen: () -> (),
	onClose: () -> ()
): PartyWindow
	local popup = Popup.new("Party", SIZE, Keep.NAME)
	popup.reach = PartyRules.DOOR_REACH
	local body = popup.body
	local tooltip = WindowParts.tooltip(popup.gui)

	local party: PartyRules.Party? = nil
	local offer: PartyRules.Offer? = nil

	local list = PartyList.new(body, send)
	list.frame.Position = UDim2.fromOffset(PAD, LOWER_TOP)
	list.frame.Size = UDim2.new(0, LIST_WIDTH, 1, -(LOWER_TOP + PAD))

	local seats: { Seat } = {}
	local seatWidth = (SIZE.X - PAD * 2 - SEAT_GAP * (Keep.SEATS - 1)) / Keep.SEATS
	for index = 1, Keep.SEATS do
		seats[index] = buildSeat(body, index, seatWidth, function(id)
			send("Remove", id)
		end, function()
			list.show("Players")
		end)
	end

	-- What it is and what it pays.
	local side = make("Frame", {
		Name = "Side",
		Position = UDim2.fromOffset(SIDE_LEFT, LOWER_TOP),
		Size = UDim2.new(1, -(SIDE_LEFT + PAD), 1, -(LOWER_TOP + PAD)),
		BackgroundTransparency = 1,
		Parent = body,
	})
	local sideWidth = SIZE.X - SIDE_LEFT - PAD
	local prizes = make("Frame", {
		Name = "Prizes",
		Size = UDim2.new(1, 0, 0, PRIZE + 20),
		BackgroundTransparency = 1,
		Parent = side,
	})
	Widgets.list(prizes, Enum.FillDirection.Horizontal, 8)

	local tiles: { [string]: Tile } = {}
	local tileWidth = (sideWidth - 2 * TILE_GAP) / 3
	for index, info in
		{
			{ "level", "Recommended" },
			{ "boss", "Boss health" },
			{ "bonus", "Party XP" },
			{ "xp", "XP" },
			{ "coins", "Coins" },
			{ "full", "Full XP today" },
		}
	do
		local tile = WindowParts.row(side, TILE, index)
		tile.Size = UDim2.fromOffset(tileWidth, TILE)
		tile.Position = UDim2.fromOffset(
			(index - 1) % 3 * (tileWidth + TILE_GAP),
			TILES_TOP + (index - 1) // 3 * (TILE + TILE_GAP)
		)
		local label = Widgets.label(tile, info[2], 12, Theme.MUTED)
		label.Position = UDim2.fromOffset(0, if PHONE then 3 else 5)
		label.TextXAlignment = Enum.TextXAlignment.Center
		local value = Widgets.label(tile, "", 16, Theme.TEXT, Theme.FONT_HEAVY)
		value.Position = UDim2.fromOffset(0, 21)
		value.TextXAlignment = Enum.TextXAlignment.Center
		tiles[info[1]] = { value = value }
	end

	-- Anyone can join
	local openRow = make("Frame", {
		Name = "Open",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, -(BUTTON_HEIGHT + (if PHONE then 6 else 14))),
		Size = UDim2.new(1, 0, 0, if PHONE then 34 else 30),
		BackgroundTransparency = 1,
		Parent = side,
	})
	local openLabel = Widgets.label(openRow, "Anyone can join", 15, Theme.TEXT, Theme.FONT_BOLD)
	openLabel.AnchorPoint = Vector2.new(0, 0.5)
	openLabel.Position = UDim2.fromScale(0, 0.5)
	local toggle, setToggle = WindowParts.toggle(openRow, false, function(on)
		send("Open", on)
	end)
	toggle.AnchorPoint = Vector2.new(1, 0.5)
	toggle.Position = UDim2.new(1, -1, 0.5, 0)

	local leaveButton = Popup.button(side, "Leave")
	leaveButton.AnchorPoint = Vector2.new(0, 1)
	leaveButton.Position = UDim2.new(0, 1, 1, -1)
	leaveButton.Size = UDim2.fromOffset(100, BUTTON_HEIGHT)
	leaveButton.Activated:Connect(function()
		send("Leave")
	end)
	local goButton = Popup.button(side, "Enter", true)
	goButton.AnchorPoint = Vector2.new(1, 1)
	goButton.Position = UDim2.new(1, -1, 1, -1)
	goButton.TextSize = 18
	goButton.TextTruncate = Enum.TextTruncate.AtEnd
	local timeLine, setTime = PartyParts.timeLine(goButton)
	timeLine.AnchorPoint = Vector2.new(0.5, 1)
	timeLine.Position = UDim2.new(0.5, 0, 1, -6)
	timeLine.Size = UDim2.new(1, -20, 0, 4)

	local goes: "Go" | "Stop" | nil = nil
	goButton.Activated:Connect(function()
		if goes then
			send(goes)
		end
	end)

	local function nearDoor(at: Vector3): boolean
		local character = me.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		return root ~= nil
			and root:IsA("BasePart")
			and (root.Position - at).Magnitude <= PartyRules.DOOR_REACH - 2
	end

	-- The way in: what the big button says and does right now.
	local function paintButtons()
		local now = party
		if now == nil then
			return
		end
		local leads = now.leader == me.UserId
		local size = #now.members
		local text: string
		goes = nil
		if leads and now.goAt then
			text, goes = "Cancel", "Stop"
		elseif leads and nearDoor(now.door) then
			text, goes = "Enter", "Go"
		elseif leads then
			text = "Go to the door"
		else
			text = "Waiting"
			for _, member in now.members do
				if member.id == now.leader then
					text = `Waiting for {member.name}`
				end
			end
		end
		goButton.Text = if goes then text:upper() else text
		goButton.TextSize = if goes then 18 else 14
		goButton.BackgroundColor3 = if goes == "Go" then Theme.ACCENT else Theme.ROW
		goButton.TextColor3 = if goes then Theme.TITLE else Theme.MUTED
		goButton:SetAttribute("SilentClick", goes == nil)
		leaveButton.Visible = size > 1
		goButton.Size = if size > 1
			then UDim2.new(1, -112, 0, BUTTON_HEIGHT)
			else UDim2.new(1, -2, 0, BUTTON_HEIGHT)
		openRow.Visible = leads
		timeLine.Visible = now.goAt ~= nil
	end

	local function paintTiles()
		local level = PartyParts.levelOf(me.UserId) or 0
		local size = if party then math.max(1, #party.members) else 1
		tiles.level.value.Text = `Lv {Keep.LEVEL}`
		tiles.level.value.TextColor3 = if level < Keep.LEVEL then Theme.BAD else Theme.TEXT
		tiles.boss.value.Text = Widgets.commas(Castellan.healthFor(size))
		local bonus = CharLevel.partyMultiplier(size)
		tiles.bonus.value.Text = `+{math.floor((bonus - 1) * 100 + 0.5)}%`
		tiles.bonus.value.TextColor3 = if bonus > 1 then Theme.GOOD else Theme.TEXT
		if offer then
			tiles.xp.value.Text = Widgets.commas(offer.xp * bonus)
			tiles.coins.value.Text = Widgets.commas(offer.coins)
			tiles.full.value.Text = `{offer.fullLeft} of {offer.fullPerDay}`
			tiles.full.value.TextColor3 = if offer.fullLeft > 0 then Theme.TEXT else Theme.BAD
		end
	end

	local function paintPrizes(now: PartyRules.Offer)
		for _, child in prizes:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		for index, prize in now.prizes do
			local def = ItemDefs.get(prize.id)
			if def == nil then
				continue
			end
			local color = Theme.RARITY_COLORS[def.rarity] or Theme.TEXT
			local holder = make("Frame", {
				Name = prize.id,
				Size = UDim2.new(0, PRIZE, 1, 0),
				BackgroundTransparency = 1,
				LayoutOrder = index,
				Parent = prizes,
			})
			local slot, edge = Widgets.slot(holder, "Slot", PRIZE)
			slot:SetAttribute("SilentClick", true)
			edge.Color = color
			edge.Transparency = 0.25
			local icon = make("ViewportFrame", {
				Name = "Icon",
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Ambient = Color3.fromRGB(170, 160, 150),
				LightColor = Color3.fromRGB(255, 244, 228),
				LightDirection = Vector3.new(-1, -1, -1),
				Parent = slot,
			})
			ItemIcon.item(icon, def)
			local under = Widgets.label(
				holder,
				if prize.chance
					then `{math.floor(prize.chance * 100 + 0.5)}%`
					elseif prize.most > prize.least then `{prize.least}-{prize.most}`
					else "First clear",
				12,
				if prize.chance then Theme.MUTED else Theme.TEXT,
				Theme.FONT_BOLD
			)
			under.Position = UDim2.fromOffset(-6, PRIZE + 4)
			under.Size = UDim2.new(1, 12, 0, 14)
			under.TextXAlignment = Enum.TextXAlignment.Center
			slot.MouseEnter:Connect(function()
				edge.Transparency = 0
				tooltip.show({
					{ text = def.name, color = color, size = 15, title = true },
					{
						text = `{def.rarity} {ItemDefs.KIND_LABELS[def.kind] or def.kind}`,
						color = Theme.MUTED,
						size = 12,
					},
				})
			end)
			slot.MouseLeave:Connect(function()
				edge.Transparency = 0.25
				tooltip.hide()
			end)
		end
	end

	local function paintSeats()
		local now = party
		local leads = now ~= nil and now.leader == me.UserId
		for index, seat in seats do
			local member = if now then now.members[index] else nil
			seat.set(
				member,
				member ~= nil and now ~= nil and member.id == now.leader,
				leads and member ~= nil and member.id ~= me.UserId,
				leads
			)
		end
	end

	-- While it's open: the countdown, and whether you're at the door.
	local running: RBXScriptConnection? = nil
	local whole = PartyRules.GATHER_TIME
	local counting: number? = nil
	local wasNear = false
	local function run()
		local now = party
		if now == nil then
			return
		end
		local goAt = now.goAt
		if goAt then
			setTime((goAt - Workspace:GetServerTimeNow()) / whole)
		end
		local near = nearDoor(now.door)
		if near ~= wasNear then
			wasNear = near
			paintButtons()
		end
	end

	popup.onClosed = function()
		if running then
			running:Disconnect()
			running = nil
		end
		tooltip.hide()
		list.close()
		onClose()
	end

	return {
		open = function(anchor)
			popup.open(anchor)
			if not popup.isOpen() then
				onClose()
				return
			end
			if running == nil then
				running = RunService.PreRender:Connect(run)
				list.open()
				for _, seat in seats do
					seat.redraw() -- they may have put on something else
				end
				paintTiles()
				paintButtons()
			end
			onOpen()
		end,
		close = popup.close,
		isOpen = popup.isOpen,
		setParty = function(now)
			party = now
			list.setParty(now)
			if now == nil then
				counting = nil
				popup.close()
				paintSeats()
				return
			end
			if now.goAt and now.goAt ~= counting then
				whole = math.max(now.goAt - Workspace:GetServerTimeNow(), 0.1)
			end
			counting = now.goAt
			setToggle(now.open)
			paintSeats()
			paintTiles()
			paintButtons()
		end,
		setOffer = function(now)
			offer = now
			list.setFarInvites(now.farInvites)
			paintPrizes(now)
			paintTiles()
		end,
	}
end

return PartyWindow
