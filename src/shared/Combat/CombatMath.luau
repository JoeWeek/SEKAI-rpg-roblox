--!strict
-- Damage formula and hitbox queries, shared so the client's instant hit
-- effects and the server's real hit check use the same shapes.

local Workspace = game:GetService("Workspace")

local WarriorKit = require(script.Parent.WarriorKit)

local CombatMath = {}

-- Damage randomness: +/- 5%.
CombatMath.DAMAGE_VARIANCE = 0.05

-- Fraction of damage that gets through `defense` (%): hits are divided by
-- 100% + Defense, so Health lasts that much longer. 100% Defense halves
-- every hit.
function CombatMath.defenseMultiplier(defense: number): number
	return 100 / (100 + math.max(defense, 0))
end

-- Damage of one hit. `roll` is a random number in [0, 1] (server picks it).
function CombatMath.hitDamage(
	damage: number, -- the attacker's total (StatMath.totalDamage)
	multiplier: number,
	defense: number,
	roll: number
): number
	local variance = 1 + (roll * 2 - 1) * CombatMath.DAMAGE_VARIANCE
	local amount = damage * multiplier * variance * CombatMath.defenseMultiplier(defense)
	return math.max(1, math.floor(amount + 0.5))
end

-- Whether a hit is critical: `critChance` is the attacker's Crit Chance
-- stat (%), `roll` a random number in [0, 1) (server picks it).
function CombatMath.isCrit(critChance: number, roll: number): boolean
	return roll * 100 < math.clamp(critChance, 0, 100)
end

-- A critical hit's damage: `critDamage` (the Crit Damage stat) % more.
function CombatMath.critHit(amount: number, critDamage: number): number
	return math.max(1, math.floor(amount * (1 + math.max(critDamage, 0) / 100) + 0.5))
end

-- Damage a player takes from an enemy attack after their Defense.
function CombatMath.damageTaken(rawDamage: number, defense: number): number
	return math.max(1, math.floor(rawDamage * CombatMath.defenseMultiplier(defense) + 0.5))
end

-- The models (direct children of `folder`) that `parts` belong to, once each.
local function modelsOf(parts: { BasePart }, folder: Instance): { Model }
	local found: { [Model]: true } = {}
	local targets: { Model } = {}
	for _, part in parts do
		local node: Instance? = part
		while node and node.Parent ~= folder do
			node = node.Parent
		end
		if node and node:IsA("Model") and not found[node] then
			found[node] = true
			table.insert(targets, node)
		end
	end
	return targets
end

