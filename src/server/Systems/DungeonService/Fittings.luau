--!strict
-- Fittings: the dungeon's moving pieces, the portcullis gates and the
-- swinging blades. The server decides what they do; each client moves the
-- parts itself (Client/Controllers/DungeonController), so they're smooth.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Keep = require(ReplicatedStorage.Shared.Dungeon.Keep)
local Masonry = require(script.Parent.Parent.Parent.Lib.Masonry)

local LOOKS = Masonry.LOOKS

export type Gate = {
	model: Model,
	open: (now: boolean?) -> (), -- now: already up, no lifting
	isOpen: () -> boolean,
}

export type Blade = {
	model: Model,
	pivot: Vector3, -- what it hangs from
	period: number,
	offset: number,
}

local Fittings = {}

-- A portcullis standing on y = 0 of the mason's frame, closing an opening
-- `half` studs to each side and `height` tall.
function Fittings.gate(mason: Masonry.Mason, half: number, height: number): Gate
	local parts = mason.into("Gate")
	local model = parts.folder :: Model
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- clients move it whole
	local bars = math.floor(half * 2 / 2.3)
	local gap = half * 2 / bars
	for index = 0, bars do
		local x = -half + index * gap
		parts.box("Bar", LOOKS.IronThin, x - 0.28, x + 0.28, 1, height, -0.28, 0.28)
		-- Its point.
		parts.part(
			"Point",
			LOOKS.IronThin,
			Vector3.new(0.55, 0.55, 0.55),
			CFrame.new(x, 1, 0) * CFrame.Angles(0, 0, math.rad(45))
		)
	end
	local rails = math.floor(height / 3.4)
	for index = 0, rails do
		local y = 2.2 + index * (height - 3.2) / rails
		parts.box("Rail", LOOKS.Rust, -half - 0.2, half + 0.2, y - 0.3, y + 0.3, -0.42, 0.42).CanCollide =
			false
	end
	model:SetAttribute(Keep.ATTRIBUTES.LIFT, height - 2.5)
	CollectionService:AddTag(model, Keep.TAGS.GATE)

	-- What stops you: an unseen slab, so the bars can be moved by clients.
	local stop = mason.box("GateStop", LOOKS.Hidden, -half, half, 0, height, -0.6, 0.6)

	local opened = false
	return {
		model = model,
		open = function(now: boolean?)
			if opened then
				return
			end
			opened = true
			local since = Workspace:GetServerTimeNow()
			model:SetAttribute(Keep.ATTRIBUTES.OPENED_AT, if now then since - 60 else since)
			if now then
				stop.CanCollide = false
				stop.CanQuery = false
			else
				task.delay(Keep.GATE.PASS_AT, function()
					stop.CanCollide = false
					stop.CanQuery = false
				end)
			end
		end,
		isOpen = function()
			return opened
		end,
	}
end

