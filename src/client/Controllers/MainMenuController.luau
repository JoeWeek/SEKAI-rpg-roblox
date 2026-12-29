--!strict
-- MainMenuController: when the main menu (UI/MainMenu) shows, and getting
-- from it into the world and back (server: CharacterSelectService).
--
--   Joining      black with SEKAI on it, then the menu. Coming back from
--                the dungeon's place, or in Studio with the attribute
--                SkipMenu on Workspace, there's no menu: you carry on as
--                the character you played last.
--   Play/Create  black, your character appears, the world.
--   Main menu    (in the Menu window) black, the menu again.
--   Buy a slot   Roblox's own buy window over the menu; the server adds the
--                slot once it's paid (PurchaseService).
--
-- The dungeon's own place has no main menu at all.
--
-- While it's up it is HudEvents.openWindow, so the HUD, prompts, menu keys
-- and sword all wait, like for any other window.

local GuiService = game:GetService("GuiService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TeleportService = game:GetService("TeleportService")
local Workspace = game:GetService("Workspace")

local uiFolder = script.Parent.Parent:WaitForChild("UI")
for _, name in { "Curtain", "HudEvents", "MainMenu", "UiSounds" } do
	uiFolder:WaitForChild(name)
end
local Config = require(ReplicatedStorage.Shared.Config)
local Places = require(ReplicatedStorage.Shared.Dungeon.Places)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local MenuController = require(script.Parent.MenuController)
local FaceForward = require(script.Parent.Parent.Movement.FaceForward)
local Curtain = require(script.Parent.Parent.UI.Curtain)
local HudEvents = require(script.Parent.Parent.UI.HudEvents)
local MainMenu = require(script.Parent.Parent.UI.MainMenu)
local UiSounds = require(script.Parent.Parent.UI.UiSounds)

local WINDOW = "MainMenu"
local TITLE = "SEKAI"

local BLACK_TIME = 0.55 -- the curtain is closed after this long
local FIRST_LOOK = 6 -- seconds of black at most before the menu is shown
local BODY_TIME = 12 -- seconds to wait for your body
local ANSWER_TIME = 15 -- seconds before a request counts as lost
local PRICE_TRIES = 5 -- times to ask Roblox what a slot costs

local player = Players.LocalPlayer

local MainMenuController = {}

local menu: MainMenu.MainMenu
local request: RemoteEvent
local shown = false
local entering = false -- into the world, behind the curtain
local asked = 0 -- counts requests; 0 is none on its way
local askCount = 0
local firstBlack = false -- the curtain from joining is still closed

local function isPlaying(): boolean
	return player:GetAttribute("DataLoaded") == true
end

local function openCurtain()
	firstBlack = false
	Curtain.open()
end

-- What Roblox draws over the game itself.
local function setRobloxUi(on: boolean)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Chat, on)
	GuiService.TouchControlsEnabled = on
	local buttons = player:WaitForChild("PlayerGui"):FindFirstChild("ContextActionGui")
	if buttons and buttons:IsA("ScreenGui") then
		buttons.Enabled = on
	end
end

local function show()
	if shown then
		return
	end
	shown = true
	HudEvents.openWindow = WINDOW
	HudEvents.windowChanged:fire(WINDOW)
	setRobloxUi(false)
	menu.show()
end

local function hide()
	if not shown then
		return
	end
	shown = false
	menu.hide()
	setRobloxUi(true)
	HudEvents.openWindow = nil
	HudEvents.windowChanged:fire(nil)
end

-- Sends a request, one at a time. If no answer comes, `lost` runs.
local function ask(lost: () -> (), kind: string, ...: any): boolean
	if asked ~= 0 or entering then
		return false
	end
	askCount += 1
	asked = askCount
	local this = askCount
	request:FireServer(kind, ...)
	task.delay(ANSWER_TIME, function()
		if asked == this then
			asked = 0
			lost()
		end
	end)
	return true
end

-- You're someone now: into the world.
local function enter()
	asked = 0
	if entering or not shown then
		return
	end
	entering = true
	Curtain.close()
	local waitUntil = os.clock() + BODY_TIME
	task.wait(BLACK_TIME)
	while os.clock() < waitUntil and isPlaying() do
		local character = player.Character
		if character and character:FindFirstChild("HumanoidRootPart") then
			break
		end
		task.wait(0.05)
	end
	entering = false
	if not isPlaying() then
		return -- straight back out; the menu is on its way
	end
	hide()
	FaceForward()
	task.wait(0.3) -- a moment for the clothes and the sword
	Curtain.open()
