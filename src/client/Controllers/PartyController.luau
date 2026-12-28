--!strict
-- PartyController: dungeon parties on this client (server: DungeonService/
-- Party). Opens the window at the gate (UI/PartyWindow), keeps the party on
-- the left of the screen while it's closed (UI/PartyPanel), counts down when
-- they're about to go in (UI/GatherPanel), and shows invitations
-- (UI/InviteCard).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local uiFolder = script.Parent.Parent:WaitForChild("UI")
for _, name in { "GatherPanel", "HudEvents", "InviteCard", "PartyPanel", "PartyWindow", "UiSounds" } do
	uiFolder:WaitForChild(name)
end
local PartyRules = require(ReplicatedStorage.Shared.Dungeon.PartyRules)
local Places = require(ReplicatedStorage.Shared.Dungeon.Places)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local GatherPanel = require(script.Parent.Parent.UI.GatherPanel)
local HudEvents = require(script.Parent.Parent.UI.HudEvents)
local InviteCard = require(script.Parent.Parent.UI.InviteCard)
local PartyPanel = require(script.Parent.Parent.UI.PartyPanel)
local PartyWindow = require(script.Parent.Parent.UI.PartyWindow)
local UiSounds = require(script.Parent.Parent.UI.UiSounds)

local player = Players.LocalPlayer

local PartyController = {}

local function level(): number
	local value = player:GetAttribute("CharLevel")
	return if typeof(value) == "number" then value else 0
end

function PartyController.start()
	if Places.isDungeon() then
		return -- parties are made in the world
	end
	local request = Remotes.get("PartyRequest")
	local function send(kind: string, ...: any)
		request:FireServer(kind, ...)
	end

	local party: PartyRules.Party? = nil
	local away = false -- on a trip, the screen black
	local window: PartyWindow.PartyWindow
	local panel: PartyPanel.PartyPanel
	local gather = GatherPanel.new(level)

	-- The two panels stand in for the window while it's closed.
	local function paint()
		local now = party
		if now == nil or away or window.isOpen() then
			panel.hide()
			gather.hide()
			return
		end
		local waiting = false
		for _, invite in now.sent do
			waiting = waiting or invite.state == "Waiting"
		end
		if #now.members > 1 or now.open or waiting then
			panel.show(now)
		else
			panel.hide()
		end
		if now.goAt then
			local ids: { number } = {}
			for _, member in now.members do
				if not member.coming then
					table.insert(ids, member.id)
				end
			end
			gather.show(ids, now.goAt)
		else
			gather.hide()
		end
	end

	window = PartyWindow.new(send, paint, function()
		send("Look", false)
		paint()
	end)
	panel = PartyPanel.new(function()
		if HudEvents.openWindow == nil and party then
			send("Look", true)
			window.open(nil)
		end
	end)
	local card = InviteCard.new(level, function(from, yes)
		send("Answer", from, yes)
	end)

	local handlers: { [string]: (...any) -> () } = {
		-- Your party as it is now, or nothing once you're out of it.
		Party = function(now: PartyRules.Party?)
			local before = party
			party = now
			window.setParty(now)
			if now and before and #now.members > #before.members then
				UiSounds.play("Confirm")
			end
			if now and now.goAt and (before == nil or before.goAt == nil) then
				UiSounds.play("Notice")
			end
			paint()
		end,
		Door = function(spot: BasePart?, offer: PartyRules.Offer)
			window.setOffer(offer)
			window.open(spot)
		end,
		Offer = window.setOffer,
		Invited = card.add,
		InviteGone = card.remove,
	}
	Remotes.get("PartyEvent").OnClientEvent:Connect(function(kind: string, ...: any)
		local handler = handlers[kind]
		if handler then
			handler(...)
		end
	end)
	player:GetAttributeChangedSignal("InMenu"):Connect(function()
		card.clear()
	end)
	Remotes.get("DungeonEvent").OnClientEvent:Connect(function(kind: string)
		if kind == "Depart" then
			away = true
			card.clear()
			window.close()
			paint()
		elseif kind == "Arrived" then
			away = false
			paint()
		end
	end)
end

return PartyController
