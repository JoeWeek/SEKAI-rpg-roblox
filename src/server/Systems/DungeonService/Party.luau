--!strict
-- Party: who goes into the dungeon together.
--
-- Using the summit gate's door opens the party window and makes you the
-- leader of a party of one. From there you can go in alone, or invite
-- players in this server, friends in another one (FarInvite) and friends who
-- aren't playing yet (the client asks Roblox for that). A leader can also
-- open the party to anyone in the server. When the leader says go, everyone
-- has a few seconds to step out, and then they all go in, wherever they are.
--
-- The members get the party as it is after every change (PartyEvent "Party",
-- nothing once they're out of it). Everyone else only sees the attributes in
-- PartyRules. "Door" opens the window, with what the dungeon would pay;
-- "Invited" and "InviteGone" are about invitations to them. Clients send
-- PartyRequest (kind, ...):
--
--   Invite (userId)    leader: ask someone
--   Remove (userId)    leader: send someone out
--   Open (boolean)     leader: whether anyone can join
--   Go, Stop           leader: start or call off going in
--   Answer (userId, yes)  to an invitation from that player
--   Join (userId)      that leader's open party
--   Leave
--   Look (boolean)     their party window was opened or closed
--
-- A party of one ends when its window closes, unless someone is still being
-- waited for.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Keep = require(ReplicatedStorage.Shared.Dungeon.Keep)
local PartyRules = require(ReplicatedStorage.Shared.Dungeon.PartyRules)
local Places = require(ReplicatedStorage.Shared.Dungeon.Places)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RateLimiter = require(script.Parent.Parent.Parent.Lib.RateLimiter)
local PlayerDataService = require(script.Parent.Parent.PlayerDataService)
local FarInvite = require(script.Parent.FarInvite)
local Rewards = require(script.Parent.Rewards)

local BEAT = 0.25 -- seconds between looks at the clock
local MISSED_REST = 6 -- seconds before someone who didn't answer can be asked again
local DECLINED_REST = 60 -- and someone who said no
local COMING_TIME = 90 -- seconds a seat is kept for someone changing servers
local ASKS_AT_ONCE = 3 -- invitations one player can have open
local ARRIVE_TIME = 60 -- seconds to wait for the body of someone who's starting to play

type Invite = {
	state: PartyRules.InviteState,
	endsAt: number,
	name: string,
	level: number,
}

type Party = {
	leader: Player,
	members: { Player }, -- in the order they joined
	standIns: { PartyRules.Member }, -- testing (/party): seats taken by nobody
	open: boolean,
	invites: { [number]: Invite }, -- by UserId
	sentOut: { [number]: true }, -- can't come back without an invitation
	goAt: number?,
	going: boolean, -- on their way in
}

-- An invitation someone here has yet to answer.
type Ask = {
	party: Party?, -- in this server...
	far: FarInvite.Ask?, -- ...or in another one
	endsAt: number,
}

-- What the dungeon does for parties.
export type Trip = {
	-- Takes them in. True if that's to another place, so they leave this
	-- server. Yields until they're off.
	enter: ({ Player }) -> boolean,
	-- In the dungeon, or on the way in or out.
	busy: (Player) -> boolean,
	-- Moves a player to another server, to join the party of `host`.
	follow: (player: Player, server: string, host: number) -> (),
}

local Party = {}

local event: RemoteEvent
local door: BasePart? = nil
local trip: Trip
local all: { [Party]: true } = {}
local parties: { [Player]: Party } = {}
local asks: { [Player]: { [number]: Ask } } = {} -- by the UserId of who asks
local looking: { [Player]: true } = {} -- their window is open
local quiet: { [string]: number } = {} -- "asker:asked" -> when they may ask again

local function clock(): number
	return Workspace:GetServerTimeNow()
end

local function tell(player: Player, text: string)
	Remotes.get("Notice"):FireClient(player, text)
end

local function levelOf(player: Player): number
	local level = player:GetAttribute("CharLevel")
	return if typeof(level) == "number" then level else 0
end

-- Whether they can be in a party right now.
local function ready(player: Player): boolean
	return player.Parent == Players and PlayerDataService.isLoaded(player) and not trip.busy(player)
end

-- Seats taken, with those kept for friends on their way.
local function taken(party: Party): number
	local count = #party.members + #party.standIns
	for _, invite in party.invites do
		if invite.state == "Coming" then
			count += 1
		end
	end
	return count
end

-- Telling clients ----------------------------------------------------------------

local function setAttributes(player: Player, party: Party?)
	local names = PartyRules.ATTRIBUTES
	player:SetAttribute(names.LEADER, if party then party.leader.UserId else nil)
	player:SetAttribute(
		names.OPEN,
		if party and party.leader == player and party.open then true else nil
	)
end

-- Sends the party as it is to everyone in it.
local function show(party: Party)
	local at = door
	if at == nil then
		return
	end
	local members: { PartyRules.Member } = {}
	for _, player in party.members do
		table.insert(
			members,
			{ id = player.UserId, name = player.DisplayName, level = levelOf(player) }
		)
	end
	for _, member in party.standIns do
		table.insert(members, member)
	end
	local sent: { PartyRules.Sent } = {}
	for id, invite in party.invites do
		table.insert(sent, { id = id, state = invite.state, endsAt = invite.endsAt })
		if invite.state == "Coming" then
			table.insert(
				members,
				{ id = id, name = invite.name, level = invite.level, coming = true }
			)
		end
	end
	local state: PartyRules.Party = {
		leader = party.leader.UserId,
		members = members,
		open = party.open,
		sent = sent,
		goAt = party.goAt,
		door = at.Position,
	}
	for _, player in party.members do
		setAttributes(player, party)
		event:FireClient(player, "Party", state)
	end
end

-- Takes back the invitations its party hasn't had an answer to.
local function withdraw(party: Party)
	for player, mine in asks do
		for from, ask in mine do
			if ask.party == party then
				mine[from] = nil
				event:FireClient(player, "InviteGone", from)
			end
		end
	end
	for id, invite in party.invites do
		if invite.state == "Waiting" then
			party.invites[id] = nil
		end
	end
end

-- Parties ------------------------------------------------------------------------

local function make(leader: Player): Party
	local party: Party = {
		leader = leader,
		members = { leader },
		standIns = {},
		open = false,
		invites = {},
		sentOut = {},
		goAt = nil,
		going = false,
	}
	all[party] = true
	parties[leader] = party
	return party
end

-- Ends a party of one that nobody is looking at or on their way to, and
-- shows any other as it is now.
local leave: (player: Player, moving: boolean?) -> ()
local function settle(party: Party)
	if
		#party.members == 1
		and #party.standIns == 0
		and not looking[party.leader]
		and not party.open
		and not party.going
		and party.goAt == nil
	then
		local waiting = false
		for _, invite in party.invites do
			if invite.state == "Waiting" or invite.state == "Coming" then
				waiting = true
			end
		end
		if not waiting then
			leave(party.leader)
			return
		end
	end
	show(party)
end

-- `moving`: straight into another party, so their window stays open.
leave = function(player: Player, moving: boolean?)
	local party = parties[player]
	if party == nil then
		return
	end
	parties[player] = nil
	local index = table.find(party.members, player)
	if index then
		table.remove(party.members, index)
	end
	if player.Parent == Players then
		setAttributes(player, nil)
		if not moving then
			looking[player] = nil
			event:FireClient(player, "Party")
		end
	end
	if #party.members == 0 then
		withdraw(party)
		all[party] = nil
		return
	end
	if party.leader == player then
		party.leader = party.members[1]
		party.goAt = nil
	end
	settle(party)
end

local function asksOf(player: Player): { [number]: Ask }
	local mine = asks[player]
	if mine == nil then
		mine = {}
		asks[player] = mine
	end
	return mine
end

local function join(player: Player, party: Party): boolean
	if parties[player] == party then
		return true
	end
	if not ready(player) then
		return false
	end
	local invite = party.invites[player.UserId]
	local seats = taken(party)
	if invite and invite.state == "Coming" then
		seats -= 1 -- theirs
	end
	if not all[party] or party.going then
		tell(player, "They've already left.")
		return false
	elseif seats >= Keep.SEATS then
		tell(player, "That party is full.")
		return false
	end
	leave(player, true)
	party.invites[player.UserId] = nil
	party.sentOut[player.UserId] = nil
	quiet[`{party.leader.UserId}:{player.UserId}`] = nil
	local mine = asksOf(player)
	for from, ask in mine do
		if ask.party == party then -- they came in without answering it
			mine[from] = nil
			event:FireClient(player, "InviteGone", from)
		end
	end
	table.insert(party.members, player)
	parties[player] = party
	if party.goAt then
		party.goAt = math.max(party.goAt, clock() + PartyRules.JOINED_TIME)
	end
	show(party)
	return true
end

local function go(party: Party)
	party.goAt = nil
	party.going = true
	withdraw(party)
	local group: { Player } = {}
	for _, player in party.members do
		if ready(player) then
			table.insert(group, player)
		end
	end
	task.spawn(function()
		local away = trip.enter(group)
		party.going = false
		if away then
			-- They leave the party as they leave the server; whoever
			-- couldn't is still in it.
			return
		end
		for _, player in table.clone(party.members) do
			leave(player)
		end
	end)
	show(party) -- (their screens are going black by now)
end

-- Invitations --------------------------------------------------------------------

-- Asks someone in this server. False if they can't be asked right now.
local function askHere(target: Player, party: Party, from: Player): boolean
	local mine = asksOf(target)
	local open = 0
	for _ in mine do
		open += 1
	end
	if not ready(target) or open >= ASKS_AT_ONCE then
		return false
	end
	local endsAt = clock() + PartyRules.INVITE_TIME
	mine[from.UserId] = { party = party, far = nil, endsAt = endsAt }
	party.invites[target.UserId] = {
		state = "Waiting",
		endsAt = endsAt,
		name = target.DisplayName,
		level = levelOf(target),
	}
	quiet[`{from.UserId}:{target.UserId}`] = endsAt
	local invitation: PartyRules.Invitation = {
		from = from.UserId,
		name = from.DisplayName,
		size = #party.members + #party.standIns,
		endsAt = endsAt,
	}
	event:FireClient(target, "Invited", invitation)
	return true
end

-- Asks a friend in another server.
local function askFar(id: number, party: Party, from: Player)
	local invite: Invite = {
		state = "Waiting",
		endsAt = clock() + PartyRules.INVITE_TIME,
		name = "",
		level = 0,
	}
	party.invites[id] = invite
	quiet[`{from.UserId}:{id}`] = invite.endsAt
	task.spawn(function()
		local ok, friends = pcall(from.IsFriendsWithAsync, from, id)
		if ok and friends and FarInvite.ask(id, from, #party.members) then
			return
		end
		if party.invites[id] == invite and invite.state == "Waiting" then
			party.invites[id] = nil
			quiet[`{from.UserId}:{id}`] = nil
			tell(from, "Couldn't reach them. Try again in a moment.")
			if all[party] then
				settle(party)
			end
		end
	end)
end

local function declined(party: Party, id: number, from: number)
	local invite = party.invites[id]
	if invite then
		invite.state = "Declined"
		invite.endsAt = clock() + DECLINED_REST
		quiet[`{from}:{id}`] = invite.endsAt
	end
	settle(party)
end

-- An invitation from another server, for someone here.
local function askedFromAfar(far: FarInvite.Ask)
	local target = Players:GetPlayerByUserId(far.to)
	if target == nil or not ready(target) then
		return
	end
	local mine = asksOf(target)
	local open = 0
	for _ in mine do
		open += 1
	end
	if open >= ASKS_AT_ONCE then
		return
	end
	local endsAt = clock() + PartyRules.INVITE_TIME
	mine[far.from] = { party = nil, far = far, endsAt = endsAt }
	local invitation: PartyRules.Invitation =
		{ from = far.from, name = far.name, size = far.size, endsAt = endsAt }
	event:FireClient(target, "Invited", invitation)
end

-- The answer of a friend in another server.
local function answeredFromAfar(answer: FarInvite.Answer)
	local from = Players:GetPlayerByUserId(answer.to)
	local party = if from then parties[from] else nil
	local invite = if party then party.invites[answer.from] else nil
	if party == nil or invite == nil or invite.state ~= "Waiting" then
		return
	end
	if answer.yes then
		invite.state = "Coming"
		invite.name = answer.name
		invite.level = answer.level
		invite.endsAt = clock() + COMING_TIME
		show(party)
	else
		declined(party, answer.from, answer.to)
	end
end

-- Requests -----------------------------------------------------------------------

local function offerTo(player: Player): PartyRules.Offer
	local offer = Rewards.offer(player)
	offer.farInvites = FarInvite.isOpen()
	return offer
end

local function nearDoor(player: Player): boolean
	local at = door
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return at ~= nil
		and humanoid ~= nil
		and humanoid.Health > 0
		and root ~= nil
		and root:IsA("BasePart")
		and (root.Position - at.Position).Magnitude <= PartyRules.DOOR_REACH
end

-- The party `player` leads, if it can still change.
local function led(player: Player): Party?
	local party = parties[player]
	return if party and party.leader == player and not party.going then party else nil
end

-- A UserId a client sent, if it could be one.
local function userId(value: unknown): number?
	if typeof(value) == "number" and value % 1 == 0 and math.abs(value) < 2 ^ 53 then
		return value
	end
	return nil
end

local handlers: { [string]: (player: Player, value: unknown, second: unknown) -> () } = {}

function handlers.Invite(player, value)
	local party, id = led(player), userId(value)
	if party == nil or id == nil or id == player.UserId then
		return
	end
	local old = party.invites[id]
	if old and (old.state == "Waiting" or old.state == "Coming") then
		return
	end
	if taken(party) >= Keep.SEATS then
		tell(player, "Your party is full.")
		return
	end
	if clock() < (quiet[`{player.UserId}:{id}`] or 0) then
		tell(player, "You've just asked them. Give it a moment.")
		return
	end
	local target = Players:GetPlayerByUserId(id)
	if target then
		if parties[target] == party then
			return
		elseif not askHere(target, party, player) then
			tell(player, `{target.DisplayName} can't join right now.`)
			return
		end
	elseif FarInvite.isOpen() then
		askFar(id, party, player)
	else
		tell(player, "They aren't in this server.")
		return
	end
	show(party)
end

function handlers.Remove(player, value)
	local party, id = led(player), userId(value)
	if party == nil or id == nil or id == player.UserId then
		return
	end
	for index, member in party.standIns do
		if member.id == id then
			table.remove(party.standIns, index)
			settle(party)
			return
		end
	end
	local target = Players:GetPlayerByUserId(id)
	if target and parties[target] == party then
		party.sentOut[id] = true
		leave(target)
		tell(target, "You're no longer in the party.")
	end
end

function handlers.Open(player, open)
	local party = led(player)
	if party and typeof(open) == "boolean" and party.open ~= open then
		party.open = open
		settle(party)
	end
end

function handlers.Go(player)
	local party = led(player)
	if party == nil or party.goAt or not ready(player) then
		return
	end
	if not nearDoor(player) then
		tell(player, "Go to the dungeon's door first.")
	elseif #party.members + #party.standIns == 1 then
		go(party)
	else
		party.goAt = clock() + PartyRules.GATHER_TIME
		show(party)
	end
end

function handlers.Stop(player)
	local party = led(player)
	if party and party.goAt then
		party.goAt = nil
		show(party)
	end
end

function handlers.Answer(player, value, yes)
	local mine, from = asks[player], userId(value)
	if mine == nil or from == nil then
		return
	end
	local ask = mine[from]
	if ask == nil then
		return
	end
	mine[from] = nil
	local party, far = ask.party, ask.far
	if party then
		if yes == true then
			quiet[`{from}:{player.UserId}`] = nil
			if not join(player, party) and all[party] then
				party.invites[player.UserId] = nil
				settle(party)
			end
		elseif all[party] then
			declined(party, player.UserId, from)
		end
	elseif far then
		if yes == true and ready(player) then
			leave(player)
			task.spawn(FarInvite.answer, far, player, levelOf(player), true)
			trip.follow(player, far.server, far.from)
		else
			FarInvite.answer(far, player, levelOf(player), false)
		end
	end
end

function handlers.Join(player, value)
	local id = userId(value)
	local leader = if id then Players:GetPlayerByUserId(id) else nil
	local party = if leader then parties[leader] else nil
	if party == nil or party.leader ~= leader or not party.open then
		tell(player, "That party isn't open any more.")
	elseif party.sentOut[player.UserId] then
		tell(player, "You need an invitation to that party.")
	elseif join(player, party) then
		tell(party.leader, `{player.DisplayName} joined your party.`)
	end
end

function handlers.Leave(player)
	local party = parties[player]
	if party and not party.going then
		leave(player)
	end
end

function handlers.Look(player, open)
	if open == true then
		looking[player] = true
		event:FireClient(player, "Offer", offerTo(player))
	else
		looking[player] = nil
	end
	local party = parties[player]
	if party and not party.going then
		settle(party)
	end
end

-- The clock ------------------------------------------------------------------------

local function beat()
	local now = clock()
	for party in table.clone(all) do
		local changed = false
		for id, invite in party.invites do
			if now >= invite.endsAt then
				changed = true
				if invite.state == "Waiting" then
					invite.state = "Missed"
					invite.endsAt = now + MISSED_REST
				else
					party.invites[id] = nil
				end
			end
		end
		if party.goAt and now >= party.goAt then
			go(party)
		elseif changed then
			settle(party)
		end
	end
	for _, mine in asks do
		for from, ask in mine do
			if now >= ask.endsAt then
				mine[from] = nil
			end
		end
	end
	for pair, at in quiet do
		if now >= at then
			quiet[pair] = nil
		end
	end
end

-- For DungeonService -----------------------------------------------------------------

-- Opens the window with their party in it, or a new one. It closes when they
-- walk away from `spot`.
local function openFor(player: Player, spot: BasePart?)
	if not ready(player) then
		return
	end
	looking[player] = true
	show(parties[player] or make(player))
	event:FireClient(player, "Door", spot, offerTo(player))
end

-- `player` used the gate's door.
function Party.atDoor(player: Player)
	openFor(player, door)
end

-- Someone just joined this server. If a friend's invitation brought them
-- here, they join that party (they've said yes in the server they came
-- from) or get the invitation (they came from outside). Yields.
function Party.arrived(player: Player)
	local data = player:GetJoinData() :: any
	local fromTeleport = data.TeleportData
	local host: number? = nil
	local saidYes = false
	if typeof(fromTeleport) == "table" then
		host = tonumber(fromTeleport[Places.JOINS_PARTY])
		saidYes = host ~= nil
	elseif typeof(data.LaunchData) == "string" then
		local id: string? = data.LaunchData:match(`^{PartyRules.LAUNCH}(%d+)$`)
		host = if id then tonumber(id) else nil
	end
	if host == nil then
		return
	end
	while player.Parent == Players and not PlayerDataService.isLoaded(player) do
		task.wait(0.5) -- their save is loading, or they're picking a character
	end
	local waitUntil = os.clock() + ARRIVE_TIME
	while
		player.Parent == Players
		and os.clock() < waitUntil
		and (door == nil or player.Character == nil or not PlayerDataService.isLoaded(player))
	do
		task.wait(0.5)
	end
	local from = Players:GetPlayerByUserId(host)
	if door == nil or not ready(player) then
		return
	end
	local party = if from then parties[from] else nil
	local invite = if party then party.invites[player.UserId] else nil
	if party and saidYes and invite and invite.state == "Coming" then
		join(player, party)
	elseif saidYes then
		tell(player, "That party has already left.")
	elseif from and from ~= player and ready(from) then
		-- (Launch data can be made up, so make sure they know each other.)
		local ok, friends = pcall(from.IsFriendsWithAsync, from, player.UserId)
		if ok and friends and ready(from) and ready(player) and not parties[player] then
			local theirs = parties[from] or make(from)
			if taken(theirs) < Keep.SEATS and not theirs.going then
				askHere(player, theirs, from)
			end
			settle(theirs)
		end
	end
end

-- Testing (/party): fills the seats of the player's party with people who
-- aren't there.
function Party.sample(player: Player)
	local people: { PartyRules.Member } = {
		{ id = 156, name = "Builderman", level = 9 },
		{ id = 261, name = "Shedletsky", level = 14 },
		{ id = 1, name = "Roblox", level = 6 },
	}
	openFor(player, nil)
	local party = led(player)
	if party == nil then
		return
	end
	for _, member in people do
		if taken(party) < Keep.SEATS then
			table.insert(party.standIns, member)
		end
	end
	show(party)
end

-- Testing (/party invite): an invitation from someone who isn't there.
function Party.sampleInvite(player: Player)
	local invitation: PartyRules.Invitation = {
		from = 156,
		name = "Builderman",
		size = 2,
		endsAt = clock() + PartyRules.INVITE_TIME,
	}
	event:FireClient(player, "Invited", invitation)
end

-- `at`: the spot in front of the gate's door.
function Party.start(at: BasePart, does: Trip)
	door = at
	trip = does
	Players.PlayerRemoving:Connect(function(player)
		leave(player)
		asks[player] = nil
		looking[player] = nil
	end)
	-- Back to the main menu, or another character.
	PlayerDataService.characterLeaving:connect(function(player)
		leave(player)
	end)
	FarInvite.start(askedFromAfar, answeredFromAfar)
	Remotes.get("PartyRequest").OnServerEvent
		:Connect(function(player: Player, kind: unknown, value: unknown, second: unknown)
			if typeof(kind) ~= "string" or not RateLimiter.allow(player, "Party", 5, 10) then
				return
			end
			local handler = handlers[kind]
			if handler then
				handler(player, value, second)
			end
		end)
	task.spawn(function()
		while true do
			task.wait(BEAT)
			beat()
		end
	end)
end

function Party.init()
	event = Remotes.get("PartyEvent")
	Remotes.get("PartyRequest")
end

return Party
