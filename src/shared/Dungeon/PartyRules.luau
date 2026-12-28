--!strict
-- Dungeon parties: what the server and the clients both need to know. The
-- server runs them (DungeonService/Party); the window, the panel at the top
-- of the screen and the invitations are drawn by
-- Client/Controllers/PartyController.

-- Someone in a party, or on their way to it from another server.
export type Member = {
	id: number, -- UserId
	name: string,
	level: number,
	coming: boolean?, -- said yes, and is changing servers
}

-- How an invitation went, as its party sees it.
export type InviteState = "Waiting" | "Coming" | "Declined" | "Missed"

export type Sent = {
	id: number, -- who was asked (UserId)
	state: InviteState,
	endsAt: number, -- server time when they can be asked again, or stop being waited for
}

-- A party, as sent to everyone in it.
export type Party = {
	leader: number, -- UserId
	members: { Member }, -- in the order they joined
	open: boolean, -- anyone in the server can join
	sent: { Sent },
	goAt: number?, -- server time when they go in, once the leader says so
	door: Vector3,
}

-- An invitation, as its receiver sees it.
export type Invitation = {
	from: number, -- UserId of who asks
	name: string,
	size: number, -- how many are in the party
	endsAt: number,
}

export type Prize = {
	id: string, -- an ItemDefs id
	least: number,
	most: number,
	chance: number?, -- 0 to 1; always there if left out
}

-- What the dungeon would pay the player now, for their window.
export type Offer = {
	xp: number, -- alone; a party gets CharLevel.partyMultiplier times that
	coins: number,
	prizes: { Prize },
	fullLeft: number, -- clears left today that pay full XP
	fullPerDay: number,
	farInvites: boolean, -- friends in other servers can be asked from here
}

local PartyRules = {}

PartyRules.INVITE_TIME = 30 -- seconds to answer an invitation
PartyRules.GATHER_TIME = 6 -- seconds between the leader's word and going in
PartyRules.JOINED_TIME = 3 -- at least this long once someone else joins
PartyRules.DOOR_REACH = 26 -- studs from the door that its leader can say so

-- Seen by everyone in the server.
PartyRules.ATTRIBUTES = table.freeze({
	LEADER = "Party", -- on each member: their leader's UserId
	OPEN = "PartyOpen", -- on a leader: anyone can join
})

-- An invitation sent through Roblox carries this and the UserId of who sent
-- it. (Roblox puts whoever accepts in that player's server.)
PartyRules.LAUNCH = "party:"

return table.freeze(PartyRules)
