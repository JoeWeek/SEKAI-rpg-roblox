--!strict
-- LevelTagController: draws "Lv 57" and the character's name above every
-- player, in place of Roblox's default name. The tag's color and style come
-- from the player's character level (Shared/Progression/LevelTags): plain
-- white below 50, then a new color every 10 levels. Display only: levels
-- come from each player's CharLevel attribute, set by the server.
--
-- Each client draws its own tags (BillboardGuis in its PlayerGui), so the
-- animated tiers cost nothing on the server or the network.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local LevelTags = require(ReplicatedStorage.Shared.Progression.LevelTags)
local HudEvents = require(script.Parent.Parent.UI.HudEvents)

type Tag = {
	gui: BillboardGui,
	level: TextLabel,
	name: TextLabel,
	gradient: UIGradient,
	animated: boolean,
	speed: number, -- sweeps per second
}

local OUTLINE = Color3.fromRGB(10, 17, 20)
local WHITE = Color3.new(1, 1, 1)
local FONT_BOLD = Font.fromEnum(Enum.Font.GothamBold)
local FONT = Font.fromEnum(Enum.Font.GothamMedium)

local localPlayer = Players.LocalPlayer

local LevelTagController = {}

local tags: { [Player]: Tag } = {}
local characterConnections: { [Player]: { RBXScriptConnection } } = {}
local playerConnections: { [Player]: { RBXScriptConnection } } = {}

local function levelOf(player: Player): number?
	local value = player:GetAttribute("CharLevel")
	return if typeof(value) == "number" then value else nil
end

-- The character's name, or their Roblox one until it's there.
local function nameOf(player: Player): string
	local value = player:GetAttribute("CharacterName")
	return if typeof(value) == "string" then value else player.DisplayName
end

local function sequence(colors: { Color3 }): ColorSequence
	if #colors < 2 then
		return ColorSequence.new(colors[1] or WHITE)
	end
	local points = {}
	for index, color in colors do
		table.insert(points, ColorSequenceKeypoint.new((index - 1) / (#colors - 1), color))
	end
	return ColorSequence.new(points)
end

local function applyLevel(player: Player, tag: Tag)
	local level = levelOf(player)
	-- (Nobody's name floats through the main menu's view, nor yours behind a
	-- banner.)
	tag.gui.Enabled = level ~= nil
		and localPlayer:GetAttribute("InMenu") ~= true
		and not (player == localPlayer and HudEvents.showingBanner)
	if level == nil then
		return
	end
	local tier = LevelTags.forLevel(level)
	tag.level.Text = if tier.style == "Celestial" then `★ Lv {level}` else `Lv {level}`

	if tier.style == "Solid" then
		tag.level.TextColor3 = tier.colors[1]
		tag.gradient.Enabled = false
		tag.animated = false
		return
	end
	-- White text tinted by the gradient. Animated tiers loop a, b, a so
	-- the sweep wraps around without a jump.
	local colors = tier.colors
	if tier.style == "Animated" then
		colors = { colors[1], colors[2], colors[1] }
	end
	tag.level.TextColor3 = WHITE
	tag.gradient.Color = sequence(colors)
	tag.gradient.Offset = Vector2.zero
	tag.gradient.Enabled = true
	tag.animated = tier.style ~= "Gradient"
	tag.speed = if tier.style == "Animated" then 0.5 else 0.35
end

local function textLabel(parent: Instance, size: number, font: Font, stroke: number): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.TextSize = size
	label.FontFace = font
	label.TextColor3 = WHITE
	label.Parent = parent
	local outline = Instance.new("UIStroke")
	outline.Color = OUTLINE
	outline.Thickness = stroke
	outline.Parent = label
	return label
end

local function removeTag(player: Player)
	local tag = tags[player]
	if tag then
		tag.gui:Destroy()
		tags[player] = nil
	end
	local connections = characterConnections[player]
	if connections then
		for _, connection in connections do
			connection:Disconnect()
		end
		characterConnections[player] = nil
	end
end

local function attach(player: Player, model: Model)
	local humanoid = model:WaitForChild("Humanoid", 10)
	local head = model:WaitForChild("Head", 10)
	if player.Character ~= model or player.Parent ~= Players then
		return
	end
	if humanoid and humanoid:IsA("Humanoid") then
		-- Hide Roblox's own name (this client only); the tag replaces it.
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	if head == nil or not head:IsA("BasePart") then
		return
	end
	removeTag(player)

	local gui = Instance.new("BillboardGui")
	gui.Name = `LevelTag_{player.UserId}`
	gui.Adornee = head
	gui.Size = UDim2.fromOffset(220, 46)
	gui.StudsOffset = Vector3.new(0, 2.7, 0)
	gui.MaxDistance = 90
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false

	local level = textLabel(gui, 22, FONT_BOLD, 2)
	level.Name = "Level"
	level.Size = UDim2.new(1, 0, 0, 26)
	local gradient = Instance.new("UIGradient")
	gradient.Enabled = false
	gradient.Parent = level

	local name = textLabel(gui, 15, FONT, 1.5)
	name.Name = "PlayerName"
	name.Position = UDim2.fromOffset(0, 26)
	name.Size = UDim2.new(1, 0, 0, 18)
	name.Text = nameOf(player)

	local tag: Tag = {
		gui = gui,
		level = level,
		name = name,
		gradient = gradient,
		animated = false,
		speed = 0,
	}
	tags[player] = tag
	applyLevel(player, tag)
	gui.Parent = localPlayer:WaitForChild("PlayerGui")

	characterConnections[player] = {
		-- Avatars can swap their head after spawning; follow the new one.
		model.ChildAdded:Connect(function(child)
			if child.Name == "Head" and child:IsA("BasePart") then
				gui.Adornee = child
			end
		end),
	}
end

local function onPlayerAdded(player: Player)
	playerConnections[player] = {
		player.CharacterAdded:Connect(function(model)
			attach(player, model)
		end),
		player.CharacterRemoving:Connect(function()
			removeTag(player)
		end),
		player:GetAttributeChangedSignal("CharLevel"):Connect(function()
			local tag = tags[player]
			if tag then
				applyLevel(player, tag)
			end
		end),
		player:GetAttributeChangedSignal("CharacterName"):Connect(function()
			local tag = tags[player]
			if tag then
				tag.name.Text = nameOf(player)
			end
		end),
	}
	if player.Character then
		task.spawn(attach, player, player.Character)
	end
end

local function onPlayerRemoving(player: Player)
	removeTag(player)
	local connections = playerConnections[player]
	if connections then
		for _, connection in connections do
			connection:Disconnect()
		end
		playerConnections[player] = nil
	end
end

function LevelTagController.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end

	localPlayer:GetAttributeChangedSignal("InMenu"):Connect(function()
		for player, tag in tags do
			applyLevel(player, tag)
		end
	end)

	HudEvents.bannerChanged:connect(function()
		local mine = tags[localPlayer]
		if mine then
			applyLevel(localPlayer, mine)
		end
	end)

	RunService.RenderStepped:Connect(function()
		local now = os.clock()
		for _, tag in tags do
			if tag.animated then
				tag.gradient.Offset = Vector2.new((now * tag.speed) % 2 - 1, 0)
			end
		end
	end)
end

return LevelTagController
