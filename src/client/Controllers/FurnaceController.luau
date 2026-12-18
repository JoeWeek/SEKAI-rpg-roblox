--!strict
-- FurnaceController: the Furnace window, and the furnace's glow while
-- someone smelts.
--
-- The server opens the window (FurnaceEvent "open") when you use the
-- furnace by the mine. On the left, every bar the furnace can make, with
-- how many you could make from what's in your bag. On the right, the
-- chosen bar: what it needs, how many to make (- / + / Max) and Smelt.
-- While a batch runs, a bar fills for each bar being smelted and Stop ends
-- it. The batch carries on if you close the window, as long as you stay by
-- the furnace (the server decides everything, see SmeltingService).
--
-- Every furnace part with a "Smelting" attribute above 0 glows brighter
-- and throws sparks, for everyone.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)
local uiFolder = script.Parent.Parent:WaitForChild("UI")
for _, name in { "Theme", "Widgets", "HudEvents", "Popup", "ItemIcon", "Items" } do
	uiFolder:WaitForChild(name)
end
local ItemIcon = require(script.Parent.Parent.UI.ItemIcon)
local Items = require(script.Parent.Parent.UI.Items)
local Popup = require(script.Parent.Parent.UI.Popup)
local Theme = require(script.Parent.Parent.UI.Theme)
local Widgets = require(script.Parent.Parent.UI.Widgets)
script.Parent.Parent:WaitForChild("Audio"):WaitForChild("Sfx")
local Sfx = require(script.Parent.Parent.Audio.Sfx)

local make = Widgets.make

type Recipe = Config.SmeltRecipe

type Job = {
	bar: string,
	done: number,
	total: number,
	seconds: number,
	at: number, -- os.clock() when the current bar started
}

local WIDTH = 640
local HEIGHT = 440
local LIST_WIDTH = 236
local ROW_HEIGHT = 66

local FurnaceController = {}

local popup: Popup.Popup
local requestRemote: RemoteEvent
local furnace: BasePart? = nil
local selected: Recipe = Config.SMELTING[1]
local amount = 1
local job: Job? = nil

-- Filled in by build().
local rows: { [string]: { frame: Frame, stroke: UIStroke, can: TextLabel } } = {}
local detail: {
	icon: ViewportFrame,
	name: TextLabel,
	info: TextLabel,
	needs: Frame,
	amountLabel: TextLabel,
	smelt: TextButton,
	stop: TextButton,
	progress: Frame,
	fill: Frame,
	progressText: TextLabel,
}

local function itemName(id: string): string
	local def = ItemDefs.get(id)
	return if def then def.name else id
end

local function drawIcon(viewport: ViewportFrame, id: string)
	local def = ItemDefs.get(id)
	if def then
		ItemIcon.item(viewport, def)
	end
end

-- How many bars of `recipe` the bag has the ore and coal for.
local function canMake(recipe: Recipe): number
	local most = math.huge
	for _, input in recipe.inputs do
		most = math.min(most, math.floor(Items.count(input.item) / input.count))
	end
	return if most == math.huge then 0 else most
end

local function inputsText(recipe: Recipe): string
	local parts = {}
	for _, input in recipe.inputs do
		table.insert(parts, `{input.count} {itemName(input.item)}`)
	end
	return table.concat(parts, " · ")
end

local function iconFrame(parent: Instance, size: number): ViewportFrame
	local viewport = make("ViewportFrame", {
		Name = "Icon",
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = Theme.SLOT,
		Ambient = Color3.fromRGB(180, 170, 160),
		LightColor = Color3.fromRGB(255, 240, 220),
		LightDirection = Vector3.new(-1, -1, -1),
		Parent = parent,
	})
	Widgets.corner(viewport, Theme.SLOT_RADIUS)
	Widgets.stroke(viewport, Theme.SILVER, 1, 0.7)
	return viewport
end

-- Refresh -------------------------------------------------------------------

