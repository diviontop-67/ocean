--!strict
--[[
GameHudSwitch - temporary game-mode HUD/UI kill switch requested by the user:
while playing the actual voyage (not the title menu), every PlayerGui ScreenGui
is disabled and CoreGui is hidden. Loading screens (BootScreen/BlueLoadingOverlay)
are left alone until the loader destroys them itself.
Set DisableInGame = false (or Workspace attribute EnableGameplayUi = true) to
restore all in-game UI without touching individual UI modules.
]]

local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local Workspace = game:GetService("Workspace")

local GameHudSwitch = {}
-- Master Revision 3/4 requires the helm HUD + Ship Systems panel (solo access).
-- Set true (or Workspace.DisableGameplayUi=true) to hide in-game UI again.
GameHudSwitch.DisableInGame = false

local KEEP_GUI_NAMES = {
	BootScreen = true,
	BlueLoadingOverlay = true,
}

local started = false

function GameHudSwitch.shouldHide(): boolean
	if Workspace:GetAttribute("EnableGameplayUi") == true then
		return false
	end
	if Workspace:GetAttribute("DisableGameplayUi") == true then
		return true
	end
	return GameHudSwitch.DisableInGame == true
end

local function hideGui(root: Instance)
	if not root:IsA("ScreenGui") then
		return
	end
	if KEEP_GUI_NAMES[root.Name] == true then
		return
	end
	if root.Enabled then
		root.Enabled = false
	end
end

function GameHudSwitch.start()
	if started then
		return
	end
	started = true
	local player = Players.LocalPlayer
	if player == nil then
		return
	end
	local playerGui = player:WaitForChild("PlayerGui", 15)
	if playerGui == nil then
		return
	end

	local function scan()
		if not GameHudSwitch.shouldHide() then
			return
		end
		for _, child in ipairs(playerGui:GetChildren()) do
			hideGui(child)
		end
		pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false)
		end)
	end

	scan()
	playerGui.DescendantAdded:Connect(function(inst: Instance)
		if not GameHudSwitch.shouldHide() then
			return
		end
		local node: Instance? = inst
		while node ~= nil and node.Parent ~= playerGui do
			node = node.Parent
		end
		if node ~= nil then
			hideGui(node)
		end
	end)
	task.spawn(function()
		while playerGui.Parent ~= nil do
			task.wait(0.2)
			scan()
		end
	end)
end

return GameHudSwitch
