--!strict
--[[
TutorialCatalog - contextual first-voyage tips. Tips are not quests and never
block gameplay. Seen flags live in the persistent player profile. Each tip ties
to a real action the player can take, and Hint carries the concrete control
affordance shown by ContextualGuide on desktop, touch and controller.
]]

local Tips = {
	TunnelBoarding = {
		Title = "BOARD THE SHIP",
		Body = "Walk to the vessel and board when the crew is ready.",
		Hint = "Follow the ship marker on deck · interact prompt appears on approach",
	},
	TunnelSpawn = {
		Title = "YOUR SHIP IS WAITING",
		Body = "Board the vessel to start the voyage. The helm is aft; SHIP SYSTEMS gives helm access to every station.",
		Hint = "Walk to the ship · SHIP SYSTEMS button (top-left) once aboard",
	},
	Helm = {
		Title = "STEER THE VESSEL",
		Body = "Turn the wheel to set your heading. Use sail trim to control wind power.",
		Hint = "Helm wheel / stick · SHIP SYSTEMS has FORE and MAIN trim for solo",
	},
	SailTrim = {
		Title = "TRIM THE SAILS",
		Body = "Reduce sail in heavy weather; full sail is not always faster.",
		Hint = "SHIP SYSTEMS · FORE/MAIN −/+ or CENTER",
	},
	WreckAnchor = {
		Title = "ANCHOR OUTSIDE THE WRECK",
		Body = "Stop the vessel before leaving it to search the wreck.",
		Hint = "SHIP SYSTEMS · LOWER ANCHOR · wait for load to settle",
	},
	Salvage = {
		Title = "SEARCH FOR SALVAGE",
		Body = "Hold the interact control to search. Salvage is shared cargo.",
		Hint = "SHIP SYSTEMS · SEARCH NEAREST WRECK when within reach of a wreck cache",
	},
	Fishing = {
		Title = "FISH THE RAIL",
		Body = "Cast from the fishing rail, wait for the bite, then fight the fish. Raw fish can be cooked at the galley.",
		Hint = "SHIP SYSTEMS · FISHING RAIL · slow below 8 studs/s · F/click fights, C cancels",
	},
	Cooking = {
		Title = "COOK YOUR CATCH",
		Body = "Use the galley cooker. Cooked fish restores hunger according to its rarity.",
		Hint = "SHIP SYSTEMS · GALLEY FOOD · cook takes 30s, then claim",
	},
	Hunger = {
		Title = "HUNGER LOW",
		Body = "Cooked fish restores hunger according to its rarity.",
		Hint = "SHIP SYSTEMS · GALLEY FOOD to eat what you have cooked",
	},
	Monster = {
		Title = "STAY ALERT",
		Body = "Watch the warning side, brace the ship and fire the harpoons only when the weak point opens.",
		Hint = "Harpoon stations or Helm · wait for the Vulnerable window after the strike",
	},
	Repair = {
		Title = "CONTROL FLOODING",
		Body = "Patch the leak at the marked repair point, then pump the bilge. Watch hull and bilge on the status strip.",
		Hint = "SHIP SYSTEMS · PORT/STBD repair, then PUMP · or walk to the repair point",
	},
	Chart = {
		Title = "READ THE CHART",
		Body = "Open the chart to see known POIs and hazards. Selecting a landmark shows bearing, distance and which way to turn.",
		Hint = "CHART button or M · pick a landmark in the right-hand list",
	},
	Return = {
		Title = "RETURN TO THE TUNNEL",
		Body = "Cargo is banked when the ship returns through the tunnel.",
		Hint = "Sail to the tunnel mouth and enter the return zone",
	},
	Settlement = {
		Title = "BANK CARGO AND REFIT",
		Body = "Returned cargo banks Marks and Captain XP. Losing the ship or abandoning the voyage forfeits the hold; spend Marks at the refit point before the next voyage.",
		Hint = "Refit point beside the tunnel · buy refits before departure",
	},
}

local Order = {
	"TunnelSpawn",
	"TunnelBoarding",
	"Helm",
	"SailTrim",
	"Chart",
	"WreckAnchor",
	"Salvage",
	"Fishing",
	"Cooking",
	"Hunger",
	"Monster",
	"Repair",
	"Return",
	"Settlement",
}

local TutorialCatalog = {}

function TutorialCatalog.Get(tipId: string)
	return Tips[tipId]
end

function TutorialCatalog.IsValid(tipId: string): boolean
	return type(tipId) == "string" and Tips[tipId] ~= nil
end

function TutorialCatalog.Validate(): (boolean, { string })
	local errors = {}
	local listed = {}
	for _, tipId in ipairs(Order) do
		listed[tipId] = true
		local tip = Tips[tipId]
		if type(tip) ~= "table" then
			table.insert(errors, "missing tip: " .. tostring(tipId))
		else
			if type(tip.Title) ~= "string" or tip.Title == "" then
				table.insert(errors, "missing title: " .. tostring(tipId))
			end
			if type(tip.Body) ~= "string" or tip.Body == "" then
				table.insert(errors, "missing body: " .. tostring(tipId))
			end
			if tip.Hint ~= nil and (type(tip.Hint) ~= "string" or tip.Hint == "") then
				table.insert(errors, "invalid hint: " .. tostring(tipId))
			end
		end
	end
	for tipId in pairs(Tips) do
		if not listed[tipId] then
			table.insert(errors, "unordered tip: " .. tostring(tipId))
		end
	end
	table.sort(errors)
	return #errors == 0, errors
end

return table.freeze({
	Tips = table.freeze(Tips),
	Order = table.freeze(Order),
	Get = TutorialCatalog.Get,
	IsValid = TutorialCatalog.IsValid,
	Validate = TutorialCatalog.Validate,
})
