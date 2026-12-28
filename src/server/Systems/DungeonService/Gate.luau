--!strict
-- Gate: the way in, at the ruined castle's summit.
--
-- The door at the bottom of the entrance's stairs (the part with the
-- attribute Role = "DungeonEntry" in Workspace.Buildings.DungeonEntrance)
-- has an "Enter" prompt. Using it gathers everyone on the stairs for a few
-- seconds, then they all go in together. Stepping off the stairs takes you
-- out of it. Members see who's coming and the countdown (DungeonEvent
-- "Gather" and "GatherEnd"; Client/Controllers/DungeonTripController).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Keep = require(ReplicatedStorage.Shared.Dungeon.Keep)
local Prompt = require(script.Parent.Parent.Parent.Lib.Prompt)
local PlayerDataService = require(script.Parent.Parent.PlayerDataService)

local MODEL = "DungeonEntrance"
local ROLE = "DungeonEntry"
local GATHER_TIME = 6 -- seconds
local JOINED_TIME = 3 -- at least this long once someone else steps in
local HOLD = 0.3
-- The stairs down to the door, in the entrance's own frame (you walk in
-- along +z, from the top step to the door).
local FROM = Vector3.new(-7.6, -10, -7)
local TO = Vector3.new(7.6, 5, 16.5)
local OUTSIDE = CFrame.new(0, 3.1, -14) -- on the paving in front, facing away

local Gate = {}

local model: Model? = nil
local event: RemoteEvent

local function onStairs(entrance: Model, player: Player): boolean
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if
		humanoid == nil
		or humanoid.Health <= 0
		or root == nil
		or not root:IsA("BasePart")
		or not PlayerDataService.isLoaded(player)
	then
		return false
	end
	local at = entrance:GetPivot():PointToObjectSpace(root.Position)
	return at.X >= FROM.X
		and at.X <= TO.X
		and at.Y >= FROM.Y
		and at.Y <= TO.Y
		and at.Z >= FROM.Z
		and at.Z <= TO.Z
end

-- Gathers whoever is on the stairs. Returns who goes in (empty if they all
-- walked off).
local function gather(entrance: Model): { Player }
	local members: { Player } = {}
	local goAt = Workspace:GetServerTimeNow() + GATHER_TIME
	while true do
		local changed = false
		for index = #members, 1, -1 do
			local member = members[index]
			if member.Parent ~= Players or not onStairs(entrance, member) then
				table.remove(members, index)
				changed = true
				if member.Parent == Players then
					event:FireClient(member, "GatherEnd")
				end
			end
		end
		for _, player in Players:GetPlayers() do
			if
				#members < Keep.SEATS
				and not table.find(members, player)
				and onStairs(entrance, player)
			then
				table.insert(members, player)
				changed = true
				if #members > 1 then
					goAt = math.max(goAt, Workspace:GetServerTimeNow() + JOINED_TIME)
				end
			end
		end
		if #members == 0 or Workspace:GetServerTimeNow() >= goAt then
			break
		end
		if changed then
			local ids: { number } = {}
			for _, member in members do
				table.insert(ids, member.UserId)
			end
			for _, member in members do
				event:FireClient(member, "Gather", ids, goAt)
			end
		end
		task.wait(0.15)
	end
	for _, member in members do
		event:FireClient(member, "GatherEnd")
	end
	return members
end

-- Where someone coming back out stands, or nil if this place has no gate.
function Gate.outside(): CFrame?
	return if model then model:GetPivot() * OUTSIDE else nil
end

-- Finds the entrance and puts the prompt on its door. `enter` is called with
-- each group that goes in.
function Gate.start(remote: RemoteEvent, enter: ({ Player }) -> ())
	event = remote
	local buildings = Workspace:WaitForChild("Buildings", 10)
	local found = if buildings then buildings:WaitForChild(MODEL, 10) else nil
	local door: BasePart? = nil
	if found and found:IsA("Model") then
		for _, part in found:GetDescendants() do
			if part:IsA("BasePart") and part:GetAttribute("Role") == ROLE then
				door = part
			end
		end
	end
	if door == nil then
		warn(`[Dungeon] no way in found (a part with Role = "{ROLE}" in Buildings.{MODEL})`)
		return
	end
	local entrance = found :: Model
	model = entrance
	-- In front of the door, at chest height.
	local pivot = entrance:GetPivot()
	local at = pivot:PointToObjectSpace(door.Position) + Vector3.new(0, -1, -1.4)
	local spot = Prompt.spot(pivot:PointToWorldSpace(at), door)
	local prompt = Prompt.new(spot, `{Keep.NAME} · Lv {Keep.LEVEL}`, "Enter", HOLD)
	prompt.Triggered:Connect(function(player)
		if not prompt.Enabled or not onStairs(entrance, player) then
			return
		end
		prompt.Enabled = false
		local members = gather(entrance)
		if #members > 0 then
			enter(members)
		end
		prompt.Enabled = true
	end)
end

return Gate
