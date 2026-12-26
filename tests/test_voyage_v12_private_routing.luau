local C=require("../src/voyage/VoyageConfig")
local D=require("../src/voyage/VoyageData")
local n=0
local function ck(x,label)n+=1;assert(x,label)end
local original=C.ResolveRouting(nil,123,456)
ck(original.GamePlaceId==C.GamePlaceId,"legacy default unchanged")
ck(original.MaxCrew==4,"legacy crew")
ck(original.LobbyDirectoryStoreName=="TempestTide_LobbyDirectory_v1","legacy namespace")
local test=C.ResolveRouting("SubmarineV12",123456789012345,789123456)
ck(test.MenuPlaceId==123456789012345 and test.LobbyPlaceId==test.MenuPlaceId and test.GamePlaceId==test.MenuPlaceId,"same current private place only")
ck(test.UniverseId==789123456,"actual current universe")
ck(test.GamePlaceId~=original.GamePlaceId,"cannot target Ocean production fallback")
ck(test.MaxCrew==6,"six players")
ck(test.LobbyDirectoryStoreName~=original.LobbyDirectoryStoreName and test.VoyageSessionsStoreName~=original.VoyageSessionsStoreName,"isolate directory and sessions")
local alt=C.ResolveRouting("SubmarineV12",123456789012346,789123456)
ck(alt.LobbyDirectoryStoreName~=test.LobbyDirectoryStoreName and alt.VoyageSessionsStoreName~=test.VoyageSessionsStoreName,"two test places same universe isolated")
local blank=C.ResolveRouting("SubmarineV12",0,0)
ck(blank.GamePlaceId==0 and blank.MenuPlaceId==0 and blank.IsV12,"unpublished blank place safe in-place")
for _,bad in ipairs({-1,0.5,math.huge,0/0,"123",9007199254740992})do
 ck(C.ResolveRouting("SubmarineV12",bad,bad).GamePlaceId==0,"invalid IDs never fall back production")
end
local configured=table.clone(C)
for k,v in pairs(test)do configured[k]=v end
configured.DefaultCapacity=configured.MaxCrew
D.configure(configured)
ck(D.normalizeCapacity(6)==6 and D.normalizeCapacity(7)==nil,"actual six crew validator")
ck(D.defaultModeForPlace(test.GamePlaceId)==nil,"shared place resolves from session")
ck(D.defaultModeForPlace(original.GamePlaceId)==nil,"old place not dedicated game")
D.configure(C)
ck(D.normalizeCapacity(5)==nil,"legacy validator unaffected")
print("PASS V12 private place routing "..n.." checks")