end

local function onAccount(account: Types.AccountSummary)
	asked = 0
	local first = not shown
	show()
	menu.setAccount(account)
	if first then
		local waitUntil = os.clock() + FIRST_LOOK
		while os.clock() < waitUntil and not menu.isReady() do
			task.wait(0.1)
		end
	end
	if shown and not entering then
		openCurtain()
	end
end

local function onRefused(text: string)
	asked = 0
	UiSounds.play("Error")
	openCurtain()
	if shown then
		menu.say(text)
	else
		HudEvents.toast:fire(text)
	end
end

local function lost()
	onRefused("That didn't work. Try again.")
end

local function play(characterId: string)
	if ask(lost, "Play", characterId) then
		Curtain.close()
	end
end

local function leave()
	if shown or not isPlaying() or asked ~= 0 then
		return
	end
	Curtain.close()
	task.wait(BLACK_TIME)
	ask(lost, "Leave")
end

-- What a character slot costs this player (Roblox sets it per country and
-- subscription). The slot stays locked until it's known, and for good if
-- there's no product or it's off sale.
local function loadSlotPrice()
	local productId = Config.PRODUCTS.CharacterSlot
	if productId <= 0 then
		return
	end
	for try = 1, PRICE_TRIES do
		local ok, info: any = pcall(function()
			return MarketplaceService:GetProductInfoAsync(productId, Enum.InfoType.Product)
		end)
		if ok then
			if info.IsForSale ~= false and typeof(info.PriceInRobux) == "number" then
				menu.setSlotPrice(info.PriceInRobux)
			end
			return
		end
		task.wait(try * 4)
	end
end

local function buySlot()
	if asked == 0 and not entering then
		MarketplaceService:PromptProductPurchase(player, Config.PRODUCTS.CharacterSlot)
	end
end

local function onSlotBought(account: Types.AccountSummary)
	if shown then
		menu.addSlot(account)
		UiSounds.play("Reward")
	end
end

-- Whether this join goes straight into the world (the server decides the
-- same way; see CharacterSelectService).
local function skipsMenu(): boolean
	local data = TeleportService:GetLocalPlayerTeleportData()
	if
		typeof(data) == "table"
		and ((data :: any)[Places.CAME_FROM] ~= nil or (data :: any)[Places.JOINS_PARTY] ~= nil)
	then
		return true
	end
	return RunService:IsStudio() and Workspace:GetAttribute("SkipMenu") == true
end

-- Black until the menu is there to be seen. If it takes long (a save still
-- open in another server), the scene shows with the menu still loading.
local function firstLook()
	if isPlaying() or skipsMenu() then
		return
	end
	firstBlack = true
	Curtain.close(TITLE, true)
	task.wait(FIRST_LOOK)
	if firstBlack and not shown then
		show()
		openCurtain()
	end
end

function MainMenuController.start()
	if Places.isDungeon() then
		return
	end
	request = Remotes.get("MenuRequest")
	menu = MainMenu.new({
		play = play,
		create = function(class, name)
			ask(lost, "Create", class, name)
		end,
		delete = function(characterId, typed)
			ask(lost, "Delete", characterId, typed)
		end,
		buySlot = buySlot,
		-- The settings window, over the menu.
		settings = (MenuController :: any).openSettings,
	})
	task.spawn(firstLook)
	task.spawn(loadSlotPrice)

	Remotes.get("MenuEvent").OnClientEvent:Connect(function(kind: string, value: any)
		if kind == "Account" then
			onAccount(value)
		elseif kind == "SlotBought" then
			onSlotBought(value)
		elseif kind == "Refused" then
			onRefused(value)
		end
	end)
	player:GetAttributeChangedSignal("DataLoaded"):Connect(function()
		if isPlaying() then
			if shown then
				enter()
			elseif firstBlack then
				openCurtain() -- playing without the menu after all
			end
		end
	end)
	HudEvents.toMainMenu:connect(leave)
end

return MainMenuController