local function refresh()
	if popup == nil then
		return
	end
	for _, recipe in Config.SMELTING do
		local row = rows[recipe.bar]
		if row then
			local n = canMake(recipe)
			row.can.Text = if n > 0 then `Can make {n}` else "Missing ore"
			row.can.TextColor3 = if n > 0 then Theme.GOOD else Theme.DIM
			local chosen = recipe == selected
			row.stroke.Color = if chosen then Theme.ACCENT else Theme.ROW_EDGE
			row.stroke.Thickness = if chosen then 2 else 1
		end
	end

	local most = math.max(1, math.min(canMake(selected), Config.FURNACE.MAX_BATCH))
	amount = math.clamp(amount, 1, most)
	detail.name.Text = itemName(selected.bar):upper()
	detail.info.Text = `{selected.seconds} s each · +{selected.xp} Artisanry XP each`
	detail.amountLabel.Text = tostring(amount)

	for _, child in detail.needs:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	for index, input in selected.inputs do
		local line = make("Frame", {
			Name = input.item,
			Size = UDim2.new(1, 0, 0, 40),
			BackgroundColor3 = Theme.ROW,
			LayoutOrder = index,
			Parent = detail.needs,
		})
		Widgets.corner(line, 4)
		Widgets.stroke(line, Theme.ROW_EDGE, 1, 0)
		local icon = iconFrame(line, 32)
		icon.Position = UDim2.fromOffset(4, 4)
		drawIcon(icon, input.item)
		local label = Widgets.label(line, itemName(input.item), 15, Theme.TEXT)
		label.Position = UDim2.fromOffset(46, 10)
		label.Size = UDim2.new(1, -140, 0, 20)
		local have = Items.count(input.item)
		local need = input.count * amount
		local count = Widgets.label(
			line,
			`{have} / {need}`,
			15,
			if have >= need then Theme.GOOD else Theme.BAD,
			Theme.FONT_BOLD
		)
		count.AnchorPoint = Vector2.new(1, 0)
		count.Position = UDim2.new(1, -12, 0, 10)
		count.Size = UDim2.fromOffset(90, 20)
		count.TextXAlignment = Enum.TextXAlignment.Right
	end

	local running = job ~= nil
	detail.smelt.Visible = not running
	detail.stop.Visible = running
	detail.progress.Visible = running
	local ready = canMake(selected) > 0
	detail.smelt.BackgroundColor3 = if ready then Theme.ACCENT else Theme.ROW
	detail.smelt.TextColor3 = if ready then Theme.TITLE else Theme.DIM
end

local function choose(recipe: Recipe)
	if selected ~= recipe then
		selected = recipe
		amount = 1
		drawIcon(detail.icon, recipe.bar)
	end
	refresh()
end

-- Building ------------------------------------------------------------------

local function buildRow(list: ScrollingFrame, recipe: Recipe, order: number)
	local frame = make("TextButton", {
		Name = recipe.bar,
		Size = UDim2.new(1, -6, 0, ROW_HEIGHT),
		BackgroundColor3 = Theme.ROW,
		AutoButtonColor = false,
		Text = "",
		LayoutOrder = order,
		Parent = list,
	})
	Widgets.corner(frame, 4)
	local stroke = Widgets.stroke(frame, Theme.ROW_EDGE, 1, 0)
	local icon = iconFrame(frame, 50)
	icon.Position = UDim2.fromOffset(8, 8)
	drawIcon(icon, recipe.bar)
	local name = Widgets.label(frame, itemName(recipe.bar), 15, Theme.TITLE, Theme.FONT_TITLE)
	name.Position = UDim2.fromOffset(68, 8)
	name.Size = UDim2.new(1, -74, 0, 18)
	local sub = Widgets.label(frame, inputsText(recipe), 12, Theme.MUTED)
	sub.Position = UDim2.fromOffset(68, 27)
	sub.Size = UDim2.new(1, -74, 0, 15)
	sub.TextTruncate = Enum.TextTruncate.AtEnd
	local can = Widgets.label(frame, "", 12, Theme.GOOD, Theme.FONT_BOLD)
	can.Position = UDim2.fromOffset(68, 44)
	can.Size = UDim2.new(1, -74, 0, 15)
	frame.Activated:Connect(function()
		choose(recipe)
	end)
	rows[recipe.bar] = { frame = frame :: any, stroke = stroke, can = can }
