--!strict
-- Interact prompts (Config.INTERACT): the player's own interact key, drawn
-- by Client/Controllers/PromptController.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local Prompt = {}

-- A prompt on `part`: `object` is the small line, `action` the big one.
-- `hold` is how many seconds to hold the key.
function Prompt.new(part: BasePart, object: string, action: string, hold: number): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = object
	prompt.ActionText = action
	prompt.HoldDuration = hold
	prompt.KeyboardKeyCode = Config.INTERACT.KEY
	prompt.GamepadKeyCode = Config.INTERACT.GAMEPAD_KEY
	prompt.MaxActivationDistance = Config.INTERACT.DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt:AddTag(Config.INTERACT.TAG)
	prompt.Parent = part
	return prompt
end

-- An unseen part to hang a prompt on.
function Prompt.spot(at: Vector3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = "PromptSpot"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.one
	part.Position = at
	part.Parent = parent
	return part
end

return Prompt
