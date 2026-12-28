--!strict
-- Chest: the reward chest that comes up through the throne hall's floor, an
-- iron-bound strongbox with gold trim and the castle's broken shackle for a
-- lock. There's one for everybody; what's in it, and when it opens, is each
-- player's own, so clients move it (Client/Controllers/ChestController).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Keep = require(ReplicatedStorage.Shared.Dungeon.Keep)
local Masonry = require(script.Parent.Parent.Parent.Lib.Masonry)
local Prompt = require(script.Parent.Parent.Parent.Lib.Prompt)
local fixed = Masonry.fixed

export type Chest = {
	model: Model,
	destroy: () -> (),
}

local function detail(hex: string, material: Enum.Material): Masonry.Look
	return { color = Color3.fromHex(hex), material = material, solid = false }
end

local WOOD = { detail("3f2a1c", Enum.Material.Wood), detail("4a3222", Enum.Material.Wood) }
local LINING = detail("2a0c10", Enum.Material.Fabric)
local IRON = detail("4c4a50", Enum.Material.Metal)
local IRON_DARK = detail("36343a", Enum.Material.Metal)
local GOLD = detail("b98a38", Enum.Material.Metal)
local COIN = { detail("e0ae48", Enum.Material.Metal), detail("c8923a", Enum.Material.Metal) }

-- Its body: half its width (x), half its depth (z) and its height. The front
-- faces +z.
local HALF, DEEP, HIGH = 4, 2.6, 3.3
local FOOT = 0.4
local LID_RISE = 2 -- of the lid's curve
local BOARDS = 7 -- round the lid
local STRAPS = { -2.3, 2.3 }

local HOLD = 0.35

local Chest = {}

