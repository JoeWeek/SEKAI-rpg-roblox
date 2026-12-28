--!strict
-- InventoryController: connects your inventory to the server (UI/Items)
-- and handles the parts of it that live outside the Inventory window.
--
--   * Hotbar keys 2-9 and 0: a tool on that key goes in your hand (or back
--     in your bag if it's already there). Key 1 draws the sword, which also
--     puts the tool away (CombatController + EquipmentService). Food or a
--     potion on that key is used (UI/Consumables).
--   * Items dropped by other players stay hidden here until they turn
--     public (Config.ITEMS.DROP_PRIVATE_TIME), since only their owner can
--     pick them up before then. The server checks this too.
--   * Notes from the server ("Your bag is full.") show as a toast.
--
-- The Inventory window itself is UI/Windows/Inventory (MenuController).

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local uiFolder = script.Parent.Parent:WaitForChild("UI")
for _, name in { "Consumables", "Items", "Hotbar", "HudEvents" } do
	uiFolder:WaitForChild(name)
end
local Consumables = require(script.Parent.Parent.UI.Consumables)
local Hotbar = require(script.Parent.Parent.UI.Hotbar)
local HudEvents = require(script.Parent.Parent.UI.HudEvents)
local Items = require(script.Parent.Parent.UI.Items)

local DROPS_FOLDER = "ItemDrops"

local player = Players.LocalPlayer

local InventoryController = {}

-- Hotbar keys -----------------------------------------------------------------

local function onHotbarUsed(slot: number)
	if slot == 1 or HudEvents.openWindow ~= nil then
		return
	end
	if Items.toggleHold(slot) then
		return
	end
	local item = Hotbar.get(slot)
	if item and item.kind == "Consumable" then
		Consumables.use(item.id)
	end
end

-- Other players' private drops --------------------------------------------------

local function isPrivateToSomeoneElse(drop: Instance): (boolean, number)
	local owner = drop:GetAttribute("OwnerId")
	local publicAt = drop:GetAttribute("PublicAt")
	if typeof(owner) ~= "number" or owner == player.UserId or typeof(publicAt) ~= "number" then
		return false, 0
	end
	local wait = publicAt - Workspace:GetServerTimeNow()
	return wait > 0, wait
end

local function setShown(drop: Instance, shown: boolean)
	for _, item in drop:GetDescendants() do
		if item:IsA("BasePart") then
			item.LocalTransparencyModifier = if shown then 0 else 1
		elseif item:IsA("ProximityPrompt") or item:IsA("Light") then
			local toggle: any = item -- both have Enabled
			toggle.Enabled = shown
		end
	end
end

local tokens: { [Instance]: number } = {}

local function checkDrop(drop: Instance)
	local token = (tokens[drop] or 0) + 1
	tokens[drop] = token
	local hidden, wait = isPrivateToSomeoneElse(drop)
	setShown(drop, not hidden)
	if hidden then
		task.delay(wait + 0.05, function()
			if tokens[drop] == token and drop.Parent ~= nil then
				checkDrop(drop)
			end
		end)
	end
end

local function watchDrop(drop: Instance)
	-- The model's parts may still be streaming in.
	task.defer(checkDrop, drop)
	drop:GetAttributeChangedSignal("PublicAt"):Connect(function()
		checkDrop(drop)
	end)
	drop.DescendantAdded:Connect(function()
		local hidden = isPrivateToSomeoneElse(drop)
		if hidden then
			setShown(drop, false)
		end
	end)
end

local function watchDrops()
	local folder = Workspace:WaitForChild(DROPS_FOLDER, 60)
	if folder == nil then
		return
	end
	folder.ChildAdded:Connect(watchDrop)
	folder.ChildRemoved:Connect(function(drop)
		tokens[drop] = nil
	end)
	for _, drop in folder:GetChildren() do
		watchDrop(drop)
	end
end

-- Lifecycle ---------------------------------------------------------------------

function InventoryController.start()
	Items.notice:connect(function(text)
		HudEvents.toast:fire(text)
	end)
	HudEvents.hotbarUsed:connect(onHotbarUsed)
	Items.start()
	task.spawn(watchDrops)
end

return InventoryController
