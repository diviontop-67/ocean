local C=require("../src/voyage/VoyageConfig")
local D=require("../src/voyage/VoyageData")
local n=0
local function ck(x,label)n+=1;assert(x,label)end
local original=C.ResolveRouting(nil,123,456)
ck(original.GamePlaceId==0 and not original.RoutingAllowed,"missing mode disables all destinations")
ck(original.MaxCrew==6,"V1.2-only crew cap")
ck(original.LobbyDirectoryStoreName=="TempestTide_LobbyDirectory_v12_disabled","disabled namespace never reused")
local test=C.ResolveRouting("SubmarineV12",123456789012345,789123456)
ck(test.MenuPlaceId==123456789012345 and test.LobbyPlaceId==test.MenuPlaceId and test.GamePlaceId==test.MenuPlaceId,"same current private place only")
ck(test.UniverseId==789123456 and test.RoutingAllowed,"actual allowed current universe")
ck(test.GamePlaceId~=original.GamePlaceId,"cannot target Ocean production fallback")
ck(test.MaxCrew==6,"six players")
ck(test.LobbyDirectoryStoreName~=original.LobbyDirectoryStoreName and test.VoyageSessionsStoreName~=original.VoyageSessionsStoreName,"isolate directory and sessions")
local alt=C.ResolveRouting("SubmarineV12",123456789012346,789123456)
ck(alt.LobbyDirectoryStoreName~=test.LobbyDirectoryStoreName and alt.VoyageSessionsStoreName~=test.VoyageSessionsStoreName,"two test places same universe isolated")
local blank=C.ResolveRouting("SubmarineV12",0,0)
ck(blank.GamePlaceId==0 and blank.MenuPlaceId==0 and blank.IsV12 and blank.RoutingAllowed,"unpublished blank place safe in-place")
for _,bad in ipairs({-1,0.5,math.huge,0/0,"123",9007199254740992})do
 local disabled=C.ResolveRouting("SubmarineV12",bad,bad);ck(disabled.GamePlaceId==0 and disabled.RoutingAllowed~=true,"invalid IDs never fall back production")
end
local configured=table.clone(C)
for k,v in pairs(test)do configured[k]=v end
configured.DefaultCapacity=configured.MaxCrew
D.configure(configured)
ck(D.normalizeCapacity(6)==6 and D.normalizeCapacity(7)==nil,"actual six crew validator")
ck(D.defaultModeForPlace(test.GamePlaceId)==nil,"shared place resolves from session")
ck(D.defaultModeForPlace(original.GamePlaceId)==nil,"old place not dedicated game")
D.configure(C)
ck(D.normalizeCapacity(6)==6 and D.normalizeCapacity(7)==nil,"default pure validators stay six, never route to old game")
for _,row in ipairs({{98704929584390,123},{123,10791409101},{0,123},{123,0}})do
 local unsafe=C.ResolveRouting("SubmarineV12",row[1],row[2]);ck(unsafe.GamePlaceId==0 and not unsafe.RoutingAllowed,"refuse original or inconsistent private identity")
end
ck(not C.ResolveRouting("Legacy",123,456).RoutingAllowed,"Legacy mode disabled in clean branch")
-- Exact real voyage entry sources must fail closed before any store,
-- Players or remote side effect on a mistaken old/unconfigured place.
local fs=require("@lune/fs");local luau=require("@lune/luau")
for _,name in ipairs({"VoyageMenuServer","VoyageLobbyServer","VoyageGameValidator","../submarine/SubmarineBootstrap.server","../submarine/SubmarineClient.client"})do
 local file="src/voyage/"..name..".luau"
 for _,case in ipairs({{Mode="Legacy",Place=123,Game=456},{Mode="SubmarineV12",Place=98704929584390,Game=456},{Mode="SubmarineV12",Place=123,Game=10791409101}})do
  local touches=0;local game={PlaceId=case.Place,GameId=case.Game,GetService=function(_,which)
   touches+=1;ck(which=="Workspace","unsafe entry requests no service except local mode")
   return {GetAttribute=function()return case.Mode end}
  end}
  luau.load(fs.readFile(file),{environment={game=game}})()
  ck(touches==1,"unsafe entry returned before side effects")
 end
end
print("PASS V12-only private place/universe routing "..n.." checks")
