--!strict
-- The red shapes a boss's attacks show on the floor before they land: a
-- wedge, a circle, a line or a ring. The outline is there from the start and
-- the inside fills up until the moment it lands, so you can read both where
-- and when. Drawn with handle adornments: flat, never in shadow, and nothing
-- for anyone to bump into.
--
-- Times are Workspace:GetServerTimeNow() times (see Shared/Combat/Castellan).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Castellan = require(ReplicatedStorage.Shared.Combat.Castellan)
local Fx = require(script.Parent.Fx)

local BASE_COLOR = Color3.fromRGB(190, 24, 26)
local FILL_COLOR = Color3.fromRGB(255, 58, 40)
local EDGE_COLOR = Color3.fromRGB(255, 92, 70)
local FLASH_COLOR = Color3.fromRGB(255, 224, 206)
local BASE_TRANSPARENCY = 0.74
local FILL_TRANSPARENCY = 0.58
local EDGE_TRANSPARENCY = 0.1
local EDGE_WIDTH = 0.45
local LINGER_TRANSPARENCY = 0.86 -- the base while it `lasts`
local LIFT = 0.12 -- studs above the floor
local THICKNESS = 0.06
local APPEAR = 0.12 -- seconds to fade in
local FLASH = 0.18 -- seconds the landing flash takes to fade

type Shown = {
	warning: Castellan.Warning,
	holder: Part,
	base: { HandleAdornment },
	edges: { HandleAdornment },
	-- Sets how full the shape is, 0 to 1.
	fill: (share: number) -> (),
	fills: { HandleAdornment },
	landed: boolean,
}

local Telegraph = {}

local shown: { Shown } = {}

-- A frame on the floor whose Z points up and X along `x`. A cylinder
-- adornment with an Angle starts at X and goes round towards Y.
local function floorFrame(at: Vector3, x: Vector3): CFrame
	local up = Vector3.yAxis
	return CFrame.fromMatrix(at + up * LIFT, x, up:Cross(x), up)
end

local function sector(
	holder: Part,
	inner: number,
	outer: number,
	degrees: number,
	color: Color3,
	layer: number
): CylinderHandleAdornment
	local adornment = Instance.new("CylinderHandleAdornment")
	adornment.Adornee = holder
	adornment.InnerRadius = inner
	adornment.Radius = outer
	adornment.Angle = degrees
	adornment.Height = THICKNESS
	adornment.Color3 = color
	adornment.CFrame = CFrame.new(0, 0, layer * THICKNESS)
	adornment.Parent = holder
	return adornment
end

local function box(
	holder: Part,
	size: Vector3,
	middle: Vector3,
	color: Color3,
	layer: number,
	turn: number?
): BoxHandleAdornment
	local adornment = Instance.new("BoxHandleAdornment")
	adornment.Adornee = holder
	adornment.Size = size
	adornment.Color3 = color
	adornment.CFrame = CFrame.new(middle + Vector3.new(0, 0, layer * THICKNESS))
		* CFrame.Angles(0, 0, turn or 0)
	adornment.Parent = holder
	return adornment
end

