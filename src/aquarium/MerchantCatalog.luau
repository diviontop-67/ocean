--!nonstrict
-- Canonical shared merchant identities and action partition. A catalog is
-- not an authorization grant: the server must admit the owner, verify actual
-- living/docked context, and establish a current proximity-bound interaction.
local M={}
-- Persistent balances and receipt amounts retain their original whole units.
M.CoinsPerUnit = 100
M.Ids=table.freeze({"FrameDealer","FrameEngineer","UtilityDealer","GearDealer","AquariumContractor"})
M.Definitions=table.freeze({
 FrameDealer=table.freeze({Name="Submarine Salesman",Category="Frames",OwnPlot=false}),
 FrameEngineer=table.freeze({Name="Frame Engineer",Category="Frame upgrades",OwnPlot=false}),
 UtilityDealer=table.freeze({Name="Utility Specialist",Category="Modules",OwnPlot=false}),
 GearDealer=table.freeze({Name="Gear Specialist",Category="Fixed gear upgrades",OwnPlot=false}),
 AquariumContractor=table.freeze({Name="Aquarium Contractor",Category="Aquarium upgrades",OwnPlot=true}),
})
local required=table.freeze({
 BuyFrame="FrameDealer",SelectFrame="FrameDealer",
 LevelFrame="FrameEngineer",PromoteFrame="FrameEngineer",
 BuyModule="UtilityDealer",EquipModule="UtilityDealer",RemoveModule="UtilityDealer",
 UpgradeWeapon="GearDealer",
 BuyAccreditation="AquariumContractor",BuyConstructionPiece="AquariumContractor",BuyRoom="AquariumContractor",BuyTank="AquariumContractor",RemoveTank="AquariumContractor",BuyDecoration="AquariumContractor",RotateDecoration="AquariumContractor",RemoveDecoration="AquariumContractor",
})
function M.IsMerchant(id)return type(id)=="string"and M.Definitions[id]~=nil end
function M.RequiresOwnPlot(id)return M.IsMerchant(id)and M.Definitions[id].OwnPlot==true end
function M.RequiredMerchant(action)return if type(action)=="string"then required[action]else nil end
function M.CanInteract(id,ctx)
 if not M.IsMerchant(id)then return false,"InvalidMerchant"end
 if type(ctx)~="table"or ctx.Living~=true or ctx.Docked~=true then return false,"MerchantContextRequired"end
 if ctx.NearMerchantId~=id then return false,"MerchantOutOfRange"end
 if M.RequiresOwnPlot(id)and ctx.OwnPlot~=true then return false,"OwnPlotRequired"end
 return true,"Ok"
end
return table.freeze(M)
