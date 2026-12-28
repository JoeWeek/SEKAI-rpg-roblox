--!strict
-- Where the main menu looks: a spot on the village plaza, with the fountain
-- and the sunset behind your character. To move it, stand Studio's camera
-- somewhere nice and copy its position and what it looks at here.

local MenuView = {}

-- The camera, and what it looks at.
MenuView.CAMERA = Vector3.new(-10, 7, -60)
MenuView.LOOK_AT = Vector3.new(0, 9, 10)
MenuView.FIELD_OF_VIEW = 50

-- Where your character stands (it drops to the ground there).
MenuView.STAND = Vector3.new(-13.5, 6, -46)

return table.freeze(MenuView)
