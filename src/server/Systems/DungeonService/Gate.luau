--!strict
-- Gate: the way in, at the ruined castle's summit.
--
-- The door at the bottom of the entrance's stairs (the part with the
-- attribute Role = "DungeonEntry" in Workspace.Buildings.DungeonEntrance)
-- has an "Enter" prompt, which opens the party window (Party).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Keep = require(ReplicatedStorage.Shared.Dungeon.Keep)
local Prompt = require(script.Parent.Parent.Parent.Lib.Prompt)

local MODEL = "DungeonEntrance"
local ROLE = "DungeonEntry"
local HOLD = 0.3
local OUTSIDE = CFrame.new(0, 3.1, -14) -- on the paving in front, facing away

local Gate = {}

local model: Model? = nil

-- Where someone coming back out stands, or nil if this place has no gate.
function Gate.outside(): CFrame?
	return if model then model:GetPivot() * OUTSIDE else nil
end

-- Finds the entrance and puts the prompt on its door; `opened` is called with
-- each player who uses it. Returns the spot in front of the door, or nil if
-- there's no entrance here. May yield.
function Gate.start(opened: (Player) -> ()): BasePart?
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
		return nil
	end
	local entrance = found :: Model
	model = entrance
	-- In front of the door, at chest height.
	local pivot = entrance:GetPivot()
	local at = pivot:PointToObjectSpace(door.Position) + Vector3.new(0, -1, -1.4)
	local spot = Prompt.spot(pivot:PointToWorldSpace(at), door)
	local prompt = Prompt.new(spot, `{Keep.NAME} · Lv {Keep.LEVEL}`, "Enter", HOLD)
	prompt.Triggered:Connect(opened)
	return spot
end

return Gate
