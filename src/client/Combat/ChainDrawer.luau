--!strict
-- A length of iron chain, drawn link by link along a curve, with a hook on
-- its far end: the Castellan's Chain Hook and Chain Whirl. Only for show, on
-- this client.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local HookShape = require(ReplicatedStorage.Shared.Combat.HookShape)
local Fx = require(script.Parent.Fx)

local LINK_LENGTH = 1.6
local LINK_WIDTH = 0.8
local LINK_THICK = 0.26
local LINK_SPACING = 1.15 -- links go through each other a little
local COLORS: { [string]: Color3 } = {
	Iron = Color3.fromRGB(100, 96, 94),
	Edge = Color3.fromRGB(140, 134, 128),
	Rust = Color3.fromRGB(130, 78, 50),
}
-- Links not in use wait far below everything.
local AWAY = CFrame.new(0, -400, 0)

-- The hook he carries, at his size, and its shank.
local HOOK: { { size: Vector3, cframe: CFrame, wedge: boolean, color: Color3 } } = {
	{
		size = Vector3.new(0.24, 0.24, HookShape.SHANK) * HookShape.SIZE,
		cframe = CFrame.new(0, 0, -HookShape.SHANK / 2 * HookShape.SIZE),
		wedge = false,
		color = COLORS.Iron,
	},
}
for _, piece in HookShape.PIECES do
	table.insert(HOOK, {
		size = piece.size * HookShape.SIZE,
		cframe = piece.cframe.Rotation + piece.cframe.Position * HookShape.SIZE,
		wedge = piece.wedge,
		color = COLORS[piece.look],
	})
end

-- A link lying flat, along Z: two sides and two ends.
local LINK: { { size: Vector3, offset: CFrame } } = {}
for _, side in { -1, 1 } do
	table.insert(LINK, {
		size = Vector3.new(LINK_THICK, LINK_THICK, LINK_LENGTH),
		offset = CFrame.new(side * (LINK_WIDTH - LINK_THICK) / 2, 0, 0),
	})
	table.insert(LINK, {
		size = Vector3.new(LINK_WIDTH, LINK_THICK, LINK_THICK),
		offset = CFrame.new(0, 0, side * (LINK_LENGTH - LINK_THICK) / 2),
	})
end

export type Chain = {
	-- Lays the chain along `curve` (0 at his hand, 1 at the hook), which is
	-- about `length` studs long.
	lay: (curve: (share: number) -> Vector3, length: number) -> (),
	destroy: () -> (),
}

local ChainDrawer = {}

local function newPart(class: "Part" | "WedgePart", size: Vector3, color: Color3): Part
	-- (A WedgePart has everything used here.)
	local part = Instance.new(class) :: Part
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CFrame = AWAY
	return part
end

local function lookAlong(at: Vector3, along: Vector3): CFrame
	if along.Magnitude < 1e-3 then
		return CFrame.new(at)
	end
	return CFrame.lookAlong(at, along)
end

-- A chain long enough for `longest` studs.
function ChainDrawer.new(longest: number): Chain
	local folder = Instance.new("Folder")
	folder.Name = "Chain"
	-- Every link's pieces in a row, then the hook's.
	local parts: { BasePart } = {}
	local links = math.ceil(longest / LINK_SPACING) + 1
	for index = 1, links do
		-- Here and there one has rusted.
		local color = if index % 7 == 3 then COLORS.Rust else COLORS.Iron
		for _, piece in LINK do
			local part = newPart("Part", piece.size, color)
			part.Name = `Link{index}`
			part.Parent = folder
			table.insert(parts, part)
		end
	end
	for _, piece in HOOK do
		local part = newPart(if piece.wedge then "WedgePart" else "Part", piece.size, piece.color)
		part.Name = "Hook"
		part.Parent = folder
		table.insert(parts, part)
	end
	folder.Parent = Fx.folder()

	return {
		lay = function(curve, length)
			local used = math.clamp(math.floor(length / LINK_SPACING), 0, links)
			local frames: { CFrame } = table.create(#parts, AWAY)
			for index = 1, used do
				local share = (index - 0.5) / used
				local from = curve(math.max(share - 0.5 / used, 0))
				local to = curve(math.min(share + 0.5 / used, 1))
				-- Every other link is turned on its side.
				local link = lookAlong((from + to) / 2, to - from)
					* CFrame.Angles(0, 0, if index % 2 == 0 then math.pi / 2 else 0)
				for number, piece in LINK do
					frames[(index - 1) * #LINK + number] = link * piece.offset
				end
			end
			local tip = curve(1)
			local frame = lookAlong(tip, tip - curve(0.96))
			for index, piece in HOOK do
				frames[links * #LINK + index] = frame * piece.cframe
			end
			Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		end,
		destroy = function()
			folder:Destroy()
		end,
	}
end

return ChainDrawer