-- A crescent blade on an iron shaft, hanging from `pivot` and swinging along
-- the mason's x.
function Fittings.blade(mason: Masonry.Mason, pivot: Vector3, period: number, offset: number): Blade
	local parts = mason.into("Blade")
	local model = parts.folder :: Model
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- clients move it whole
	local numbers = Keep.BLADE
	local radius = numbers.RADIUS
	local hang = CFrame.new(pivot)

	local hub = parts.part(
		"Hub",
		LOOKS.IronThin,
		Vector3.new(4.4, 3, 3),
		hang * CFrame.Angles(0, math.rad(90), 0)
	)
	hub.Shape = Enum.PartType.Cylinder
	parts.box(
		"Shaft",
		LOOKS.IronThin,
		pivot.X - 0.55,
		pivot.X + 0.55,
		pivot.Y - numbers.LENGTH + 2,
		pivot.Y,
		pivot.Z - 0.4,
		pivot.Z + 0.4
	)
	for index = 1, 3 do
		local y = pivot.Y - index * numbers.LENGTH * 0.24
		parts.box(
			"ShaftBand",
			LOOKS.Rust,
			pivot.X - 0.8,
			pivot.X + 0.8,
			y - 0.35,
			y + 0.35,
			pivot.Z - 0.62,
			pivot.Z + 0.62
		).CanCollide =
			false
	end
	-- The crescent: a fan of plates with a bright edge.
	local heart = hang * CFrame.new(0, -numbers.LENGTH + radius * 0.55, 0)
	local plates = 11
	local spread = math.rad(78)
	local edge: Masonry.Look = {
		color = Color3.fromRGB(176, 180, 188),
		material = Enum.Material.Metal,
		solid = false,
		shadow = false,
	}
	local rim = radius * 1.45
	local wide = 2 * rim * math.tan(spread / plates) + 0.12
	-- How deep the blade is: less towards its horns.
	local function depthAt(angle: number): number
		return radius * (1.05 - 0.62 * math.abs(angle / spread) ^ 1.6)
	end
	-- A point on its inner edge.
	local function innerAt(angle: number): Vector3
		local out = rim - depthAt(angle)
		return Vector3.new(math.sin(angle) * out, -math.cos(angle) * out, 0)
	end
	for index = 1, plates do
		local angle = -spread + (index - 0.5) * 2 * spread / plates
		local deep = depthAt(angle)
		local outer = math.min(deep, radius * 0.45)
		local out = heart * CFrame.Angles(0, 0, angle)
		parts.part(
			"Plate",
			LOOKS.IronThin,
			Vector3.new(wide, outer, 0.55),
			out * CFrame.new(0, -rim + outer / 2, 0)
		)
		if deep > outer + 0.1 then
			parts.part(
				"Plate",
				LOOKS.IronThin,
				Vector3.new(wide * (rim - outer) / rim, deep - outer + 0.1, 0.5),
				out * CFrame.new(0, -rim + (outer + deep) / 2, 0)
			)
		end
		parts.part("Edge", edge, Vector3.new(wide, 0.8, 0.26), out * CFrame.new(0, -rim - 0.3, 0))
		-- A thick spine along the inner edge.
		local step = spread / plates
		local from, to = innerAt(angle - step), innerAt(angle + step)
		local run = to - from
		parts.part(
			"Spine",
			LOOKS.Rust,
			Vector3.new(run.Magnitude + 0.35, 1, 0.9),
			heart * CFrame.new((from + to) / 2) * CFrame.Angles(0, 0, math.atan2(run.Y, run.X))
		)
	end
	parts.box(
		"Heart",
		LOOKS.IronThin,
		pivot.X - 1.6,
		pivot.X + 1.6,
		pivot.Y - numbers.LENGTH - 1.5,
		pivot.Y - numbers.LENGTH + 4,
		pivot.Z - 0.5,
		pivot.Z + 0.5
	)
	model.WorldPivot = mason.base * hang
	model:SetAttribute(Keep.ATTRIBUTES.PERIOD, period)
	model:SetAttribute(Keep.ATTRIBUTES.OFFSET, offset)
	CollectionService:AddTag(model, Keep.TAGS.BLADE)
	return {
		model = model,
		pivot = (mason.base * hang).Position,
		period = period,
		offset = offset,
	}
end

-- Every doorway in the dungeon has the same opening.
Fittings.DOOR = table.freeze({ half = 8, spring = 12, rise = 9 })
-- From the front of a doorway's wall to its back, where the next room starts.
Fittings.DOOR_DEPTH = 6.4

export type Side = { half: number, height: number } -- how wide and tall a room's end wall is

-- The wall between two rooms, with a gate in it: `near` is the end wall of
-- the room you leave, `far` the front wall of the one you enter. The gate
-- slides up between the two. It stands on y = 0 of the mason's frame, facing
-- +z (the room you leave).
function Fittings.doorway(mason: Masonry.Mason, near: Side, far: Side): Gate
	local depth = Fittings.DOOR_DEPTH
	for index, side in { near, far } do
		local front = if index == 1 then 0 else -depth + 2.5
		mason.archWall({
			name = "DoorWall",
			look = LOOKS.Wall,
			x0 = -side.half,
			x1 = side.half,
			y0 = 0,
			y1 = side.height,
			z0 = front - 2.5,
			z1 = front,
			arch = Fittings.DOOR,
			trim = LOOKS.Trim,
			ring = 2.4,
			proud = 0.7,
			stones = 6,
		})
	end
	mason.box("DoorFloor", LOOKS.Floor, -12, 12, -3, 0, -depth, 0)
	mason.box("DoorSill", LOOKS.Trim, -8, 8, -0.2, 0.14, -depth, 0)
	local door = Fittings.DOOR
	return Fittings.gate(
		mason.at(CFrame.new(0, 0, -depth / 2)),
		door.half + 0.4,
		door.spring + door.rise + 0.4
	)
end

