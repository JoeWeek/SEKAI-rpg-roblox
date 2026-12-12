--!strict
-- DevCommands: chat commands for testing in Studio.
-- Only active when RunService:IsStudio() is true, which is never the case on
-- live Roblox servers, so players can't use these.
--
--   /xp <skill> <amount>   add XP, e.g. /xp combat 5000
--   /level <skill> <lvl>   set a skill to a level, e.g. /level mining 30
--   /resetskills           every skill back to level 1
--   /newchar               make a Warrior in a free slot and switch to it
--   /char <slot>           switch to the character in that slot (1, 2, ...)
--   /whoami                print account and character info to Output
--   /weapon [id]           hold a different weapon; no id lists them

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")

local Config = require(ReplicatedStorage.Shared.Config)
local SkillMath = require(ReplicatedStorage.Shared.SkillMath)
local Types = require(ReplicatedStorage.Shared.Types)
local Weapons = require(ReplicatedStorage.Shared.Items.Weapons)
local EquipmentService = require(script.Parent.EquipmentService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local SkillsService = require(script.Parent.SkillsService)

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
	say(player, "all skills reset to level 1")
end

commands.newchar = function(player)
	local character, reason = PlayerDataService.createCharacter(player, "Warrior")
	if character == nil then
		say(player, `can't make a character: {reason}`)
		return
	end
	PlayerDataService.selectCharacter(player, character.id)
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
	if PlayerDataService.selectCharacter(player, character.id) then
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
			`slot {slot}: {character.name} ({character.class}), total level {SkillMath.totalLevel(
				character.skillXp
			)}, {character.coins} coins{marker}`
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
	local ok, reason = EquipmentService.setWeapon(player, weapon.id)
	say(player, if ok then `now holding {weapon.displayName}` else `can't: {reason}`)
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
		"[Dev] Studio test commands on: /xp, /level, /resetskills, /newchar, /char, /whoami, /weapon"
	)
end

return DevCommands
