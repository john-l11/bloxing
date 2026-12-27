--!strict
-- Each player's computer moves its own boxer and the server only hears where it is, so a cheater can
-- claim to be anywhere. This puts a boxer back when it moved further than any boxer could.

local Combat = require(script.Parent:WaitForChild("Combat"))

local MoveCheck = {}

-- Studs per second a boxer may keep up. The fastest honest one is Longarm stepping back to back: 7.5 studs
-- every 11 frames, so 41. Walking tops out at 22.4 (Buzzsaw in Fleet Feet).
local MAX_SPEED = 60
-- Studs a boxer may save up while standing still or moving slower. With lag, positions arrive late and all
-- at once, so this covers about 0.5 seconds of nonstop steps, or 0.9 of walking. It also covers walking on
-- into a step before the server answers, and being pushed out of the other boxer (MIN_GAP on the client).
local MAX_SAVED = 20
-- After being put back, how close a boxer must be to that spot before the server believes it again. Until
-- then, what arrives was sent before the player's computer heard about it.
local BACK_IN_PLACE = 8

export type Track = {
	spot: Vector3, -- The last position the server believed.
	-- Where it last was with nothing to explain. A teleport arrives as a few big moves, and the first of
	-- those still pass, so putting it back at spot would leave it halfway.
	safe: Vector3,
	saved: number,
	returning: boolean,
}

function MoveCheck.new(spot: Vector3): Track
	return { spot = spot, safe = spot, saved = MAX_SAVED, returning = false }
end

-- Call before any hits are checked. Returns true when the boxer was put back.
function MoveCheck.update(track: Track, fighter: Combat.Fighter, dt: number): boolean
	local position = fighter.root.Position
	track.saved = math.min(MAX_SAVED, track.saved + MAX_SPEED * dt)
	if track.saved == MAX_SAVED and not track.returning then
		track.safe = track.spot
	end

	-- Height is left out: falling, and being lifted back into the ring, are no cheat.
	local moved = Vector3.new(position.X - track.spot.X, 0, position.Z - track.spot.Z).Magnitude
	local allowed = if track.returning then BACK_IN_PLACE else track.saved
	-- A made-up position can also be "not a number", which is never <= anything.
	if moved <= allowed then
		track.saved = if track.returning then MAX_SAVED else track.saved - moved
		track.returning = false
		track.spot = position
		return false
	end

	track.returning = true
	track.spot = track.safe
	fighter.root.CFrame = CFrame.new(track.spot) * fighter.root.CFrame.Rotation
	fighter.root.AssemblyLinearVelocity = Vector3.zero
	return true
end

return MoveCheck
