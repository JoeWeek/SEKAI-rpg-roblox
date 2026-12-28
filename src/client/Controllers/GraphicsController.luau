--!strict
-- GraphicsController: puts the choices of Menu -> Graphics on screen.
--
--   Shadows    none, the sun's, or the lamps' and fires' too
--   Effects    fewer particles (map fires, smoke, water; bursts in combat
--              ask Combat/EffectLevel)
--   Details    how far away small decoration is drawn: flowers, stall goods,
--              trims and the like. Only parts you can walk through, so
--              nothing you could bump into ever goes missing
--   Glow       bloom and sun rays
--   FPS        the frame counter in the top right corner
--
-- The rest is done where it belongs: brightness by MoodController, leaves by
-- WindController, field of view by MovementController, screen shake by
-- Combat/Fx. Roblox's own graphics slider works on top of all this.
--
-- Everything here only changes this player's screen. The world streams in
-- and out around the player, so parts are picked up and let go as they come
-- and go.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local uiFolder = script.Parent.Parent:WaitForChild("UI")
for _, name in { "Settings", "Theme", "Widgets" } do
	uiFolder:WaitForChild(name)
end
script.Parent.Parent:WaitForChild("Combat"):WaitForChild("EffectLevel")
local EffectLevel = require(script.Parent.Parent.Combat.EffectLevel)
local Settings = require(script.Parent.Parent.UI.Settings)
local Theme = require(script.Parent.Parent.UI.Theme)
local Widgets = require(script.Parent.Parent.UI.Widgets)

-- How far the smallest details show, in studs from the camera.
local DETAIL_RANGE: { [string]: number } = { Low = 110, Medium = 220, High = math.huge }
-- Up to how long a part is one of those, in studs. Longer ones, up to the
-- second number, show twice as far; anything longer always shows.
local SMALL_SIZE = 2.5
local DETAIL_SIZE = 7
-- Details are shown and hidden by the square of ground they stand on.
local CELL = 40
-- Parts changed per step at most, so walking never stutters.
local PARTS_PER_STEP = 1200
local STEP = 0.15
local HYSTERESIS = 12 -- studs; keeps a square from flickering at the edge
-- Instances looked through per frame when the game starts.
local SCAN_PER_FRAME = 3000

-- Folders whose parts belong to something that shows and hides them itself.
local NOT_DETAILS: { [string]: boolean } = {
	ClientFx = true,
	Dungeon = true,
	FishingFx = true,
	GatherFx = true,
	ItemDrops = true,
	Mobs = true,
	NPCs = true,
	TreeFx = true,
	YoungCrops = true,
}
local GATHER_TAG = "GatherNode"

type Cell = {
	middle: Vector3,
	reach: number, -- x DETAIL_RANGE
	parts: { [BasePart]: boolean },
	count: number,
	hidden: boolean,
}

local GraphicsController = {}

local lamps: { [Light]: boolean } = {} -- lights that cast shadows
local emitters: { [ParticleEmitter]: number } = {} -- -> its full Rate
local glows: { PostEffect } = {}
local cells: { [Vector3]: Cell } = {}
local cellOf: { [BasePart]: Cell } = {}

-- Details ---------------------------------------------------------------------

local function longest(part: BasePart): number
	local size = part.Size
	return math.max(size.X, size.Y, size.Z)
end

local function isDetail(part: BasePart): boolean
	if part.CanCollide or not part.Anchored or part.Transparency >= 1 then
		return false
	end
	if longest(part) > DETAIL_SIZE then
		return false
	end
	-- Lit windows and lamps are what a far village is made of.
	if part.Material == Enum.Material.Neon or part.Material == Enum.Material.Glass then
		return false
	end
	-- A picture or a sign would stay behind without its part.
	if
		part:FindFirstChildWhichIsA("Decal") ~= nil
		or part:FindFirstChildWhichIsA("SurfaceGui") ~= nil
	then
		return false
	end
	local above: Instance? = part.Parent
	while above and above ~= Workspace do
		if NOT_DETAILS[above.Name] or above:HasTag(GATHER_TAG) then
			return false
		end
		above = above.Parent
	end
	return above == Workspace
end

local function range(): number
	return DETAIL_RANGE[Settings.get().details] or math.huge
end

local function setCell(cell: Cell, hidden: boolean)
	cell.hidden = hidden
	for part in cell.parts do
		part.LocalTransparencyModifier = if hidden then 1 else 0
	end
end

