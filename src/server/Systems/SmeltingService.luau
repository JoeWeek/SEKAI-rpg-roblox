--!strict
-- SmeltingService: the furnace by the mine (Workspace.Buildings.Smelter's
-- FurnaceMouth part, or any part tagged "Furnace") turns ore and coal into
-- bars.
--
-- Hold the interact key on its prompt. If the Smith has taught you
-- ("Smelting" lesson) the Furnace window opens (Client/Controllers/
-- FurnaceController). There you pick a recipe from Config.SMELTING and how
-- many bars, and the client sends FurnaceRequest ("smelt", furnace, itemId,
-- count) or ("stop"). Lib/CraftJobs then makes the bars one by one while you
-- stay within Config.FURNACE.REACH of the furnace.
--
-- FurnaceEvent (server -> owner):
--   ("open", furnace, job?)       show the window (job = the batch running)
--   ("progress", job), ("stopped", reason)    see Lib/CraftJobs
--
-- The furnace part's "Smelting" attribute counts players smelting at it
-- right now; clients make it glow and throw sparks while it's above 0.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local CraftJobs = require(script.Parent.Parent.Lib.CraftJobs)
local RateLimiter = require(script.Parent.Parent.Lib.RateLimiter)
local NpcService = require(script.Parent.NpcService)

-- Any part with this tag (or named FurnaceMouth under the Smelter) smelts.
local TAG = "Furnace"
local HOLD_TIME = 0.4

local LESSON = "Smelting"

local SmeltingService = {}

local furnaces: { [BasePart]: boolean } = {}
local jobs: CraftJobs.Jobs
local furnaceEvent: RemoteEvent
local noticeRemote: RemoteEvent

local function taught(player: Player): boolean
	if NpcService.knows(player, LESSON) then
		return true
	end
	noticeRemote:FireClient(player, "The Smith on North Street can teach you to smelt.")
	return false
end

local function onRequest(
	player: Player,
	kind: unknown,
	furnace: unknown,
	itemId: unknown,
	count: unknown
)
	if not RateLimiter.allow(player, "Furnace", 4, 4) then
		return
	end
	if kind == "stop" then
		jobs.stop(player, "stopped")
		return
	end
	if kind ~= "smelt" then
		return
	end
	if typeof(furnace) ~= "Instance" or not furnace:IsA("BasePart") or not furnaces[furnace] then
		return
	end
	if typeof(count) ~= "number" or count ~= count or count < 1 then
		return
	end
	if taught(player) then
		local wanted = math.min(math.floor(count), Config.FURNACE.MAX_BATCH)
		jobs.begin(player, furnace, itemId, wanted)
	end
end

local function open(player: Player, furnace: BasePart)
	if RateLimiter.allow(player, "FurnaceOpen", 2, 2) and taught(player) then
		furnaceEvent:FireClient(player, "open", furnace, jobs.infoOf(player))
	end
end

local function addFurnace(furnace: BasePart)
	if furnaces[furnace] then
		return
	end
	furnaces[furnace] = true
	furnace:SetAttribute("Smelting", 0)
	local old = furnace:FindFirstChild("SmeltPrompt")
	if old then
		old:Destroy()
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "SmeltPrompt"
	prompt.ActionText = "Use furnace"
	prompt.ObjectText = "Furnace"
	prompt.KeyboardKeyCode = Config.INTERACT.KEY
	prompt:AddTag(Config.INTERACT.TAG)
	prompt.GamepadKeyCode = Config.INTERACT.GAMEPAD_KEY
	prompt.MaxActivationDistance = Config.INTERACT.DISTANCE
	prompt.HoldDuration = HOLD_TIME
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Parent = furnace
	prompt.Triggered:Connect(function(player)
		open(player, furnace)
	end)
end

function SmeltingService.init()
	furnaceEvent = Remotes.get("FurnaceEvent")
	noticeRemote = Remotes.get("Notice")
	jobs = CraftJobs.new({
		event = furnaceEvent,
		recipes = Config.SMELTING,
		reach = Config.FURNACE.REACH,
		missing = "You don't have the ore and coal for that.",
		tooFar = "Stand by the furnace to smelt.",
		busyAttribute = "Smelting",
	})
	Remotes.get("FurnaceRequest").OnServerEvent:Connect(onRequest)
end

function SmeltingService.start()
	local buildings = Workspace:WaitForChild("Buildings", 10)
	local smelter = if buildings then buildings:FindFirstChild("Smelter") else nil
	local mouth = if smelter then smelter:FindFirstChild("FurnaceMouth", true) else nil
	if mouth and mouth:IsA("BasePart") then
		addFurnace(mouth)
	end
	for _, tagged in CollectionService:GetTagged(TAG) do
		if tagged:IsA("BasePart") then
			addFurnace(tagged)
		end
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(function(tagged)
		if tagged:IsA("BasePart") then
			addFurnace(tagged)
		end
	end)
	if mouth == nil and #CollectionService:GetTagged(TAG) == 0 then
		warn("[Smelting] no furnace found (Buildings.Smelter.FurnaceMouth)")
	end
end

return SmeltingService
