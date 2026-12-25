--!strict

-- Procedural boxing poses. Punches are timed from the same frame data the server
-- uses, so the glove reaches full extension on the first active frame.
-- Legs are left to the regular walk and idle animations.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Gear = require(Shared:WaitForChild("Gear"))
local Types = require(Shared:WaitForChild("Types"))

type Pose = { [string]: CFrame }
type Joint = any -- AnimationConstraint on current avatars, Motor6D on older rigs
type Rig = {
	model: Model,
	joints: { [string]: Joint },
	current: Pose,
	snap: Types.FighterSnap?,
	serial: number,
	moveStart: number,
	won: boolean,
}

local FighterAnimator = {}

local JOINTS = { "Waist", "Neck", "LeftShoulder", "LeftElbow", "RightShoulder", "RightElbow" }

local function rx(degrees: number): CFrame
	return CFrame.Angles(math.rad(degrees), 0, 0)
end
local function ry(degrees: number): CFrame
	return CFrame.Angles(0, math.rad(degrees), 0)
end
local function rz(degrees: number): CFrame
	return CFrame.Angles(0, 0, math.rad(degrees))
end

-- Arms: +X raises forward, elbows: +X bends. Torso and neck: +X leans back, +Y turns left.
local GUARD: Pose = {
	Waist = rx(-6) * ry(-12),
	Neck = ry(12),
	LeftShoulder = rx(58) * rz(10),
	LeftElbow = rx(92),
	RightShoulder = rx(36) * rz(-12),
	RightElbow = rx(122),
}

local function with(changes: Pose): Pose
	local pose = table.clone(GUARD)
	for name, value in changes do
		pose[name] = value
	end
	return pose
end

local BLOCK = with({
	Waist = rx(-14),
	Neck = rx(-10),
	LeftShoulder = rx(74) * rz(16),
	LeftElbow = rx(112),
	RightShoulder = rx(74) * rz(-16),
	RightElbow = rx(112),
})
local BLOCKSTUN = with({
	Waist = rx(4),
	Neck = rx(-6),
	LeftShoulder = rx(66) * rz(18),
	LeftElbow = rx(120),
	RightShoulder = rx(66) * rz(-18),
	RightElbow = rx(120),
})
local HITSTUN = with({
	Waist = rx(18) * ry(16),
	Neck = rx(24) * ry(14),
	LeftShoulder = rx(34) * rz(-18),
	LeftElbow = rx(58),
	RightShoulder = rx(22) * rz(20),
	RightElbow = rx(64),
})
local DOWN: Pose = {
	Waist = rx(4),
	Neck = rx(10) * ry(30),
	LeftShoulder = rz(-64),
	LeftElbow = rx(18),
	RightShoulder = rz(52),
	RightElbow = rx(34),
}
local WIN: Pose = {
	Waist = rx(6),
	Neck = rx(8),
	LeftShoulder = rx(168) * rz(-14),
	LeftElbow = rx(12),
	RightShoulder = rx(168) * rz(14),
	RightElbow = rx(12),
}

-- Select screen: hands a little lower than GUARD, so the face shows.
local PREVIEW = with({
	LeftShoulder = rx(34) * rz(-8),
	LeftElbow = rx(92),
	RightShoulder = rx(18) * rz(10),
	RightElbow = rx(104),
})

local PUNCHES: { [string]: { windup: Pose, strike: Pose } } = {
	jab = {
		windup = with({ Waist = rx(-4) * ry(4), LeftShoulder = rx(44) * rz(6), LeftElbow = rx(112) }),
		strike = with({
			Waist = rx(-8) * ry(-28),
			Neck = ry(28),
			LeftShoulder = ry(28) * rx(94),
			LeftElbow = rx(2),
		}),
	},
	cross = {
		windup = with({ Waist = rx(-4) * ry(-32), Neck = ry(32), RightShoulder = rx(28) * rz(-6), RightElbow = rx(126) }),
		strike = with({
			Waist = rx(-12) * ry(42),
			Neck = ry(-42),
			RightShoulder = ry(-42) * rx(98),
			RightElbow = rx(2),
			LeftShoulder = rx(42) * rz(10),
			LeftElbow = rx(118),
		}),
	},
	hook = {
		windup = with({ Waist = rx(-6) * ry(38), Neck = ry(-38), LeftShoulder = ry(58) * rx(76) * ry(-70), LeftElbow = rx(76) }),
		strike = with({
			Waist = rx(-6) * ry(-48),
			Neck = ry(48),
			LeftShoulder = ry(22) * rx(90) * ry(-84),
			LeftElbow = rx(80),
		}),
	},
}

local rigs: { [number]: Rig } = {}

local function findJoints(model: Model): { [string]: Joint }
	local joints: { [string]: Joint } = {}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("AnimationConstraint") or descendant:IsA("Motor6D") then
			joints[descendant.Name] = descendant
		end
	end
	return joints
end

local function release(rig: Rig)
	for _, name in JOINTS do
		local joint = rig.joints[name]
		if joint and joint.Parent then
			joint.Transform = CFrame.identity
		end
	end
end

local function blend(a: Pose, b: Pose, alpha: number): Pose
	local out: Pose = {}
	for _, name in JOINTS do
		out[name] = a[name]:Lerp(b[name], alpha)
	end
	return out
end

