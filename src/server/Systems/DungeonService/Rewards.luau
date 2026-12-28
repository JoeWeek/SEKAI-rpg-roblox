--!strict
-- Rewards: what beating the Castellan pays.
--
-- Character XP comes at once. Coins and items wait in the player's own
-- chest: open() hands them over, and settle() does the same without the
-- show for someone who goes without opening it (leaves, or loses their
-- connection), so a win is never lost.
--
-- Every clear is worth full XP three times a day, then half (Activities).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local Keep = require(ReplicatedStorage.Shared.Dungeon.Keep)
local PartyRules = require(ReplicatedStorage.Shared.Dungeon.PartyRules)
local Bag = require(ReplicatedStorage.Shared.Items.Bag)
local Activities = require(ReplicatedStorage.Shared.Progression.Activities)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local CharacterLevelService = require(script.Parent.Parent.CharacterLevelService)
local CoinService = require(script.Parent.Parent.CoinService)
local InventoryService = require(script.Parent.Parent.InventoryService)
local PlayerDataService = require(script.Parent.Parent.PlayerDataService)

local KEY = "CastleDungeon" -- saved in CharacterData.activityDone: never change it
local FIRST_DONE = `DungeonFirstClear:{KEY}`

local FIRST_COINS = 10000
local COINS = 5000
local FIRST_ITEM = "ShacklebreakerRing"
local LINKS = { 2, 4 } -- from, to
-- One more roll in every chest: the chance of each (the rest is nothing).
local ROLL: { { item: string, chance: number } } = {
	{ item = "GoldTrimSword", chance = 0.12 },
	{ item = "ChainmailHauberk", chance = 0.10 },
	{ item = "KiteShield", chance = 0.05 },
}

export type Loot = {
	coins: number,
	items: { Types.ItemStack },
}

type Waiting = { character: Types.CharacterData, loot: Loot }

local Rewards = {}

local random = Random.new()
local waiting: { [Player]: Waiting } = {}

-- What's in a chest. `luck` (0 to 1) decides the extra roll.
function Rewards.fill(first: boolean, links: number, luck: number): Loot
	local items: { Types.ItemStack } = {}
	if first then
		table.insert(items, { id = FIRST_ITEM, n = 1 })
	end
	table.insert(items, { id = "ShackleLink", n = links })
	local from = 0
	for _, roll in ROLL do
		if luck >= from and luck < from + roll.chance then
			table.insert(items, { id = roll.item, n = 1 })
		end
		from += roll.chance
	end
	return { coins = if first then FIRST_COINS else COINS, items = items }
end

-- What beating him would pay `player` now, for the window at the gate.
function Rewards.offer(player: Player): PartyRules.Offer
	local character = PlayerDataService.getActiveCharacter(player)
	local first = character ~= nil and not character.activityDone[FIRST_DONE]
	local options = { contentLevel = Keep.LEVEL, key = KEY }
	local xp, fullLeft = CharacterLevelService.preview(player, "DungeonClear", options)
	if first then
		xp = CharacterLevelService.preview(player, "DungeonFirstClear", options)
	end
	local prizes: { PartyRules.Prize } = {}
	if first then
		table.insert(prizes, { id = FIRST_ITEM, least = 1, most = 1 })
	end
	table.insert(prizes, { id = "ShackleLink", least = LINKS[1], most = LINKS[2] })
	for _, roll in ROLL do
		table.insert(prizes, { id = roll.item, least = 1, most = 1, chance = roll.chance })
	end
	local daily = Activities.get("DungeonClear")
	return {
		xp = xp,
		coins = if first then FIRST_COINS else COINS,
		prizes = prizes,
		fullLeft = fullLeft,
		fullPerDay = if daily then daily.fullPerDay else 0,
		farInvites = false,
	}
end

-- Pays `player` the XP and fills their chest. `partySize`: how many beat him
-- together. False if their save isn't loaded.
function Rewards.win(player: Player, partySize: number): boolean
	local character = PlayerDataService.getActiveCharacter(player)
	if character == nil or not PlayerDataService.isLoaded(player) then
		return false
	end
	Rewards.settle(player) -- one they never opened
	local first = not character.activityDone[FIRST_DONE]
	CharacterLevelService.awardActivity(
		player,
		if first then "DungeonFirstClear" else "DungeonClear",
		{ contentLevel = Keep.LEVEL, key = KEY, partySize = partySize }
	)
	waiting[player] = {
		character = character,
		loot = Rewards.fill(first, random:NextInteger(LINKS[1], LINKS[2]), random:NextNumber()),
	}
	return true
end

-- Testing (/chest): one of everything, or what an ordinary clear pays.
function Rewards.sample(player: Player, ordinary: boolean)
	local character = PlayerDataService.getActiveCharacter(player)
	if character == nil then
		return
	end
	local links = random:NextInteger(LINKS[1], LINKS[2])
	local loot = Rewards.fill(not ordinary, links, if ordinary then random:NextNumber() else 1)
	if not ordinary then
		for _, roll in ROLL do
			table.insert(loot.items, { id = roll.item, n = 1 })
		end
	end
	waiting[player] = { character = character, loot = loot }
end

-- Hands over what's in the player's chest and returns it (nil if it's
-- empty). What doesn't fit in their bag drops at `at`.
function Rewards.open(player: Player, at: Vector3): Loot?
	local mine = waiting[player]
	if
		mine == nil
		or not PlayerDataService.isLoaded(player)
		or PlayerDataService.getActiveCharacter(player) ~= mine.character
	then
		return nil
	end
	waiting[player] = nil
	CoinService.add(player, mine.loot.coins)
	for _, stack in mine.loot.items do
		if not InventoryService.give(player, stack.id, stack.n) then
			InventoryService.dropAt(player, stack.id, stack.n, at)
		end
	end
	task.spawn(PlayerDataService.saveNow, player)
	return mine.loot
end

-- Hands it over to someone who's going without opening it. What doesn't fit
-- in their bag goes to their bank.
function Rewards.settle(player: Player)
	local mine = waiting[player]
	if mine == nil then
		return
	end
	waiting[player] = nil
	local character, loot = mine.character, mine.loot
	local here = PlayerDataService.isLoaded(player)
		and PlayerDataService.getActiveCharacter(player) == character
	if here then
		CoinService.add(player, loot.coins)
	else
		-- Their last save is about to be written, or they've switched to
		-- another character: straight into this one's.
		character.coins += loot.coins
	end
	for _, stack in loot.items do
		local kept = if here
			then InventoryService.give(player, stack.id, stack.n)
			else Bag.add(character, stack.id, stack.n)
		if not kept then
			character.bank[stack.id] = (character.bank[stack.id] or 0) + stack.n
		end
	end
	if here and player.Parent == Players then
		Remotes.get("Notice"):FireClient(player, "Your chest's loot is in your bag.")
	end
end

function Rewards.init()
	PlayerDataService.profileReleasing:connect(Rewards.settle)
end

return Rewards
