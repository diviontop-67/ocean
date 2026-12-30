local D=require('../src/overhaul_ui/HarborDialogue')
local U=require('../src/overhaul_ui/OverhaulUIModel')
local seen={}
for id,panel in pairs(U.MerchantPanels) do
 local m=U.new(1)
 m.Private={Generation=1,PlotId='A'};m.Vehicle={Phase='Docked'};m.Context={OwnPlot=true,NearMerchantId=id}
 m.ViewedPlot={PlotId='A',OwnerUserId=1,Occupied=true,Generation=1}
 m.MerchantClock=0;m.Merchant={Generation=1,PlotId='A',NearMerchantId=id,ActiveMerchantId=id,MerchantExpiresAt=20}
 assert(not D.begin(m,id,seen,1))
 m.Merchant.Accepted=true;m.Panel=panel
 local d=D.begin(m,id,seen,1)
 assert(d.Line==d.Role.First and d.Panel==panel)
 assert(D.choose(d,m,1,'help') and d.Line==d.Role.Help)
 assert(not D.choose(d,m,2,'shop'))
 m.Context.NearMerchantId=nil;assert(not D.choose(d,m,1,'shop'))
 m.Context.NearMerchantId=id
 assert(D.choose(d,m,1,'shop') and not D.choose(d,m,1,'shop'))
 assert(D.feedback(id,{Ok=false,Reason='InsufficientCoins'})==d.Role.LowCoins)
 assert(D.feedback(id,{Ok=true})==d.Role.Success)
 d=D.begin(m,id,seen,1);assert(d.Line==d.Role.Return)
 assert(D.choose(d,m,1,'leave') and not D.choose(d,m,1,'shop'))
end
print('Five merchant conversations passed')