local function buildBody(at: Masonry.Mason)
	local top = FOOT + HIGH
	at.box("Floor", WOOD[1], -HALF, HALF, FOOT, FOOT + 0.4, -DEEP, DEEP)
	-- Three planks to each side.
	local tall = HIGH / 3
	for plank = 0, 2 do
		local y0, y1 = FOOT + plank * tall, FOOT + (plank + 1) * tall - 0.06
		for side = -1, 1, 2 do
			local look = WOOD[if (plank + side) % 4 < 2 then 1 else 2]
			-- (Each sits a little in or out of line.)
			local out = DEEP - fixed(plank, side) * 0.06
			at.box("Plank", look, -HALF, HALF, y0, y1, side * out, side * (DEEP - 0.4))
			at.box(
				"PlankEnd",
				look,
				side * (HALF - fixed(plank, side + 7) * 0.06),
				side * (HALF - 0.4),
				y0,
				y1,
				-DEEP + 0.3,
				DEEP - 0.3
			)
		end
	end
	for x = -1, 1, 2 do
		for z = -1, 1, 2 do
			-- Corner irons, on blocky feet.
			at.box(
				"Corner",
				IRON,
				x * (HALF + 0.14),
				x * (HALF - 0.6),
				FOOT - 0.05,
				top,
				z * (DEEP + 0.14),
				z * (DEEP - 0.6)
			)
			at.box(
				"Foot",
				IRON_DARK,
				x * (HALF + 0.24),
				x * (HALF - 0.9),
				0,
				FOOT + 0.35,
				z * (DEEP + 0.24),
				z * (DEEP - 0.9)
			)
			at.box(
				"FootTrim",
				GOLD,
				x * (HALF + 0.27),
				x * (HALF - 0.93),
				FOOT + 0.35,
				FOOT + 0.5,
				z * (DEEP + 0.27),
				z * (DEEP - 0.93)
			)
		end
		-- A ring to carry it by.
		local pull = CFrame.new(x * (HALF + 0.24), top - 1.15, 0)
			* CFrame.Angles(0, math.rad(90), 0)
		at.part("PullPlate", IRON_DARK, Vector3.new(1.5, 0.7, 0.24), pull)
		for step = 0, 5 do
			local angle = math.rad(180 + step * 36)
			at.part(
				"Pull",
				IRON,
				Vector3.new(0.2, 0.42, 0.2),
				pull
					* CFrame.new(0, 0, x * 0.18)
					* CFrame.Angles(0, 0, angle)
					* CFrame.new(0.58, 0, 0)
			)
		end
	end
	for z = -1, 1, 2 do
		at.box("Rail", IRON, -HALF, HALF, FOOT, FOOT + 0.42, z * (DEEP + 0.08), z * (DEEP - 0.3))
		at.box("Rail", IRON, -HALF, HALF, top - 0.5, top, z * (DEEP + 0.1), z * (DEEP - 0.42))
		at.box(
			"RailTrim",
			GOLD,
			-HALF + 0.6,
			HALF - 0.6,
			top - 0.62,
			top - 0.48,
			z * (DEEP + 0.14),
			z * (DEEP - 0.1)
		)
		for _, x in STRAPS do
			at.box("Strap", IRON, x - 0.36, x + 0.36, FOOT, top - 0.4, z * (DEEP + 0.13), z * DEEP)
			for stud = 0, 2 do
				at.part(
					"Stud",
					GOLD,
					Vector3.new(0.26, 0.26, 0.14),
					CFrame.new(x, FOOT + 0.75 + stud * 0.82, z * (DEEP + 0.18))
						* CFrame.Angles(0, 0, math.rad(45))
				)
			end
		end
	end
	for x = -1, 1, 2 do
		at.box(
			"Rail",
			IRON,
			x * (HALF + 0.1),
			x * (HALF - 0.42),
			top - 0.5,
			top,
			-DEEP + 0.5,
			DEEP - 0.5
		)
	end

	-- The lock: the broken shackle on an iron plate.
	at.box("LockPlate", IRON_DARK, -1.05, 1.05, top - 2.15, top - 0.1, DEEP, DEEP + 0.24)
	for step = 0, 8 do
		local angle = math.rad(-90 + 26 + step * (308 / 8))
		at.part(
			"LockCrest",
			GOLD,
			Vector3.new(0.2, 0.42, 0.2),
			CFrame.new(0, top - 1.2, DEEP + 0.3)
				* CFrame.Angles(0, 0, angle)
				* CFrame.new(0.62, 0, 0)
		)
	end
	at.box(
		"Keyhole",
		Masonry.LOOKS.Void,
		-0.13,
		0.13,
		top - 1.55,
		top - 0.95,
		DEEP + 0.2,
		DEEP + 0.3
	)

	-- Inside: red cloth, and coins heaped to the brim.
	at.box(
		"Lining",
		LINING,
		-HALF + 0.42,
		HALF - 0.42,
		FOOT + 0.4,
		top - 1.1,
		-DEEP + 0.42,
		DEEP - 0.42
	)
	for index = 1, 34 do
		local x = (fixed(index, 1) * 2 - 1) * (HALF - 0.95)
		local z = (fixed(index, 2) * 2 - 1) * (DEEP - 0.95)
		local middle = 1 - math.max(math.abs(x) / HALF, math.abs(z) / DEEP)
		local coin = at.part(
			"Coin",
			COIN[index % 2 + 1],
			Vector3.new(0.16, 0.95, 0.95),
			CFrame.new(x, top - 1.05 + middle * 0.85 * fixed(index, 3), z)
				* CFrame.Angles(
					fixed(index, 4) * math.pi,
					fixed(index, 5) * math.pi,
					math.rad(90) + (fixed(index, 6) - 0.5) * 1.1
				)
		)
		coin.Shape = Enum.PartType.Cylinder
		coin.CastShadow = false
	end
end

