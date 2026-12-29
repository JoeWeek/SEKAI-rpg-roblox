--!strict
-- The throne hall's fires during his opening: they go out one by one, come
-- back as cold soul fire, and are warm again once he's up. Only on this
-- client; the hall's own fires (server, Lib/Flames) are switched off and on.

local Workspace = game:GetService("Workspace")

local Fx = require(script.Parent.Parent.Fx)
local Emitters = require(script.Parent.Emitters)

export type HallFires = {
	count: number,
	-- `index` counts from the door to the throne.
	out: (index: number) -> (),
	ghost: (index: number) -> (),
	flare: () -> (), -- they leap up
	update: (time: number) -> (), -- flickers their light
	warm: () -> (), -- all as they were
	destroy: () -> (),
}

type Fire = {
	at: Vector3,
	emitters: { ParticleEmitter },
	lights: { Light },
	coals: BasePart?,
	coalsColor: Color3,
	spot: Part,
	smoke: ParticleEmitter,
	flames: ParticleEmitter,
	embers: ParticleEmitter,
	halo: ParticleEmitter,
	light: PointLight,
	state: "Warm" | "Out" | "Ghost",
	changed: number,
}

local DEAD_COALS = Color3.fromRGB(34, 32, 34)
local LIGHT = 1.5
local LIGHT_RANGE = 40

local HallFires = {}

function HallFires.new(hall: Instance, center: Vector3, parent: Instance): HallFires
	local coals: { BasePart } = {}
	local fires: { Fire } = {}
	for _, instance in hall:GetDescendants() do
		if instance:IsA("BasePart") and instance.Name == "Coals" then
			table.insert(coals, instance)
		end
	end
	for _, instance in hall:GetDescendants() do
		local foot = if instance:IsA("Model") and instance.Name == "Fire"
			then instance:FindFirstChild("Foot")
			else nil
		if foot == nil or not foot:IsA("BasePart") then
			continue
		end
		local at = foot.CFrame.Position
		local bed: BasePart? = nil
		for _, one in coals do
			if (one.CFrame.Position - at).Magnitude < 2 then
				bed = one
			end
		end
		local spot =
			Emitters.holder(Vector3.new(1, 0.4, 1), CFrame.new(at + Vector3.new(0, 0.4, 0)), parent)
		local light = Instance.new("PointLight")
		light.Color = Emitters.SOUL
		light.Range = LIGHT_RANGE
		light.Brightness = 0
		light.Shadows = false
		light.Enabled = false
		light.Parent = spot
		local fire: Fire = {
			at = at,
			emitters = {},
			lights = {},
			coals = bed,
			coalsColor = if bed then bed.Color else DEAD_COALS,
			spot = spot,
			smoke = Emitters.haze(spot, {
				size = 2.4,
				speed = { 2, 6 },
				life = { 1.2, 2.2 },
				rise = 3,
				drag = 1,
				spread = 25,
				see = 0.6,
				color = Emitters.SOOT,
			}),
			flames = Emitters.flames(spot, {
				rate = 16,
				size = 3.4,
				speed = { 2, 6 },
				life = { 0.45, 0.8 },
				rise = 9,
				spread = 8,
			}),
			embers = Emitters.embers(spot, {
				rate = 7,
				size = 0.3,
				speed = { 3, 9 },
				life = { 0.8, 1.8 },
				rise = 4,
				drag = 1,
				spread = 30,
			}),
			halo = Emitters.glow(spot, {
				rate = 3,
				size = 7,
				speed = { 0.4, 0.8 },
				life = { 0.7, 1 },
				see = 0.22,
			}),
			light = light,
			state = "Warm",
			changed = 0,
		}
		for _, inside in instance:GetDescendants() do
			if inside:IsA("ParticleEmitter") then
				table.insert(fire.emitters, inside)
			elseif inside:IsA("Light") then
				table.insert(fire.lights, inside)
			end
		end
		table.insert(fires, fire)
	end
	-- From the door (+z) to the throne.
	table.sort(fires, function(a, b)
		if math.abs(a.at.Z - b.at.Z) > 1 then
			return a.at.Z > b.at.Z
		end
		return a.at.X < b.at.X
	end)

	local function own(fire: Fire, on: boolean)
		for _, emitter in fire.emitters do
			emitter.Enabled = on
			if not on then
				emitter:Clear()
			end
		end
		for _, light in fire.lights do
			light.Enabled = on
		end
	end
	local function soul(fire: Fire, on: boolean)
		fire.flames.Enabled = on
		fire.embers.Enabled = on
		fire.halo.Enabled = on
		fire.light.Enabled = on
	end

	local function warm()
		for _, fire in fires do
			if fire.state == "Warm" then
				continue
			end
			fire.state = "Warm"
			soul(fire, false)
			own(fire, true)
			if fire.coals then
				fire.coals.Color = fire.coalsColor
			end
		end
	end

	return {
		count = #fires,
		out = function(index)
			local fire = fires[index]
			if fire == nil or fire.state ~= "Warm" then
				return
			end
			fire.state = "Out"
			own(fire, false)
			Emitters.burst(fire.smoke, 16)
			if fire.coals then
				fire.coals.Color = DEAD_COALS
			end
			Fx.sound("FireOut", fire.at)
		end,
		ghost = function(index)
			local fire = fires[index]
			if fire == nil or fire.state == "Ghost" then
				return
			end
			own(fire, false)
			fire.state = "Ghost"
			fire.changed = Workspace:GetServerTimeNow()
			soul(fire, true)
			Emitters.burst(fire.flames, 14)
			Emitters.burst(fire.embers, 26)
			if fire.coals then
				fire.coals.Color = Emitters.SOUL_DEEP
			end
			Fx.sound("FireIgnite", fire.at, 1.2, 0.62)
		end,
		flare = function()
			for _, fire in fires do
				if fire.state == "Ghost" then
					fire.changed = Workspace:GetServerTimeNow()
					Emitters.burst(fire.flames, 22)
					Emitters.burst(fire.embers, 40)
				end
			end
		end,
		update = function()
			local now = Workspace:GetServerTimeNow()
			for index, fire in fires do
				if fire.state == "Ghost" then
					-- Bright as it leaps up, then a restless flicker.
					local since = now - fire.changed
					local leap = 1.6 * math.exp(-since * 3)
					local flicker = 0.16 * math.noise(now * 6, index * 7)
						+ 0.1 * math.noise(now * 17, index * 7)
					fire.light.Brightness = LIGHT
						* math.min(since * 8, 1)
						* (1 + leap + flicker * 2)
				end
			end
		end,
		warm = warm,
		destroy = function()
			warm()
			for _, fire in fires do
				fire.spot:Destroy()
			end
		end,
	}
end

return HallFires