-- A tall narrow window with the moon behind it, on a wall that faces +z.
-- `frame` is the middle of its sill.
function Fittings.window(mason: Masonry.Mason, frame: CFrame, half: number, tall: number)
	local rise = half * 1.9
	local at = mason.at(frame)
	at.box("WindowDark", LOOKS.Void, -half - 0.1, half + 0.1, 0, tall, 0, 0.12).CanCollide = false
	at.box(
		"WindowPane",
		LOOKS.Moonlit,
		-half * 0.86,
		half * 0.86,
		0.5,
		tall - rise * 0.55,
		0.12,
		0.24
	)
	at.box("WindowBar", LOOKS.IronThin, -0.16, 0.16, 0, tall - rise * 0.3, 0.2, 0.5)
	for index = 1, 3 do
		local y = index * (tall - rise) / 3.4
		at.box("WindowBar", LOOKS.IronThin, -half, half, y - 0.14, y + 0.14, 0.2, 0.46)
	end
	at.arch(
		"WindowArch",
		LOOKS.Trim,
		CFrame.new(0, 0, 0.3),
		{ half = half, spring = tall - rise, rise = rise },
		half * 0.5,
		1.4,
		3
	)
	for side = -1, 1, 2 do
		at.box("WindowJamb", LOOKS.Trim, side * half, side * half * 1.5, 0, tall - rise, -0.4, 1).CanCollide =
			false
	end
	at.box("WindowSill", LOOKS.Trim, -half * 1.8, half * 1.8, -0.8, 0, -0.4, 1.5).CanCollide = false
end

local SHAFT = "rbxasset://textures/particles/smoke_main.dds" -- as in the mine's

-- Moonlight coming down through a hole at `top`: a cold pool of light on the
-- floor `drop` studs under it, and faint shafts spread over `wide` studs.
function Fittings.moonlight(mason: Masonry.Mason, top: Vector3, drop: number, wide: number)
	local color = Color3.fromRGB(150, 176, 232)
	local function anchor(name: string, at: Vector3): Part
		local part = mason.part(name, LOOKS.Hidden, Vector3.one, CFrame.new(at))
		part.CanCollide = false
		part.CanQuery = false
		return part
	end
	local source = anchor("Moonlight", top)
	local ground = anchor("MoonlightGround", top - Vector3.new(0, drop, 0))
	local light = Instance.new("SpotLight")
	light.Name = "MoonLight"
	light.Face = Enum.NormalId.Bottom
	light.Angle = 90
	light.Range = 60
	light.Brightness = 2.8
	light.Color = color
	light.Shadows = true
	light.Parent = source

	for index = 0, 3 do
		local angle = index / 4 * math.pi * 2 + 0.5
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle)) * wide
		local from, to = Instance.new("Attachment"), Instance.new("Attachment")
		from.Position = out * 0.45
		to.Position = out + Vector3.new(wide * 0.3, 0, 0)
		from.Parent = source
		to.Parent = ground
		local shaft = Instance.new("Beam")
		shaft.Name = "MoonShaft"
		shaft.Attachment0 = from
		shaft.Attachment1 = to
		shaft.Texture = SHAFT
		shaft.Color = ColorSequence.new(color)
		shaft.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.72),
			NumberSequenceKeypoint.new(0.6, 0.84),
			NumberSequenceKeypoint.new(1, 1),
		})
		shaft.LightEmission = 1
		shaft.LightInfluence = 0
		shaft.FaceCamera = true
		shaft.Segments = 1
		shaft.Width0 = wide * 0.35
		shaft.Width1 = wide
		shaft.Parent = source
	end
end

-- A big iron shackle hanging open from `top` (the end of its chain).
function Fittings.shackle(mason: Masonry.Mason, top: Vector3, radius: number)
	local middle = CFrame.new(top - Vector3.new(0, radius, 0)) * CFrame.Angles(0, math.rad(35), 0)
	local pieces = 10
	for index = 1, pieces do
		-- Its two halves hang a little apart at the bottom.
		local angle = math.rad(-90 + 20 + (index - 1) * (320 / (pieces - 1)))
		mason.part(
			"Shackle",
			LOOKS.IronThin,
			Vector3.new(radius * 0.2, radius * 0.66, radius * 0.62),
			middle * CFrame.Angles(0, 0, angle) * CFrame.new(radius, 0, 0)
		)
	end
	for side = -1, 1, 2 do
		-- The lugs its bolt went through, and its hinges.
		mason.part(
			"ShackleLug",
			LOOKS.IronThin,
			Vector3.new(radius * 0.2, radius * 0.5, radius * 0.4),
			middle * CFrame.new(side * radius * 0.26, -radius * 1.2, 0)
		)
		mason.part(
			"ShackleHinge",
			LOOKS.Rust,
			Vector3.new(radius * 0.34, radius * 0.34, radius * 0.74),
			middle * CFrame.new(side * radius, 0, 0)
		).CanCollide =
			false
	end
end

return Fittings
