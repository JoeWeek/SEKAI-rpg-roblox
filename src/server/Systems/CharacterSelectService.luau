--!strict
-- CharacterSelectService: the main menu's server side. Which character a
-- player plays, making and deleting them, and the way from the menu into
-- the world and back.
--
-- Joining: PlayerDataService loads the account, then either
--   * the main menu shows (player attribute InMenu, no body in the world)
--     until they press Play, or
--   * they carry straight on as the character they last played: in the
--     dungeon's own place, and when they come back from it or follow a
--     friend's party here from another server.
--
-- The dungeon's own place never shows the menu. A playtest there without a
-- character gets one made up for it.
--
-- Playing a character makes it the active one (PlayerDataService) and gives
-- the player a body (SpawnService). "Main menu" in the Menu window does the
-- opposite, and saves. It isn't possible inside the dungeon.
--
-- Clients send MenuRequest (kind, ...):
--   Play (id)
--   Create (class, name)   makes it and starts playing it
--   Delete (id, name)      `name` typed by the player, to be sure
--   Leave                  back to the menu
-- and get MenuEvent (kind, ...):
--   Account (Types.AccountSummary)  the menu's contents; shows the menu
--   SlotBought (Types.AccountSummary)  the same, with room for one more
--   Refused (text)                  why the last request didn't work
--
-- More slots are sold for Robux (Config.PRODUCTS.CharacterSlot): the menu
-- opens Roblox's buy window and PurchaseService hands the slot over.
--
-- Names must fit Shared/CharacterNames and get through Roblox's text filter
-- unchanged. They're filtered again every time the account loads, as Roblox
-- asks for text that was saved; one that no longer passes is shown as the
-- player's display name.
--
-- In Studio, giving Workspace the attribute SkipMenu = true starts playtests
-- as the last character, without the menu.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local Workspace = game:GetService("Workspace")

