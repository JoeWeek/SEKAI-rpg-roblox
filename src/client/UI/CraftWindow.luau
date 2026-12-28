--!strict
-- CraftWindow: the window you make things in: the Furnace and the Smith's
-- Forge. The server decides everything (Lib/CraftJobs); this shows it.
--
-- On the left, everything that can be made here, with how many you could
-- make from what's in your bag. On the right, the chosen one: what it
-- needs, how many (only where `maxBatch` is set) and the button. While a
-- job runs, a bar fills as it goes and Stop ends it. It carries on if you
-- close the window, as long as you stay near.
--
--   local window = CraftWindow.new({ name = "Furnace", ... })
--   Remotes.get("FurnaceEvent").OnClientEvent:Connect(window.onEvent)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local ItemDefs = require(ReplicatedStorage.Shared.Items.ItemDefs)
local ItemPanes = require(script.Parent.ItemPanes)
local Items = require(script.Parent.Items)
local ItemText = require(script.Parent.ItemText)
local Popup = require(script.Parent.Popup)
local Theme = require(script.Parent.Theme)
local Widgets = require(script.Parent.Widgets)

local make = Widgets.make

type Recipe = Config.CraftRecipe

type Job = {
	item: string,
	done: number,
	total: number,
	seconds: number,
	at: number, -- os.clock() when the current one started
}

export type Options = {
	name: string, -- also the title
	height: number,
	recipes: { Recipe },
	reach: number, -- walking further than this closes it
	verb: string, -- the button: "Smelt"
	doing: string, -- on the progress bar: "Smelting"
	missing: string, -- in the list, when you can't make one: "Missing ore"
	maxBatch: number?, -- how many one press can make (nil: one at a time)
	make: (station: BasePart, itemId: string, count: number) -> (),
	stop: () -> (),
	made: ((station: BasePart) -> ())?, -- one of yours is done
}

export type Window = {
	popup: Popup.Popup,
	onEvent: (kind: unknown, ...any) -> (),
}

local CraftWindow = {}

local WIDTH = 640
local NEEDS_TOP = 90

local function inputsText(recipe: Recipe): string
	local parts = {}
	for _, input in recipe.inputs do
		table.insert(parts, `{input.count} {ItemText.name(input.item)}`)
	end
	return table.concat(parts, " · ")
end

-- How many of `recipe` the bag has the materials for.
local function canMake(recipe: Recipe): number
	local most = math.huge
	for _, input in recipe.inputs do
		most = math.min(most, math.floor(Items.count(input.item) / input.count))
	end
	return if most == math.huge then 0 else most
end

