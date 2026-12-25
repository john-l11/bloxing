local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Director = require(script:WaitForChild("Director"))
local Profiles = require(script:WaitForChild("Profiles"))
local Purchases = require(script:WaitForChild("Purchases"))

local folder = Instance.new("Folder")
folder.Name = "Remotes"

local remotes = {}
for _, name in {
	"CombatInput",
	"SelectBoxer",
	"GetUpPress",
	"Snapshot",
	"Hit",
	"LobbyAction",
	"LobbyState",
	"OpenPanel",
	"Notice",
} do
	local event = Instance.new("RemoteEvent")
	event.Name = name
	event.Parent = folder
	remotes[name] = event
end
folder.Parent = ReplicatedStorage

Profiles.start()
Purchases.start(remotes.Notice)
Director.start(remotes)
