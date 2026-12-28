--!strict
-- CoinService: each character's coins. They're saved with the character
-- (Types.CharacterData.coins) and shown in the Inventory through the player
-- attribute "Coins".
--
--   CoinService.add(player, 500)
--   if CoinService.spend(player, 40) then ... end

local PlayerDataService = require(script.Parent.PlayerDataService)

local CoinService = {}

local function publish(player: Player)
	local character = PlayerDataService.getActiveCharacter(player)
	player:SetAttribute("Coins", if character then character.coins else nil)
end

function CoinService.get(player: Player): number
	local character = PlayerDataService.getActiveCharacter(player)
	return if character then character.coins else 0
end

-- Gives `amount` whole coins. False if their save isn't loaded.
function CoinService.add(player: Player, amount: number): boolean
	local character = PlayerDataService.getActiveCharacter(player)
	local whole = math.floor(amount)
	if
		not PlayerDataService.isLoaded(player)
		or character == nil
		or whole ~= whole
		or whole < 1
	then
		return false
	end
	character.coins += whole
	publish(player)
	return true
end

-- Takes `amount` whole coins. False (and nothing taken) if they have fewer.
function CoinService.spend(player: Player, amount: number): boolean
	local character = PlayerDataService.getActiveCharacter(player)
	local whole = math.floor(amount)
	if
		not PlayerDataService.isLoaded(player)
		or character == nil
		or whole ~= whole
		or whole < 1
		or character.coins < whole
	then
		return false
	end
	character.coins -= whole
	publish(player)
	return true
end

function CoinService.init()
	PlayerDataService.activeCharacterChanged:connect(publish)
end

return CoinService
