--!strict
-- Every RemoteEvent the game uses, in one place. The server creates them
-- (in ReplicatedStorage.Remotes); clients wait for them. Clients never
-- create remotes, and the server validates everything a client sends.
--
--   XpGained       server -> owner   (skill, amount, newTotalXp)
--   CharXpGained   server -> owner   (amount, newTotalCharXp, reason)
--   SpendAP        client -> server  (points)        { [attribute]: points to add }; see CharacterLevelService
--   ResetAP        client -> server  (price)         take every spent point back, for the coins shown
--   CombatRequest  client -> server  (action, ...)   see CombatService
--   CombatEvent    server -> clients (kind, ...)     see CombatService
--   SprintState    client -> server  (sprinting: boolean)  see VitalsService
--   InventoryRequest  client -> server  (seq, action, ...)  see InventoryService
--   InventorySync     server -> owner   (snapshot)          see InventoryService
--   GatherSwing    client -> server  (node: Model?)  a tool swing; see GatheringService
--   GatherEvent    server -> clients (kind, ...)     swings, hits and breaks
--   DialogueEvent  server -> owner   (kind, ...)     see NpcService
--   DialogueRequest client -> server (kind, ...)     see NpcService
--   Notice         server -> owner   (text)          a short message on screen
--   FurnaceRequest client -> server  (kind, ...)     see SmeltingService
--   FurnaceEvent   server -> owner   (kind, ...)     open the Furnace window, progress
--   ForgeRequest   client -> server  (kind, ...)     see ForgeService
--   ForgeEvent     server -> owner   (kind, ...)     open the Forge window, progress
--   StoreRequest   client -> server  (kind, itemId, count)  buy or sell; see StoreService
--   StoreEvent     server -> owner   (kind, ...)     open the store, a trade went through
--   UseItem        both ways         eat or drink an item; see ConsumableService
--   FishingRequest client -> server  (kind, ...)     cast, hook, reel; see FishingService
--   FishingEvent   server -> clients (kind, ...)     bobbers, bites, catches
--   QuestBoardEvent server -> owner  (board)         open the quest board up close
--   QuestEvent     server -> owner   (kind, ...)     your quests and jobs; see QuestService
--   QuestRequest   client -> server  (kind, ...)     take a job, track a quest
--   DiscoveryEvent server -> owner   (kind, ...)     places found and the collection log; see DiscoveryService
--   BossEvent      server -> clients (kind, model, ...)  see Shared/Combat/Castellan
--   BossRequest    client -> server  (kind)          "Skip": vote his opening off
--   DungeonEvent   server -> clients (kind, ...)     the gate, trips, the fire, chests; see DungeonService
--   PartyRequest   client -> server  (kind, ...)     dungeon parties; see DungeonService/Party
--   PartyEvent     server -> owner   (kind, ...)     your party, the gate's window, invitations
--   SettingsRequest client -> server (kind, ...)     load or save your settings; see SettingsService
--   SettingsEvent  server -> owner   (saved)         your saved settings and keys
--   MenuRequest    client -> server  (kind, ...)     the main menu; see CharacterSelectService
--   MenuEvent      server -> owner   (kind, ...)     your characters, what was refused

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

export type RemoteName =
	"XpGained"
	| "CharXpGained"
	| "SpendAP"
	| "ResetAP"
	| "CombatRequest"
	| "CombatEvent"
	| "SprintState"
	| "InventoryRequest"
	| "InventorySync"
	| "GatherSwing"
	| "GatherEvent"
	| "DialogueEvent"
	| "DialogueRequest"
	| "Notice"
	| "FurnaceRequest"
	| "FurnaceEvent"
	| "ForgeRequest"
	| "ForgeEvent"
	| "StoreRequest"
	| "StoreEvent"
	| "UseItem"
	| "FishingRequest"
	| "FishingEvent"
	| "QuestBoardEvent"
	| "QuestEvent"
	| "QuestRequest"
	| "DiscoveryEvent"
	| "BossEvent"
	| "BossRequest"
	| "DungeonEvent"
	| "PartyRequest"
	| "PartyEvent"
	| "SettingsRequest"
	| "SettingsEvent"
	| "MenuRequest"
	| "MenuEvent"

local FOLDER_NAME = "Remotes"

local Remotes = {}

-- Server: returns the remote, creating it if needed (never yields).
-- Client: waits for the server to create it (yields, so call from start()).
function Remotes.get(name: RemoteName): RemoteEvent
	if RunService:IsServer() then
		local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
		if folder == nil then
			local created = Instance.new("Folder")
			created.Name = FOLDER_NAME
			created.Parent = ReplicatedStorage
			folder = created
		end
		local remote = folder:FindFirstChild(name)
		if remote == nil then
			local created = Instance.new("RemoteEvent")
			created.Name = name
			created.Parent = folder
			return created
		end
		return remote :: RemoteEvent
	end

	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME)
	return folder:WaitForChild(name) :: RemoteEvent
end

return Remotes
