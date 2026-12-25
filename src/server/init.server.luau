local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(script:WaitForChild("Arena"))
local Ring = require(script:WaitForChild("Ring"))
local MatchService = require(script:WaitForChild("MatchService"))

local folder = Instance.new("Folder")
folder.Name = "Remotes"
folder.Parent = ReplicatedStorage

local function remote(name: string): RemoteEvent
	local event = Instance.new("RemoteEvent")
	event.Name = name
	event.Parent = folder
	return event
end

Arena.build()
Ring.build()

local match = MatchService.new({
	CombatInput = remote("CombatInput"),
	SelectBoxer = remote("SelectBoxer"),
	GetUpPress = remote("GetUpPress"),
	Snapshot = remote("Snapshot"),
	Hit = remote("Hit"),
})

match:run()
