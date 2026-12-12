--!strict
-- In-memory stand-in for a DataStore. Used only in Studio when the place
-- can't reach real DataStores (unpublished place, or Game Settings >
-- Security > "Enable Studio Access to API Services" is off).
-- Nothing persists after the playtest stops.
--
-- Values go through JSON on the way in and out, like the real thing, so
-- data that can't be saved (Instances, NaN, mixed tables) shows up in Studio.

local HttpService = game:GetService("HttpService")

-- The part of the DataStore API that PlayerDataService uses.
export type Store = {
	UpdateAsync: (self: Store, key: string, transform: (any, any) -> ...any) -> ...any,
}

local MockDataStore = {}

function MockDataStore.new(): Store
	local data: { [string]: string } = {}

	local store = {}

	function store.UpdateAsync(_self: Store, key: string, transform: (any, any) -> ...any): any
		task.wait(0.05) -- real calls yield, so code must cope with that
		local saved = data[key]
		local old = if saved then HttpService:JSONDecode(saved) else nil
		local new = transform(old, nil)
		if new == nil then
			return old
		end
		data[key] = HttpService:JSONEncode(new)
		return HttpService:JSONDecode(data[key])
	end

	return store :: any
end

return MockDataStore
