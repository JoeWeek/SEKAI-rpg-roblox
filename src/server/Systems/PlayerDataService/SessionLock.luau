--!strict
-- Session locking: the rules for the DataStore UpdateAsync callbacks.
--
-- Only one server may own an account's save at a time. Without this, a
-- player who hops servers before the old server finishes saving can lose
-- progress or duplicate items (a classic exploit). The lock is stored next
-- to the profile:
--
--   { profile = <AccountProfile>, lock = { jobId, sessionId, placeId, time }?, savedAt }
--
--   * claim: take the lock if it's free, ours, or stale (its server stopped
--     refreshing it, e.g. crashed). Otherwise report "locked" and write nothing.
--   * save: only writes while our session still owns the lock. Refreshes the
--     lock time (autosave) or clears it (release on leave/shutdown).
--
-- These functions are pure (no DataStore calls, no yielding), because
-- UpdateAsync callbacks must not yield and may run more than once.

local Schema = require(script.Parent.Schema)

export type Lock = {
	jobId: string, -- server that owns the save
	sessionId: string, -- unique per load, so a late save from an old session can't clobber a new one
	placeId: number,
	time: number, -- os.time() when last refreshed
}

export type Record = {
	profile: any,
	lock: Lock?,
	savedAt: number,
}

export type ClaimResult = "claimed" | "locked" | "newerVersion" | "corrupt"
export type SaveResult = "saved" | "lockLost"

local SessionLock = {}

local function isLock(value: unknown): boolean
	if typeof(value) ~= "table" then
		return false
	end
	local lock = value :: { [any]: any }
	return typeof(lock.jobId) == "string"
		and typeof(lock.sessionId) == "string"
		and typeof(lock.time) == "number"
end

-- Decides what to write when a server tries to load an account.
-- `stored` is whatever the DataStore holds (nil for a brand-new account).
function SessionLock.claim(stored: unknown, lock: Lock, staleAfter: number): (ClaimResult, Record?)
	local now = lock.time

	if stored == nil then
		return "claimed", { profile = Schema.newProfile(now), lock = lock, savedAt = now }
	end

	if typeof(stored) ~= "table" or typeof((stored :: any).profile) ~= "table" then
		-- Never overwrite data we can't read: that would wipe a real save.
		return "corrupt", nil
	end
	local record = stored :: { [any]: any }

	local current = record.lock
	if isLock(current) then
		local sameServer = current.jobId == lock.jobId
		local fresh = now - current.time < staleAfter
		if not sameServer and fresh then
			return "locked", nil
		end
	end

	local migrated, reason = Schema.migrate(record.profile)
	if migrated == nil then
		if reason == "newerVersion" then
			return "newerVersion", nil
		end
		return "corrupt", nil
	end
	if not Schema.canHold(migrated) then
		return "newerVersion", nil
	end

	return "claimed", { profile = Schema.reconcile(migrated, now), lock = lock, savedAt = now }
end

-- Decides what to write when a server saves an account it has loaded.
-- `profile` should be a copy, since the returned record gets stored.
function SessionLock.save(
	stored: unknown,
	lock: Lock,
	profile: any,
	release: boolean,
	now: number
): (SaveResult, Record?)
	if typeof(stored) ~= "table" then
		return "lockLost", nil
	end
	local current = (stored :: any).lock
	if not isLock(current) or current.sessionId ~= lock.sessionId then
		-- Another server took over (our lock went stale). Its copy is newer.
		return "lockLost", nil
	end

	local newLock: Lock? = nil
	if not release then
		newLock = {
			jobId = lock.jobId,
			sessionId = lock.sessionId,
			placeId = lock.placeId,
			time = now,
		}
	end
	return "saved", { profile = profile, lock = newLock, savedAt = now }
end

return SessionLock
