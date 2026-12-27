--!strict

-- The grunts boxers make when they get hit. Each kind of hit has its own group,
-- and one sound from that group is picked at random every time.

local ContentProvider = game:GetService("ContentProvider")
local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Types"))

local HitSounds = {}

-- Paste the asset ids here after uploading the files in sound-samples/grunts/approved.
-- An id of 0 is skipped, so a missing sound is just silent.
local SOUNDS: { [string]: { number } } = {
	light = {
		0, -- light-B
		0, -- light-C
	},
	heavy = {
		0, -- heavy-A
		0, -- heavy-B
	},
	body = {
		0, -- body-A
		0, -- body-B
	},
	knockdown = {
		0, -- knockdown-A
		0, -- knockdown-D
	},
}

-- Which group each punch uses.
local GROUP_FOR: { [string]: string } = {
	jab = "light",
	cross = "heavy",
	hook = "heavy",
	lowJab = "body",
	lowCross = "body",
}

local VOLUME = 0.7
-- Each grunt is played up to this much higher or lower, so repeats sound less alike.
local PITCH_CHANGE = 0.06

local ready: { [string]: { Sound } } = {}
-- The grunt each boxer is making right now. A new one cuts it off: nobody has two voices.
local playing: { [number]: Sound } = {}
local wasDown: { [number]: boolean } = {}

local function rootOf(userId: number): BasePart?
	for _, child in workspace:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("BoxerUserId") == userId then
			return child:FindFirstChild("HumanoidRootPart") :: BasePart?
		end
	end
	return nil
end

local function play(group: string, userId: number)
	local choices = ready[group]
	local root = rootOf(userId)
	if not choices or #choices == 0 or not root then
		return
	end
	local old = playing[userId]
	if old then
		old:Destroy()
	end
	local sound = choices[math.random(#choices)]:Clone()
	sound.PlaybackSpeed = 1 + (math.random() * 2 - 1) * PITCH_CHANGE
	sound.Parent = root
	playing[userId] = sound
	sound.Ended:Once(function()
		if playing[userId] == sound then
			playing[userId] = nil
		end
		sound:Destroy()
	end)
	sound:Play()
end

-- A punch landed. Blocked punches get no grunt.
function HitSounds.hit(event: Types.ExchangeSnap)
	if event.blocked or wasDown[event.defenderId] then
		return
	end
	local group = if event.counter and event.moveId == "jab" then "heavy" else GROUP_FOR[event.moveId]
	if group then
		play(group, event.defenderId)
	end
end

-- Watches for boxers going down. A nil snapshot means we are back in the lobby.
function HitSounds.sync(snap: Types.Snapshot?)
	if not snap then
		table.clear(wasDown)
		table.clear(playing)
		return
	end
	for _, fighter in snap.fighters do
		local down = fighter.state == "down"
		if down and not wasDown[fighter.userId] then
			play("knockdown", fighter.userId)
		end
		wasDown[fighter.userId] = down
	end
end

function HitSounds.start()
	local folder = Instance.new("Folder")
	folder.Name = "HitSounds"
	folder.Parent = SoundService
	local all: { Instance } = {}
	for group, ids in SOUNDS do
		ready[group] = {}
		for _, id in ids do
			if id ~= 0 then
				local sound = Instance.new("Sound")
				sound.Name = group
				sound.SoundId = "rbxassetid://" .. id
				sound.Volume = VOLUME
				sound.RollOffMinDistance = 20
				sound.RollOffMaxDistance = 120
				sound.Parent = folder
				table.insert(ready[group], sound)
				table.insert(all, sound)
			end
		end
	end
	-- Load them now, so the first punch isn't silent.
	task.spawn(function()
		ContentProvider:PreloadAsync(all)
	end)
end

return HitSounds
