-- Exact source helper, compiled from the existing MenuBootLoader because
-- the rest of that module needs native ReplicatedFirst and TweenService.
local fs=require("@lune/fs")
local s=fs.readFile("src/menu/MenuBootLoader.luau")
local a=assert(string.find(s,"local function v12ArrivalMessage(",1,true))
local b=assert(string.find(s,"local function completeGateAndFade(",a,true))
local helper=assert(loadstring(string.sub(s,a,b-1).."\nreturn v12ArrivalMessage"))()
assert(string.find(helper(nil,"IslandFull"),"six aquarium plots",1,true))
assert(string.find(helper(nil,"CrashSettlementPending"),"expedition",1,true))
assert(string.find(helper(nil,"LeaseExpired"),"save",1,true))
assert(string.find(helper("MissingTemplate","IslandFull"),"assets",1,true))
assert(not string.find(helper(nil,"FramePlacement:secret engine traceback"),"secret",1,true))
print("PASS V12 arrival loader truthful bounded admission messages")
