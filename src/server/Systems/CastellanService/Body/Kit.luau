--!strict
-- What the Castellan's body is put together with: plain blocks and wedges
-- welded to the bones of his skeleton. Everything is placed in one space, the
-- standing model's, measured from his root: x to his right, y up, z behind
-- him, in the Elite Ghost's size. The kit scales it up.

export type Look = {
	color: Color3,
	material: Enum.Material?,
	transparency: number?,
}

local function look(
	red: number,
	green: number,
	blue: number,
	material: Enum.Material?,
	transparency: number?
): Look
	return {
		color = Color3.fromRGB(red, green, blue),
		material = material,
		transparency = transparency,
	}
end

local Kit = {}

local Fabric = Enum.Material.Fabric
local Neon = Enum.Material.Neon

-- The Elite Ghost's colours. (The Metal materials read teal in the castle's
-- light, so all his iron is smooth plastic.)
Kit.LOOKS = {
	IronDark = look(80, 76, 78),
	Iron = look(112, 107, 105),
	IronLight = look(152, 146, 139), -- edges that catch the light
	Steel = look(182, 178, 172), -- a sharp edge
	Rust = look(130, 78, 50),
	Gold = look(200, 158, 74),
	GoldDark = look(148, 108, 48),
	Cloth = look(118, 30, 40, Fabric),
	ClothDark = look(80, 20, 30, Fabric), -- the inside of a fold
	Leather = look(64, 45, 34, Fabric),
	LeatherDark = look(42, 30, 24, Fabric),
	Bone = look(208, 198, 172),
	BoneDark = look(160, 146, 118),
	Hollow = look(18, 20, 24),
	Ghost = look(160, 224, 210, nil, 0.24),
	GhostThin = look(160, 224, 210, nil, 0.45),
	GhostFaint = look(160, 224, 210, nil, 0.64),
	Soul = look(120, 232, 200, Neon),
}

export type Builder = {
	-- A part of the skeleton, on a Motor6D at `jointAt`. The joints aren't
	-- turned, so a pose's pitch, yaw and roll are his own.
	bone: (
		name: string,
		jointName: string,
		parent: BasePart,
		jointAt: Vector3,
		size: Vector3,
		at: Vector3,
		style: Look
	) -> Part,
	-- Fixed to a bone. A wedge's slope faces its front (-Z) and it's full
	-- height at the back.
	block: (bone: BasePart, name: string, size: Vector3, cframe: CFrame, style: Look) -> Part,
	wedge: (bone: BasePart, name: string, size: Vector3, cframe: CFrame, style: Look) -> WedgePart,
	-- A round slab lying across `cframe`'s X.
	disc: (
		bone: BasePart,
		name: string,
		radius: number,
		thickness: number,
		cframe: CFrame,
		style: Look
	) -> Part,
	-- A bar between two points. `depth` is its size towards `facing`.
	bar: (
		bone: BasePart,
		name: string,
		from: Vector3,
		to: Vector3,
		width: number,
		depth: number,
		style: Look,
		facing: Vector3?
	) -> Part,
	-- A flat point between two points, `width` wide along `across` at `from`.
	spike: (
		bone: BasePart,
		name: string,
		from: Vector3,
		to: Vector3,
		width: number,
		thickness: number,
		style: Look,
		across: Vector3?
	) -> (),
	-- Half of one: a torn shard, straight on the side `across` points to.
	shard: (
		bone: BasePart,
		name: string,
		from: Vector3,
		to: Vector3,
		width: number,
		thickness: number,
		style: Look,
		across: Vector3?
	) -> WedgePart,
	-- Flat plates in an oval round `center`'s Y, the first one in front.
	-- `lean` tips their tops outward (degrees). `skip` leaves plates out.
	ring: (
		bone: BasePart,
		name: string,
		center: CFrame,
		radius: Vector2,
		height: number,
		thickness: number,
		count: number,
		style: Look,
		options: { lean: number?, skip: { [number]: boolean }? }?
	) -> (),
	rivet: (bone: BasePart, at: Vector3, size: number?, style: Look?) -> (),
	-- An attachment on a finished part.
	attach: (part: BasePart, name: string, at: Vector3) -> Attachment,
	-- Where he catches fire in the last phase, and how big a flame.
	kindle: (part: BasePart, at: Vector3, size: number) -> (),
}

-- (x, y, z), turned by pitch, yaw and roll in degrees.
function Kit.at(
	x: number,
	y: number,
	z: number,
	pitch: number?,
	yaw: number?,
	roll: number?
): CFrame
	return CFrame.new(x, y, z)
		* CFrame.fromEulerAnglesYXZ(math.rad(pitch or 0), math.rad(yaw or 0), math.rad(roll or 0))
end

-- Halfway between two points, Y along the way and Z as near `depth` as it goes.
local function between(from: Vector3, to: Vector3, depth: Vector3): CFrame
	local up = (to - from).Unit
	local back = depth - up * depth:Dot(up)
	if back.Magnitude < 1e-3 then
		back = up:Cross(Vector3.xAxis)
	end
	back = back.Unit
	return CFrame.fromMatrix((from + to) / 2, up:Cross(back), up, back)
end

