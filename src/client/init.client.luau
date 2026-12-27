--!strict

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")

local ControlsMenu = require(script:WaitForChild("ControlsMenu"))
local FighterAnimator = require(script:WaitForChild("FighterAnimator"))
local FighterController = require(script:WaitForChild("FighterController"))
local HitSounds = require(script:WaitForChild("HitSounds"))
local HUD = require(script:WaitForChild("HUD"))
local Input = require(script:WaitForChild("Input"))
local LobbyUI = require(script:WaitForChild("LobbyUI"))
local SelectScreen = require(script:WaitForChild("SelectScreen"))
local Types = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Types"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("Remotes")

local snapshot: Types.Snapshot? = nil

local lobbyAction = remotes:WaitForChild("LobbyAction")
local function act(action: string, value: any)
	lobbyAction:FireServer(action, value)
end

-- The server lights the plaza. In a ring, this client switches to indoor light.
local INDOOR = {
	ClockTime = 0,
	Brightness = 1,
	Ambient = Color3.fromRGB(138, 130, 142),
	OutdoorAmbient = Color3.fromRGB(138, 130, 142),
	EnvironmentDiffuseScale = 0.2,
}
local outdoor: { [string]: any } = {}
for name in INDOOR do
	outdoor[name] = (Lighting :: any)[name]
end

local hud = HUD.new(playerGui, act)
local lobby = LobbyUI.new(playerGui, act)
local controls = ControlsMenu.new(playerGui, lobby.cover, function(layout)
	remotes.SaveControls:FireServer(layout)
end)
local select = SelectScreen.new(playerGui, function(boxerId: string, gloves: string, shoes: string, level: string)
	remotes.SelectBoxer:FireServer(boxerId, gloves, shoes, level)
end, function()
	act("leave", nil)
end)

local function phaseChanged(snap: Types.Snapshot?)
	for name, value in if snap then INDOOR else outdoor do
		(Lighting :: any)[name] = value
	end
	controls.allow(snap == nil)
	lobby.setInMatch(snap ~= nil)
end
StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)

-- A nil snapshot means the match is over and we are back in the lobby.
remotes:WaitForChild("Snapshot").OnClientEvent:Connect(function(snap: Types.Snapshot?)
	local before = snapshot and snapshot.phase
	snapshot = snap
	if before ~= (snap and snap.phase) then
		phaseChanged(snap)
	end
	FighterAnimator.sync(snap)
	HitSounds.sync(snap)
	select.update(snap)
end)
remotes:WaitForChild("LobbyState").OnClientEvent:Connect(function(state: Types.LobbySnap)
	controls.allow(snapshot == nil and state.offer == nil)
	lobby.setState(state)
end)
remotes:WaitForChild("OpenPanel").OnClientEvent:Connect(function(name: string)
	controls.close()
	lobby.open(name)
end)
remotes:WaitForChild("Notice").OnClientEvent:Connect(lobby.notice)

remotes:WaitForChild("Hit").OnClientEvent:Connect(function(event: Types.ExchangeSnap)
	hud.hit(event)
	FighterController.shake(event)
	HitSounds.hit(event)
end)

Input.start(
	{
		CombatInput = remotes:WaitForChild("CombatInput"),
		GetUpPress = remotes:WaitForChild("GetUpPress"),
	},
	hud.buttons,
	function(): boolean
		return snapshot ~= nil and snapshot.you ~= nil
	end,
	function(): boolean
		return snapshot ~= nil and snapshot.phase == "fight" and snapshot.you ~= nil
	end,
	function(): boolean
		local getUp = snapshot and snapshot.getUp
		return getUp ~= nil and getUp.userId == player.UserId
	end,
	function(): boolean
		return snapshot ~= nil and snapshot.mode == "training" and snapshot.phase == "fight"
	end,
	function(dir: Vector3)
		-- Only predict a step the server will start right away. Buffered ones play when it confirms them.
		local you = snapshot and snapshot.you
		if you and you.stamina > 0 and (you.state == "idle" or you.state == "block") then
			FighterController.predictStep(dir)
		end
	end,
	hud.training
)

FighterAnimator.start()
HitSounds.start()

RunService.RenderStepped:Connect(function(dt)
	FighterController.update(dt, snapshot)
	FighterController.camera(snapshot, dt)
	hud.update(snapshot, dt)
	lobby.step()
end)
