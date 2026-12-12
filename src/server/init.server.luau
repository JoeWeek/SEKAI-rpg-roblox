--!strict
-- SEKAI server entry point. Two-phase bootstrap: every system in Systems/
-- gets init() first (set up, no yielding), then start() (may yield).
-- Add a system by dropping a ModuleScript into Systems/.

local Types = require(game:GetService("ReplicatedStorage").Shared.Types)

local systemsFolder = script:WaitForChild("Systems")

local systems: { [string]: Types.Module } = {}
for _, child in systemsFolder:GetChildren() do
	if child:IsA("ModuleScript") then
		systems[child.Name] = (require :: any)(child)
	end
end

for name, system in systems do
	if system.init then
		debug.setmemorycategory(name)
		system.init()
	end
end
debug.resetmemorycategory()

for _, system in systems do
	if system.start then
		task.spawn(system.start)
	end
end

print("[SEKAI] server started")
