--!strict
-- CastellanService: the summit dungeon's boss, Castellan Morvane.
--
-- DungeonService builds his throne hall (Arena) at the end of the dungeon
-- and calls open() to put him in it. In Studio, /boss takes you there.
--
--   Brain     which attack comes next (pure, no game objects)
--   Fight     one fight: runs the attacks, decides every hit
--   Mover     moves him (server-owned physics, so it looks smooth)
--   Timeline  when each attack's events land, read from the animations
--   Body      what he's made of
--   Rig       the fight's models: him, the ward's anchors, shades
--   Arena     the throne hall and its pillars
--
-- The numbers are in Shared/Combat/Castellan; what clients draw is in
-- Client/Controllers/BossController.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Castellan = require(ReplicatedStorage.Shared.Combat.Castellan)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Signal = require(ReplicatedStorage.Shared.Signal)
local MobService = require(script.Parent.MobService)
local Arena = require(script.Arena)
local Fight = require(script.Fight)
local Rig = require(script.Rig)
local Timeline = require(script.Timeline)

local COMBAT_XP = 600 -- shared by the damage each player did
local BODY_TIME = 5 -- seconds before his body is cleared away

local CastellanService = {}

-- Fires when he's beaten.
CastellanService.beaten = Signal.new() :: Signal.Signal<()>
CastellanService.BODY_TIME = BODY_TIME

local bossEvent: RemoteEvent
local fight: Fight.Fight? = nil

local function send(player: Player?, kind: string, ...: any)
	if player then
		bossEvent:FireClient(player, kind, ...)
	else
		bossEvent:FireAllClients(kind, ...)
	end
end

-- Puts him in `arena`, under its floor until someone comes close.
function CastellanService.open(arena: Arena.Arena)
	CastellanService.close()
	fight = Fight.new(arena, send)
end

-- Ends the fight and takes him away.
function CastellanService.close()
	if fight then
		fight.destroy()
		fight = nil
	end
end

-- Whether he's been beaten (and nobody has opened a new fight since).
function CastellanService.isBeaten(): boolean
	return fight ~= nil and fight.isOver()
end

-- Testing: his health as a share of full. False if there's no fight.
function CastellanService.setHealthShare(share: number): boolean
	if fight == nil or fight.isOver() then
		return false
	end
	fight.setHealthShare(share)
	return true
end

-- Testing: beats him on the spot. False if there's no fight.
function CastellanService.beat(): boolean
	if fight == nil or fight.isOver() then
		return false
	end
	MobService.setDamageTaken(fight.model, 1)
	return MobService.damage(fight.model, math.huge) > 0
end

-- Testing: starts the fight over from his opening. False if there's no fight.
function CastellanService.replay(): boolean
	if fight == nil or fight.isOver() then
		return false
	end
	fight.replay()
	return true
end

local SHORT_NAMES: { [string]: Castellan.AttackId } = {
	cleave = "TwinCleave",
	hook = "ChainHook",
	slam = "GraveSlam",
	ward = "ShackleWard",
	whirl = "ChainWhirl",
	fire = "Gravefire",
}

-- Testing: his next attack, by its short name. False if there's no such
-- attack or no fight.
function CastellanService.force(name: string): boolean
	local id = SHORT_NAMES[name]
	if id == nil or fight == nil or fight.isOver() then
		return false
	end
	fight.force(id :: Castellan.AttackId)
	return true
end

function CastellanService.init()
	bossEvent = Remotes.get("BossEvent")

	MobService.register(Castellan.MOB_TYPE, {
		displayName = Castellan.NAME,
		build = Rig.castellan,
		died = function(model)
			if fight and fight.model == model then
				fight.died()
				CastellanService.beaten:fire()
			end
		end,
		maxHealth = Castellan.HEALTH,
		defense = Castellan.DEFENSE,
		combatXp = COMBAT_XP,
		respawnTime = BODY_TIME,
	})
	MobService.register(Castellan.ANCHOR_TYPE, {
		displayName = "Shackle Anchor",
		build = Rig.anchor,
		died = function(model)
			-- Clients draw it breaking; the model just goes.
			local owner = if fight then fight.model else nil
			local at = model:GetPivot().Position
			for _, part in model:GetDescendants() do
				if part:IsA("BasePart") then
					part.Transparency = 1
				elseif part:IsA("Light") then
					part.Enabled = false
				end
			end
			if owner then
				send(nil, "AnchorBroke", owner, at)
			end
		end,
		maxHealth = Castellan.WARD.ANCHOR_HEALTH,
		defense = 0,
		combatXp = 0,
		respawnTime = 1,
	})
	-- Stands in for the castle's Ghost until that mob type exists.
	MobService.register(Castellan.SHADE_TYPE, {
		displayName = "Shade",
		build = Rig.shade,
		maxHealth = 100,
		defense = 0,
		combatXp = 0,
		respawnTime = 2,
		attack = {
			damage = 5,
			radius = 6,
			aggroRange = 24,
			reach = 7,
			windup = 0.9,
			cooldown = 1.8,
		},
	})
end

function CastellanService.start()
	Remotes.get("BossRequest").OnServerEvent:Connect(function(player: Player, kind: unknown)
		if kind == "Skip" and fight then
			fight.skip(player)
		end
	end)
	task.spawn(Timeline.load)
end

return CastellanService