local function addDetail(part: BasePart)
	if cellOf[part] or not isDetail(part) then
		return
	end
	local at = part.Position
	local reach = if longest(part) > SMALL_SIZE then 2 else 1
	-- Small and longer parts of a square are kept apart (the key's Y).
	local key = Vector3.new(math.floor(at.X / CELL), reach, math.floor(at.Z / CELL))
	local cell = cells[key]
	if cell == nil then
		cell = {
			middle = Vector3.new((key.X + 0.5) * CELL, 0, (key.Z + 0.5) * CELL),
			reach = reach,
			parts = {},
			count = 0,
			hidden = false,
		}
		cells[key] = cell
	end
	cell.parts[part] = true
	cell.count += 1
	cellOf[part] = cell
	if cell.hidden then
		part.LocalTransparencyModifier = 1
	end
end

local function removeDetail(part: BasePart)
	local cell = cellOf[part]
	if cell then
		cellOf[part] = nil
		cell.parts[part] = nil
		cell.count -= 1
		if cell.hidden then
			part.LocalTransparencyModifier = 0
		end
	end
end

-- Shows and hides the squares that came into or went out of range.
local function stepDetails()
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end
	local base = range()
	local from = camera.CFrame.Position * Vector3.new(1, 0, 1)
	local budget = PARTS_PER_STEP
	for key, cell in cells do
		if cell.count == 0 then
			cells[key] = nil
			continue
		end
		local reach = base * cell.reach
		local limit = if cell.hidden then reach - HYSTERESIS else reach
		local hidden = (cell.middle - from).Magnitude > limit
		if hidden ~= cell.hidden then
			setCell(cell, hidden)
			budget -= cell.count
			if budget <= 0 then
				return
			end
		end
	end
end

-- Lights and particles --------------------------------------------------------

local function applyLamps()
	local on = Settings.get().shadows == "All"
	for light in lamps do
		light.Shadows = on
	end
end

local function applyShadows()
	Lighting.GlobalShadows = Settings.get().shadows ~= "Off"
	applyLamps()
end

local function applyEffects()
	local share = EffectLevel.share()
	for emitter, full in emitters do
		emitter.Rate = full * share
	end
end

local function applyGlow()
	local on = Settings.get().glow
	for _, effect in glows do
		effect.Enabled = on
	end
end

-- The world, as it comes and goes ---------------------------------------------

local function add(instance: Instance)
	if instance:IsA("BasePart") then
		addDetail(instance)
	elseif instance:IsA("Light") then
		if instance.Shadows and not lamps[instance] then
			lamps[instance] = true
			instance.Shadows = Settings.get().shadows == "All"
		end
	elseif instance:IsA("ParticleEmitter") then
		if emitters[instance] == nil then
			emitters[instance] = instance.Rate
			instance.Rate *= EffectLevel.share()
		end
	end
end

local function remove(instance: Instance)
	if instance:IsA("BasePart") then
		removeDetail(instance)
	elseif instance:IsA("Light") then
		if lamps[instance] then
			lamps[instance] = nil
			instance.Shadows = true
		end
	elseif instance:IsA("ParticleEmitter") then
		local full = emitters[instance]
		if full then
			emitters[instance] = nil
			instance.Rate = full
		end
	end
end

-- FPS -------------------------------------------------------------------------

local function buildFps(): (ScreenGui, TextLabel)
	local gui = Widgets.make("ScreenGui", {
		Name = "SekaiFps",
		ResetOnSpawn = false,
		DisplayOrder = 30,
		Enabled = false,
	})
	local label = Widgets.label(gui, "", 14, Theme.TEXT, Theme.FONT_BOLD)
	label.AnchorPoint = Vector2.new(1, 0)
	label.Position = UDim2.new(1, -14, 0, 8)
	label.Size = UDim2.fromOffset(80, 18)
	label.TextXAlignment = Enum.TextXAlignment.Right
	label.TextStrokeTransparency = 0.5
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return gui, label
end

local function startFps()
	local gui, label = buildFps()
	local frames = 0
	local since = os.clock()
	RunService.RenderStepped:Connect(function()
		if not gui.Enabled then
			return
		end
		frames += 1
		local now = os.clock()
		if now - since >= 0.5 then
			label.Text = `{math.round(frames / (now - since))} FPS`
			frames = 0
			since = now
		end
	end)
	local function apply()
		gui.Enabled = Settings.get().showFps
		frames = 0
		since = os.clock()
	end
	Settings.changed:connect(function(key)
		if key == "showFps" then
			apply()
		end
	end)
	apply()
end

-- Lifecycle -------------------------------------------------------------------

function GraphicsController.start()
	-- Only effects that are on in the place: what's off stays off.
	for _, effect in Lighting:GetChildren() do
		if (effect:IsA("BloomEffect") or effect:IsA("SunRaysEffect")) and effect.Enabled then
			table.insert(glows, effect)
		end
	end
	applyShadows()
	applyGlow()
	Settings.changed:connect(function(key)
		if key == "shadows" then
			applyShadows()
		elseif key == "effects" then
			applyEffects()
		elseif key == "glow" then
			applyGlow()
		end
	end)
	task.spawn(startFps)

	Workspace.DescendantAdded:Connect(add)
	Workspace.DescendantRemoving:Connect(remove)
	for index, instance in Workspace:GetDescendants() do
		if instance:IsDescendantOf(Workspace) then
			add(instance)
		end
		if index % SCAN_PER_FRAME == 0 then
			task.wait()
		end
	end

	while true do
		task.wait(STEP)
		stepDetails()
	end
end

return GraphicsController
