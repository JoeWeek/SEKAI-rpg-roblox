--!strict
-- Minimal typed signal for module-to-module events on the same side
-- (server systems talking to each other, or client controllers).
--
--   local changed = Signal.new() :: Signal.Signal<Player, number>
--   local disconnect = changed:connect(function(player, value) ... end)
--   changed:fire(player, 5)
--   disconnect()
--
-- Each listener runs in its own thread (task.spawn), so one listener that
-- errors or yields can't break the others or the code that fired.

export type Signal<T...> = {
	connect: (self: Signal<T...>, callback: (T...) -> ()) -> () -> (),
	fire: (self: Signal<T...>, T...) -> (),
}

local Signal = {}

function Signal.new<T...>(): Signal<T...>
	local listeners: { [{}]: (T...) -> () } = {}

	local signal = {}

	function signal.connect(_self: Signal<T...>, callback: (T...) -> ()): () -> ()
		local key = {}
		listeners[key] = callback
		return function()
			listeners[key] = nil
		end
	end

	function signal.fire(_self: Signal<T...>, ...: T...)
		for _, callback in table.clone(listeners) do
			task.spawn(callback, ...)
		end
	end

	return signal :: Signal<T...>
end

return Signal
