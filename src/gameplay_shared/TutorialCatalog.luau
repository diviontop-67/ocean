--!strict
--[[
TutorialCatalog - contextual first-voyage tips. Tips are not quests and never
block gameplay. Seen flags live in the persistent player profile.
]]

local Tips = {
	TunnelBoarding = { Title = "BOARD THE SHIP", Body = "Walk to the vessel and board when the crew is ready." },
	Helm = { Title = "STEER THE VESSEL", Body = "Turn the wheel to set your heading. Use sail trim to control wind power." },
	SailTrim = { Title = "TRIM THE SAILS", Body = "Reduce sail in heavy weather; full sail is not always faster." },
	WreckAnchor = { Title = "ANCHOR OUTSIDE THE WRECK", Body = "Stop the vessel before leaving it to search the wreck." },
	Salvage = { Title = "SEARCH FOR SALVAGE", Body = "Hold the interact control to search. Salvage is shared cargo." },
	Fishing = { Title = "FISH THE RAIL", Body = "Raw fish can be cooked in the ship's galley to restore hunger." },
	Cooking = { Title = "COOK YOUR CATCH", Body = "Use the galley cooker. Cooked fish restores hunger according to its rarity." },
	Hunger = { Title = "HUNGER LOW", Body = "Cooked fish restores hunger according to its rarity." },
	Monster = { Title = "STAY ALERT", Body = "Watch its attack tell, steer the ship, and use the harpoons when safe." },
	Repair = { Title = "CONTROL FLOODING", Body = "Repair the leak, then pump out the water already inside the hull." },
	Return = { Title = "RETURN TO THE TUNNEL", Body = "Cargo is banked when the ship returns through the tunnel." },
}

local Order = {
	"TunnelBoarding",
	"Helm",
	"SailTrim",
	"WreckAnchor",
	"Salvage",
	"Fishing",
	"Cooking",
	"Hunger",
	"Monster",
	"Repair",
	"Return",
}

return table.freeze({
	Tips = table.freeze(Tips),
	Order = table.freeze(Order),
})