function Kit.newPart(class: "Part" | "WedgePart", name: string, size: Vector3, style: Look): Part
	-- (A WedgePart has everything used here but Shape.)
	local part = Instance.new(class) :: Part
	part.Name = name
	part.Size = size
	part.Color = style.color
	part.Material = style.material or Enum.Material.SmoothPlastic
	part.Transparency = style.transparency or 0
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	-- He floats and you can dodge through him: nothing on him is solid, and
	-- swords look for his Hitbox.
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
	return part
end

-- Builds into `model`. `origin` is where his root stands.
function Kit.new(model: Model, origin: CFrame, scale: number): Builder
	local function place(cframe: CFrame): CFrame
		return origin * (cframe.Rotation + cframe.Position * scale)
	end

	local function fix(
		class: "Part" | "WedgePart",
		bone: BasePart,
		name: string,
		size: Vector3,
		cframe: CFrame,
		style: Look
	): Part
		local part = Kit.newPart(class, name, size * scale, style)
		part.CFrame = place(cframe)
		-- Trims and rivets are too small for their shadow to be missed.
		part.CastShadow = style.material ~= Neon
			and (style.transparency or 0) == 0
			and math.max(size.X, size.Y, size.Z) >= 0.5
		part.Parent = model
		local weld = Instance.new("Weld")
		weld.Part0 = bone
		weld.Part1 = part
		weld.C0 = bone.CFrame:ToObjectSpace(part.CFrame)
		weld.Parent = part
		return part
	end

	local builder = {} :: Builder

	function builder.bone(name, jointName, parent, jointAt, size, at, style)
		local part = Kit.newPart("Part", name, size * scale, style)
		part.CFrame = place(CFrame.new(at))
		part.Parent = model
		local joint = Instance.new("Motor6D")
		joint.Name = jointName
		joint.Part0 = parent
		joint.Part1 = part
		local jointFrame = place(CFrame.new(jointAt))
		joint.C0 = parent.CFrame:ToObjectSpace(jointFrame)
		joint.C1 = part.CFrame:ToObjectSpace(jointFrame)
		joint.Parent = parent
		return part
	end

	function builder.block(bone, name, size, cframe, style)
		return fix("Part", bone, name, size, cframe, style)
	end

	function builder.wedge(bone, name, size, cframe, style)
		return fix("WedgePart", bone, name, size, cframe, style) :: any
	end

	function builder.disc(bone, name, radius, thickness, cframe, style)
		local part =
			fix("Part", bone, name, Vector3.new(thickness, radius * 2, radius * 2), cframe, style)
		part.Shape = Enum.PartType.Cylinder
		return part
	end

	function builder.bar(bone, name, from, to, width, depth, style, facing)
		return fix(
			"Part",
			bone,
			name,
			Vector3.new(width, (to - from).Magnitude, depth),
			between(from, to, facing or Vector3.zAxis),
			style
		)
	end

	function builder.shard(bone, name, from, to, width, thickness, style, across)
		return fix(
			"WedgePart",
			bone,
			name,
			Vector3.new(thickness, (to - from).Magnitude, width),
			between(from, to, across or Vector3.xAxis),
			style
		) :: any
	end

	function builder.spike(bone, name, from, to, width, thickness, style, across)
		local frame = between(from, to, across or Vector3.xAxis)
		local size = Vector3.new(thickness, (to - from).Magnitude, width / 2)
		local half = CFrame.new(0, 0, -width / 4)
		fix("WedgePart", bone, name, size, frame * half, style)
		fix("WedgePart", bone, name, size, frame * CFrame.Angles(0, math.pi, 0) * half, style)
	end

	function builder.ring(bone, name, center, radius, height, thickness, count, style, options)
		local lean = if options then options.lean or 0 else 0
		local skip = if options then options.skip else nil
		local step = math.pi * 2 / count
		-- Wide enough to close the corners outside and at the tipped tops.
		local extra = math.tan(step / 2) * (thickness + height * math.sin(math.rad(math.abs(lean))))
		-- The corners stand further out than the middles of the plates.
		local corner = radius / math.cos(step / 2)
		local function cornerAt(index: number): Vector3
			local angle = (index - 1.5) * step
			return Vector3.new(math.sin(angle) * corner.X, 0, -math.cos(angle) * corner.Y)
		end
		for index = 1, count do
			if skip and skip[index] then
				continue
			end
			local from, to = cornerAt(index), cornerAt(index + 1)
			local along = to - from
			local out = -along:Cross(Vector3.yAxis).Unit
			if out:Dot(from + to) < 0 then
				out = -out
			end
			fix(
				"Part",
				bone,
				name,
				Vector3.new(along.Magnitude + extra, height, thickness),
				center
					* CFrame.fromMatrix(
						(from + to) / 2,
						out:Cross(Vector3.yAxis),
						Vector3.yAxis,
						-out
					)
					* CFrame.Angles(math.rad(-lean), 0, 0),
				style
			)
		end
	end

	function builder.rivet(bone, at, size, style)
		local part = fix(
			"Part",
			bone,
			"Rivet",
			Vector3.one * (size or 0.12),
			CFrame.new(at),
			style or Kit.LOOKS.IronLight
		)
		part.Shape = Enum.PartType.Ball
	end

	function builder.attach(part, name, at)
		local attachment = Instance.new("Attachment")
		attachment.Name = name
		attachment.CFrame = part.CFrame:ToObjectSpace(place(CFrame.new(at)))
		attachment.Parent = part
		return attachment
	end

	function builder.kindle(part, at, size)
		builder.attach(part, "Kindle", at):SetAttribute("Size", size)
	end

	return builder
end

return Kit
