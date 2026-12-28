--!strict
-- QuestState: your quests and daily jobs on this client. The server owns
-- them (QuestService) and sends all of them after every change.
--
--   QuestState.start()          connect to the server (from a controller's start)
--   QuestState.data()           the current quests (read only; ask Shared/
--                               Quests/QuestLogic what they mean)
--   QuestState.changed          fires after they change
--   QuestState.happened         (kind, ...) news to show: "accepted", "ready",
--                               "completed", "jobTaken", "jobDone", "jobsDone"
--   QuestState.track(questId)   point the marker at a quest ("" = the story)
--   QuestState.takeJob(jobId)   take a daily job (standing at the board)
--   QuestState.jobsToday()      today's three
--   QuestState.targetOf(where)  where an objective's `where` is in the world

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Signal = require(ReplicatedStorage.Shared.Signal)
local Types = require(ReplicatedStorage.Shared.Types)
local NpcDefs = require(ReplicatedStorage.Shared.Npc.NpcDefs)
local DailyJobs = require(ReplicatedStorage.Shared.Quests.DailyJobs)
local QuestLogic = require(ReplicatedStorage.Shared.Quests.QuestLogic)
local Landmarks = require(ReplicatedStorage.Shared.World.Landmarks)

local NPC_RADIUS = 12 -- studs: this close to an NPC, you've arrived

local QuestState = {}

QuestState.changed = Signal.new() :: Signal.Signal<()>
QuestState.happened = Signal.new() :: Signal.Signal<string, any, any>

local data: Types.QuestData = QuestLogic.empty()
local request: RemoteEvent? = nil
local started = false

local function send(kind: string, arg: string?)
	local remote = request
	if remote then
		remote:FireServer(kind, arg)
	end
end

local function onEvent(kind: unknown, a: any, b: any)
	if kind == "sync" and typeof(a) == "table" then
		data = a
		QuestState.changed:fire()
	elseif typeof(kind) == "string" then
		QuestState.happened:fire(kind, a, b)
	end
end

function QuestState.start()
	if started then
		return
	end
	started = true
	Remotes.get("QuestEvent").OnClientEvent:Connect(onEvent)
	request = Remotes.get("QuestRequest")
	send("sync")
end

function QuestState.data(): Types.QuestData
	return data
end

function QuestState.track(questId: string)
	if data.tracked ~= questId then
		data.tracked = questId -- shows straight away; the server's copy follows
		QuestState.changed:fire()
		send("track", questId)
	end
end

function QuestState.takeJob(jobId: string)
	send("takeJob", jobId)
end

function QuestState.jobsToday(): { DailyJobs.Job }
	return DailyJobs.forDay(DailyJobs.today())
end

-- Where `where` (an NpcId or a Landmarks spot) is, and how close counts as
-- being there.
function QuestState.targetOf(where: string): (Vector3?, number)
	local npc = NpcDefs.get(where)
	if npc then
		local folder = Workspace:FindFirstChild("NPCs")
		local stands = if folder then folder:GetAttribute(`At_{where}`) else nil
		return if typeof(stands) == "Vector3" then stands else npc.at, NPC_RADIUS
	end
	local spot = Landmarks.spot(where)
	if spot then
		return spot.at, spot.radius
	end
	return nil, 0
end

return QuestState
