--!strict
-- Places mobs leave alone. A safe zone is an invisible box in the map (a
-- Part with the CollectionService tag "MobSafeZone"): mobs that walk don't
-- notice players in one, give up on a player who gets into one, and don't
-- wander in themselves. The castle's entrance and the summit by the dungeon
-- are safe zones; move or resize the boxes in Studio to change them.

local CollectionService = game:GetService("CollectionService")

local TAG = "MobSafeZone"

local SafeZones = {}

function SafeZones.contains(point: Vector3): boolean
	for _, zone in CollectionService:GetTagged(TAG) do
		if zone:IsA("BasePart") then
			local offset = zone.CFrame:PointToObjectSpace(point)
			local half = zone.Size / 2
			if
				math.abs(offset.X) <= half.X
				and math.abs(offset.Y) <= half.Y
				and math.abs(offset.Z) <= half.Z
			then
				return true
			end
		end
	end
	return false
end

return SafeZones