-- Circle hitboxes reach this many studs above and below their centre (the
-- character's root), so enemies a little up or down a slope still count.
CombatMath.CIRCLE_REACH = 8

-- How far `part` is from `point` across the ground (heights ignored),
-- measured to the nearest point of the part's box.
local function flatDistance(part: BasePart, point: Vector3): number
	local relative = part.CFrame:PointToObjectSpace(point)
	local half = part.Size / 2
	local nearest = part.CFrame:PointToWorldSpace(
		Vector3.new(
			math.clamp(relative.X, -half.X, half.X),
			math.clamp(relative.Y, -half.Y, half.Y),
			math.clamp(relative.Z, -half.Z, half.Z)
		)
	)
	local offset = nearest - point
	return Vector3.new(offset.X, 0, offset.Z).Magnitude
end

-- Every model in `folder` (a direct child) that `move` would hit when used
-- from `rootCFrame`. `padding` grows the shape (the server adds a little to
-- forgive network delay).
function CombatMath.findTargets(
	rootCFrame: CFrame,
	move: WarriorKit.Move,
	padding: number,
	folder: Instance
): { Model }
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { folder }

	local flatLook = Vector3.new(rootCFrame.LookVector.X, 0, rootCFrame.LookVector.Z)
	if flatLook.Magnitude < 1e-3 then
		flatLook = Vector3.new(0, 0, -1)
	end
	local facing = CFrame.lookAt(rootCFrame.Position, rootCFrame.Position + flatLook.Unit)

	local parts: { BasePart }
	if move.shape == "Sphere" then
		local center = (facing * CFrame.new(0, 0, -move.forwardOffset)).Position
		parts = Workspace:GetPartBoundsInRadius(center, move.range + padding, params)
	elseif move.shape == "Circle" then
		local center = (facing * CFrame.new(0, 0, -move.forwardOffset)).Position
		local radius = move.range + padding
		local reach = CombatMath.CIRCLE_REACH + padding
		-- Everything in the column around the circle, then keep the parts
		-- that come within `radius` of the centre across the ground.
		local column = Workspace:GetPartBoundsInBox(
			CFrame.new(center),
			Vector3.new(radius * 2, reach * 2, radius * 2),
			params
		)
		parts = {}
		for _, part in column do
			if flatDistance(part, center) <= radius then
				table.insert(parts, part)
			end
		end
	else
		local length = move.range + padding
		-- Box starts 1 stud behind the root (so point-blank targets count) and reaches `range` ahead.
		local boxCFrame = facing * CFrame.new(0, 0, -(length - 1) / 2)
		local size = Vector3.new(move.width + padding, 7 + padding, length + 1)
		parts = Workspace:GetPartBoundsInBox(boxCFrame, size, params)
	end

	return modelsOf(parts, folder)
end

-- A weapon as a line down its length (blade tip to pommel), in its
-- Handle's space, plus how thick it is around that line. Only visible
-- parts count (not the invisible grip parts).
export type SwordLine = { from: Vector3, to: Vector3, radius: number }

function CombatMath.swordLine(weapon: Model, handle: BasePart): SwordLine
	local low = Vector3.one * math.huge
	local high = -low
	for _, part in weapon:GetDescendants() do
		if part:IsA("BasePart") and part.Transparency < 1 then
			local relative = handle.CFrame:ToObjectSpace(part.CFrame)
			local half = part.Size / 2
			for _, corner in
				{
					Vector3.new(1, 1, 1),
					Vector3.new(1, 1, -1),
					Vector3.new(1, -1, 1),
					Vector3.new(1, -1, -1),
					Vector3.new(-1, 1, 1),
					Vector3.new(-1, 1, -1),
					Vector3.new(-1, -1, 1),
					Vector3.new(-1, -1, -1),
				}
			do
				local point = relative * (half * corner)
				low = low:Min(point)
				high = high:Max(point)
			end
		end
	end
	if low.X > high.X then
		low, high = -handle.Size / 2, handle.Size / 2
	end
	local center = (low + high) / 2
	local size = high - low
	-- The longest side is the length; the thinnest gives the thickness.
	local axis = if size.Y >= size.X and size.Y >= size.Z
		then Vector3.yAxis * size.Y
		elseif size.X >= size.Z then Vector3.xAxis * size.X
		else Vector3.zAxis * size.Z
	return {
		from = center - axis / 2,
		to = center + axis / 2,
		radius = math.min(size.X, size.Y, size.Z) / 2,
	}
end

-- How far `point` is from the outside of `part`'s box (0 if inside).
local function distanceToPart(part: BasePart, point: Vector3): number
	local relative = part.CFrame:PointToObjectSpace(point)
	local half = part.Size / 2
	local clamped = Vector3.new(
		math.clamp(relative.X, -half.X, half.X),
		math.clamp(relative.Y, -half.Y, half.Y),
		math.clamp(relative.Z, -half.Z, half.Z)
	)
	return (relative - clamped).Magnitude
end

local LINE_STEP = 0.2 -- studs between checked points along the line

-- Every model in `folder` with a part whose box comes within `reach` studs
-- of the line from `from` to `to` (world space).
function CombatMath.targetsNearLine(
	from: Vector3,
	to: Vector3,
	reach: number,
	folder: Instance
): { Model }
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { folder }

	-- Quick pass: everything in a box around the line, `reach` wider on
	-- every side. Then measure the real distance to each part found.
	local offset = to - from
	local length = offset.Magnitude
	local frame = if length > 1e-3 then CFrame.lookAt((from + to) / 2, to) else CFrame.new(from)
	local box = Vector3.new(reach * 2, reach * 2, length + reach * 2)
	local steps = math.max(1, math.ceil(length / LINE_STEP))

	local near: { BasePart } = {}
	for _, part in Workspace:GetPartBoundsInBox(frame, box, params) do
		for step = 0, steps do
			if distanceToPart(part, from + offset * (step / steps)) <= reach then
				table.insert(near, part)
				break
			end
		end
	end
	return modelsOf(near, folder)
end

return CombatMath
