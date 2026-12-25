--!strict
--[[
CrewRoleCatalog - fixed shipboard crew roles and the callout suggestions each
role is allowed to send. Role IDs are canonical; labels are presentation only.
Pure data and validation/normalization helpers, no Services.
]]

local RoleSignalAllowlist = {
	MonsterSighted = true,
	StormAhead = true,
	WaveIncoming = true,
	WreckHere = true,
	RepairNeeded = true,
	ManHarpoons = true,
	PumpBilge = true,
	ReefSails = true,
	AnchorNow = true,
	ReturnTunnel = true,
}

local Roles = {
	Helmsman = {
		Id = "Helmsman",
		DisplayName = "Helmsman",
		ShortLabel = "HELM",
		Description = "Steers the vessel, calls headings and gives orders to trim sails.",
		AllowedSuggestions = {
			"StormAhead",
			"WaveIncoming",
			"ReefSails",
			"AnchorNow",
			"ReturnTunnel",
		},
	},
	Engineer = {
		Id = "Engineer",
		DisplayName = "Engineer",
		ShortLabel = "ENG",
		Description = "Keeps the hull watertight, repairs leaks and runs the bilge pumps.",
		AllowedSuggestions = {
			"RepairNeeded",
			"PumpBilge",
			"ReturnTunnel",
		},
	},
	Lookout = {
		Id = "Lookout",
		DisplayName = "Lookout",
		ShortLabel = "LOOK",
		Description = "Scans the horizon for monsters, weather, wrecks and hazards.",
		AllowedSuggestions = {
			"MonsterSighted",
			"StormAhead",
			"WaveIncoming",
			"WreckHere",
			"ManHarpoons",
		},
	},
	Deckhand = {
		Id = "Deckhand",
		DisplayName = "Deckhand",
		ShortLabel = "DECK",
		Description = "Works the deck: sails, salvage, harpoons and damage control.",
		AllowedSuggestions = {
			"WreckHere",
			"RepairNeeded",
			"ManHarpoons",
			"ReefSails",
			"AnchorNow",
		},
	},
}

local Order = { "Helmsman", "Engineer", "Lookout", "Deckhand" }
local MaxDescriptionLength = 160
local MaxDisplayNameLength = 32

for _, role in pairs(Roles) do
	table.freeze(role.AllowedSuggestions)
	table.freeze(role)
end

local NormalizedLookup = {}
for _, roleId in ipairs(Order) do
	NormalizedLookup[string.lower(roleId)] = roleId
end

local EMPTY_SUGGESTIONS: { string } = table.freeze({})

local Catalog = {}

Catalog.Roles = table.freeze(Roles)
Catalog.Order = table.freeze(Order)
Catalog.SignalAllowlist = table.freeze(RoleSignalAllowlist)
Catalog.MaxDescriptionLength = MaxDescriptionLength
Catalog.MaxDisplayNameLength = MaxDisplayNameLength

function Catalog.IsValidRole(roleId: any): boolean
	return type(roleId) == "string" and Roles[roleId] ~= nil
end

function Catalog.Get(roleId: string)
	if type(roleId) ~= "string" then
		return nil
	end
	return Roles[roleId]
end

function Catalog.IsValidSignal(signalId: any): boolean
	return type(signalId) == "string" and RoleSignalAllowlist[signalId] == true
end

function Catalog.NormalizeRoleId(value: any): string?
	if type(value) ~= "string" then
		return nil
	end
	local key = string.lower(value)
	key = string.gsub(key, "[^%w]", "")
	local exact = NormalizedLookup[key]
	if exact ~= nil then
		return exact
	end
	-- Accept role display names with punctuation/spacing normalized away.
	for _, role in pairs(Roles) do
		local displayKey = string.gsub(string.lower(role.DisplayName), "[^%w]", "")
		if displayKey == key then
			return role.Id
		end
	end
	return nil
end