local function punchPose(rig: Rig, snap: Types.FighterSnap): Pose?
	local boxer = Gear.build(snap.boxerId, snap.gloves, snap.shoes)
	local move = boxer and boxer.moves[snap.moveId]
	local punch = PUNCHES[snap.moveId]
	if not move or not punch then
		return nil
	end
	local frame = (os.clock() - rig.moveStart) / Config.FRAME
	if frame < move.startup then
		local alpha = frame / move.startup
		if alpha < 0.5 then
			return blend(GUARD, punch.windup, alpha * 2)
		end
		return blend(punch.windup, punch.strike, ((alpha - 0.5) * 2) ^ 2)
	end
	frame = frame - move.startup
	if frame < move.active then
		return punch.strike
	end
	local back = math.clamp((frame - move.active) / move.recovery, 0, 1)
	return blend(punch.strike, GUARD, back * back * (3 - 2 * back))
end

local function targetPose(rig: Rig): (Pose, number)
	local snap = rig.snap
	if rig.won then
		return WIN, 8
	elseif not snap then
		return GUARD, 12
	elseif snap.state == "down" or snap.state == "getup" then
		return DOWN, 10
	elseif snap.state == "hitstun" then
		return HITSTUN, 40
	elseif snap.state == "blockstun" then
		return BLOCKSTUN, 40
	elseif snap.state == "block" then
		return BLOCK, 26
	end
	local punch = punchPose(rig, snap)
	if punch then
		return punch, 60
	end
	return GUARD, 16
end

-- Which fighters exist and what they are doing, from the latest snapshot.
function FighterAnimator.sync(snap: Types.Snapshot?)
	local seen: { [number]: boolean } = {}
	for _, fighter in if snap then snap.fighters else {} do
		seen[fighter.userId] = true
		local rig = rigs[fighter.userId]
		if not rig or not rig.model:IsDescendantOf(workspace) then
			local model: Model? = nil
			for _, child in workspace:GetChildren() do
				if child:IsA("Model") and child:GetAttribute("BoxerUserId") == fighter.userId then
					model = child
				end
			end
			if not model then
				continue
			end
			rig = {
				model = model,
				joints = findJoints(model),
				current = table.clone(GUARD),
				snap = nil,
				serial = fighter.serial,
				moveStart = 0,
				won = false,
			}
			rigs[fighter.userId] = rig
		end

		if fighter.serial ~= rig.serial then
			rig.serial = fighter.serial
			-- The snapshot can arrive partway through the move, so back-date the start.
			local boxer = Gear.build(fighter.boxerId, fighter.gloves, fighter.shoes)
			local move = boxer and boxer.moves[fighter.moveId]
			local elapsed = fighter.frame
			if move and fighter.state == "active" then
				elapsed = elapsed + move.startup
			elseif move and fighter.state == "recover" then
				elapsed = elapsed + move.startup + move.active
			end
			rig.moveStart = os.clock() - elapsed * Config.FRAME
		end
		rig.snap = fighter
		rig.won = snap ~= nil and snap.phase == "end" and snap.result ~= nil and not snap.result.draw and snap.result.winnerId == fighter.userId
	end

	for userId, rig in rigs do
		if not seen[userId] then
			release(rig)
			rigs[userId] = nil
		end
	end
end

function FighterAnimator.start()
	-- The Animator writes Transform before PreSimulation. These joints are overwritten outright.
	RunService.PreSimulation:Connect(function(dt)
		for _, rig in rigs do
			-- Joints can replicate after the model does.
			if not rig.joints.RightShoulder then
				rig.joints = findJoints(rig.model)
			end
			local target, rate = targetPose(rig)
			local alpha = 1 - math.exp(-rate * dt)
			for _, name in JOINTS do
				rig.current[name] = rig.current[name]:Lerp(target[name], alpha)
				local joint = rig.joints[name]
				if joint and joint.Parent then
					joint.Transform = rig.current[name]
				end
			end
		end
	end)
end

-- Places the parts of a model that is not being simulated (a ViewportFrame preview) in a guard pose.
-- Returns false if the avatar is not whole yet, which happens while it is still loading.
function FighterAnimator.poseStatic(model: Model): boolean
	local root = model:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return false
	end
	root.CFrame = CFrame.identity
	local joints = findJoints(model)
	local placed: { [Instance]: boolean } = { [root] = true }
	local progress = true
	while progress do
		progress = false
		for name, joint in joints do
			local parent, child = joint.Part0, joint.Part1
			if parent and child and placed[parent] and not placed[child] then
				child.CFrame = parent.CFrame * joint.C0 * (PREVIEW[name] or CFrame.identity) * joint.C1:Inverse()
				placed[child] = true
				progress = true
			end
		end
	end
	for _, weld in model:GetDescendants() do
		if weld:IsA("Weld") and weld.Part0 and weld.Part1 then
			if placed[weld.Part1] and not placed[weld.Part0] then
				weld.Part0.CFrame = weld.Part1.CFrame * weld.C1 * weld.C0:Inverse()
			elseif placed[weld.Part0] and not placed[weld.Part1] then
				weld.Part1.CFrame = weld.Part0.CFrame * weld.C0 * weld.C1:Inverse()
			end
		elseif weld:IsA("RigidConstraint") and weld.Attachment0 and weld.Attachment1 then
			-- Current avatars attach accessories this way.
			local a, b = weld.Attachment0, weld.Attachment1
			local partA, partB = a.Parent, b.Parent
			if partA and partB and partA:IsA("BasePart") and partB:IsA("BasePart") then
				if placed[partA] and not placed[partB] then
					partB.CFrame = partA.CFrame * a.CFrame * b.CFrame:Inverse()
				elseif placed[partB] and not placed[partA] then
					partA.CFrame = partB.CFrame * b.CFrame * a.CFrame:Inverse()
				end
			end
		end
	end
	for _, name in { "Head", "LeftHand", "RightHand", "LeftFoot", "RightFoot" } do
		local part = model:FindFirstChild(name)
		if not part or not placed[part] then
			return false
		end
	end
	return true
end

return FighterAnimator
