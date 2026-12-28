--!strict
-- WindController: leaves that move with the wind.
--
-- Every part tagged "WindShake" (the oak leaf meshes, the apple trees' and
-- berry bushes' leaves) near the camera sways a little around its base, in a
-- breeze that rises and falls in gusts and slowly turns. Big canopies move
-- less than small ones, so a 40-stud crown never swings by more than about
-- half a stud. Display only: the parts move on this client and nowhere else.
--
--   WindController.shake(model)   a short shudder (an axe hit on a tree)
--   WindController.pause(model, seconds)  leave that model alone while
--                                         something else moves it
--
-- Parts are put back exactly where they were when they leave the area, or
-- when the player switches "Moving leaves" off (Menu -> Graphics).

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

script.Parent.Parent:WaitForChild("UI"):WaitForChild("Settings")
local Settings = require(script.Parent.Parent.UI.Settings)

local TAG = "WindShake"
-- Only leaves this close to the camera move.
local RADIUS = 150
-- How often the set of nearby leaves is rebuilt (seconds).
local REFRESH = 0.5
-- Sway of a leaf mass: about this many studs at its top, in a normal breeze.
local REACH_STUDS = 0.35
local MIN_ANGLE, MAX_ANGLE = 0.006, 0.05 -- radians
local SHAKE_TIME = 0.7
local SHAKE_ANGLE = 0.035

type Leaf = {
	part: BasePart,
	home: CFrame,
	pivot: Vector3, -- the base it sways around, in the part's space
	amplitude: number,
	phase: number,
	model: Model?,
}

local WindController = {}

local leaves: { [BasePart]: Leaf } = {}
local active: { Leaf } = {}
local moved: { [BasePart]: boolean } = {}
local shakeUntil: { [Model]: number } = {}
local pausedUntil: { [Model]: number } = {}
local random = Random.new()

local function add(instance: Instance)
	if not instance:IsA("BasePart") or leaves[instance] then
		return
	end
	local size = instance.Size
	leaves[instance] = {
		part = instance,
		home = instance.CFrame,
		pivot = Vector3.new(0, -size.Y * 0.45, 0),
		amplitude = math.clamp(REACH_STUDS / math.max(size.Y, 0.1), MIN_ANGLE, MAX_ANGLE),
		phase = random:NextNumber(0, math.pi * 2),
		model = instance:FindFirstAncestorOfClass("Model"),
	}
end

local function remove(instance: Instance)
	if instance:IsA("BasePart") then
		leaves[instance] = nil
		moved[instance] = nil
	end
end

-- Puts parts that left the area back home.
local function rebuildActive()
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end
	local on = Settings.get().leaves
	local origin = camera.CFrame.Position
	local nextActive: { Leaf } = {}
	local stillMoved: { [BasePart]: boolean } = {}
	local backParts: { BasePart } = {}
	local backFrames: { CFrame } = {}
	for part, leaf in leaves do
		if part.Parent == nil then
			continue
		end
		if on and (leaf.home.Position - origin).Magnitude <= RADIUS then
			table.insert(nextActive, leaf)
			stillMoved[part] = true
		elseif moved[part] then
			table.insert(backParts, part)
			table.insert(backFrames, leaf.home)
		end
	end
	if #backParts > 0 then
		Workspace:BulkMoveTo(backParts, backFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
	active = nextActive
	moved = stillMoved
end

-- A short shudder through every leaf of `model`.
function WindController.shake(model: Model)
	shakeUntil[model] = os.clock() + SHAKE_TIME
end

-- Leaves `model` alone for `seconds` (something else is moving it).
function WindController.pause(model: Model, seconds: number)
	pausedUntil[model] = os.clock() + seconds
end

function WindController.start()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(remove)
	for _, instance in CollectionService:GetTagged(TAG) do
		add(instance)
	end

	local nextRefresh = 0
	local parts: { BasePart } = {}
	local frames: { CFrame } = {}
	RunService.RenderStepped:Connect(function()
		local now = os.clock()
		if now >= nextRefresh then
			nextRefresh = now + REFRESH
			rebuildActive()
			for model, untilTime in shakeUntil do
				if now > untilTime then
					shakeUntil[model] = nil
				end
			end
			for model, untilTime in pausedUntil do
				if now > untilTime then
					pausedUntil[model] = nil
				end
			end
		end
		-- The breeze: a slowly turning direction and gusts that come and go.
		local heading = 0.6 + math.sin(now * 0.05) * 0.5
		local wind = Vector3.new(math.cos(heading), 0, math.sin(heading))
		local axis = Vector3.new(0, 1, 0):Cross(wind)
		local gust = math.clamp(0.75 + math.noise(now * 0.15, 0.37) * 1.6, 0.25, 1.8)

		table.clear(parts)
		table.clear(frames)
		for _, leaf in active do
			local model = leaf.model
			if model and pausedUntil[model] then
				continue
			end
			local part = leaf.part
			if part.LocalTransparencyModifier >= 0.99 then
				continue
			end
			local t = now + leaf.phase
			local angle = leaf.amplitude
				* (gust * (0.55 + 0.45 * math.sin(t * 1.3)) + 0.3 * math.sin(t * 3.7 + leaf.phase))
			local twist = leaf.amplitude * 0.4 * math.sin(t * 0.9)
			local shakeEnd = if model then shakeUntil[model] else nil
			if shakeEnd then
				local left = math.max(0, shakeEnd - now) / SHAKE_TIME
				angle += SHAKE_ANGLE * left * math.sin(now * 32 + leaf.phase)
			end
			local pivot = leaf.home * leaf.pivot
			local sway = CFrame.new(pivot)
				* CFrame.fromAxisAngle(axis, angle)
				* CFrame.Angles(0, twist, 0)
				* CFrame.new(-pivot)
			table.insert(parts, part)
			table.insert(frames, sway * leaf.home)
		end
		if #parts > 0 then
			Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end)
end

return WindController
