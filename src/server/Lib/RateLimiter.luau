--!strict
-- Per-player token buckets for remote handlers. Exploiters can fire a
-- remote thousands of times a second; this drops anything over budget.
--
--   if not RateLimiter.allow(player, "Combat", 8, 8) then return end
--
-- `ratePerSecond` tokens refill each second, up to `burst` saved up.

local Players = game:GetService("Players")

type Bucket = { tokens: number, last: number }

local RateLimiter = {}

local buckets: { [Player]: { [string]: Bucket } } = {}

function RateLimiter.allow(
	player: Player,
	key: string,
	ratePerSecond: number,
	burst: number
): boolean
	local now = os.clock()
	local playerBuckets = buckets[player]
	if playerBuckets == nil then
		playerBuckets = {}
		buckets[player] = playerBuckets
	end
	local bucket = playerBuckets[key]
	if bucket == nil then
		bucket = { tokens = burst, last = now }
		playerBuckets[key] = bucket
	end
	bucket.tokens = math.min(burst, bucket.tokens + (now - bucket.last) * ratePerSecond)
	bucket.last = now
	if bucket.tokens < 1 then
		return false
	end
	bucket.tokens -= 1
	return true
end

Players.PlayerRemoving:Connect(function(player)
	buckets[player] = nil
end)

return RateLimiter
