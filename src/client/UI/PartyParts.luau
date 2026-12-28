--!strict
-- PartyParts: small pieces the party window, the party panel and the
-- invitations share.

local Players = game:GetService("Players")

local Theme = require(script.Parent.Theme)
local Widgets = require(script.Parent.Widgets)

local make = Widgets.make

local PartyParts = {}

-- A player's face in a rounded square. Set its Image with PartyParts.head.
function PartyParts.face(parent: Instance, size: number): ImageLabel
	local face = make("ImageLabel", {
		Name = "Face",
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = Theme.SLOT,
		Parent = parent,
	})
	Widgets.corner(face, Theme.SLOT_RADIUS)
	Widgets.stroke(face, Theme.SILVER, 1, 0.5)
	return face
end

function PartyParts.head(userId: number): string
	return `rbxthumb://type=AvatarHeadShot&id={userId}&w=150&h=150`
end

function PartyParts.fullBody(userId: number): string
	return `rbxthumb://type=Avatar&id={userId}&w=352&h=352`
end

-- The leader's crown, `size` wide.
function PartyParts.crown(parent: Instance, size: number): Frame
	local holder = make("Frame", {
		Name = "Crown",
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	local line = Instance.new("Path2D")
	line.Color3 = Theme.TITLE
	line.Thickness = math.max(1.5, size / 11)
	line.Closed = true
	local points = {}
	for _, at in
		{
			Vector2.new(0.08, 0.28),
			Vector2.new(0.32, 0.52),
			Vector2.new(0.5, 0.16),
			Vector2.new(0.68, 0.52),
			Vector2.new(0.92, 0.28),
			Vector2.new(0.8, 0.82),
			Vector2.new(0.2, 0.82),
		}
	do
		table.insert(points, Path2DControlPoint.new(UDim2.fromScale(at.X, at.Y)))
	end
	line:SetControlPoints(points)
	line.Parent = holder
	return holder
end

-- A plus sign from two bars.
function PartyParts.plus(parent: Instance, size: number): Frame
	local holder = make("Frame", {
		Name = "Plus",
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	for _, bar in { UDim2.new(1, 0, 0, 2), UDim2.new(0, 2, 1, 0) } do
		make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = bar,
			BackgroundColor3 = Theme.SILVER,
			BackgroundTransparency = 0.45,
			BorderSizePixel = 0,
			Parent = holder,
		})
	end
	return holder
end

-- A thin line that runs out. `set` takes how much is left, 0 to 1.
function PartyParts.timeLine(parent: Instance): (Frame, (left: number) -> ())
	local track = make("Frame", {
		Name = "Time",
		Size = UDim2.new(1, 0, 0, 5),
		BackgroundColor3 = Theme.TRACK,
		Parent = parent,
	})
	Widgets.corner(track, 3)
	local fill = make("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.ACCENT,
		Parent = track,
	})
	Widgets.corner(fill, 3)
	return track,
		function(left: number)
			fill.Size = UDim2.fromScale(math.clamp(left, 0, 1), 1)
		end
end

-- Someone's level as it is now, or nil if they aren't in this server.
function PartyParts.levelOf(userId: number): number?
	local player = Players:GetPlayerByUserId(userId)
	local level = if player then player:GetAttribute("CharLevel") else nil
	return if typeof(level) == "number" then level else nil
end

-- 15274 -> "15,274"
function PartyParts.commas(value: number): string
	local text = tostring(math.floor(value + 0.5))
	while true do
		local longer, changed = text:gsub("^(%-?%d+)(%d%d%d)", "%1,%2")
		text = longer
		if changed == 0 then
			return text
		end
	end
end

return PartyParts