function CraftWindow.new(options: Options): Window
	local popup = Popup.new(options.name, Vector2.new(WIDTH, options.height), options.name)
	popup.reach = options.reach
	local list, detail = ItemPanes.split(popup.body)

	local station: BasePart? = nil
	local selected: Recipe = options.recipes[1]
	local amount = 1
	local job: Job? = nil
	local rows: { [Recipe]: ItemPanes.Row } = {}
	local refresh: () -> ()

	for index, recipe in options.recipes do
		rows[recipe] = ItemPanes.row(list, recipe.item, index, function()
			if selected ~= recipe then
				selected = recipe
				amount = 1
			end
			refresh()
		end)
	end

	local heading = ItemPanes.heading(detail)

	-- What it needs, then (for gear and tools) a line about it.
	local needs = make("Frame", {
		Name = "Needs",
		Position = UDim2.fromOffset(0, NEEDS_TOP),
		Size = UDim2.new(1, 0, 1, -(NEEDS_TOP + 46)),
		BackgroundTransparency = 1,
		Parent = detail,
	})
	Widgets.list(needs, Enum.FillDirection.Vertical, 6)
	Widgets.titleRule(needs, "Needs", 0)
	local needLines: { Frame } = {}

	local stepper: ItemPanes.Stepper? = nil
	if options.maxBatch then
		local made = ItemPanes.stepper(needs, "Max", function(step)
			amount = if step == "Most" then options.maxBatch or 1 else amount + step :: number
			refresh()
		end)
		made.frame.LayoutOrder = 100
		stepper = made
	end
	local note = Widgets.label(needs, "", 14, Theme.MUTED)
	note.Name = "Note"
	note.LayoutOrder = 101
	note.Size = UDim2.new(1, 0, 0, 0)
	note.AutomaticSize = Enum.AutomaticSize.Y
	note.TextWrapped = true
	Widgets.padding(note, 2, 8)

	local button, setButton = ItemPanes.action(detail, options.verb, function()
		local at = station
		if at and canMake(selected) > 0 then
			options.make(at, selected.item, amount)
		end
	end)

	local progress = make("Frame", {
		Name = "Progress",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, -110, 0, 46),
		BackgroundColor3 = Theme.TRACK,
		Visible = false,
		Parent = detail,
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

	local stop = Popup.button(detail, "Stop")
	stop.AnchorPoint = Vector2.new(1, 1)
	stop.Position = UDim2.fromScale(1, 1)
	stop.Size = UDim2.fromOffset(100, 46)
	stop.Visible = false
	stop.Activated:Connect(options.stop)

	refresh = function()
		for recipe, row in rows do
			local n = canMake(recipe)
			row.set(
				inputsText(recipe),
				if n > 0 then `Can make {n}` else options.missing,
				if n > 0 then Theme.GOOD else Theme.DIM
			)
			row.choose(recipe == selected)
		end

		local most = math.clamp(canMake(selected), 1, options.maxBatch or 1)
		amount = math.clamp(amount, 1, most)
		if stepper then
			stepper.set(amount)
		end
		local each = if options.maxBatch then " each" else ""
		heading.set(
			selected.item,
			`{selected.seconds} s{each} · +{selected.xp} Artisanry XP{each}`
		)

		for _, line in needLines do
			line:Destroy()
		end
		table.clear(needLines)
		for index, input in selected.inputs do
			local have = Items.count(input.item)
			local need = input.count * amount
			table.insert(
				needLines,
				ItemPanes.line(
					needs,
					input.item,
					`{have} / {need}`,
					if have >= need then Theme.GOOD else Theme.BAD,
					index
				)
			)
		end
		local def = ItemDefs.get(selected.item)
		note.Visible = def ~= nil and def.kind ~= "Material" and def.note ~= ""
		note.Text = if def then def.note else ""

		local running = job ~= nil
		button.Visible = not running
		stop.Visible = running
		progress.Visible = running
		setButton(canMake(selected) > 0)
	end

	local function setJob(info: unknown)
		job = nil
		if typeof(info) ~= "table" then
			return
		end
		local data = info :: { [string]: any }
		if typeof(data.item) ~= "string" then
			return
		end
		job = {
			item = data.item,
			done = tonumber(data.done) or 0,
			total = tonumber(data.total) or 1,
			seconds = tonumber(data.seconds) or 1,
			at = os.clock(),
		}
	end

	Items.changed:connect(function()
		if popup.isOpen() then
			refresh()
		end
	end)
	RunService.RenderStepped:Connect(function()
		local current = job
		if current and popup.isOpen() then
			local part = math.clamp((os.clock() - current.at) / current.seconds, 0, 1)
			local share = (current.done + part) / math.max(1, current.total)
			fill.Size = UDim2.fromScale(math.clamp(share, 0, 1), 1)
			local doing = options.doing:upper()
			progressText.Text = if current.total > 1
				then `{doing} {math.min(current.done + 1, current.total)} OF {current.total}`
				else doing
		end
	end)
	Players.LocalPlayer.CharacterRemoving:Connect(popup.close)

	return {
		popup = popup,
		onEvent = function(kind, ...)
			if kind == "open" then
				local part, info = ...
				if typeof(part) ~= "Instance" or not part:IsA("BasePart") then
					return
				end
				station = part
				setJob(info)
				local current = job
				if current then
					for _, recipe in options.recipes do
						if recipe.item == current.item then
							selected = recipe
						end
					end
				end
				refresh()
				popup.openWhenClear(part)
			elseif kind == "progress" then
				local before = if job then job.done else nil
				setJob(...)
				local made = options.made
				if made and station and before and job and job.done > before then
					made(station)
				end
				refresh()
			elseif kind == "stopped" then
				job = nil
				refresh()
			end
		end,
	}
end

return CraftWindow
