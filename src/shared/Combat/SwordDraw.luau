--!strict
-- The Warrior's sword draw: an animation made in Moon Animator 2, used
-- exactly as uploaded. The character reaches across for the hilt; at the
-- "drawsword" marker the sword moves from the sheath into the right hand,
-- then the animation pulls it out and ends in a fighting stance.
--
-- The sheath is placed so the hilt sits where the hand is at that marker
-- (see Server/Systems/EquipmentService/DrawPose), so the switch can't be
-- seen.

local AnimEvents = require(script.Parent.AnimEvents)

local SwordDraw = {}

SwordDraw.ANIMATION_ID = "rbxassetid://84057163982442"
-- Marker where the hand closes on the hilt.
SwordDraw.DRAW_EVENT = "drawsword"
-- Animation length in seconds, used until the animation has loaded.
SwordDraw.LENGTH = 0.5
-- Blend-in time when it starts playing. Keep it shorter than the time to
-- the marker (0.13s), so the hand is fully on the animation by then.
SwordDraw.FADE_IN = 0.1
-- The body part the sheath hangs from.
SwordDraw.SHEATH_ANCHOR = "LowerTorso"

-- Moon Animator 2 exports each event as a KeyframeMarker named "EventName"
-- with the event as its value ("Drawsword"), and sometimes as a keyframe
-- name too. Case doesn't matter. See AnimEvents.
SwordDraw.isEvent = AnimEvents.isEvent

-- Calls `callback` (once) when the track reaches the event's marker.
-- Returns the connections so the caller can disconnect them.
SwordDraw.onEvent = AnimEvents.onEvent

return SwordDraw
