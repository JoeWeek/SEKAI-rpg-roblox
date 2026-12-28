--!strict
-- A length of iron chain, drawn link by link along a curve, with a hook on
-- its far end: the Castellan's Chain Hook and Chain Whirl. Only for show, on
-- this client.

local Workspace = game:GetService("Workspace")

local Fx = require(script.Parent.Fx)

local LINK_LENGTH = 1.5
local LINK_SPACING = 1.15 -- links overlap a little
local IRON = Color3.fromRGB(86, 82, 80)
local RUST = Color3.fromRGB(124, 76, 50)
-- Links not in use wait far below everything.
local AWAY = CFrame.new(0, -400, 0)

-- The hook, point forward (-Z): shank, bend and barb.
local HOOK: { { size: Vector3, cframe: CFrame, color: Color3 } } = {
	{ size = Vector3.new(0.5, 0.5, 2.4), cframe = CFrame.new(0, 0, -0.6), color = IRON },
	{ size = Vector3.new(0.5, 1.5, 0.5), cframe = CFrame.new(0, -0.6, -1.9), color = IRON },
	{
		size = Vector3.new(0.42, 0.42, 1.5),
		cframe = CFrame.new(0, -1.3, -1.35) * CFrame.Angles(math.rad(-16), 0, 0),
		color = RUST,
	},
}

export type Chain = {
	-- Lays the chain along `curve` (0 at his hand, 1 at the hook), which is
	-- about `length` studs long.
	lay: (curve: (share: number) -> Vector3, length: number) -> (),
	destroy: () -> (),
}

local ChainDrawer = {}

local function newPart(size: Vector3, color: Color3): Part
	local part = Instance.new("Part")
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
	local links: { BasePart } = {}
	for index = 1, math.ceil(longest / LINK_SPACING) + 1 do
		local link = newPart(Vector3.new(0.75, 0.24, LINK_LENGTH), IRON)
		link.Name = `Link{index}`
		link.Parent = folder
		table.insert(links, link)
	end
	local hook: { BasePart } = {}
	for _, piece in HOOK do
		local part = newPart(piece.size, piece.color)
		part.Name = "Hook"
		part.Parent = folder
		table.insert(hook, part)
	end
	folder.Parent = Fx.folder()

	local parts: { BasePart } = table.clone(links)
	for _, part in hook do
		table.insert(parts, part)
	end

	return {
		lay = function(curve, length)
			local used = math.clamp(math.floor(length / LINK_SPACING), 0, #links)
			local frames: { CFrame } = table.create(#parts, AWAY)
			for index = 1, used do
				local share = (index - 0.5) / used
				local from = curve(math.max(share - 0.5 / used, 0))
				local to = curve(math.min(share + 0.5 / used, 1))
				-- Every other link is turned on its side.
				frames[index] = lookAlong((from + to) / 2, to - from)
					* CFrame.Angles(0, 0, if index % 2 == 0 then math.pi / 2 else 0)
			end
			local tip = curve(1)
			local frame = lookAlong(tip, tip - curve(0.96))
			for index, piece in HOOK do
				frames[#links + index] = frame * piece.cframe
			end
			Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		end,
		destroy = function()
			folder:Destroy()
		end,
	}
end

return ChainDrawer