end

local function build()
	popup = Popup.new("Furnace", Vector2.new(WIDTH, HEIGHT), "Furnace")
	popup.reach = Config.FURNACE.REACH
	local body = popup.body

	-- Left: what the furnace can make.
	local list = make("ScrollingFrame", {
		Name = "Recipes",
		Position = UDim2.fromOffset(16, 16),
		Size = UDim2.new(0, LIST_WIDTH, 1, -32),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Theme.SILVER,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = body,
	})
	Widgets.list(list, Enum.FillDirection.Vertical, 8)
	for index, recipe in Config.SMELTING do
		buildRow(list, recipe, index)
	end

	make("Frame", {
		Name = "Divider",
		Position = UDim2.fromOffset(LIST_WIDTH + 28, 16),
		Size = UDim2.new(0, 1, 1, -32),
		BackgroundColor3 = Theme.SILVER,
		BackgroundTransparency = 0.8,
		BorderSizePixel = 0,
		Parent = body,
	})

	-- Right: the chosen bar.
	local right = make("Frame", {
		Name = "Detail",
		Position = UDim2.fromOffset(LIST_WIDTH + 44, 16),
		Size = UDim2.new(1, -(LIST_WIDTH + 60), 1, -32),
		BackgroundTransparency = 1,
		Parent = body,
	})
	local icon = iconFrame(right, 76)
	local name = Widgets.label(right, "", 20, Theme.TITLE, Theme.FONT_TITLE)
	name.Position = UDim2.fromOffset(90, 12)
	name.Size = UDim2.new(1, -90, 0, 24)
	local info = Widgets.label(right, "", 13, Theme.MUTED)
	info.Position = UDim2.fromOffset(90, 42)
	info.Size = UDim2.new(1, -90, 0, 16)

	local needsTitle = Widgets.titleRule(right, "Needs")
	needsTitle.Position = UDim2.fromOffset(0, 90)
	local needs = make("Frame", {
		Name = "Needs",
		Position = UDim2.fromOffset(0, 120),
		Size = UDim2.new(1, 0, 0, 90),
		BackgroundTransparency = 1,
		Parent = right,
	})
	Widgets.list(needs, Enum.FillDirection.Vertical, 6)

	-- How many: [-] n [+] [Max]
	local amountRow = make("Frame", {
		Name = "Amount",
		Position = UDim2.fromOffset(0, 222),
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundTransparency = 1,
		Parent = right,
	})
	Widgets.list(amountRow, Enum.FillDirection.Horizontal, 8, nil, Enum.VerticalAlignment.Center)
	local howMany = Widgets.label(amountRow, "HOW MANY", 13, Theme.MUTED, Theme.FONT_BOLD)
	howMany.Size = UDim2.fromOffset(84, 20)
	howMany.LayoutOrder = 1
	local minus = Popup.button(amountRow, "-")
	minus.Size = UDim2.fromOffset(36, 36)
	minus.LayoutOrder = 2
	local amountLabel = make("TextLabel", {
		Name = "Count",
		Size = UDim2.fromOffset(52, 36),
		BackgroundColor3 = Theme.TRACK,
		Text = "1",
		TextSize = 18,
		FontFace = Theme.FONT_HEAVY,
		TextColor3 = Theme.TEXT,
		LayoutOrder = 3,
		Parent = amountRow,
	})
	Widgets.corner(amountLabel, 4)
	Widgets.stroke(amountLabel, Theme.SILVER, 1, 0.6)
	local plus = Popup.button(amountRow, "+")
	plus.Size = UDim2.fromOffset(36, 36)
	plus.LayoutOrder = 4
	local max = Popup.button(amountRow, "Max")
	max.Size = UDim2.fromOffset(64, 36)
	max.LayoutOrder = 5
	minus.Activated:Connect(function()
		amount -= 1
		refresh()
	end)
	plus.Activated:Connect(function()
		amount += 1
		refresh()
	end)
	max.Activated:Connect(function()
		amount = Config.FURNACE.MAX_BATCH
		refresh()
	end)

	local smelt = Popup.button(right, "Smelt", true)
	smelt.AnchorPoint = Vector2.new(0, 1)
	smelt.Position = UDim2.fromScale(0, 1)
	smelt.Size = UDim2.new(1, 0, 0, 46)
	smelt.Activated:Connect(function()
		local at = furnace
		if at and canMake(selected) > 0 then
			requestRemote:FireServer("smelt", at, selected.bar, amount)
		end
	end)

	local progress = make("Frame", {
		Name = "Progress",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, -110, 0, 46),
		BackgroundColor3 = Theme.TRACK,
		Visible = false,
		Parent = right,
	})
	Widgets.corner(progress, 5)
	Widgets.stroke(progress, Theme.SILVER, 1, 0.55)
	local fill = make("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Parent = progress,
	})
	Widgets.corner(fill, 5)
	Widgets.gradient(fill, Color3.fromHex("#e98a3a"), Color3.fromHex("#9c3b17"))
	local progressText = Widgets.label(progress, "", 15, Theme.TITLE, Theme.FONT_TITLE)
	progressText.Size = UDim2.fromScale(1, 1)
	progressText.TextXAlignment = Enum.TextXAlignment.Center
	progressText.ZIndex = 2

	local stop = Popup.button(right, "Stop")
	stop.AnchorPoint = Vector2.new(1, 1)
	stop.Position = UDim2.fromScale(1, 1)
	stop.Size = UDim2.fromOffset(100, 46)
	stop.Visible = false
	stop.Activated:Connect(function()
		requestRemote:FireServer("stop")
	end)

	detail = {
		icon = icon,
		name = name,
		info = info,
		needs = needs,
		amountLabel = amountLabel,
		smelt = smelt,
		stop = stop,
		progress = progress,
		fill = fill,
		progressText = progressText,
	}
	drawIcon(icon, selected.bar)
