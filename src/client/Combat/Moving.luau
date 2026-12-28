--!strict
-- Models that this client moves itself, whole: anchored parts, put where a
-- new pivot has them. The server built them and never moves them, so
-- everyone's copy can follow the server's clock smoothly.

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

export type Moving = {
	model: Model,
	home: CFrame, -- its pivot as the server built it
	parts: { BasePart },
	offsets: { CFrame }, -- of each part from `home`
}

local Moving = {}

-- Kept once seen, because a model that streams out and back in is the same
-- one, wherever this client left its parts.
local seen: { [Model]: Moving } = setmetatable({}, { __mode = "k" }) :: any

function Moving.of(model: Model): Moving
	local known = seen[model]
	if known then
		return known
	end
	local home = model:GetPivot()
	local new: Moving = { model = model, home = home, parts = {}, offsets = {} }
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			table.insert(new.parts, part)
			table.insert(new.offsets, home:ToObjectSpace(part.CFrame))
		end
	end
	seen[model] = new
	return new
end

function Moving.to(moving: Moving, pivot: CFrame)
	local frames = table.create(#moving.parts)
	for index, offset in moving.offsets do
		frames[index] = pivot * offset
	end
	Workspace:BulkMoveTo(moving.parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

-- Calls `add` for every model in the world tagged `tag`, now and later, and
-- `remove` when it goes.
function Moving.track(tag: string, add: (Model) -> (), remove: (Model) -> ())
	local function came(instance: Instance)
		if not instance:IsA("Model") then
			return
		end
		task.defer(function() -- once all of its parts are here
			if instance:IsDescendantOf(Workspace) then
				add(instance)
			end
		end)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(came)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(function(instance)
		remove(instance :: Model)
	end)
	for _, instance in CollectionService:GetTagged(tag) do
		came(instance)
	end
end

return Moving
