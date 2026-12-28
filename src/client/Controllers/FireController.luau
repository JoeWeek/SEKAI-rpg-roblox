--!strict
-- FireController: makes firelight flicker.
--
-- Every light tagged "FireLight" (the one in assets/Effects/Fire has the tag)
-- near the camera breathes a little around the brightness it was given. The
-- flames themselves move on their own, with no code. Display only.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local TAG = "FireLight"
local RADIUS = 140 -- only fires this close to the camera flicker
local STEP = 1 / 20 -- seconds between changes
local SLOW, FAST = 0.13, 0.07 -- how far each wave swings, as a share of the brightness

type Flame = {
	light: Light,
	base: number,
	seed: number,
}

local FireController = {}

local flames: { [Instance]: Flame } = {}
local random = Random.new()

local function add(instance: Instance)
	if instance:IsA("Light") and not flames[instance] then
		flames[instance] =
			{ light = instance, base = instance.Brightness, seed = random:NextNumber(0, 1000) }
	end
end

local function position(light: Light): Vector3?
	local parent = light.Parent
	if parent and parent:IsA("Attachment") then
		return parent.WorldPosition
	elseif parent and parent:IsA("BasePart") then
		return parent.Position
	end
	return nil
end

local function step(now: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	for _, flame in flames do
		local at = if flame.light.Enabled then position(flame.light) else nil
		if at and (at - eye).Magnitude < RADIUS then
			local slow = math.noise(now * 2.2, flame.seed) * 2 * SLOW
			local fast = math.noise(now * 7.5, flame.seed + 50) * 2 * FAST
			flame.light.Brightness = flame.base * (1 + slow + fast)
		end
	end
end

function FireController.start()
	for _, light in CollectionService:GetTagged(TAG) do
		add(light)
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(light)
		-- Put its brightness back: a light that streams out and in again would
		-- otherwise start from wherever the flicker left it.
		local flame = flames[light]
		if flame then
			flame.light.Brightness = flame.base
			flames[light] = nil
		end
	end)

	local waited = 0
	RunService.Heartbeat:Connect(function(delta)
		waited += delta
		if waited >= STEP then
			waited = 0
			step(os.clock())
		end
	end)
end

return FireController
