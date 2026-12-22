--!strict
-- Sfx: plays SEKAI's sounds (the list is in SoundList), on this client
-- only, through Roblox's Audio API.
--
--   Sfx.play("UiClick")                          a flat (2D) sound
--   Sfx.playAt("Chop", treePart)                 a sound in the world,
--   Sfx.playAt("RockBreak", position)            at a part or a point
--   Sfx.playAt("Swing", root, { volume = 0.8, pitch = 1.1, delay = 0.1 })
--   local reel = Sfx.loop("ReelLoop", root)      a looping sound; later
--   reel.stop(0.3)                               reel.stop(fadeSeconds)
--
-- How it's wired: every sound is an AudioPlayer. Flat ones go straight to
-- their bus; ones in the world go through an AudioEmitter on the part or
-- point, heard by a listener on the camera for their bus. Each bus (UI,
-- Combat, World, Ambience, Music) is an AudioFader set by its slider in
-- Menu -> Settings, and all of them play out of one AudioDeviceOutput. The
-- world buses pass a reverb that CaveController fades in inside the caves;
-- UI and Music are flat only and skip it.
--
-- Sounds too far from the camera to hear aren't started at all.

local SoundService = game:GetService("SoundService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

script.Parent.Parent:WaitForChild("UI"):WaitForChild("Settings")
local Settings = require(script.Parent.Parent.UI.Settings)
local SoundList = require(script.Parent.SoundList)

export type Where = Vector3 | Instance
export type Options = {
	volume: number?, -- times the sound's own volume
	pitch: number?, -- times its playback speed
	delay: number?, -- seconds to wait before it starts
	-- Seconds early: the clip starts this much before its `from`, so its
	-- sound lands that long after now. Lets a caller time a sound between
	-- frames (footsteps). Only for clips with a `from`.
	lead: number?,
}
export type Loop = {
	stop: (fade: number?) -> (),
	setVolume: (volume: number, fade: number?) -> (),
	setPitch: (pitch: number) -> (),
	isPlaying: () -> boolean,
}

local BUSES: { SoundList.Bus } = { "UI", "Combat", "World", "Ambience", "Music" }
-- Buses with no place in the world: always flat, no cave echo.
local FLAT: { [SoundList.Bus]: boolean } = { UI = true, Music = true }
local SETTING: { [SoundList.Bus]: Settings.Key } = {
	UI = "uiVolume",
	Combat = "combatVolume",
	World = "worldVolume",
	Ambience = "ambienceVolume",
	Music = "musicVolume",
}
-- Each bus's level under its Settings slider: Combat sits a little above
-- the rest (Joseph, Dec 18: "slightly louder", about +2.3 dB).
local BUS_LEVEL: { [SoundList.Bus]: number } = {
	UI = 1,
	Combat = 1.3,
	World = 1,
	Ambience = 1,
	Music = 1,
}
local GROUP = "Sekai" -- AudioInteractionGroup prefix: emitters only reach their own bus
local MAX_VOLUME = 10 -- AudioPlayer.Volume's limit
local DEFAULT_LIMIT = 6
local DEFAULT_RANGE = { 12, 100 }
local CLEANUP_AFTER = 15 -- seconds: a one-shot that never reports Ended is cleared anyway
local PRELOAD_WAIT = 30 -- seconds to keep the preloading players about
-- Inside the caves (CaveController.blend 0..1): the echo's level.
local CAVE_WET_FROM = -40 -- dB, just inside
local CAVE_WET_TO = -9 -- dB, all the way in

local Sfx = {}

local sounds = SoundList
local folder: Folder? = nil
local faders: { [string]: AudioFader } = {}
local listeners: { AudioListener } = {}
local reverbs: { AudioReverb } = {}
local playing: { [string]: number } = {}
local lastStart: { [string]: number } = {}
local lastClip: { [string]: number } = {}
local warned: { [string]: boolean } = {}
-- Loops fading in or out (stepped each Heartbeat, so they keep fading
-- even when the game window isn't drawing).
type Fade = {
	from: number,
	to: number,
	started: number,
	seconds: number,
	after: (() -> ())?,
}
local fades: { [AudioPlayer]: Fade } = {}
local random = Random.new()

local function wire(source: Instance, target: Instance, parent: Instance): Wire
	local made = Instance.new("Wire")
	made.SourceInstance = source
	made.TargetInstance = target
	made.Parent = parent
	return made
end

local function applyVolumes()
	local values = Settings.get() :: any
	for bus, fader in faders do
		local key: SoundList.Bus = bus :: SoundList.Bus
		local value = values[SETTING[key]]
		fader.Volume = (if typeof(value) == "number" then value else 1) * BUS_LEVEL[key]
	end
end

local function stepFades()
	local now = os.clock()
	for player, fade in fades do
		local t = math.clamp((now - fade.started) / fade.seconds, 0, 1)
		player.Volume = fade.from + (fade.to - fade.from) * t
		if t >= 1 then
			fades[player] = nil
			if fade.after then
				fade.after()
			end
		end
	end
end

local function placeListeners()
	local camera = Workspace.CurrentCamera
	for _, listener in listeners do
		listener.Parent = camera
	end
end

-- Builds the buses. Called once by AudioController.
function Sfx.init()
	if folder then
		return
	end
	local root = Instance.new("Folder")
	root.Name = "SekaiAudio"
	root.Parent = SoundService
	folder = root
	local output = Instance.new("AudioDeviceOutput")
	output.Name = "Output"
	output.Parent = root
	for _, bus: SoundList.Bus in BUSES do
		local fader = Instance.new("AudioFader")
		fader.Name = bus
		fader.Parent = root
		wire(fader, output, root)
		faders[bus] = fader
		if FLAT[bus] then
			continue
		end
		-- The world's sounds for this bus, heard from the camera...
		local listener = Instance.new("AudioListener")
		listener.Name = `{bus}Listener`
		listener.AudioInteractionGroup = GROUP .. bus
		table.insert(listeners, listener)
		wire(listener, fader, root)
		-- ...plus the cave echo, mixed in beside them (off outdoors).
		local reverb = Instance.new("AudioReverb")
		reverb.Name = `{bus}CaveEcho`
		reverb.Bypass = true
		reverb.DryLevel = -80
		reverb.WetLevel = CAVE_WET_FROM
		reverb.DecayTime = 2.4
		reverb.Density = 0.9
		reverb.Diffusion = 0.85
		reverb.EarlyDelayTime = 0.03
		reverb.LateDelayTime = 0.04
		reverb.HighCutFrequency = 5500
		reverb.Parent = root
		wire(listener, reverb, root)
		wire(reverb, fader, root)
		table.insert(reverbs, reverb)
	end
	placeListeners()
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(placeListeners)
	applyVolumes()
	Settings.changed:connect(applyVolumes)
	RunService.Heartbeat:Connect(stepFades)

	-- Fetch every file now, so the first play of each doesn't lag: an
	-- AudioPlayer loads its file once it's in the game, so one of each is
	-- parked here (wired to nothing, silent) until it's ready.
	-- (ContentProvider:PreloadAsync takes a bare id for an image and fails
	-- on audio.)
	task.spawn(function()
		local holder = Instance.new("Folder")
		holder.Name = "Preload"
		local seen: { [number]: boolean } = {}
		local loading: { AudioPlayer } = {}
		for _, def in sounds do
			for _, clip in def.clips do
				if not seen[clip.id] then
					seen[clip.id] = true
					local player = Instance.new("AudioPlayer")
					player.Asset = `rbxassetid://{clip.id}`
					player.Parent = holder
					table.insert(loading, player)
				end
			end
		end
		holder.Parent = root
		local deadline = os.clock() + PRELOAD_WAIT
		for _, player in loading do
			while not player.IsReady and os.clock() < deadline do
				task.wait(0.1)
			end
		end
		holder:Destroy()
	end)
end

-- Puts a caller's own AudioPlayer on `bus`, flat, for sounds that need more
-- than a one-shot or a loop (Music). The caller plays and destroys it.
function Sfx.connect(player: AudioPlayer, bus: SoundList.Bus)
	player.Parent = folder
	wire(player, faders[bus], player)
end

-- How deep into a cave the camera is (0 outside, 1 inside): fades the echo.
function Sfx.setCave(amount: number)
	local wet = CAVE_WET_FROM + (CAVE_WET_TO - CAVE_WET_FROM) * amount
	for _, reverb in reverbs do
		reverb.Bypass = amount <= 0.001
		reverb.WetLevel = wet
	end
end

-- True if `name` is in the SoundList.
function Sfx.has(name: string): boolean
	return sounds[name] ~= nil
end

local function lookup(name: string): SoundList.Def?
	local def = sounds[name]
	if def == nil and not warned[name] then
		warned[name] = true
		warn(`[Sfx] no sound named {name}`)
	end
	return def
end

local function pickClip(name: string, def: SoundList.Def): SoundList.Clip
	local count = #def.clips
	local index = 1
	if count > 1 then
		index = random:NextInteger(1, count - 1)
		local last = lastClip[name]
		if last and index >= last then
			index += 1
		end
	end
	lastClip[name] = index
	return def.clips[index]
end

-- Where `where` is now, or nil if it has no position.
local function positionOf(where: Where): Vector3?
	if typeof(where) == "Vector3" then
		return where
	end
	local instance = where :: Instance
	if instance:IsA("BasePart") then
		return instance.Position
	elseif instance:IsA("Attachment") then
		return instance.WorldPosition
	elseif instance:IsA("Model") then
		return instance:GetPivot().Position
	end
	return nil
end

local function inRange(def: SoundList.Def, where: Where): boolean
	local camera = Workspace.CurrentCamera
	local position = positionOf(where)
	if camera == nil or position == nil then
		return false
	end
	local range = def.range or DEFAULT_RANGE
	return (position - camera.CFrame.Position).Magnitude <= range[2] + 10
end

-- Room for another play of `name` (its limit and gap)?
local function allowed(name: string, def: SoundList.Def): boolean
	if (playing[name] or 0) >= (def.limit or DEFAULT_LIMIT) then
		return false
	end
	local now = os.clock()
	if def.gap and lastStart[name] and now - lastStart[name] < def.gap then
		return false
	end
	lastStart[name] = now
	return true
end

local function newPlayer(
	def: SoundList.Def,
	clip: SoundList.Clip,
	options: Options?,
	looped: boolean
): AudioPlayer
	local player = Instance.new("AudioPlayer")
	player.Asset = `rbxassetid://{clip.id}`
	player.Volume = math.clamp(
		def.volume * (clip.gain or 1) * (if options and options.volume then options.volume else 1),
		0,
		MAX_VOLUME
	)
	local speed = 1
	if def.pitch then
		speed = random:NextNumber(def.pitch[1], def.pitch[2])
	end
	if options and options.pitch then
		speed *= options.pitch
	end
	player.PlaybackSpeed = speed
	if clip.from or clip.to then
		local first = clip.from or 0
		local lead = if options and options.lead and clip.from then options.lead else 0
		if lead > 0 and not looped then
			first = math.max(0, first - lead * speed)
		end
		local region = NumberRange.new(first, clip.to or 3600)
		player.PlaybackRegion = region
		if looped then
			player.LoopRegion = region
		end
	end
	player.Looping = looped
	return player
end

-- The emitter for a sound at `where`: on the part or attachment itself,
-- or on a point made for it (returned too, to clean up).
local function newEmitter(def: SoundList.Def, where: Where): (AudioEmitter?, Attachment?)
	local anchor: Instance? = nil
	local point: Attachment? = nil
	if typeof(where) == "Vector3" then
		local made = Instance.new("Attachment")
		made.Name = "SfxPoint"
		made.Parent = Workspace.Terrain
		made.WorldPosition = where
		point = made
		anchor = made
	else
		local instance = where :: Instance
		if instance:IsA("BasePart") or instance:IsA("Attachment") then
			anchor = instance
		elseif instance:IsA("Model") then
			anchor = instance.PrimaryPart or instance:FindFirstChildWhichIsA("BasePart", true)
		end
	end
	if anchor == nil then
		return nil, nil
	end
	local range = def.range or DEFAULT_RANGE
	local emitter = Instance.new("AudioEmitter")
	emitter.Name = "SfxEmitter"
	emitter.AudioInteractionGroup = GROUP .. def.bus
	emitter.DistanceAttenuationMode = Enum.DistanceAttenuationMode.InverseTapered
	emitter.DistanceAttenuationBounds = NumberRange.new(range[1], range[2])
	emitter.Parent = anchor
	return emitter, point
end

-- Builds and starts one play. Returns its AudioPlayer and a cleanup.
local function start(
	name: string,
	def: SoundList.Def,
	where: Where?,
	options: Options?,
	looped: boolean
): (AudioPlayer?, (() -> ())?)
	local root = folder
	if root == nil then
		return nil, nil
	end
	local clip = pickClip(name, def)
	local player = newPlayer(def, clip, options, looped)
	local parts: { Instance } = { player }
	if where ~= nil and not FLAT[def.bus] then
		local emitter, point = newEmitter(def, where)
		if emitter == nil then
			player:Destroy()
			return nil, nil
		end
		player.Parent = emitter
		wire(player, emitter, player)
		table.insert(parts, emitter)
		if point then
			table.insert(parts, point)
		end
	else
		player.Parent = root
		wire(player, faders[def.bus], player)
	end
	playing[name] = (playing[name] or 0) + 1
	local done = false
	local function cleanup()
		if done then
			return
		end
		done = true
		playing[name] = math.max(0, (playing[name] or 1) - 1)
		for _, part in parts do
			part:Destroy()
		end
	end
	return player, cleanup
end

local function play(name: string, where: Where?, options: Options?)
	local def = lookup(name)
	if def == nil or folder == nil then
		return
	end
	if where ~= nil and not FLAT[def.bus] and not inRange(def, where) then
		return
	end
	if not allowed(name, def) then
		return
	end
	local function go()
		local player, cleanup = start(name, def, where, options, false)
		if player == nil or cleanup == nil then
			return
		end
		player.Ended:Once(cleanup)
		task.delay(CLEANUP_AFTER, cleanup)
		player:Play()
	end
	local wait = if options then options.delay else nil
	if wait and wait > 0 then
		task.delay(wait, go)
	else
		go()
	end
end

-- Plays `name` flat: the same wherever you are (UI, and a few others).
function Sfx.play(name: string, options: Options?)
	play(name, nil, options)
end

-- Plays `name` in the world at a part, attachment, model or point. It
-- follows a part it's on as it moves.
function Sfx.playAt(name: string, where: Where, options: Options?)
	play(name, where, options)
end

local function stoppedLoop(): Loop
	return {
		stop = function(_fade: number?) end,
		setVolume = function(_volume: number, _fade: number?) end,
		setPitch = function(_pitch: number) end,
		isPlaying = function()
			return false
		end,
	}
end

-- Starts `name` looping, at `where` (nil: flat). Returns a handle to fade
-- it, change it and stop it. A loop isn't skipped for being far away:
-- whoever starts it decides when (Ambience starts and stops its own by
-- distance).
function Sfx.loop(name: string, where: Where?, options: Options?): Loop
	local def = lookup(name)
	if def == nil or folder == nil then
		return stoppedLoop()
	end
	-- Built at its full level first, to know what setVolume(1) means.
	local player, cleanup = start(name, def, where, {
		pitch = if options then options.pitch else nil,
	}, true)
	if player == nil or cleanup == nil then
		return stoppedLoop()
	end
	local base = player.Volume
	if options and options.volume then
		player.Volume = math.clamp(base * options.volume, 0, MAX_VOLUME)
	end
	local active = true
	local function fadeTo(volume: number, seconds: number?, after: (() -> ())?)
		fades[player] = nil
		if seconds == nil or seconds <= 0 then
			player.Volume = volume
			if after then
				after()
			end
			return
		end
		fades[player] = {
			from = player.Volume,
			to = volume,
			started = os.clock(),
			seconds = seconds,
			after = after,
		}
	end
	-- Start somewhere along a long loop, so two beds don't start in step.
	task.spawn(function()
		local waited = 0
		while active and not player.IsReady and waited < 10 do
			waited += task.wait(0.1)
		end
		local region = player.PlaybackRegion
		local whole = region.Min <= 0 and region.Max >= player.TimeLength
		if active and player.IsReady and whole and player.TimeLength > 8 then
			player.TimePosition = random:NextNumber(0, player.TimeLength * 0.7)
		end
	end)
	player:Play()
	return {
		stop = function(fade: number?)
			if not active then
				return
			end
			active = false
			fadeTo(0, fade, function()
				fades[player] = nil
				cleanup()
			end)
		end,
		setVolume = function(volume: number, fade: number?)
			if active then
				fadeTo(math.clamp(base * volume, 0, MAX_VOLUME), fade)
			end
		end,
		setPitch = function(pitch: number)
			if active then
				player.PlaybackSpeed = pitch
			end
		end,
		isPlaying = function()
			return active
		end,
	}
end

return Sfx
