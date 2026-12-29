--!strict
-- UiSounds: the short sounds the menus and HUD make. They play through
-- Audio/Sfx; the files and their volumes are in Audio/SoundList (the "Ui"
-- sounds), all following the "UI sounds" slider in Menu -> Settings.
--
--   Hover          hovering over an item (hotbar, inventory, equipment)
--   Click          any button pressed (played for every button on its own)
--   OpenMenu       opening the Menu or Profile window, a popup
--   OpenInventory  opening the Inventory
--   Close          closing any window
--   CloseInventory closing the Inventory
--   Tab            switching tabs, the next line of a conversation
--   Equip/Unequip  taking a tool out or putting it away
--   Error          something you can't do
--   Notice         a message from the game
--   Confirm        something done (a smelt queued...)
--   Reward         a quest or reward collected
--   SkillLevelUp   a skill level up
--   CharLevelUp    a character level up
--
-- Every button in PlayerGui clicks when pressed; give a button the
-- attribute SilentClick = true to keep it quiet (one with its own sound).

local Players = game:GetService("Players")

script.Parent.Parent:WaitForChild("Audio"):WaitForChild("Sfx")
local Sfx = require(script.Parent.Parent.Audio.Sfx)
local Device = require(script.Parent.Device)

export type SoundName =
	"Hover"
	| "Click"
	| "OpenMenu"
	| "OpenInventory"
	| "Close"
	| "CloseInventory"
	| "Tab"
	| "Equip"
	| "Unequip"
	| "Error"
	| "Notice"
	| "Confirm"
	| "Reward"
	| "SkillLevelUp"
	| "CharLevelUp"

local SFX: { [SoundName]: string } = {
	Hover = "UiHover",
	Click = "UiClick",
	OpenMenu = "UiOpen",
	OpenInventory = "UiInventoryOpen",
	Close = "UiClose",
	CloseInventory = "UiInventoryClose",
	Tab = "UiTab",
	Equip = "UiEquip",
	Unequip = "UiUnequip",
	Error = "UiError",
	Notice = "UiNotify",
	Confirm = "UiConfirm",
	Reward = "UiReward",
	SkillLevelUp = "SkillLevelUp",
	CharLevelUp = "CharLevelUp",
}

local UiSounds = {}

local started = false

-- Plays a UI sound.
function UiSounds.play(name: SoundName)
	if name == "Hover" and Device.byTouch() then
		return -- a finger doesn't hover: it's about to click
	end
	Sfx.play(SFX[name])
end

local function hookButton(button: Instance)
	if button:IsA("GuiButton") then
		button.Activated:Connect(function()
			if button:GetAttribute("SilentClick") ~= true then
				Sfx.play("UiClick")
			end
		end)
	end
end

function UiSounds.init()
	if started then
		return
	end
	started = true
	Sfx.init()
	task.spawn(function()
		local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
		playerGui.DescendantAdded:Connect(hookButton)
		for _, descendant in playerGui:GetDescendants() do
			hookButton(descendant)
		end
	end)
end

return UiSounds
