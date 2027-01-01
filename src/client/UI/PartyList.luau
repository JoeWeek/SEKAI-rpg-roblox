--!strict
-- PartyList: the part of the party window where you find people.
--
--   Players       everyone in this server, friends first
--   Friends       friends who are online, wherever they are, and Roblox's
--                 list for the rest
--   Open parties  parties anyone can join
--
-- Rows are kept from one refresh to the next, so nothing jumps while you
-- look at it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Keep = require(ReplicatedStorage.Shared.Dungeon.Keep)
local PartyRules = require(ReplicatedStorage.Shared.Dungeon.PartyRules)
local Device = require(script.Parent.Device)
local Friends = require(script.Parent.Friends)
local HudEvents = require(script.Parent.HudEvents)
local PartyParts = require(script.Parent.PartyParts)
local Theme = require(script.Parent.Theme)
local UiSounds = require(script.Parent.UiSounds)
local Widgets = require(script.Parent.Widgets)
local WindowParts = require(script.Parent.Windows.WindowParts)

local make = Widgets.make

type Tab = "Players" | "Friends" | "Open"

-- What a row shows. Without `press` its button is greyed out; without
-- `button` it has none.
type Entry = {
	key: string,
	face: number, -- UserId
	name: string,
	note: string,
	button: string?,
	press: (() -> ())?,
	endsAt: number?, -- a line under the button runs out until then
}

type Row = {
	frame: Frame,
	set: (entry: Entry, order: number) -> (),
	tick: (now: number) -> (),
}

export type PartyList = {
	frame: Frame,
	show: (tab: Tab) -> (),
	setParty: (party: PartyRules.Party?) -> (),
	setFarInvites: (open: boolean) -> (),
	open: () -> (), -- the window is on screen: keep up with the server
	close: () -> (),
}

local TABS: { { id: Tab, label: string } } = {
	{ id = "Players", label = "Players" },
	{ id = "Friends", label = "Friends" },
	{ id = "Open", label = "Open parties" },
}
local TAB_HEIGHT = if Device.PHONE then 38 else 34
local ROW_HEIGHT = 50
local FACE = 36
local BUTTON = if Device.PHONE then Vector2.new(108, 40) else Vector2.new(98, 32)
local STATE_WORDS: { [PartyRules.InviteState]: string } = {
	Waiting = "Invited",
	Coming = "On the way",
	Declined = "Not now",
	Missed = "No answer",
}
local FRIENDS_AGAIN = 31 -- seconds between looks at who's online

local me = Players.LocalPlayer

local PartyList = {}

local function levelNote(userId: number): string
	local level = PartyParts.levelOf(userId)
	return if level then `Lv {level}` else ""
end

local function buildRow(parent: Instance): Row
	local frame = WindowParts.row(parent, ROW_HEIGHT, 0)
	local face = PartyParts.face(frame, FACE)
	face.AnchorPoint = Vector2.new(0, 0.5)
	face.Position = UDim2.new(0, 8, 0.5, 0)
	local name = Widgets.label(frame, "", 15, Theme.TEXT, Theme.FONT_BOLD)
	name.Position = UDim2.fromOffset(FACE + 20, 6)
	name.Size = UDim2.new(1, -(FACE + 20 + BUTTON.X + 20), 0, 20)
	name.TextTruncate = Enum.TextTruncate.AtEnd
	local note = Widgets.label(frame, "", 13, Theme.MUTED)
	note.Position = UDim2.fromOffset(FACE + 20, 26)
	note.Size = UDim2.new(1, -(FACE + 20 + BUTTON.X + 20), 0, 17)
	note.TextTruncate = Enum.TextTruncate.AtEnd

	local button = make("TextButton", {
		Name = "Act",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, 0),
		Size = UDim2.fromOffset(BUTTON.X, BUTTON.Y),
		BackgroundColor3 = Theme.ACCENT,
		AutoButtonColor = false,
		TextSize = 14,
		FontFace = Theme.FONT_BOLD,
		TextColor3 = Theme.TITLE,
		Parent = frame,
	})
	Widgets.corner(button, 5)
	local edge = Widgets.stroke(button, Theme.SILVER, 1, 0.4)
	local line = make("Frame", {
		Name = "Left",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 5, 1, -3),
		Size = UDim2.new(1, -10, 0, 2),
		BackgroundColor3 = Theme.ACCENT,
		BorderSizePixel = 0,
		Visible = false,
		Parent = button,
	})

	local press: (() -> ())? = nil
	local endsAt: number? = nil
	button.MouseEnter:Connect(function()
		if press then
			edge.Transparency = 0.05
			UiSounds.play("Hover")
		end
	end)
	button.MouseLeave:Connect(function()
		edge.Transparency = if press then 0.4 else 0.8
	end)
	button.Activated:Connect(function()
		if press then
			Widgets.pop(button)
			press()
		end
	end)

	return {
		frame = frame,
		set = function(entry, order)
			frame.LayoutOrder = order
			face.Image = PartyParts.head(entry.face)
			name.Text = entry.name
			note.Text = entry.note
			press = entry.press
			endsAt = entry.endsAt
			button.Visible = entry.button ~= nil
			button.Text = entry.button or ""
			local on = press ~= nil
			button:SetAttribute("SilentClick", not on)
			button.BackgroundColor3 = if on then Theme.ACCENT else Theme.TRACK
			button.TextColor3 = if on then Theme.TITLE else Theme.MUTED
			edge.Transparency = if on then 0.4 else 0.8
			line.Visible = endsAt ~= nil
		end,
		tick = function(now)
			local at = endsAt
			if at then
				local left = math.clamp((at - now) / PartyRules.INVITE_TIME, 0, 1)
				line.Size = UDim2.new(left, -10 * left, 0, 2)
			end
		end,
	}
