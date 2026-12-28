--!strict
-- CastellanService: the summit dungeon's boss, Castellan Morvane.
--
-- For now he lives in a plain grey arena built far from the map the first
-- time someone goes there (/boss in Studio, see DevCommands), and nothing in
-- the live game leads to it. The dungeon will put him in his throne hall.
--
--   Brain     which attack comes next (pure, no game objects)
--   Fight     one fight: runs the attacks, decides every hit
--   Mover     moves him (server-owned physics, so it looks smooth)
--   Timeline  when each attack's events land, read from the animations
--   Rig       stand-in models until the finished ones exist
--   Arena     the grey arena and its pillars
--
-- The numbers are in Shared/Combat/Castellan; what clients draw is in
-- Client/Controllers/BossController. While you're in the arena, dying brings
-- you back to its entrance.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Castellan = require(ReplicatedStorage.Shared.Combat.Castellan)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local MobService = require(script.Parent.MobService)
local Arena = require(script.Arena)
local Fight = require(script.Fight)
local Rig = require(script.Rig)
local Timeline = require(script.Timeline)

local ARENA_AT = Vector3.new(-6000, 400, -6000) -- far from everything on the map
local COMBAT_XP = 600 -- shared by the damage each player did
local BODY_TIME = 5 -- seconds before his body is cleared away

local CastellanService = {}

local bossEvent: RemoteEvent
local arena: Arena.Arena? = nil
local fight: Fight.Fight? = nil
-- Players in the arena, and where they came from.
local visitors: { [Player]: CFrame } = {}

local function send(player: Player?, kind: string, ...: any)
	if player then
		bossEvent:FireClient(player, kind, ...)
	else
		bossEvent:FireAllClients(kind, ...)
	end
end

local function placeCharacter(player: Player, at: CFrame)
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if character == nil or root == nil or not root:IsA("BasePart") then
		return
	end
	-- Load that part of the world for them first (it may be far away).
	pcall(function()
		player:RequestStreamAroundAsync(at.Position, 5)
	end)
	if character.Parent then
		character:PivotTo(at)
		root.AssemblyLinearVelocity = Vector3.zero
	end
end

local function goToEntrance(player: Player)
	local current = arena
	if current then
		placeCharacter(player, current.entrance * CFrame.new(0, 4, 0))
	end
end

local function closeArena()
	if fight then
		fight.destroy()
		fight = nil
	end
	if arena then
		arena.destroy()
		arena = nil
	end
end

-- Takes `player` to the arena, building it (or a new fight in it, if the
-- last one was won) as needed. Yields.
function CastellanService.enter(player: Player)
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if root == nil or not root:IsA("BasePart") then
		return
	end
	if not visitors[player] then
		visitors[player] = root.CFrame
	end
	local current = arena
	if current == nil then
		current = Arena.build(ARENA_AT)
		arena = current
	end
	if fight and fight.isOver() then
		fight.destroy()
		fight = nil
	end
	if fight == nil then
		fight = Fight.new(current :: Arena.Arena, send)
	end
	goToEntrance(player)
end

-- Brings `player` back to where they were. The arena goes once it's empty.
function CastellanService.leave(player: Player)
	local back = visitors[player]
	if not back then
		return
	end
	visitors[player] = nil
	placeCharacter(player, back)
	if next(visitors) == nil then
		closeArena()
	end
end

-- Testing: his health as a share of full. False if there's no fight.
function CastellanService.setHealthShare(share: number): boolean
	if fight == nil or fight.isOver() then
		return false
	end
	fight.setHealthShare(share)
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

local function watch(player: Player)
	player.CharacterAdded:Connect(function(character)
		if not visitors[player] then
			return
		end
		character:WaitForChild("HumanoidRootPart", 10)
		task.wait(0.5) -- after Roblox has put them at their spawn point
		if visitors[player] and player.Character == character then
			goToEntrance(player)
		end
	end)
end

function CastellanService.start()
	task.spawn(Timeline.load)
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		if visitors[player] then
			visitors[player] = nil
			if next(visitors) == nil then
				closeArena()
			end
		end
	end)
end

return CastellanService