end

-- Furnace glow ----------------------------------------------------------------

type Glow = {
	light: PointLight?,
	baseBrightness: number,
	sparks: ParticleEmitter,
	fire: Sfx.Loop?, -- its crackle, while the camera is near
	smelting: boolean,
}

-- The fire's crackle: within FIRE_HEAR studs of the camera, louder while
-- smelting.
local FIRE_HEAR = 70
local FIRE_IDLE = 0.45

local glows: { [BasePart]: Glow } = {}

local function watchFurnace(part: BasePart)
	if glows[part] then
		return
	end
	local light = part:FindFirstChildOfClass("PointLight")
	local sparks = make("ParticleEmitter", {
		Name = "SmeltSparks",
		Enabled = false,
		Rate = 14,
		Lifetime = NumberRange.new(0.5, 1.1),
		Speed = NumberRange.new(4, 9),
		SpreadAngle = Vector2.new(25, 25),
		Acceleration = Vector3.new(0, -12, 0),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.18),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Color = ColorSequence.new(Color3.fromRGB(255, 200, 110), Color3.fromRGB(255, 90, 30)),
		LightEmission = 1,
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		EmissionDirection = Enum.NormalId.Front,
		Parent = part,
	})
	glows[part] = {
		light = light,
		baseBrightness = if light then light.Brightness else 1,
		sparks = sparks,
		fire = nil,
		smelting = ((part:GetAttribute("Smelting") or 0) :: number) > 0,
	}
end