end

-- `send` passes a request to the server.
function PartyList.new(parent: Instance, send: (kind: string, ...any) -> ()): PartyList
	local frame = make("Frame", {
		Name = "People",
		BackgroundTransparency = 1,
		Parent = parent,
	})
	local strip = make("Frame", {
		Name = "Tabs",
		Size = UDim2.new(1, 0, 0, TAB_HEIGHT),
		BackgroundTransparency = 1,
		Parent = frame,
	})
	Widgets.list(strip, Enum.FillDirection.Horizontal, 24, nil, Enum.VerticalAlignment.Center)
	make("Frame", {
		Name = "Rule",
		Position = UDim2.fromOffset(0, TAB_HEIGHT - 1),
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundColor3 = Theme.SILVER,
		BackgroundTransparency = 0.8,
		BorderSizePixel = 0,
		Parent = frame,
	})
	local list = make("ScrollingFrame", {
		Name = "List",
		Position = UDim2.fromOffset(0, TAB_HEIGHT + 10),
		Size = UDim2.new(1, 0, 1, -(TAB_HEIGHT + 10)),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Theme.SILVER,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = frame,
	})
	Widgets.list(list, Enum.FillDirection.Vertical, 6)
	-- (Room for the rows' edges and the scroll bar.)
	make("UIPadding", {
		PaddingLeft = UDim.new(0, 1),
		PaddingRight = UDim.new(0, 10),
		PaddingTop = UDim.new(0, 1),
		PaddingBottom = UDim.new(0, 1),
		Parent = list,
	})
	local nobody = Widgets.label(frame, "", 15, Theme.DIM)
	nobody.AnchorPoint = Vector2.new(0.5, 0.5)
	nobody.Position = UDim2.new(0.5, 0, 0.5, TAB_HEIGHT / 2)
	nobody.TextXAlignment = Enum.TextXAlignment.Center

	-- The rest of your friends, in Roblox's own list.
	local more = make("TextButton", {
		Name = "MoreFriends",
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundColor3 = Theme.ROW,
		AutoButtonColor = false,
		Text = "All friends",
		TextSize = 14,
		FontFace = Theme.FONT_BOLD,
		TextColor3 = Theme.TEXT,
		LayoutOrder = 10000,
		Visible = false,
		Parent = list,
	})
	Widgets.corner(more, 4)
	local moreEdge = Widgets.stroke(more, Theme.SILVER, 1, 0.6)
	more.MouseEnter:Connect(function()
		moreEdge.Transparency = 0.1
		UiSounds.play("Hover")
	end)
	more.MouseLeave:Connect(function()
		moreEdge.Transparency = 0.6
	end)

	local tab: Tab = "Players"
	local party: PartyRules.Party? = nil
	local farInvites = false
	local friends: { Friends.Friend } = {}
	local rows: { [string]: Row } = {}
	local connections: { RBXScriptConnection } = {}
	local isOpen = false
	local queued = false
	local asking = false -- Roblox's own invitation is on its way

	-- Roblox's invitation, to `id` or from its whole list.
	local function throughRoblox(id: number?)
		if asking then
			return
		end
		asking = true
		task.spawn(function()
			if not Friends.invite(id) then
				HudEvents.toast:fire("Roblox can't send that invitation from here.")
				UiSounds.play("Error")
			end
			asking = false
		end)
	end
	more.Activated:Connect(function()
		throughRoblox(nil)
	end)

	-- The button for someone who could be invited; `ask` does it.
	local function inviteButton(
		entry: Entry,
		ask: () -> (),
		members: { [number]: boolean },
		sent: { [number]: PartyRules.Sent }
	)
		local mine = party
		if members[entry.face] then
			entry.button = "In party"
			return
		elseif mine == nil or mine.leader ~= me.UserId then
			return
		end
		local invite = sent[entry.face]
		if invite then
			entry.button = STATE_WORDS[invite.state]
			entry.endsAt = if invite.state == "Waiting" then invite.endsAt else nil
		else
			entry.button = "Invite"
			entry.press = if #mine.members < Keep.SEATS then ask else nil
		end
	end

	local function entriesNow(): { Entry }
		local members: { [number]: boolean } = {}
		local sent: { [number]: PartyRules.Sent } = {}
		if party then
			for _, member in party.members do
				members[member.id] = true
			end
			for _, invite in party.sent do
				sent[invite.id] = invite
			end
		end
		-- How many are in each leader's party.
		local sizes: { [number]: number } = {}
		for _, other in Players:GetPlayers() do
			local leader = other:GetAttribute(PartyRules.ATTRIBUTES.LEADER)
			if typeof(leader) == "number" then
				sizes[leader] = (sizes[leader] or 0) + 1
			end
		end

		local entries: { Entry } = {}
		local function here(other: Player)
			if other:GetAttribute("InMenu") == true then
				return -- nobody to invite yet
			end
			local note = levelNote(other.UserId)
			local leader = other:GetAttribute(PartyRules.ATTRIBUTES.LEADER)
			local size = if typeof(leader) == "number" then sizes[leader] or 1 else 1
			if size > 1 and not members[other.UserId] then
				note ..= ` · in a party of {size}`
			end
			local entry: Entry = {
				key = `p{other.UserId}`,
				face = other.UserId,
				name = other.DisplayName,
				note = note,
			}
			inviteButton(entry, function()
				send("Invite", other.UserId)
			end, members, sent)
			table.insert(entries, entry)
		end

		if tab == "Players" then
			local others = Players:GetPlayers()
			local isFriend: { [Player]: boolean } = {}
			for _, other in others do
				isFriend[other] = other ~= me and Friends.isFriend(other)
			end
			table.sort(others, function(a, b)
				if isFriend[a] ~= isFriend[b] then
					return isFriend[a]
				end
				return a.DisplayName:lower() < b.DisplayName:lower()
			end)
			for _, other in others do
				if other ~= me and other.Parent == Players then
					here(other)
				end
			end
		elseif tab == "Friends" then
			local inServer: { [number]: boolean } = {}
			for _, other in Players:GetPlayers() do
				if other ~= me and Friends.isFriend(other) then
					inServer[other.UserId] = true
					here(other)
				end
			end
			for _, playing in { true, false } do
				for _, friend in friends do
					if friend.playing ~= playing or inServer[friend.id] then
						continue
					end
					local entry: Entry = {
						key = `f{friend.id}`,
						face = friend.id,
						name = friend.name,
						note = if playing then "In another server" else "Online",
					}
					inviteButton(entry, function()
						if playing and farInvites then
							send("Invite", friend.id)
						else
							throughRoblox(friend.id)
						end
					end, members, sent)
					table.insert(entries, entry)
				end
			end
		else
			for _, other in Players:GetPlayers() do
				local size = sizes[other.UserId] or 0
				if
					other:GetAttribute(PartyRules.ATTRIBUTES.OPEN) == true
					and size > 0
					and not members[other.UserId]
				then
					table.insert(entries, {
						key = `o{other.UserId}`,
						face = other.UserId,
						name = other.DisplayName,
						note = `{levelNote(other.UserId)} · {size} of {Keep.SEATS}`,
						button = if size < Keep.SEATS then "Join" else "Full",
						press = if size < Keep.SEATS
							then function()
								send("Join", other.UserId)
							end
							else nil,
					})
				end
			end
		end
		return entries
	end

	local function refresh()
		local shown = tab
		local entries = entriesNow() -- (may yield, the first time it sees someone)
		if tab ~= shown then
			return
		end
		local used: { [string]: boolean } = {}
		for order, entry in entries do
			used[entry.key] = true
			local row = rows[entry.key]
			if row == nil then
				row = buildRow(list)
				rows[entry.key] = row
			end
			row.set(entry, order)
			row.tick(Workspace:GetServerTimeNow())
		end
		for key, row in rows do
			if not used[key] then
				row.frame:Destroy()
				rows[key] = nil
			end
		end
		more.Visible = tab == "Friends"
		nobody.Text = if #entries > 0
			then ""
			elseif tab == "Players" then "Nobody else is here"
			elseif tab == "Friends" then "No friends online"
			else "No open parties"
	end

	local function queueRefresh()
		if queued or not isOpen then
			return
		end
		queued = true
		task.defer(function()
			queued = false
			if isOpen then
				refresh()
			end
		end)
	end

	-- Tabs
	local paints: { [Tab]: (hover: boolean) -> () } = {}
	local function pick(id: Tab)
		tab = id
		for _, paint in paints do
			paint(false)
		end
		list.CanvasPosition = Vector2.zero
		queueRefresh()
	end
	for index, option in TABS do
		local button = make("TextButton", {
			Name = option.id,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			BackgroundTransparency = 1,
			AutoButtonColor = false,
			Text = option.label,
			TextSize = 16,
			FontFace = Theme.FONT_TITLE,
			LayoutOrder = index,
			Parent = strip,
		})
		button:SetAttribute("SilentClick", true)
		local under = make("Frame", {
			Name = "Under",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 1),
			Size = UDim2.fromOffset(0, 2),
			BackgroundColor3 = Theme.ACCENT,
			BorderSizePixel = 0,
			ZIndex = 2,
			Parent = button,
		})
		paints[option.id] = function(hover: boolean)
			local on = tab == option.id
			button.TextColor3 = if on then Theme.TITLE elseif hover then Theme.TEXT else Theme.DIM
			TweenService
				:Create(under, Theme.FAST, { Size = UDim2.new(if on then 1 else 0, 0, 0, 2) })
				:Play()
		end
		button.MouseEnter:Connect(function()
			paints[option.id](true)
			UiSounds.play("Hover")
		end)
		button.MouseLeave:Connect(function()
			paints[option.id](false)
		end)
		button.Activated:Connect(function()
			if tab ~= option.id then
				UiSounds.play("Tab")
				pick(option.id)
			end
		end)
	end
	pick("Players")

	local function watch(other: Player)
		table.insert(connections, other.AttributeChanged:Connect(queueRefresh))
	end

	return {
		frame = frame,
		show = pick,
		setParty = function(now)
			party = now
			queueRefresh()
		end,
		setFarInvites = function(open)
			farInvites = open
		end,
		open = function()
			if isOpen then
				return
			end
			isOpen = true
			table.insert(connections, Players.PlayerRemoving:Connect(queueRefresh))
			table.insert(
				connections,
				Players.PlayerAdded:Connect(function(other)
					watch(other)
					queueRefresh()
				end)
			)
			for _, other in Players:GetPlayers() do
				watch(other)
			end
			local lookAt = 0
			table.insert(
				connections,
				RunService.PreRender:Connect(function()
					local now = Workspace:GetServerTimeNow()
					for _, row in rows do
						row.tick(now)
					end
					if os.clock() >= lookAt then
						lookAt = os.clock() + FRIENDS_AGAIN
						task.spawn(function()
							friends = Friends.online()
							queueRefresh()
						end)
					end
				end)
			)
			queueRefresh()
		end,
		close = function()
			isOpen = false
			for _, connection in connections do
				connection:Disconnect()
			end
			table.clear(connections)
		end,
	}
end

return PartyList
