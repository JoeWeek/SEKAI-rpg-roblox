--!strict
-- The iron hook on the Castellan's chain. The one that hangs from his fist
-- (server, CastellanService/Body) and the one that flies (Client/Combat/
-- ChainDrawer) are both built from this list.
--
-- It points forward (-Z) with its barb curling under (-Y). The chain is
-- fastened at the origin. Sizes are in the Elite Ghost's scale: times SIZE
-- gives studs.

export type Piece = {
	size: Vector3,
	cframe: CFrame,
	wedge: boolean, -- a WedgePart, else a block
	look: "Iron" | "Edge" | "Rust",
}

local HookShape = {}

HookShape.SIZE = 1.7
-- How far out the shank runs before the bend.
HookShape.SHANK = 1

local pieces: { Piece } = {}

-- Y from `from` to `to`, X across the hook.
local function along(from: Vector3, to: Vector3): CFrame
	local up = (to - from).Unit
	return CFrame.fromMatrix((from + to) / 2, Vector3.xAxis, up, -up:Cross(Vector3.xAxis))
end

local function bar(from: Vector3, to: Vector3, width: number, look: "Iron" | "Edge" | "Rust")
	table.insert(pieces, {
		size = Vector3.new(width, (to - from).Magnitude + width * 0.35, width),
		cframe = along(from, to),
		wedge = false,
		look = look,
	})
end

local function point(from: Vector3, to: Vector3, width: number, look: "Iron" | "Edge" | "Rust")
	local size = Vector3.new(width * 0.8, (to - from).Magnitude, width / 2)
	local half = CFrame.new(0, 0, -width / 4)
	for _, turn in { 0, math.pi } do
		table.insert(pieces, {
			size = size,
			cframe = along(from, to) * CFrame.Angles(0, turn, 0) * half,
			wedge = true,
			look = look,
		})
	end
end

local v = Vector3.new
local bend = {
	v(0, 0, -0.98),
	v(0, -0.1, -1.24),
	v(0, -0.36, -1.4),
	v(0, -0.66, -1.3),
	v(0, -0.8, -1.04),
}
for index = 1, #bend - 1 do
	bar(bend[index], bend[index + 1], 0.29 - index * 0.02, if index == 1 then "Rust" else "Iron")
end
point(bend[#bend] + v(0, 0.02, 0.02), v(0, -0.62, -0.5), 0.3, "Edge")
-- The spike that bites into stone.
point(v(0, -0.2, -1.36), v(0, -0.28, -1.86), 0.26, "Edge")
-- A shackle where the chain comes in.
bar(v(-0.16, 0, 0.16), v(-0.16, 0, -0.18), 0.1, "Rust")
bar(v(0.16, 0, 0.16), v(0.16, 0, -0.18), 0.1, "Rust")
bar(v(0, 0, -0.2), v(0, 0, -0.1), 0.36, "Rust")

HookShape.PIECES = pieces

return HookShape
