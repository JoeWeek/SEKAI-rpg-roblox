--!strict
-- ToolRackService: spare tools left out in the world, until the NPCs who
-- should hand them over have their scripts (the rod rack on the fishing
-- pier, the axe stuck in a stump at the sawpit).
--
-- A rack is a BasePart (or a Model with a PrimaryPart) tagged "ToolRack"
-- with an ItemId attribute. It gets a "Take" prompt; a player who has none
-- of that item gets one, and anyone who already has one is told so. The
-- rack never runs out.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local InventoryService = require(script.Parent.InventoryService)

local TAG = "ToolRack"
local HOLD_TIME = 0.3
-- One take per player per this many seconds (prompt spam).
local COOLDOWN = 1

local ToolRackService = {}

local noticeRemote: RemoteEvent
local racks: { [Instance]: boolean } = {}
local lastTake: { [Player]: number } = {}

local function notify(player: Player, text: string)
	noticeRemote:FireClient(player, text)
end

local function take(player: Player, itemId: string)
	local now = os.clock()
	if now - (lastTake[player] or 0) < COOLDOWN then
		return
	end
	lastTake[player] = now
	local def = ItemDefs.get(itemId)
	if def == nil then
		return
	end
	if InventoryService.count(player, itemId) > 0 then
		notify(player, "You already have a " .. def.name .. ".")
		return
	end
	if not InventoryService.give(player, itemId, 1) then
		notify(player, "Your bag is full.")
		return
	end
	notify(player, "You took the " .. def.name .. ".")
end

local function addRack(rack: Instance)
	if racks[rack] then
		return
	end
	local itemId = rack:GetAttribute("ItemId")
	local def = if typeof(itemId) == "string" then ItemDefs.get(itemId) else nil
	local part: BasePart? = if rack:IsA("BasePart")
		then rack
		elseif rack:IsA("Model") then rack.PrimaryPart
		else nil
	if def == nil or part == nil then
		warn("[ToolRack] " .. rack:GetFullName() .. " needs an ItemId attribute and a part")
		return
	end
	racks[rack] = true
	local old = part:FindFirstChild("RackPrompt")
	if old then
		old:Destroy()
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "RackPrompt"
	prompt.ActionText = "Take"
	prompt.ObjectText = def.name
	prompt.KeyboardKeyCode = Config.INTERACT.KEY
	prompt.GamepadKeyCode = Config.INTERACT.GAMEPAD_KEY
	prompt.MaxActivationDistance = Config.INTERACT.DISTANCE
	prompt.HoldDuration = HOLD_TIME
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Parent = part
	prompt.Triggered:Connect(function(player)
		take(player, def.id)
	end)
end

function ToolRackService.init()
	noticeRemote = Remotes.get("Notice")
end

function ToolRackService.start()
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		lastTake[player] = nil
	end)
	for _, rack in CollectionService:GetTagged(TAG) do
		addRack(rack)
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(addRack)
end

return ToolRackService