function Catalog.ValidateRole(roleId: any): (boolean, string?)
	local canonical = Catalog.NormalizeRoleId(roleId)
	if canonical == nil then
		return false, "Unknown crew role: " .. tostring(roleId)
	end
	return true, nil
end

function Catalog.GetAllowedSuggestions(roleId: string): { string }
	local canonical = Catalog.NormalizeRoleId(roleId)
	if canonical == nil then
		return EMPTY_SUGGESTIONS
	end
	local role = Roles[canonical]
	if role == nil then
		return EMPTY_SUGGESTIONS
	end
	return role.AllowedSuggestions
end

function Catalog.IsSuggestionAllowed(roleId: string, signalId: string): boolean
	local canonical = Catalog.NormalizeRoleId(roleId)
	if canonical == nil or not Catalog.IsValidSignal(signalId) then
		return false
	end
	local role = Roles[canonical]
	if role == nil then
		return false
	end
	for _, allowed in ipairs(role.AllowedSuggestions) do
		if allowed == signalId then
			return true
		end
	end
	return false
end

function Catalog.ValidateSuggestion(roleId: string, signalId: string): (boolean, string?)
	local roleOk, roleReason = Catalog.ValidateRole(roleId)
	if not roleOk then
		return false, roleReason
	end
	if not Catalog.IsValidSignal(signalId) then
		return false, "Signal is not allowlisted: " .. tostring(signalId)
	end
	if not Catalog.IsSuggestionAllowed(roleId, signalId) then
		return false, "Role " .. tostring(roleId) .. " may not send signal " .. tostring(signalId)
	end
	return true, nil
end

function Catalog.GetRolesForSignal(signalId: string): { string }
	local matches = {}
	if not Catalog.IsValidSignal(signalId) then
		return matches
	end
	for _, roleId in ipairs(Order) do
		if Catalog.IsSuggestionAllowed(roleId, signalId) then
			table.insert(matches, roleId)
		end
	end
	return matches
end

function Catalog.ValidateDefinition(definition: any): (boolean, string?)
	if type(definition) ~= "table" then
		return false, "Role definition must be a table."
	end
	if not Catalog.IsValidRole(definition.Id) then
		return false, "Role Id is not registered: " .. tostring(definition.Id)
	end
	if type(definition.DisplayName) ~= "string" or #definition.DisplayName == 0 or #definition.DisplayName > MaxDisplayNameLength then
		return false, "Role DisplayName is missing or too long."
	end
	if type(definition.ShortLabel) ~= "string" or #definition.ShortLabel == 0 or #definition.ShortLabel > 8 then
		return false, "Role ShortLabel is missing or too long."
	end
	if type(definition.Description) ~= "string" or #definition.Description == 0 or #definition.Description > MaxDescriptionLength then
		return false, "Role Description is missing or too long."
	end
	if type(definition.AllowedSuggestions) ~= "table" or #definition.AllowedSuggestions == 0 then
		return false, "Role AllowedSuggestions must be a non-empty list."
	end
	local seen = {}
	for _, signalId in ipairs(definition.AllowedSuggestions) do
		if not Catalog.IsValidSignal(signalId) then
			return false, "Role suggestion is not allowlisted: " .. tostring(signalId)
		end
		if seen[signalId] then
			return false, "Role suggestion is duplicated: " .. tostring(signalId)
		end
		seen[signalId] = true
	end
	return true, nil
end

function Catalog.ValidateAll(): (boolean, { string })
	local errors = {}
	for _, roleId in ipairs(Order) do
		local role = Roles[roleId]
		if role == nil then
			table.insert(errors, "Missing role definition: " .. roleId)
		else
			local ok, reason = Catalog.ValidateDefinition(role)
			if not ok then
				table.insert(errors, tostring(reason))
			end
			if role.Id ~= roleId then
				table.insert(errors, "Role key mismatch for " .. roleId)
			end
		end
	end
	return #errors == 0, errors
end

return table.freeze(Catalog)
