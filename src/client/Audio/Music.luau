--!strict
-- Music: the background music, on this client. The first song plays GAP
-- seconds (5 minutes) after you join. When a song has fully finished, the
-- countdown starts again, and then the next one from the pool plays.
--
-- The pool is played in a shuffled order: every song plays once before any
-- comes round again, and never the same one twice in a row (unless it's
-- the only one).
--
-- Volume follows the "Music" slider in Menu -> Settings (Sfx's Music bus).
--
-- To add a song: upload it to Roblox as Audio and add a line to SONGS.

local Sfx = require(script.Parent.Sfx)

type Song = {
	name: string,
	id: number,
	to: number?, -- seconds: where it ends, if the file has silence after it
	volume: number, -- how loud it sits in the mix (0..1)
}

-- The pool. All by Joseph.
local SONGS: { Song } = {
	{ name = "SHINSEKAI", id = 70954955093274, to = 97, volume = 0.5 },
}
local GAP = 5 * 60 -- seconds before the first song, and from the end of one to the next
local LOAD_WAIT = 30 -- seconds a song gets to load before it's skipped
local END_SLACK = 5 -- seconds past a song's length before we stop waiting for its end

local Music = {}

local random = Random.new()
local queue: { Song } = {} -- what's left of this shuffle, last one first
local lastSong: Song? = nil
local started = false

local function nextSong(): Song
	if #queue == 0 then
		queue = table.clone(SONGS)
		random:Shuffle(queue)
		-- A new shuffle mustn't open with the song that just played.
		if #queue > 1 and queue[#queue] == lastSong then
			queue[1], queue[#queue] = queue[#queue], queue[1]
		end
	end
	local song = table.remove(queue) :: Song
	lastSong = song
	return song
end

-- Plays `song` through and returns once it's over. False if it wouldn't load.
local function playThrough(song: Song): boolean
	local player = Instance.new("AudioPlayer")
	player.Name = "Music"
	player.Asset = `rbxassetid://{song.id}`
	player.Volume = song.volume
	if song.to then
		player.PlaybackRegion = NumberRange.new(0, song.to)
	end
	Sfx.connect(player, "Music")

	local deadline = os.clock() + LOAD_WAIT
	while not player.IsReady and os.clock() < deadline do
		task.wait(0.1)
	end
	if not player.IsReady then
		warn(`[Music] {song.name} didn't load, skipping it`)
		player:Destroy()
		return false
	end

	local ended = false
	player.Ended:Once(function()
		ended = true
	end)
	player:Play()
	-- Ended is the real signal; the clock is only there so a missed one
	-- can't stop the music for good.
	local latest = os.clock() + (song.to or player.TimeLength) + END_SLACK
	while not ended and os.clock() < latest do
		task.wait(0.25)
	end
	player:Destroy()
	return true
end

-- Starts the music. Called once by AudioController, after Sfx.init.
function Music.start()
	if started or #SONGS == 0 then
		return
	end
	started = true
	task.spawn(function()
		while true do
			task.wait(GAP)
			local failed = 0
			while failed < #SONGS and not playThrough(nextSong()) do
				failed += 1
			end
		end
	end)
end

return Music
