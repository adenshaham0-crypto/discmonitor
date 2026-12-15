--!strict
-- Font datatype. Unlike the other datatypes a Font is mutable: Weight, Style and Bold can be assigned.

local Enums = require("../core/Enums")
local Types = require("../core/Types")

local Font = {}

-- Enum.Font -> { family file, weight, style }. Covers the fonts that ship with the client.
local LEGACY: { [string]: { string } } = {
	Legacy = { "LegacyArial", "Regular", "Normal" },
	Arial = { "Arial", "Regular", "Normal" },
	ArialBold = { "Arial", "Bold", "Normal" },
	SourceSans = { "SourceSansPro", "Regular", "Normal" },
	SourceSansBold = { "SourceSansPro", "Bold", "Normal" },
	SourceSansSemibold = { "SourceSansPro", "SemiBold", "Normal" },
	SourceSansLight = { "SourceSansPro", "Light", "Normal" },
	SourceSansItalic = { "SourceSansPro", "Regular", "Italic" },
	Bodoni = { "AccanthisADFStd", "Regular", "Normal" },
	Garamond = { "Guru", "Regular", "Normal" },
	Cartoon = { "ComicNeueAngular", "Regular", "Normal" },
	Code = { "Inconsolata", "Regular", "Normal" },
	Highway = { "HighwayGothic", "Regular", "Normal" },
	SciFi = { "Zekton", "Regular", "Normal" },
	Arcade = { "PressStart2P", "Regular", "Normal" },
	Fantasy = { "Balthazar", "Regular", "Normal" },
	Antique = { "RomanAntique", "Regular", "Normal" },
	Gotham = { "GothamSSm", "Book", "Normal" },
	GothamMedium = { "GothamSSm", "Medium", "Normal" },
	GothamBold = { "GothamSSm", "Bold", "Normal" },
	GothamBlack = { "GothamSSm", "Heavy", "Normal" },
	AmaticSC = { "AmaticSC", "Regular", "Normal" },
	Bangers = { "Bangers", "Regular", "Normal" },
	Creepster = { "Creepster", "Regular", "Normal" },
	DenkOne = { "DenkOne", "Regular", "Normal" },
	Fondamento = { "Fondamento", "Regular", "Normal" },
	FredokaOne = { "FredokaOne", "Regular", "Normal" },
	GrenzeGotisch = { "GrenzeGotisch", "Regular", "Normal" },
	IndieFlower = { "IndieFlower", "Regular", "Normal" },
	JosefinSans = { "JosefinSans", "Regular", "Normal" },
	Jura = { "Jura", "Regular", "Normal" },
	Kalam = { "Kalam", "Regular", "Normal" },
	LuckiestGuy = { "LuckiestGuy", "Regular", "Normal" },
	Merriweather = { "Merriweather", "Regular", "Normal" },
	Michroma = { "Michroma", "Regular", "Normal" },
	Nunito = { "Nunito", "Regular", "Normal" },
	Oswald = { "Oswald", "Regular", "Normal" },
	PatrickHand = { "PatrickHand", "Regular", "Normal" },
	PermanentMarker = { "PermanentMarker", "Regular", "Normal" },
	Roboto = { "Roboto", "Regular", "Normal" },
	RobotoCondensed = { "RobotoCondensed", "Regular", "Normal" },
	RobotoMono = { "RobotoMono", "Regular", "Normal" },
	Sarpanch = { "Sarpanch", "Regular", "Normal" },
	SpecialElite = { "SpecialElite", "Regular", "Normal" },
	TitilliumWeb = { "TitilliumWeb", "Regular", "Normal" },
	Ubuntu = { "Ubuntu", "Regular", "Normal" },
	BuilderSans = { "BuilderSans", "Regular", "Normal" },
	BuilderSansMedium = { "BuilderSans", "Medium", "Normal" },
	BuilderSansBold = { "BuilderSans", "Bold", "Normal" },
	BuilderSansExtraBold = { "BuilderSans", "ExtraBold", "Normal" },
}
-- Enum.FontWeight has no "Book" item; Gotham's regular cut is Regular.
LEGACY.Gotham[2] = "Regular"

local function weightItem(value: any, position: number, name: string): any
	if value == nil then
		return Enums.item("FontWeight", "Regular")
	end
	local item = Enums.coerce("FontWeight", value)
	if item == nil then
		error(`invalid argument #{position} to '{name}' (Enum.FontWeight expected, got {Types.typeof(value)})`, 3)
	end
	return item
end

local function styleItem(value: any, position: number, name: string): any
	if value == nil then
		return Enums.item("FontStyle", "Normal")
	end
	local item = Enums.coerce("FontStyle", value)
	if item == nil then
		error(`invalid argument #{position} to '{name}' (Enum.FontStyle expected, got {Types.typeof(value)})`, 3)
	end
	return item
end

local make = Types.record("Font", {
	fields = { "Family", "Weight", "Style" },
	tostring = function(self: any): string
		return `Font \{ Family = {self.Family}, Weight = {self.Weight.Name}, Style = {self.Style.Name} }`
	end,
	derive = function(fields: any, key: any): any
		if key == "Bold" then
			return fields.Weight.Value >= 600
		end
		return nil
	end,
	mutable = {
		Weight = function(value: any): any
			return weightItem(value, 1, "Weight")
		end,
		Style = function(value: any): any
			return styleItem(value, 1, "Style")
		end,
	},
})

local function new(family: any, weight: any, style: any): any
	if type(family) ~= "string" then
		error(`invalid argument #1 to 'new' (string expected, got {Types.typeof(family)})`, 2)
	end
	return make({ Family = family, Weight = weightItem(weight, 2, "new"), Style = styleItem(style, 3, "new") })
end

-- The Font a legacy Enum.Font item stands for, or nil when the table above does not list it.
function Font.fromLegacy(item: any): any
	local entry = if Types.is(item, "EnumItem") then LEGACY[item.Name] else nil
	if entry == nil then
		return nil
	end
	return new(`rbxasset://fonts/families/{entry[1]}.json`, entry[2], entry[3])
end

Font.Font = table.freeze({
	new = new,
	fromEnum = function(item: any): any
		if not Types.is(item, "EnumItem") or item.EnumType.Name ~= "Font" then
			error(`invalid argument #1 to 'fromEnum' (Enum.Font expected, got {Types.typeof(item)})`, 2)
		end
		local font = Font.fromLegacy(item)
		if font == nil then
			error(`[harness] Enum.Font.{item.Name} is not in the headless runtime's font table (datatypes/Font.luau)`, 0)
		end
		return font
	end,
	fromName = function(name: any, weight: any, style: any): any
		if type(name) ~= "string" then
			error(`invalid argument #1 to 'fromName' (string expected, got {Types.typeof(name)})`, 2)
		end
		return new(`rbxasset://fonts/families/{name}.json`, weight, style)
	end,
	fromId = function(id: any, weight: any, style: any): any
		if type(id) ~= "number" then
			error(`invalid argument #1 to 'fromId' (number expected, got {Types.typeof(id)})`, 2)
		end
		return new(`rbxassetid://{id}`, weight, style)
	end,
})

return Font
