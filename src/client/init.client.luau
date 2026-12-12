--!strict
-- SEKAI client entry point. Same two-phase bootstrap as the server:
-- init() every controller in Controllers/, then start() them.

local Types =
	require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Types"))

local controllersFolder = script:WaitForChild("Controllers")

local controllers: { [string]: Types.Module } = {}
for _, child in controllersFolder:GetChildren() do
	if child:IsA("ModuleScript") then
		controllers[child.Name] = (require :: any)(child)
	end
end

for _, controller in controllers do
	if controller.init then
		controller.init()
	end
end

for _, controller in controllers do
	if controller.start then
		task.spawn(controller.start)
	end
end

print("[SEKAI] client started")
