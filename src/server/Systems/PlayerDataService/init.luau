--!strict
-- PlayerDataService: loads, caches and saves each player's account.
--
-- This is the only module that touches DataStores. Everything else reads
-- and changes the in-memory profile through the functions below, and this
-- module persists it:
--   * on join: claim the session lock and load (kick if it can't load safely)
--   * every Config.AUTOSAVE_INTERVAL seconds, staggered per player
--   * whenever saveNow is called (before a teleport to another place)
--   * on leave and on server shutdown (BindToClose): final save + release,
--     tried again for a few minutes if DataStores are down
--
-- One account (one DataStore key) holds every character slot. Each character
-- has its own class, skills, coins, inventory and bank. See Schema.luau for
-- the saved shape and SessionLock.luau for the locking rules.
--
-- Loading an account doesn't start a character: that's selectCharacter's job
-- (CharacterSelectService calls it once the player has picked one in the main
-- menu). Until then isLoaded() is false and there's no active character, so
-- gameplay systems leave the player alone.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Signal = require(ReplicatedStorage.Shared.Signal)
local Types = require(ReplicatedStorage.Shared.Types)
local MockDataStore = require(script.MockDataStore)
local Schema = require(script.Schema)
local SessionLock = require(script.SessionLock)

type AccountProfile = Types.AccountProfile
type CharacterData = Types.CharacterData

type Session = {
	player: Player,
	userId: number,
	key: string,
	lock: SessionLock.Lock,
	profile: AccountProfile,
	activeCharacter: CharacterData?,
	nextAutosaveAt: number, -- os.clock()
	saving: boolean, -- a DataStore write is in flight
	releasing: boolean, -- final save started; no more autosaves
	lockLost: boolean, -- another server took the save over; never write again
}

local IS_STUDIO = RunService:IsStudio()

local RETRY_ATTEMPTS = 5
-- A lock not refreshed for this long belongs to a dead server and may be taken.
local LOCK_STALE_SECONDS = Config.AUTOSAVE_INTERVAL * 2.5
-- If another live server holds the lock (the player just came from it, say
-- through the dungeon's gate), wait this long between tries for it to finish
-- its final save. Quick at first: that save usually takes about a second.
local LOCK_WAITS = { 1, 1, 2, 3, 4, 6, 8 }
-- Roblox gives BindToClose about 30 seconds.
local SHUTDOWN_TIMEOUT = if IS_STUDIO then 5 else 25
-- A final save that fails is tried again this often, this many times. By the
-- end the lock has gone stale, so another server may have the save by then.
local FINAL_SAVE_WAIT = 10
local FINAL_SAVE_TRIES = 10
local SIZE_WARNING_BYTES = 3_000_000 -- DataStore values max out around 4 MB

local KICK_MESSAGES: { [string]: string } = {
	failed = "We couldn't load your save right now. Your progress is safe. Please rejoin in a moment.",
	locked = "Your save is still being used by another server. Please rejoin in a minute.",
	newerVersion = "This server is running an older version of SEKAI. Please rejoin to get a newer server.",
	corrupt = "Something is wrong with your save, so we didn't load it to keep it safe. Please contact the developer.",
	lockLost = "Your save was opened on another server, so this session was closed to protect it.",
}

local PlayerDataService = {}

-- Fires once a player's account has loaded (before a character is picked).
PlayerDataService.profileLoaded = Signal.new() :: Signal.Signal<Player, AccountProfile>
-- Fires when a player starts playing as a character (picked in the menu, or
-- a switch).
PlayerDataService.activeCharacterChanged = Signal.new() :: Signal.Signal<Player, CharacterData>
-- Fires right before a player stops playing as a character, back to the menu
-- or for another one. It's still the active one, so listeners can settle
-- what it's owed. (Leaving the game fires profileReleasing instead.)
PlayerDataService.characterLeaving = Signal.new() :: Signal.Signal<Player, CharacterData>
-- Fires right before the final save on leave/shutdown. Listeners can write
-- last-moment state into the profile; anything written after this is lost.
PlayerDataService.profileReleasing = Signal.new() :: Signal.Signal<Player, AccountProfile>

local store: MockDataStore.Store
local sessions: { [Player]: Session } = {}
local loading: { [Player]: true } = {}
local releasingUserIds: { [number]: true } = {}
local activeReleases = 0
local shuttingDown = false

local function withRetry(label: string, fn: () -> ...any): boolean
	local delaySeconds = 1
	for attempt = 1, RETRY_ATTEMPTS do
		local ok, err = pcall(fn)
		if ok then
			return true
		end
		warn(`[PlayerData] {label} failed (attempt {attempt}/{RETRY_ATTEMPTS}): {err}`)
		if attempt < RETRY_ATTEMPTS then
			task.wait(delaySeconds)
			delaySeconds = math.min(delaySeconds * 2, 8)
		end
	end
	return false
end

local function openStore(): MockDataStore.Store
	local name = if IS_STUDIO then `{Config.DATASTORE_NAME}_Studio` else Config.DATASTORE_NAME
	if not IS_STUDIO then
		return DataStoreService:GetDataStore(name) :: any
	end
	-- In Studio, check DataStores actually work; fall back to memory if not.
	local ok, result = pcall(function()
		local dataStore = DataStoreService:GetDataStore(name)
		dataStore:GetAsync("__studio_probe")
		return dataStore
	end)
	if ok then
		return result :: any
	end
	warn(
		`[PlayerData] DataStores aren't available in this Studio session ({result}). Using a temporary in-memory store, so progress won't persist. To save for real: publish the place and turn on Game Settings > Security > Enable Studio Access to API Services.`
	)
	return MockDataStore.new()
end

-- Tries once (with retries for errors) to claim the lock and load.
local function claimProfile(
	key: string,
	lock: SessionLock.Lock,
	userId: number
): (string, AccountProfile?)
	local outcome: string? = nil
	local profile: AccountProfile? = nil
	local ok = withRetry(`load {key}`, function()
		outcome = nil
		profile = nil
		store:UpdateAsync(key, function(stored)
			local result, record = SessionLock.claim(stored, lock, LOCK_STALE_SECONDS)
			outcome = result
			if record then
				profile = record.profile
				-- userIds tag the key for GDPR data-erasure requests.
				return record, { userId }
			end
			return nil
		end)
	end)
	if not ok or outcome == nil then
		return "failed", nil
	end
	return outcome, profile
end

-- Writes the profile. Returns true if it was saved.
local function writeSession(session: Session, release: boolean): boolean
	if session.lockLost then
		return false
	end

	local snapshot, dropped = Schema.savableCopy(session.profile)
	if #dropped > 0 then
		-- One bad number would make every save of this account fail.
		warn(`[PlayerData] {session.key}: can't save {table.concat(dropped, ", ")}; left out`)
	end
	local outcome: string? = nil
	local ok = withRetry(`save {session.key}`, function()
		outcome = nil
		store:UpdateAsync(session.key, function(stored)
			local result, record =
				SessionLock.save(stored, session.lock, snapshot, release, os.time())
			outcome = result
			if record then
				return record, { session.userId }
			end
			return nil
		end)
	end)

	if ok and outcome == "lockLost" then
		warn(
			`[PlayerData] {session.key}: another server took over this save; this server will stop writing it`
		)
		session.lockLost = true
		if session.player.Parent == Players then
			session.player:Kick(KICK_MESSAGES.lockLost)
		end
		return false
	end
	if not ok then
		warn(
			`[PlayerData] {session.key}: save failed after {RETRY_ATTEMPTS} attempts; will retry next autosave`
		)
		return false
	end

	local okSize, encoded = pcall(HttpService.JSONEncode, HttpService, snapshot)
	if okSize and #encoded > SIZE_WARNING_BYTES then
		warn(`[PlayerData] {session.key} is {#encoded} bytes, close to the DataStore size limit`)
	end
	return true
end

local function autosave(session: Session)
	if session.saving or session.releasing then
		return
	end
	session.saving = true
	writeSession(session, false)
	session.saving = false
end

-- Saves `player` right away and keeps the session. True once it's written.
-- Yields, also for a save that's already running.
function PlayerDataService.saveNow(player: Player): boolean
	local session = sessions[player]
	if session == nil then
		return false
	end
	while session.saving do
		task.wait()
	end
	if session.releasing then
		return false
	end
	session.saving = true
	local saved = writeSession(session, false)
	session.saving = false
	return saved
end

-- Final save + unlock. Safe to call more than once.
local function releaseSession(session: Session)
	if session.releasing then
		return
	end
	session.releasing = true
	activeReleases += 1
	releasingUserIds[session.userId] = true

	if sessions[session.player] == session then
		PlayerDataService.profileReleasing:fire(session.player, session.profile)
	end
	local active = session.activeCharacter
	if active then
		active.lastPlayedAt = os.time()
	end

	-- Let an autosave that's already running finish first.
	while session.saving do
		task.wait()
	end
	session.saving = true
	local tries = 1
	while not writeSession(session, true) and not session.lockLost and tries < FINAL_SAVE_TRIES do
		-- DataStores are down. This copy is the newest, so hold on to it:
		-- the lock keeps other servers from loading the older one meanwhile.
		tries += 1
		task.wait(FINAL_SAVE_WAIT)
	end
	session.saving = false

	if sessions[session.player] == session then
		sessions[session.player] = nil
	end
	releasingUserIds[session.userId] = nil
	activeReleases -= 1
end

-- Stops playing the active character, if there is one.
local function clearActiveCharacter(session: Session)
	local character = session.activeCharacter
	if character == nil then
		return
	end
	PlayerDataService.characterLeaving:fire(session.player, character)
	character.lastPlayedAt = os.time()
	session.activeCharacter = nil
	session.player:SetAttribute("DataLoaded", nil)
	session.player:SetAttribute("CharacterName", nil)
	session.player:SetAttribute("CharacterClass", nil)
end

local function setActiveCharacter(session: Session, character: CharacterData)
	session.activeCharacter = character
	session.profile.lastCharacterId = character.id
	character.lastPlayedAt = os.time()

	local player = session.player
	player:SetAttribute("CharacterName", character.name)
	player:SetAttribute("CharacterClass", character.class)
	PlayerDataService.activeCharacterChanged:fire(player, character)
	player:SetAttribute("DataLoaded", true)
end

local function findCharacter(profile: AccountProfile, characterId: string?): CharacterData?
	for _, character in profile.characters do
		if character.id == characterId then
			return character
		end
	end
	return nil
end

local function loadPlayer(player: Player)
	if loading[player] or sessions[player] then
		return
	end
	loading[player] = true
	local userId = player.UserId

	-- Rejoined this same server quickly: wait for our own release of the old session.
	local waitUntil = os.clock() + SHUTDOWN_TIMEOUT
	while releasingUserIds[userId] and os.clock() < waitUntil do
		task.wait(0.25)
	end
	if releasingUserIds[userId] then
		-- Still not saved: loading now would bring back an older copy.
		loading[player] = nil
		player:Kick(KICK_MESSAGES.locked)
		return
	end

	local key = `account_{userId}`
	local sessionId = HttpService:GenerateGUID(false)
	local outcome = "failed"
	local profile: AccountProfile? = nil
	local lock: SessionLock.Lock
	for attempt = 1, #LOCK_WAITS + 1 do
		if player.Parent ~= Players then
			loading[player] = nil
			return
		end
		lock = {
			jobId = game.JobId,
			sessionId = sessionId,
			placeId = game.PlaceId,
			time = os.time(),
		}
		outcome, profile = claimProfile(key, lock, userId)
		if outcome ~= "locked" then
			break
		end
		if attempt <= #LOCK_WAITS then
			task.wait(LOCK_WAITS[attempt])
		end
	end
	loading[player] = nil

	if outcome ~= "claimed" or profile == nil then
		warn(`[PlayerData] {key}: not loaded ({outcome})`)
		player:Kick(KICK_MESSAGES[outcome] or KICK_MESSAGES.failed)
		return
	end

	local session: Session = {
		player = player,
		userId = userId,
		key = key,
		lock = lock,
		profile = profile,
		activeCharacter = nil,
		-- Spread autosaves out so players don't all save on the same tick.
		nextAutosaveAt = os.clock()
			+ Config.AUTOSAVE_INTERVAL
			+ (userId % Config.AUTOSAVE_INTERVAL),
		saving = false,
		releasing = false,
		lockLost = false,
	}

	if player.Parent ~= Players or shuttingDown then
		-- Left (or server closing) while we were loading: hand the lock straight back.
		releaseSession(session)
		return
	end
	sessions[player] = session

	PlayerDataService.profileLoaded:fire(player, profile)
end

-- Public API ---------------------------------------------------------------

-- Whether the player is playing a character right now (false while their
-- account loads and in the main menu).
function PlayerDataService.isLoaded(player: Player): boolean
	local session = sessions[player]
	return session ~= nil and not session.releasing and session.activeCharacter ~= nil
end

-- The loaded account, or nil if it hasn't finished loading. (It loads before
-- a character is picked.)
function PlayerDataService.getProfile(player: Player): AccountProfile?
	local session = sessions[player]
	return if session then session.profile else nil
end

-- The character the player is currently playing, or nil while loading and in
-- the main menu.
function PlayerDataService.getActiveCharacter(player: Player): CharacterData?
	local session = sessions[player]
	return if session then session.activeCharacter else nil
end

function PlayerDataService.getCharacterSlots(player: Player): number
	local session = sessions[player]
	return if session then Schema.characterSlots(session.profile) else 0
end

-- Makes a new character in a free slot, starting from zero. `name` must have
-- been checked and filtered (CharacterSelectService does). Returns the
-- character, or nil and a reason ("notLoaded", "invalidClass", "noFreeSlot").
function PlayerDataService.createCharacter(
	player: Player,
	class: Types.ClassName,
	name: string
): (CharacterData?, string?)
	local session = sessions[player]
	if session == nil or session.releasing then
		return nil, "notLoaded"
	end
	if not table.find(Config.CLASSES, class) then
		return nil, "invalidClass"
	end
	local characters = session.profile.characters
	if #characters >= Schema.characterSlots(session.profile) then
		return nil, "noFreeSlot"
	end
	local character = Schema.newCharacter(HttpService:GenerateGUID(false), name, class, os.time())
	table.insert(characters, character)
	return character, nil
end

-- Deletes a character for good, with everything it has. Not the one being
-- played. (Roblox keeps older versions of the whole save for 30 days.)
function PlayerDataService.deleteCharacter(player: Player, characterId: string): boolean
	local session = sessions[player]
	if session == nil or session.releasing then
		return false
	end
	local profile = session.profile
	local character = findCharacter(profile, characterId)
	if character == nil or character == session.activeCharacter then
		return false
	end
	table.remove(profile.characters, table.find(profile.characters, character) :: number)
	if profile.lastCharacterId == characterId then
		profile.lastCharacterId = nil
	end
	return true
end

-- Starts playing one of the player's characters. Doesn't touch their body:
-- CharacterSelectService.play does both.
function PlayerDataService.selectCharacter(player: Player, characterId: string): boolean
	local session = sessions[player]
	if session == nil or session.releasing then
		return false
	end
	local character = findCharacter(session.profile, characterId)
	if character == nil or character == session.activeCharacter then
		return false
	end
	clearActiveCharacter(session)
	setActiveCharacter(session, character)
	return true
end

-- Stops playing the active character (back to the main menu).
function PlayerDataService.leaveCharacter(player: Player): boolean
	local session = sessions[player]
	if session == nil or session.releasing or session.activeCharacter == nil then
		return false
	end
	clearActiveCharacter(session)
	return true
end

-- Lifecycle ----------------------------------------------------------------

function PlayerDataService.init() end

function PlayerDataService.start()
	store = openStore()

	Players.PlayerAdded:Connect(loadPlayer)
	for _, player in Players:GetPlayers() do
		task.spawn(loadPlayer, player)
	end

	Players.PlayerRemoving:Connect(function(player)
		local session = sessions[player]
		if session then
			releaseSession(session)
		end
	end)

	game:BindToClose(function()
		shuttingDown = true
		for _, session in sessions do
			task.spawn(releaseSession, session)
		end
		local deadline = os.clock() + SHUTDOWN_TIMEOUT
		while (activeReleases > 0 or next(loading) ~= nil) and os.clock() < deadline do
			task.wait(0.1)
		end
	end)

	-- Autosave loop.
	while true do
		task.wait(1)
		local now = os.clock()
		for _, session in sessions do
			if now >= session.nextAutosaveAt and not session.saving and not session.releasing then
				session.nextAutosaveAt = now + Config.AUTOSAVE_INTERVAL
				task.spawn(autosave, session)
			end
		end
	end
end

return PlayerDataService
