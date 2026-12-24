--!strict
-- CaveController: how it sounds inside the mine's caves.
--
-- The caves are marked by invisible boxes tagged "CaveZone" (built with the
-- cave, Workspace.MineCave.Zones). MoodController watches them and eases the
-- light over to the cave's; this follows its "Cave" mood and gives sounds a
-- cave echo (Audio/Ambience: the birds and wind fade, a hollow room tone and
-- drips come in). Walking back out eases everything back. Display only, on
-- this client.
--
--   CaveController.inside()   true while the camera is in a cave

local SoundService = game:GetService("SoundService")

script.Parent.Parent:WaitForChild("Audio"):WaitForChild("Ambience")
local Ambience = require(script.Parent.Parent.Audio.Ambience)
local MoodController = require(script.Parent:WaitForChild("MoodController"))

local MOOD = "Cave"

local CaveController = {}

function CaveController.inside(): boolean
	return MoodController.inside(MOOD)
end

function CaveController.start()
	MoodController.watch(MOOD, function(amount: number)
		-- the echo, the room tone and drips in; birds and wind out
		Ambience.setCave(amount)
	end, function(isInside: boolean)
		SoundService.AmbientReverb = if isInside
			then Enum.ReverbType.Cave
			else Enum.ReverbType.NoReverb
	end)
end

return CaveController