local CharacterNames = require(ReplicatedStorage.Shared.CharacterNames)
local Config = require(ReplicatedStorage.Shared.Config)
local MenuView = require(ReplicatedStorage.Shared.MenuView)
local Places = require(ReplicatedStorage.Shared.Dungeon.Places)
local CharLevel = require(ReplicatedStorage.Shared.Progression.CharLevel)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local WornArmor = require(ReplicatedStorage.Shared.Items.WornArmor)
local Types = require(ReplicatedStorage.Shared.Types)
local RateLimiter = require(script.Parent.Parent.Lib.RateLimiter)
local DungeonService = require(script.Parent.DungeonService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local PurchaseService = require(script.Parent.PurchaseService)
local SpawnService = require(script.Parent.SpawnService)

local CharacterSelectService = {}

local SKIP_ATTRIBUTE = "SkipMenu"

local menuEvent: RemoteEvent
local focus: BasePart

-- Players with a request being worked on (some of it yields).
local busy: { [Player]: true } = {}
-- What each saved name is shown as, by character id.
local shownNames: { [Player]: { [string]: string } } = {}

-- Names ----------------------------------------------------------------------

-- `text` as everyone may see it, or nil if Roblox couldn't say. Yields.
local function filtered(player: Player, text: string): string?
	local ok, result = pcall(function(): string
		return TextService:FilterStringAsync(text, player.UserId)
			:GetNonChatStringForBroadcastAsync()
	end)
	if not ok then
		warn(`[Menu] couldn't filter a name: {result}`)
		return nil
	end
	return result
end

local function shownName(player: Player, character: Types.CharacterData): string
	local names = shownNames[player]
	return (if names then names[character.id] else nil) or player.DisplayName
end

-- Filters every name on the account. Yields.
local function checkNames(player: Player, profile: Types.AccountProfile)
	local names: { [string]: string } = {}
	local left = #profile.characters
	for _, character in profile.characters do
		task.spawn(function()
			if filtered(player, character.name) == character.name then
				names[character.id] = character.name
			end
			left -= 1
		end)
	end
	while left > 0 do
		task.wait()
	end
	if player.Parent == Players then
		shownNames[player] = names
	end
end

-- The menu -------------------------------------------------------------------

local function sendAccount(player: Player, kind: "Account" | "SlotBought")
	local profile = PlayerDataService.getProfile(player)
	if profile == nil then
		return
	end
	local characters: { Types.CharacterSummary } = {}
	for _, character in profile.characters do
		local weapon = character.equipped.Weapon
		table.insert(characters, {
			id = character.id,
			name = shownName(player, character),
			class = character.class,
			level = CharLevel.levelFromXp(character.charXp),
			weapon = if weapon then weapon.id else nil,
			worn = WornArmor.fromEquipped(character.equipped),
			lastPlayedAt = character.lastPlayedAt,
		})
	end
	local account: Types.AccountSummary = {
		characters = characters,
		slots = PlayerDataService.getCharacterSlots(player),
		selected = profile.lastCharacterId,
	}
	menuEvent:FireClient(player, kind, account)
end

local function showMenu(player: Player)
	player:SetAttribute("InMenu", true)
	-- The map around the menu's view streams in while they have no body.
	player.ReplicationFocus = focus
	sendAccount(player, "Account")
end

local function refuse(player: Player, text: string)
	menuEvent:FireClient(player, "Refused", text)
end

-- Into the world as one of their characters, from the menu or straight from
-- another character. False if it isn't theirs or they're already playing it.
-- Yields until their body is there.
function CharacterSelectService.play(player: Player, characterId: string): boolean
	if not PlayerDataService.selectCharacter(player, characterId) then
		return false
	end
	local character = PlayerDataService.getActiveCharacter(player)
	if character then
		player:SetAttribute("CharacterName", shownName(player, character))
	end
	player:SetAttribute("InMenu", nil)
	player.ReplicationFocus = nil
	SpawnService.spawn(player)
	return true
end

-- Requests -------------------------------------------------------------------

local handlers: { [string]: (player: Player, first: unknown, second: unknown) -> () } = {}

function handlers.Play(player, id)
	if typeof(id) == "string" and player:GetAttribute("InMenu") then
		CharacterSelectService.play(player, id)
	end
end

function handlers.Create(player, class, text)
	if player:GetAttribute("InMenu") ~= true then
		return
	end
	local profile = PlayerDataService.getProfile(player)
	if profile == nil then
		return
	end
	local name, problem = CharacterNames.check(text)
	if name == nil then
		refuse(player, problem or "That name can't be used.")
		return
	end
	if typeof(class) ~= "string" or not table.find(Config.CLASSES, class :: any) then
		return
	end
	if #profile.characters >= PlayerDataService.getCharacterSlots(player) then
		refuse(player, "All your slots are full.")
		return
	end
	if not RateLimiter.allow(player, "NameFilter", 1 / 10, 6) then
		refuse(player, "Too many tries. Wait a moment.")
		return
	end
	local passed = filtered(player, name)
	if passed == nil then
		refuse(player, "Names can't be checked right now. Try again in a moment.")
		return
	elseif passed ~= name then
		refuse(player, "Roblox doesn't allow that name.")
		return
	end
	-- Roblox asks for a limit on how often new text goes up for others.
	if not RateLimiter.allow(player, "NewCharacter", 1 / 60, 2) then
		refuse(player, "You just made one. Wait a minute.")
		return
	end
	local character = PlayerDataService.createCharacter(player, class :: any, name)
	if character == nil then
		refuse(player, "That didn't work. Try again.")
		return
	end
	local names = shownNames[player]
	if names then
		names[character.id] = name
	end
	task.spawn(PlayerDataService.saveNow, player)
	CharacterSelectService.play(player, character.id)
end

function handlers.Delete(player, id, text)
	local profile = PlayerDataService.getProfile(player)
	if profile == nil or player:GetAttribute("InMenu") ~= true or typeof(text) ~= "string" then
		return
	end
	for _, character in profile.characters do
		if character.id == id then
			if text:lower() ~= shownName(player, character):lower() then
				return
			end
			if PlayerDataService.deleteCharacter(player, character.id) then
				task.spawn(PlayerDataService.saveNow, player)
				sendAccount(player, "Account")
			end
			return
		end
	end
end

function handlers.Leave(player)
	if not PlayerDataService.isLoaded(player) then
		return
	end
	if Places.isDungeon() or DungeonService.isBusy(player) then
		refuse(player, "Leave the dungeon first.")
		return
	end
	if PlayerDataService.leaveCharacter(player) then
		SpawnService.remove(player)
		task.spawn(PlayerDataService.saveNow, player)
		showMenu(player)
	end
end

-- A slot was bought (PurchaseService).
local function addSlot(player: Player, profile: Types.AccountProfile)
	profile.extraCharacterSlots += 1
	if player:GetAttribute("InMenu") then
		sendAccount(player, "SlotBought")
	elseif PlayerDataService.isLoaded(player) then
		Remotes.get("Notice"):FireClient(player, "Your new character slot is in the main menu.")
	end
end

local function onRequest(player: Player, kind: unknown, first: unknown, second: unknown)
	if typeof(kind) ~= "string" or not RateLimiter.allow(player, "Menu", 2, 6) then
		return
	end
	local handler = handlers[kind]
	if handler == nil or busy[player] then
		return
	end
	busy[player] = true
	local ok, err: any = (pcall :: any)(handler, player, first, second)
	busy[player] = nil
	if not ok then
		warn(`[Menu] {player.Name} {kind}: {err}`)
		refuse(player, "That didn't work. Try again.")
	end
end

-- Joining --------------------------------------------------------------------

-- The character to carry on as without showing the menu, or nil.
local function resumes(player: Player, profile: Types.AccountProfile): string?
	local last = profile.lastCharacterId
	local character = profile.characters[1]
	for _, other in profile.characters do
		if other.id == last then
			character = other
		end
	end
	if character == nil then
		return nil
	end
	local data = player:GetJoinData().TeleportData
	local traveled = typeof(data) == "table"
		and ((data :: any)[Places.CAME_FROM] ~= nil or (data :: any)[Places.JOINS_PARTY] ~= nil)
	local skips = RunService:IsStudio() and Workspace:GetAttribute(SKIP_ATTRIBUTE) == true
	return if traveled or skips or Places.isDungeon() then character.id else nil
end

-- In the dungeon's own place without a character to carry on as. Nobody gets
-- there through the gate like that: it's a playtest, or someone who joined
-- the place by itself (DungeonService sends those to the world).
local function withoutCharacter(player: Player)
	if RunService:IsStudio() then
		local made =
			PlayerDataService.createCharacter(player, Config.CLASSES[1], player.DisplayName)
		if made then
			CharacterSelectService.play(player, made.id)
		end
	elseif game.PrivateServerId ~= "" then
		player:Kick("Pick a character in SEKAI first.")
	end
end

local function onAccount(player: Player, profile: Types.AccountProfile)
	checkNames(player, profile)
	if player.Parent ~= Players then
		return
	end
	local id = resumes(player, profile)
	if id then
		CharacterSelectService.play(player, id)
	elseif Places.isDungeon() then
		withoutCharacter(player)
	else
		showMenu(player)
	end
end

function CharacterSelectService.init()
	menuEvent = Remotes.get("MenuEvent")
	Remotes.get("MenuRequest").OnServerEvent:Connect(onRequest)
	PurchaseService.sell(Config.PRODUCTS.CharacterSlot, addSlot)

	focus = Instance.new("Part")
	focus.Name = "MenuFocus"
	focus.Anchored = true
	focus.CanCollide = false
	focus.CanTouch = false
	focus.CanQuery = false
	focus.Transparency = 1
	focus.Size = Vector3.one
	focus.Position = MenuView.STAND
	focus.Parent = Workspace

	PlayerDataService.profileLoaded:connect(onAccount)
end

function CharacterSelectService.start()
	-- The menu's view can stream in while the account loads.
	local function look(player: Player)
		if player.Character == nil and not Places.isDungeon() then
			player.ReplicationFocus = focus
		end
	end
	Players.PlayerAdded:Connect(look)
	for _, player in Players:GetPlayers() do
		look(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
		shownNames[player] = nil
	end)
end

return CharacterSelectService
