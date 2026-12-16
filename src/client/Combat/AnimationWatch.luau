--!strict
-- Tells you when any player's character (yours or someone else's) starts
-- playing one of a set of animations. Animations other players play reach
-- every client on their own, so watching each character's Animator is
-- enough to show their effects too.

local Players = game:GetService("Players")

export type Callback = (character: Model, track: AnimationTrack) -> ()

local AnimationWatch = {}

-- The number at the end of an animation id ("rbxassetid://123" -> "123").
function AnimationWatch.assetNumber(animationId: string): string
	return animationId:match("%d+$") or animationId
end

local function trackAsset(track: AnimationTrack): string?
	local animation: Animation? = track.Animation
	return if animation then AnimationWatch.assetNumber(animation.AnimationId) else nil
end

-- Calls `callback` each time a character starts one of `animationIds`
-- (and once for any already playing when this starts).
function AnimationWatch.onPlayed(animationIds: { string }, callback: Callback)
	local wanted: { [string]: true } = {}
	for _, id in animationIds do
		wanted[AnimationWatch.assetNumber(id)] = true
	end

	local function check(character: Model, track: AnimationTrack)
		local asset = trackAsset(track)
		if asset and wanted[asset] then
			callback(character, track)
		end
	end

	local function watchCharacter(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10)
		local animator = if humanoid then humanoid:WaitForChild("Animator", 10) else nil
		if animator == nil or not animator:IsA("Animator") then
			return
		end
		animator.AnimationPlayed:Connect(function(track)
			check(character, track)
		end)
		for _, track in animator:GetPlayingAnimationTracks() do
			check(character, track)
		end
	end

	local function watchPlayer(player: Player)
		player.CharacterAdded:Connect(watchCharacter)
		if player.Character then
			task.spawn(watchCharacter, player.Character)
		end
	end

	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
end

return AnimationWatch
