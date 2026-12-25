--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")

local FighterAnimator = require(script:WaitForChild("FighterAnimator"))
local FighterController = require(script:WaitForChild("FighterController"))
local HUD = require(script:WaitForChild("HUD"))
local Input = require(script:WaitForChild("Input"))
local SelectScreen = require(script:WaitForChild("SelectScreen"))
local Types = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Types"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("Remotes")

local snapshot: Types.Snapshot? = nil

-- The player list sits on top of the opponent's stamina bar.
StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)

local hud = HUD.new(playerGui)
local select = SelectScreen.new(playerGui, function(boxerId: string, mode: string)
	remotes.SelectBoxer:FireServer(boxerId, mode)
end)

remotes:WaitForChild("Snapshot").OnClientEvent:Connect(function(snap: Types.Snapshot)
	if snapshot == nil or snapshot.phase ~= snap.phase then
		-- Chat overlaps the boxer cards, so it is only up outside the select screen.
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Chat, snap.phase ~= "select")
	end
	snapshot = snap
	FighterAnimator.sync(snap)
	select.update(snap)
end)

remotes:WaitForChild("Hit").OnClientEvent:Connect(function(event: Types.ExchangeSnap)
	hud.hit(event)
	FighterController.shake(event)
end)

Input.start(
	{
		CombatInput = remotes:WaitForChild("CombatInput"),
		GetUpPress = remotes:WaitForChild("GetUpPress"),
	},
	hud.buttons,
	function(): boolean
		return snapshot ~= nil and snapshot.phase == "fight" and snapshot.you ~= nil
	end,
	function(): boolean
		local getUp = snapshot and snapshot.getUp
		return getUp ~= nil and getUp.userId == player.UserId
	end,
	function(dir: Vector3)
		-- Only predict a step the server will start right away. Buffered ones play when it confirms them.
		local you = snapshot and snapshot.you
		if you and you.stamina > 0 and (you.state == "idle" or you.state == "block") then
			FighterController.predictStep(dir)
		end
	end
)

FighterAnimator.start()

RunService.RenderStepped:Connect(function(dt)
	FighterController.update(dt, snapshot)
	FighterController.camera(snapshot, dt)
	hud.update(snapshot, dt)
end)
