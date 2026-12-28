--!strict
-- The rules for character names, shared so the creation screen can say
-- what's wrong while you type and the server can check the same thing.
--
-- Letters (accented ones too) with single spaces, hyphens or apostrophes
-- between them, 3 to 16 characters: "Kaya", "Sir Lupus", "D'Arvit". No
-- digits or symbols. Two characters may share a name.
--
-- This is only about the shape. What it says goes through Roblox's text
-- filter on the server (CharacterSelectService).

local CharacterNames = {}

CharacterNames.MIN = 3
CharacterNames.MAX = 16

-- Letters outside ASCII that are allowed: Latin with accents, minus the
-- two maths signs in the middle of that range.
local ACCENTED_FROM, ACCENTED_TO = 0xC0, 0x24F
local TIMES, DIVIDE = 0xD7, 0xF7

local function isLetter(code: number): boolean
	return (code >= 65 and code <= 90)
		or (code >= 97 and code <= 122)
		or (code >= ACCENTED_FROM and code <= ACCENTED_TO and code ~= TIMES and code ~= DIVIDE)
end

local function isJoiner(code: number): boolean
	return code == 32 or code == 39 or code == 45 -- space, apostrophe, hyphen
end

-- Drops everything a name can't have ("xX_Kaya99" -> "xXKaya") and cuts it
-- to length: for the box as you type, and to suggest a name.
function CharacterNames.strip(text: string): string
	if utf8.len(text) == nil then
		return ""
	end
	local kept: { string } = {}
	for _, code in utf8.codes(text) do
		if #kept < CharacterNames.MAX and (isLetter(code) or isJoiner(code)) then
			table.insert(kept, utf8.char(code))
		end
	end
	return table.concat(kept)
end

-- The name as it will be saved, or nil and what's wrong with it.
function CharacterNames.check(text: unknown): (string?, string?)
	if typeof(text) ~= "string" or #text > CharacterNames.MAX * 8 or utf8.len(text) == nil then
		return nil, "That name can't be used."
	end
	local name = (text:gsub("^%s+", ""):gsub("%s+$", ""))
	local length = utf8.len(name) or 0
	if length < CharacterNames.MIN then
		return nil, `At least {CharacterNames.MIN} letters`
	elseif length > CharacterNames.MAX then
		return nil, `{CharacterNames.MAX} letters at most`
	end
	local joined = true -- a name can't start with a joiner...
	for _, code in utf8.codes(name) do
		if isJoiner(code) then
			if joined then
				return nil, "Letters only"
			end
			joined = true
		elseif isLetter(code) then
			joined = false
		else
			return nil, "Letters only"
		end
	end
	if joined then -- ...or end with one
		return nil, "Letters only"
	end
	return name, nil
end

return table.freeze(CharacterNames)