local function build(warning: Castellan.Warning): Shown
	local holder = Instance.new("Part")
	holder.Name = "Telegraph"
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.one * 0.2

	local reach = warning.reach
	local base: { HandleAdornment } = {}
	local edges: { HandleAdornment } = {}
	local fills: { HandleAdornment } = {}
	local fill: (share: number) -> ()

	if warning.shape == "Line" then
		local half = warning.halfWidth or 1
		holder.CFrame = floorFrame(warning.at, warning.facing)
		table.insert(
			base,
			box(
				holder,
				Vector3.new(reach, half * 2, THICKNESS),
				Vector3.new(reach / 2, 0, 0),
				BASE_COLOR,
				0
			)
		)
		for _, side in { -1, 1 } do
			table.insert(
				edges,
				box(
					holder,
					Vector3.new(reach, EDGE_WIDTH, THICKNESS),
					Vector3.new(reach / 2, side * half, 0),
					EDGE_COLOR,
					2
				)
			)
		end
		table.insert(
			edges,
			box(
				holder,
				Vector3.new(EDGE_WIDTH, half * 2 + EDGE_WIDTH, THICKNESS),
				Vector3.new(reach, 0, 0),
				EDGE_COLOR,
				2
			)
		)
		local inside =
			box(holder, Vector3.new(0.05, half * 2, THICKNESS), Vector3.zero, FILL_COLOR, 1)
		table.insert(fills, inside)
		fill = function(share)
			local length = math.max(reach * share, 0.05)
			inside.Size = Vector3.new(length, half * 2, THICKNESS)
			inside.CFrame = CFrame.new(length / 2, 0, THICKNESS)
		end
	else
		local half = if warning.shape == "Arc" then warning.halfAngle or 45 else 180
		local degrees = half * 2
		local inner = warning.inner or 0
		-- A wedge starts at its right-hand side and goes round to the left.
		local start = if warning.shape == "Arc"
			then CFrame.Angles(0, -math.rad(half), 0) * warning.facing
			else warning.facing
		holder.CFrame = floorFrame(warning.at, start)
		table.insert(base, sector(holder, inner, reach, degrees, BASE_COLOR, 0))
		table.insert(edges, sector(holder, reach - EDGE_WIDTH, reach, degrees, EDGE_COLOR, 2))
		if inner > 0 then
			table.insert(edges, sector(holder, inner, inner + EDGE_WIDTH, degrees, EDGE_COLOR, 2))
		end
		if warning.shape == "Arc" then
			for _, angle in { 0, math.rad(degrees) } do
				local along = Vector3.new(math.cos(angle), math.sin(angle), 0)
				table.insert(
					edges,
					box(
						holder,
						Vector3.new(reach, EDGE_WIDTH, THICKNESS),
						along * reach / 2,
						EDGE_COLOR,
						2,
						angle
					)
				)
			end
		end
		local inside = sector(holder, inner, inner + 0.05, degrees, FILL_COLOR, 1)
		table.insert(fills, inside)
		fill = function(share)
			inside.Radius = inner + math.max((reach - inner) * share, 0.05)
		end
	end

	holder.Parent = Fx.folder()
	return {
		warning = warning,
		holder = holder,
		base = base,
		edges = edges,
		fill = fill,
		fills = fills,
		landed = false,
	}
end

local function setTransparency(adornments: { HandleAdornment }, transparency: number)
	for _, adornment in adornments do
		adornment.Transparency = transparency
	end
end

-- One frame of one shape. Returns false once it's gone.
local function update(entry: Shown, now: number): boolean
	local warning = entry.warning
	if now < warning.hits then
		local seen = math.clamp((now - warning.from) / APPEAR, 0, 1)
		local share =
			math.clamp((now - warning.from) / math.max(warning.hits - warning.from, 0.05), 0, 1)
		entry.fill(share)
		setTransparency(entry.base, 1 - (1 - BASE_TRANSPARENCY) * seen)
		setTransparency(entry.fills, 1 - (1 - FILL_TRANSPARENCY) * seen)
		-- The outline pulses faster and brighter as it's about to land.
		local pulse = 0.5 + 0.5 * math.sin((now - warning.from) * (10 + 22 * share * share))
		local dim = EDGE_TRANSPARENCY + 0.35 * (1 - share) * pulse
		setTransparency(entry.edges, 1 - (1 - dim) * seen)
		return true
	end

	-- Landed: a flash that fades.
	if not entry.landed then
		entry.landed = true
		entry.fill(1)
		for _, adornment in entry.fills do
			adornment.Color3 = FLASH_COLOR
		end
	end
	local fade = math.clamp((now - warning.hits) / FLASH, 0, 1)
	setTransparency(entry.fills, 0.25 + 0.75 * fade)
	local lasts = warning.lasts
	if lasts and now < lasts then
		setTransparency(entry.base, LINGER_TRANSPARENCY)
		setTransparency(entry.edges, 0.45)
		return true
	end
	setTransparency(entry.base, BASE_TRANSPARENCY + (1 - BASE_TRANSPARENCY) * fade)
	setTransparency(entry.edges, EDGE_TRANSPARENCY + (1 - EDGE_TRANSPARENCY) * fade)
	return fade < 1
end

-- Shows a warning until it lands (or `lasts` runs out).
function Telegraph.show(warning: Castellan.Warning)
	local now = Workspace:GetServerTimeNow()
	if now > (warning.lasts or warning.hits) then
		return
	end
	local entry = build(warning)
	update(entry, now)
	table.insert(shown, entry)
end

-- Takes every warning away at once (the fight stopped).
function Telegraph.clear()
	for _, entry in shown do
		entry.holder:Destroy()
	end
	table.clear(shown)
end

RunService.PreRender:Connect(function()
	if #shown == 0 then
		return
	end
	local now = Workspace:GetServerTimeNow()
	for index = #shown, 1, -1 do
		local entry = shown[index]
		if not update(entry, now) then
			entry.holder:Destroy()
			table.remove(shown, index)
		end
	end
end)

return Telegraph