-- The lid, in a frame whose origin is its hinge: it reaches out along +z.
local function buildLid(at: Masonry.Mason)
	at.box("LidRim", IRON, -HALF - 0.1, HALF + 0.1, 0.02, 0.5, 2 * DEEP - 0.5, 2 * DEEP + 0.14)
	at.box("LidRim", IRON, -HALF - 0.1, HALF + 0.1, 0.02, 0.5, -0.14, 0.5)
	at.box("LidTrim", GOLD, -HALF, HALF, 0.42, 0.56, 2 * DEEP - 0.4, 2 * DEEP + 0.18)
	-- Round the curve, from the front edge over to the back.
	local function around(turn: number, more: number): CFrame
		local angle = turn * math.pi
		local z = DEEP + math.cos(angle) * (DEEP + more)
		local y = 0.3 + math.sin(angle) * (LID_RISE + more)
		-- (Its y points out of the curve.)
		local out = Vector3.new(0, math.sin(angle) * DEEP, math.cos(angle) * LID_RISE).Unit
		return CFrame.fromMatrix(Vector3.new(0, y, z), Vector3.xAxis, out)
	end
	for board = 1, BOARDS do
		local middle = around((board - 0.5) / BOARDS, -0.18)
		local from, to = around((board - 1) / BOARDS, 0), around(board / BOARDS, 0)
		local wide = (from.Position - to.Position).Magnitude
		at.part(
			"LidBoard",
			WOOD[board % 2 + 1],
			Vector3.new(HALF * 2 - 0.1 - fixed(board, 9) * 0.08, 0.36, wide),
			middle
		)
		for _, x in { -HALF + 0.35, STRAPS[1], STRAPS[2], HALF - 0.35 } do
			local edge = math.abs(x) > 3
			at.part(
				"LidStrap",
				IRON,
				Vector3.new(if edge then 0.86 else 0.72, 0.34, wide + 0.1),
				middle * CFrame.new(x, 0.14, 0)
			)
			if not edge then
				at.part(
					"LidStud",
					GOLD,
					Vector3.new(0.26, 0.16, 0.26),
					middle * CFrame.new(x, 0.33, 0) * CFrame.Angles(0, math.rad(45), 0)
				)
			end
		end
	end
	-- A gold spine along the top, and its closed ends.
	at.part("LidSpine", GOLD, Vector3.new(HALF * 2 - 1.3, 0.2, 0.34), around(0.5, 0.06))
	for side = -1, 1, 2 do
		local x = side * (HALF - 0.36)
		for layer, share in { 0.97, 0.86, 0.6 } do
			local y0 = 0.02 + (layer - 1) * 0.68
			at.box(
				"LidEnd",
				WOOD[layer % 2 + 1],
				x - 0.17,
				x + 0.17,
				y0,
				y0 + 0.68,
				DEEP * (1 - share),
				DEEP * (1 + share)
			)
		end
	end
	-- The hasp over the lock.
	at.box("Hasp", IRON, -0.5, 0.5, -0.5, 0.75, 2 * DEEP + 0.1, 2 * DEEP + 0.4)
	at.box("HaspTrim", GOLD, -0.36, 0.36, -0.1, 0.45, 2 * DEEP + 0.36, 2 * DEEP + 0.48)
	at.box("LidLining", LINING, -HALF + 0.5, HALF - 0.5, 0.1, 0.24, 0.5, 2 * DEEP - 0.5)
end

-- Builds the chest standing at `ground` with its front towards its +z, and
-- has it rise now. `opened` is called with whoever opens it.
function Chest.new(ground: CFrame, parent: Instance, opened: (Player, Model) -> ()): Chest
	local folder = Instance.new("Folder")
	folder.Name = "RewardChest"
	local mason = Masonry.new(folder, ground)
	local body = mason.into("Chest")
	local model = body.folder :: Model
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- clients move it whole
	buildBody(body)
	local hinge = CFrame.new(0, FOOT + HIGH, -DEEP)
	local lid = body.into("Lid").at(hinge)
	buildLid(lid)
	model.WorldPivot = ground;
	(lid.folder :: Model).WorldPivot = ground * hinge
	model:SetAttribute(Keep.ATTRIBUTES.CAME_AT, Workspace:GetServerTimeNow())
	CollectionService:AddTag(model, Keep.TAGS.CHEST)
	folder.Parent = parent

	-- Once it's up, it's solid and can be opened.
	task.delay(Keep.CHEST.RISE, function()
		if folder.Parent == nil then
			return
		end
		mason.box(
			"ChestStop",
			Masonry.LOOKS.Hidden,
			-HALF,
			HALF,
			0,
			FOOT + HIGH + LID_RISE,
			-DEEP,
			DEEP
		)
		local spot = Prompt.spot((ground * CFrame.new(0, 4.4, 0)).Position, folder)
		local prompt = Prompt.new(spot, "Castellan's Chest", "Open", HOLD)
		-- (Clients hide it once they've opened theirs.)
		prompt.Name = "ChestPrompt"
		prompt.Triggered:Connect(function(player)
			opened(player, model)
		end)
	end)

	return {
		model = model,
		destroy = function()
			folder:Destroy()
		end,
	}
end

return Chest
