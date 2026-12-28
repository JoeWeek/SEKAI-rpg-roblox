--!strict
-- FarInvite: party invitations to friends playing in another server of the
-- world.
--
-- Servers pass them to each other (MessagingService, which usually takes a
-- second or two and may lose one now and then). Whoever says yes is moved to
-- the server that asked, which is the only one that knows it did: see
-- Party.arrived.
--
-- Friends who aren't playing are asked through Roblox itself instead, by the
-- client (SocialService); Roblox puts them in the right server.

local MessagingService = game:GetService("MessagingService")
local RunService = game:GetService("RunService")

local TOPIC = "DungeonInvite"
local TRIES = 5
local RETRY_TIME = 10

export type Ask = {
	to: number, -- UserId of the friend
	from: number, -- UserId of who asks
	name: string,
	size: number, -- how many are in the party
	server: string, -- JobId of the server that asks
}

export type Answer = {
	to: number, -- UserId of who asked
	from: number, -- UserId of the friend
	name: string,
	level: number,
	yes: boolean,
	server: string, -- JobId of the server that asked
}

local FarInvite = {}

local listening = false

local function publish(message: { [string]: any }): boolean
	local ok, err = pcall(function()
		MessagingService:PublishAsync(TOPIC, message)
	end)
	if not ok then
		warn(`[Dungeon] an invitation to another server failed: {err}`)
	end
	return ok
end

-- Whether friends in other servers can be asked to come here: not from
-- Studio, nor to a private server, which can't be joined that way.
function FarInvite.isOpen(): boolean
	return listening and game.PrivateServerId == ""
end

-- Yields. False if it couldn't be sent.
function FarInvite.ask(to: number, from: Player, size: number): boolean
	local ask: Ask = {
		to = to,
		from = from.UserId,
		name = from.DisplayName,
		size = size,
		server = game.JobId,
	}
	return publish({ ask = ask })
end

-- Yields.
function FarInvite.answer(ask: Ask, friend: Player, level: number, yes: boolean)
	local answer: Answer = {
		to = ask.from,
		from = friend.UserId,
		name = friend.DisplayName,
		level = level,
		yes = yes,
		server = ask.server,
	}
	publish({ answer = answer })
end

-- `asked` gets the invitations of other servers, `answered` the answers to
-- this one's. (Every server hears every message.)
function FarInvite.start(asked: (Ask) -> (), answered: (Answer) -> ())
	if RunService:IsStudio() then
		return
	end
	task.spawn(function()
		for _ = 1, TRIES do
			local ok, err = pcall(function()
				MessagingService:SubscribeAsync(TOPIC, function(message)
					local data = message.Data
					if typeof(data) ~= "table" then
						return
					elseif data.ask and data.ask.server ~= game.JobId then
						asked(data.ask)
					elseif data.answer and data.answer.server == game.JobId then
						answered(data.answer)
					end
				end)
			end)
			if ok then
				listening = true
				return
			end
			warn(`[Dungeon] can't hear other servers' invitations yet: {err}`)
			task.wait(RETRY_TIME)
		end
	end)
end

return FarInvite
