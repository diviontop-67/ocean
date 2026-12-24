--!strict
--[[
CrewSignalCatalog - fixed allowlist of crew callout signals. No free text.
]]

local Catalog = {
	MonsterSighted = { Label = "MONSTER SIGHTED", Cooldown = 5, Color = "Warning", Icon = "!" },
	StormAhead = { Label = "STORM AHEAD", Cooldown = 5, Color = "Warning", Icon = "~" },
	WaveIncoming = { Label = "WAVE INCOMING", Cooldown = 4, Color = "Warning", Icon = ">" },
	WreckHere = { Label = "WRECK HERE", Cooldown = 4, Color = "Neutral", Icon = "W" },
	RepairNeeded = { Label = "REPAIR NEEDED", Cooldown = 3, Color = "Warning", Icon = "+" },
	ManHarpoons = { Label = "MAN THE HARPOONS", Cooldown = 4, Color = "Action", Icon = "H" },
	PumpBilge = { Label = "PUMP THE BILGE", Cooldown = 3, Color = "Warning", Icon = "B" },
	ReefSails = { Label = "REEF THE SAILS", Cooldown = 4, Color = "Action", Icon = "S" },
	AnchorNow = { Label = "DROP ANCHOR", Cooldown = 5, Color = "Action", Icon = "A" },
	ReturnTunnel = { Label = "RETURN TO THE TUNNEL", Cooldown = 8, Color = "Action", Icon = "T" },
}

local Order = {
	"MonsterSighted",
	"StormAhead",
	"WaveIncoming",
	"WreckHere",
	"RepairNeeded",
	"ManHarpoons",
	"PumpBilge",
	"ReefSails",
	"AnchorNow",
	"ReturnTunnel",
}

return table.freeze({
	Signals = table.freeze(Catalog),
	Order = table.freeze(Order),
	MaxIdLength = 32,
})
