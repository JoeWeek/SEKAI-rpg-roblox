--!strict
-- QuestBoardService: the "Read notices" prompt on the village quest board.
--
-- The board is Workspace.Buildings.QuestBoard (its QuestPanel part), or any
-- BasePart tagged "QuestBoard". Using it sends QuestBoardEvent ("open",
-- board) to that player, and their client shows the board up close
-- (Client/Controllers/QuestBoardController): today's daily jobs and who in
-- the village needs a hand. Taking a job goes through QuestService, which
-- checks with isNear that you're at a board.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local TAG = "QuestBoard"
local HOLD_TIME = 0.3
local REACH = 30 -- studs from a board that still count as standing at it

local QuestBoardService = {}

local boardEvent: RemoteEvent
local boards: { [BasePart]: boolean } = {}

local function addBoard(board: Instance)
	if not board:IsA("BasePart") or boards[board] then
		return
	end
	boards[board] = true
	local old = board:FindFirstChild("BoardPrompt")
	if old then
		old:Destroy()
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "BoardPrompt"
	prompt.ActionText = "Read notices"
	prompt.ObjectText = "Quest Board"
	prompt.KeyboardKeyCode = Config.INTERACT.KEY
	prompt:AddTag(Config.INTERACT.TAG)
	prompt.GamepadKeyCode = Config.INTERACT.GAMEPAD_KEY
	prompt.MaxActivationDistance = Config.INTERACT.DISTANCE
	prompt.HoldDuration = HOLD_TIME
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Parent = board
	prompt.Triggered:Connect(function(player)
		boardEvent:FireClient(player, "open", board)
	end)
end

-- Whether the player is standing at a quest board.
function QuestBoardService.isNear(player: Player): boolean
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if root == nil or not root:IsA("BasePart") then
		return false
	end
	for board in boards do
		if (board.Position - root.Position).Magnitude <= REACH then
			return true
		end
	end
	return false
end

function QuestBoardService.init()
	boardEvent = Remotes.get("QuestBoardEvent")
end

function QuestBoardService.start()
	local buildings = Workspace:WaitForChild("Buildings", 10)
	local model = if buildings then buildings:FindFirstChild("QuestBoard") else nil
	local panel = if model then model:FindFirstChild("QuestPanel", true) else nil
	if panel then
		addBoard(panel)
	end
	for _, tagged in CollectionService:GetTagged(TAG) do
		addBoard(tagged)
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(addBoard)
	if panel == nil and #CollectionService:GetTagged(TAG) == 0 then
		warn("[QuestBoard] no board found (Buildings.QuestBoard.QuestPanel)")
	end
end

return QuestBoardService