local function updateGlows()
	local t = os.clock()
	local camera = Workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else nil
	for part, glow in glows do
		local smelting = (part:GetAttribute("Smelting") or 0) :: number > 0
		if smelting ~= glow.smelting then
			glow.smelting = smelting
			if smelting then
				Sfx.playAt("FireIgnite", part)
			end
			local fire = glow.fire
			if fire then
				fire.setVolume(if smelting then 1 else FIRE_IDLE, 0.8)
			end
		end
		local near = eye ~= nil and (part.Position - eye).Magnitude < FIRE_HEAR
		if near and glow.fire == nil then
			local fire = Sfx.loop("FurnaceFire", part, { volume = 0 })
			fire.setVolume(if smelting then 1 else FIRE_IDLE, 1)
			glow.fire = fire
		elseif not near and glow.fire then
			(glow.fire :: Sfx.Loop).stop(1)
			glow.fire = nil
		end
		glow.sparks.Enabled = smelting
		local light = glow.light
		if light then
			light.Brightness = if smelting
				then glow.baseBrightness * (1.8 + math.noise(t * 3, 0.5) * 0.8)
				else glow.baseBrightness
		end
	end
end

-- Events --------------------------------------------------------------------

local function setJob(info: unknown)
	if typeof(info) ~= "table" then
		job = nil
		return
	end
	local data = info :: { [string]: any }
	if typeof(data.bar) ~= "string" then
		job = nil
		return
	end
	job = {
		bar = data.bar,
		done = tonumber(data.done) or 0,
		total = tonumber(data.total) or 1,
		seconds = tonumber(data.seconds) or 1,
		at = os.clock(),
	}
end

local function onEvent(kind: string, ...: any)
	if kind == "open" then
		local part, info = ...
		if typeof(part) ~= "Instance" or not part:IsA("BasePart") then
			return
		end
		furnace = part
		setJob(info)
		if job then
			for _, recipe in Config.SMELTING do
				if recipe.bar == (job :: Job).bar then
					selected = recipe
					drawIcon(detail.icon, recipe.bar)
				end
			end
		end
		popup.open(part)
		refresh()
	elseif kind == "progress" then
		local before = if job then (job :: Job).done else nil
		setJob(...)
		-- A bar done: it clinks out of the furnace.
		if before and job and (job :: Job).done > before and furnace then
			Sfx.playAt("SmeltDone", furnace :: BasePart)
		end
		refresh()
	elseif kind == "stopped" then
		job = nil
		refresh()
	end
end

function FurnaceController.start()
	Items.start()
	build()
	requestRemote = Remotes.get("FurnaceRequest")
	Remotes.get("FurnaceEvent").OnClientEvent:Connect(onEvent)
	Items.changed:connect(function()
		if popup.isOpen() then
			refresh()
		end
	end)

	local buildings = Workspace:WaitForChild("Buildings", 10)
	local smelter = if buildings then buildings:FindFirstChild("Smelter") else nil
	local mouth = if smelter then smelter:FindFirstChild("FurnaceMouth", true) else nil
	if mouth and mouth:IsA("BasePart") then
		watchFurnace(mouth)
	end
	for _, tagged in CollectionService:GetTagged("Furnace") do
		if tagged:IsA("BasePart") then
			watchFurnace(tagged)
		end
	end

	RunService.RenderStepped:Connect(function()
		updateGlows()
		local current = job
		if current and popup.isOpen() then
			local part = math.clamp((os.clock() - current.at) / current.seconds, 0, 1)
			local share = (current.done + part) / math.max(1, current.total)
			detail.fill.Size = UDim2.fromScale(math.clamp(share, 0, 1), 1)
			detail.progressText.Text =
				`SMELTING {math.min(current.done + 1, current.total)} OF {current.total}`
		end
	end)
	Players.LocalPlayer.CharacterRemoving:Connect(function()
		popup.close()
	end)
end

return FurnaceController
