--!strict
-- DevCommands: chat commands for testing in Studio.
-- Only active when RunService:IsStudio() is true, which is never the case on
-- live Roblox servers, so players can't use these.
--
--   /xp <skill> <amount>   add XP, e.g. /xp combat 5000
--   /level <skill> <lvl>   set a skill to a level, e.g. /level mining 30
--   /resetskills           every skill back to level 0
--   /newchar               make a Warrior in a free slot and switch to it
--   /char <slot>           switch to the character in that slot (1, 2, ...)
--   /whoami                print account and character info to Output
--   /weapon [id]           put on a different weapon (given to you if you
--                          don't have it); no id lists them
--   /charlevel <lvl>       set character level, e.g. /charlevel 50
--   /charxp <amount>       add character XP
--   /activity <name> [level] [key]
--                          award an activity's XP as if finished, e.g.
--                          /activity DungeonClear 20 castle. No name lists them
--   /resetchar             character level 0, AP refunded, activities forgotten
--   /arena [off]           spawn the practice mobs in front of you; off
--                          removes them
--   /mobs off | on         take the castle's ghosts away, or bring them back
--   /mob <type>            spawn one mob in front of you, e.g. /mob elite ghost
--                          (it doesn't come back once it dies)
--   /dungeon [room] [off]  go into the castle dungeon (it's built far from the
--                          map). A room number skips ahead: 1 stair, 2 hall,
--                          3 bridge, 4 court, 5 boss. off brings you back
--   /gate                  stand at the summit gate; the door is down the stairs
--   /party [invite]        the party window with every seat filled; invite
--                          shows an invitation instead
--   /boss [off]            straight to the Castellan, same as /dungeon 5
--   /boss <percent>        set his health, e.g. /boss 31 to see the last phase
--   /boss <attack>         his next attack, e.g. /boss hook. Names: cleave,
--                          hook, slam, ward, whirl, fire
--   /boss win              beat him on the spot
--   /boss intro            start over, from him climbing out of the floor
--   /chest [clear]         the dungeon's chest with one of everything in it;
--                          clear: with what one clear pays
--   /give <item> [count]   put an item in your bag, by id or name, e.g.
--                          /give iron sword, /give potion 20. No item lists
--                          every item id
--   /coins <amount>        add coins, e.g. /coins 500
--   /enhance <0-10>        everything you wear to that level, for free
--   /items                 one of every item (a stack of each stackable
--                          one), to see the Inventory full
--   /clearbag              empty your bag (worn gear stays on)
--   /cleardrops            remove every dropped item lying around
--   /regrow                grow every ore rock, crop, bush and tree back now
--   /forgetnpcs            forget the NPCs you met and what they taught you
--   /quest                 do everything the tracked quest asks for (then go
--                          and hand it in); /quest turnin hands it in from
--                          here, /quest reset forgets every quest and job
--   /find [reset]          find every place on the map; reset forgets the
--                          places and the collection log
--   /log                   fill the collection log
--   /hold [tool]           put a tool in your hand (given if you lack it),
--                          e.g. /hold pickaxe; no tool puts it away

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local SkillMath = require(ReplicatedStorage.Shared.SkillMath)
local Types = require(ReplicatedStorage.Shared.Types)
local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)
local Weapons = require(ReplicatedStorage.Shared.Items.Weapons)
local Activities = require(ReplicatedStorage.Shared.Progression.Activities)
local CharLevel = require(ReplicatedStorage.Shared.Progression.CharLevel)
local Landmarks = require(ReplicatedStorage.Shared.World.Landmarks)
local CastellanService = require(script.Parent.CastellanService)
local CharacterLevelService = require(script.Parent.CharacterLevelService)
local CharacterSelectService = require(script.Parent.CharacterSelectService)
local CoinService = require(script.Parent.CoinService)
local DiscoveryService = require(script.Parent.DiscoveryService)
local DungeonService = require(script.Parent.DungeonService)
local EquipmentService = require(script.Parent.EquipmentService)
local InventoryService = require(script.Parent.InventoryService)
local WorldDrops = require(script.Parent.InventoryService.WorldDrops)
local PlayerDataService = require(script.Parent.PlayerDataService)
local SkillsService = require(script.Parent.SkillsService)
local TestArena = require(script.Parent.TestArena)
local GatheringService = require(script.Parent.GatheringService)
local MobService = require(script.Parent.MobService)
local MobSpawner = require(script.Parent.MobSpawner)
local NpcService = require(script.Parent.NpcService)
local QuestService = require(script.Parent.QuestService)

type Handler = (player: Player, args: { string }) -> ()

local DevCommands = {}

local commands: { [string]: Handler } = {}

local function say(player: Player, message: string)
	print(`[Dev] {player.Name}: {message}`)
end

local function parseSkill(text: string?): Types.SkillName?
	if text == nil then
		return nil
	end
	for _, skill: Types.SkillName in Config.SKILLS do
		if skill:lower() == text:lower() then
			return skill
		end
	end
	return nil
end

local function parseNumber(text: string?): number?
	local value = if text then tonumber(text) else nil
	if value == nil or value ~= value or math.abs(value) == math.huge then
		return nil
	end
	return value
end

commands.xp = function(player, args)
	local skill: Types.SkillName? = parseSkill(args[2])
	local amount = parseNumber(args[3])
	if skill == nil or amount == nil then
		say(player, "usage: /xp <skill> <amount>")
		return
	end
	local gained = SkillsService.grantXp(player, skill, amount)
	say(player, `+{gained} {skill} XP (now level {SkillsService.getLevel(player, skill)})`)
end

commands.level = function(player, args)
	local skill: Types.SkillName? = parseSkill(args[2])
	local level = parseNumber(args[3])
	if skill == nil or level == nil then
		say(player, "usage: /level <skill> <level>")
		return
	end
	SkillsService.setXp(player, skill, SkillMath.xpForLevel(math.floor(level)))
	say(player, `{skill} set to level {SkillsService.getLevel(player, skill)}`)
end

commands.resetskills = function(player)
	for _, skill: Types.SkillName in Config.SKILLS do
		SkillsService.setXp(player, skill, 0)
	end
	say(player, "all skills reset to level 0")
end

commands.newchar = function(player)
	local character, reason =
		PlayerDataService.createCharacter(player, "Warrior", player.DisplayName)
	if character == nil then
		say(player, `can't make a character: {reason}`)
		return
	end
	CharacterSelectService.play(player, character.id)
	say(
		player,
		`made and switched to a new Warrior ({PlayerDataService.getCharacterSlots(player)} slots)`
	)
end

commands.char = function(player, args)
	local profile = PlayerDataService.getProfile(player)
	local slot = parseNumber(args[2])
	local character = if profile and slot then profile.characters[slot] else nil
	if character == nil then
		say(player, "usage: /char <slot>, with a slot that has a character")
		return
	end
	if CharacterSelectService.play(player, character.id) then
		say(player, `switched to slot {slot}`)
	else
		say(player, `already playing slot {slot}`)
	end
end

commands.whoami = function(player)
	local profile = PlayerDataService.getProfile(player)
	local active = PlayerDataService.getActiveCharacter(player)
	if profile == nil or active == nil then
		say(player, "not loaded yet")
		return
	end
	say(
		player,
		`account v{profile.version}, {#profile.characters}/{PlayerDataService.getCharacterSlots(
			player
		)} slots used`
	)
	for slot, character in profile.characters do
		local marker = if character == active then "  <- playing" else ""
		say(
			player,
			`slot {slot}: {character.name} ({character.class}), level {CharLevel.levelFromXp(
				character.charXp
			)} ({character.charXp} XP), {character.coins} coins{marker}`
		)
	end
end

commands.weapon = function(player, args)
	local weapon = if args[2] then Weapons.find(args[2]) else nil
	if weapon == nil then
		local current = EquipmentService.getWeapon(player)
		say(
			player,
			`holding {if current then current.id else "nothing"}. weapons: {table.concat(
				Weapons.ids(),
				", "
			)}`
		)
		return
	end
	local ok, reason = InventoryService.equipItem(player, weapon.id)
	say(player, if ok then `now holding {weapon.displayName}` else `can't: {reason}`)
end

commands.charlevel = function(player, args)
	local level = parseNumber(args[2])
	if level == nil then
		say(player, "usage: /charlevel <level>")
		return
	end
	CharacterLevelService.setXp(player, CharLevel.xpForLevel(math.floor(level)))
	say(player, `character level set to {CharacterLevelService.getLevel(player)}`)
end

commands.charxp = function(player, args)
	local amount = parseNumber(args[2])
	if amount == nil then
		say(player, "usage: /charxp <amount>")
		return
	end
	local gained = CharacterLevelService.grantXp(player, amount, "Dev")
	say(player, `+{gained} character XP (now level {CharacterLevelService.getLevel(player)})`)
end

commands.activity = function(player, args)
	local name: Activities.ActivityName? = nil
	for id: Activities.ActivityName in Activities.LIST do
		if id:lower() == (args[2] or ""):lower() then
			name = id
		end
	end
	if name == nil then
		local names = {}
		for id: Activities.ActivityName in Activities.LIST do
			table.insert(names, id)
		end
		table.sort(names)
		say(player, `usage: /activity <name> [level] [key]. names: {table.concat(names, ", ")}`)
		return
	end
	local gained = CharacterLevelService.awardActivity(player, name, {
		contentLevel = parseNumber(args[3]),
		key = args[4] or "dev",
		rarity = if name == "LogEntry" then "Rare" else nil,
	})
	say(
		player,
		`{name}: +{gained} character XP (now level {CharacterLevelService.getLevel(player)})`
	)
end

commands.resetchar = function(player)
	local character = PlayerDataService.getActiveCharacter(player)
	if character then
		for _, attribute: Types.AttributeName in Config.ATTRIBUTES do
			character.attributes[attribute] = 0
		end
	end
	CharacterLevelService.resetActivities(player)
	CharacterLevelService.setXp(player, 0)
	say(player, "character level reset to 0 (skill level-ups already paid stay paid)")
end

commands.arena = function(player, args)
	if (args[2] or ""):lower() == "off" then
		say(player, `removed {TestArena.clear()} practice mobs`)
		return
	end
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if character == nil or root == nil or not root:IsA("BasePart") then
		say(player, "spawn your character first")
		return
	end
	local count = TestArena.spawnAt(root.CFrame, { character :: Instance })
	say(player, `spawned {count} practice mobs in front of you (/arena off removes them)`)
end

commands.mobs = function(player, args)
	if (args[2] or ""):lower() == "off" then
		say(player, `took {MobSpawner.clear()} mobs away (/mobs on brings them back)`)
	else
		say(player, `mobs are out in {MobSpawner.fill()} areas`)
	end
end

commands.mob = function(player, args)
	-- "/mob elite ghost" and "/mob EliteGhost" both work.
	local wanted = table.concat(args, "", 2):lower()
	local typeName: string? = nil
	for _, name in MobService.typeNames() do
		if name:lower() == wanted then
			typeName = name
		end
	end
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if typeName == nil then
		say(player, `usage: /mob <type>. types: {table.concat(MobService.typeNames(), ", ")}`)
	elseif character == nil or root == nil or not root:IsA("BasePart") then
		say(player, "spawn your character first")
	else
		local ahead = root.CFrame * CFrame.new(0, 0, -16)
		local params = RaycastParams.new()
		params.FilterDescendantsInstances = { character :: Instance }
		local hit = Workspace:Raycast(ahead.Position, Vector3.new(0, -40, 0), params)
		local at = if hit then hit.Position else ahead.Position - Vector3.new(0, 3, 0)
		local back = root.Position - at
		MobService.spawn(
			typeName,
			CFrame.lookAlong(at, Vector3.new(back.X, 0, back.Z)),
			"DevCommand",
			{ respawn = false }
		)
		say(player, `spawned {typeName}`)
	end
end

commands.dungeon = function(player, args)
	local option = (args[2] or ""):lower()
	local room = parseNumber(args[2])
	if option == "off" then
		DungeonService.leave(player)
		say(player, "back from the dungeon")
	elseif option == "" or (room and room >= 1 and room <= 5) then
		say(player, "going into the dungeon (/dungeon off brings you back)")
		DungeonService.enter(player, if room then math.floor(room) else nil)
	else
		say(player, "usage: /dungeon, /dungeon <1 to 5>, /dungeon off")
	end
end

commands.boss = function(player, args)
	local option = (args[2] or ""):lower()
	if option == "" then
		say(player, "going to the Castellan (/boss off brings you back)")
		DungeonService.enter(player, 5)
	elseif option == "off" then
		DungeonService.leave(player)
		say(player, "back from the dungeon")
	else
		local percent = parseNumber(args[2])
		local ok = if percent
			then CastellanService.setHealthShare(percent / 100)
			elseif option == "win" then CastellanService.beat()
			elseif option == "intro" then CastellanService.replay()
			else CastellanService.force(option)
		say(
			player,
			if ok
				then `boss: {option}`
				else "usage: /boss, /boss off, /boss win, /boss intro, /boss <percent>, /boss <cleave|hook|slam|ward|whirl|fire>"
		)
	end
end

commands.gate = function(player)
	if DungeonService.toGate(player) then
		say(player, "at the summit gate: the door is down the stairs behind you")
	else
		say(player, "there's no gate in this place")
	end
end

commands.party = function(player, args)
	local invite = (args[2] or ""):lower() == "invite"
	if not DungeonService.sampleParty(player, invite) then
		say(player, "there's no gate in this place")
	elseif invite then
		say(player, "an invitation from someone who isn't there")
	else
		say(player, "the party window, its seats filled (/party invite: an invitation)")
	end
end

commands.chest = function(player, args)
	DungeonService.sampleChest(player, (args[2] or ""):lower() == "clear")
	say(player, "a dungeon chest in front of you (/chest clear: with what one clear pays)")
end

commands.give = function(player, args)
	-- The count is the last word if it's a number: /give health potion 5.
	local words = table.clone(args)
	table.remove(words, 1)
	local count = 1
	local last = parseNumber(words[#words])
	if last and #words > 1 then
		count = math.max(1, math.floor(last))
		table.remove(words)
	end
	local def = ItemDefs.find(table.concat(words, " "))
	if def == nil then
		local ids = {}
		for _, item in ItemDefs.all() do
			table.insert(ids, item.id)
		end
		say(player, `usage: /give <item> [count]. items: {table.concat(ids, ", ")}`)
		return
	end
	if InventoryService.give(player, def.id, count) then
		say(player, `+{count} {def.name}`)
	else
		local space = InventoryService.spaceFor(player, def.id)
		say(player, `no room for {count} {def.name} (room for {space})`)
	end
end

commands.enhance = function(player, args)
	local plus = parseNumber(args[2])
	if plus == nil then
		say(player, "usage: /enhance <0-10>")
		return
	end
	InventoryService.setWornPlus(player, plus)
	say(player, `everything you wear is now +{math.clamp(math.floor(plus), 0, 10)}`)
end

commands.coins = function(player, args)
	local amount = parseNumber(args[2])
	if amount == nil or not CoinService.add(player, amount) then
		say(player, "usage: /coins <amount>")
		return
	end
	say(player, `+{math.floor(amount)} coins (now {CoinService.get(player)})`)
end

-- How many of each stackable item /items hands out.
local SAMPLE_COUNTS: { [string]: number } = {
	Consumable = 12,
	Material = 25,
}

commands.items = function(player)
	local given, skipped = 0, 0
	for index, def in ItemDefs.all() do
		local count = if def.stack > 1
			then math.min(def.stack, (SAMPLE_COUNTS[def.kind] or 1) + index % 7)
			else 1
		if
			InventoryService.count(player, def.id) == 0
			and InventoryService.give(player, def.id, count)
		then
			given += 1
		else
			skipped += 1
		end
	end
	say(player, `gave {given} items ({skipped} skipped: already had them, or no room)`)
end

commands.clearbag = function(player)
	say(player, `emptied {InventoryService.clearBag(player)} bag slots`)
end

commands.cleardrops = function(player)
	say(player, `removed {WorldDrops.clear()} dropped items`)
end

commands.regrow = function(player)
	local total, depleted = GatheringService.count()
	GatheringService.regrowAll()
	say(player, `regrew {depleted} of {total} gathering nodes`)
end

commands.quest = function(player, args)
	local what = (args[2] or ""):lower()
	if what == "reset" then
		QuestService.forget(player)
		say(player, "forgot every quest and job")
	elseif what == "turnin" then
		say(player, `handed in {QuestService.handInTracked(player) or "nothing"}`)
	else
		say(player, `did everything for {QuestService.finishTracked(player) or "nothing"}`)
	end
end

commands.find = function(player, args)
	if (args[2] or ""):lower() == "reset" then
		DiscoveryService.forget(player)
		say(player, "forgot every place and collection log entry")
		return
	end
	for _, landmark in Landmarks.LIST do
		DiscoveryService.find(player, landmark)
	end
	say(player, "found every place")
end

commands.log = function(player)
	DiscoveryService.logEverything(player)
	say(player, "filled the collection log")
end

commands.forgetnpcs = function(player)
	NpcService.forget(player)
	DiscoveryService.resync(player)
	say(player, "forgot every NPC and lesson; talk to them again for their gifts")
end

commands.hold = function(player, args)
	local text = table.concat(args, " ", 2)
	local def = if text ~= "" then ItemDefs.find(text) else nil
	if text == "" then
		InventoryService.hold(player, nil)
		say(player, "put the tool away")
	elseif def == nil then
		say(player, `no item matches "{text}"`)
	else
		if InventoryService.count(player, def.id) == 0 then
			InventoryService.give(player, def.id, 1)
		end
		say(
			player,
			if InventoryService.hold(player, def.id)
				then `holding {def.name}`
				else `can't hold {def.name}`
		)
	end
end

local function run(player: Player, text: string)
	local args = string.split(text, " ")
	local name = (args[1] or ""):sub(2):lower()
	local handler = commands[name]
	if handler then
		handler(player, args)
	end
end

function DevCommands.init() end

function DevCommands.start()
	if not RunService:IsStudio() then
		return
	end

	if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
		for name in commands do
			local command = Instance.new("TextChatCommand")
			command.Name = `Dev_{name}`
			command.PrimaryAlias = `/{name}`
			command.Triggered:Connect(function(source: TextSource, text: string)
				local player = Players:GetPlayerByUserId(source.UserId)
				if player then
					run(player, text)
				end
			end)
			command.Parent = TextChatService
		end
	else
		local function hook(player: Player)
			player.Chatted:Connect(function(message)
				if message:sub(1, 1) == "/" then
					run(player, message)
				end
			end)
		end
		Players.PlayerAdded:Connect(hook)
		for _, player in Players:GetPlayers() do
			hook(player)
		end
	end
	print(
		"[Dev] Studio test commands on: /xp, /level, /resetskills, /newchar, /char, /whoami, /weapon, "
			.. "/charlevel, /charxp, /activity, /resetchar, /arena, /mobs, /mob, /dungeon, /boss, /gate, /party, /chest, /give, /coins, /items, /clearbag, /cleardrops, /quest, /find, /log"
	)
end

return DevCommands
