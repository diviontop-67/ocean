-- Actual accepted virtual Zebra passive-escape states and exact source-only
-- audio routing. All Sound IDs are fixture:// in this test, never live.
local rb=require("@lune/roblox");local fs=require("@lune/fs");local luau=require("@lune/luau")
local Rules=require("../src/subcapture/CreatureRules")
local Fish=require("../src/subcapture/CreatureCatalog")
assert(Fish.ZebraEnabled==false);Fish.ZebraEnabled=true
local V=rb.Vector3;local n=0;local now=1000
local function ck(x,m)n+=1;assert(x,m or tostring(n))end
local reg=rb.Instance.new("Folder");local workspace=rb.Instance.new("Workspace");local soundRoot=rb.Instance.new("SoundService")
for _,name in ipairs({"Fish_ZebraTell","Fish_ZebraFlee","Fish_GlowTell","Fish_GlowSignal"})do
 local s=rb.Instance.new("Sound");s.Name=name;s.SoundId="fixture://"..name;s:SetAttribute("TT_VerifiedCue",true);s.Parent=reg
end
local played={}
local Audio=luau.load(fs.readFile("src/overhaul_world/WorldAudio.luau"),{environment={game={GetService=function(_,name)if name=="SoundService"then return soundRoot end;error(name)end},workspace=workspace,Instance=rb.Instance,Vector3=V,Enum=rb.Enum}})()
local function newAudio()
 return Audio.new({registry=function()return reg end,now=function()return now end,volume=function()return 1 end,ambienceVolume=function()return 1 end,
 verifiedSoundId=function(id)return id:match("^fixture://")~=nil end,playSound=function(s)table.insert(played,{Name=s.Name,Id=s.SoundId,Parent=s.Parent})end,soundFinished=function()return false end})
end
local a=newAudio();local uid=25
local actor={UserId=uid,OwnerUserId=uid,VehicleId="zebra-car",Generation=1,Revision=1,FrameId="GUPPY-01",ExpeditionId="zebra-session",WorldSessionId="zebra-world",Phase="Flight",WaterType="Freshwater",Position=V.new(0,-30,5),Speed=2,BrightLight=true}
local e=Rules.New({Id="actual-zebra",SpeciesId="ZEBRAANGELFISH",ZoneId="Rootmaze",Position=V.new(0,-30,0),Center=V.new(0,-30,0),HalfExtents=V.new(5,2,5),SizeClass="Standard",Seed=31},now-.1)
e.NextAttackAt=now
local hits=0;local cb={Clear=function()return true end,ValidPosition=function()return true end,Damage=function()hits+=1;return true end}
local function view(snapshot,at,trip)
 return {SessionId=trip or actor.ExpeditionId,ExpeditionId=trip or actor.ExpeditionId,FrameId=actor.FrameId,ServerTime=at,Phase="IDLE",Creatures={snapshot}}
end
Rules.Step(e,now,actor,function()return actor end,cb);ck(e.State=="TELL"and e.Telegraph.Kind=="Escape")
local tell=Rules.Snapshot(e);a:OnCaptureView(view(tell,now),actor)
ck(#played==1 and played[1].Name=="Fish.ZebraTell"and played[1].Id=="fixture://Fish_ZebraTell","actual exact species warning")
a:OnCaptureView(view(tell,now),actor);ck(#played==1,"same accepted warning isn't replayed")
a:OnCaptureView(view(tell,now,"old-trip"),actor);ck(#played==1)
local start=e.Telegraph.ActiveAt
while now<start-.05 do now+=.05;Rules.Step(e,now,actor,function()return actor end,cb)end
now=start+.01;Rules.Step(e,now,actor,function()return actor end,cb)
ck(e.State=="ESCAPE" and hits==0)
local active=Rules.Snapshot(e);a:OnCaptureView(view(active,now),actor)
ck(#played==2 and played[2].Name=="Fish.ZebraFlee"and played[2].Id=="fixture://Fish_ZebraFlee","actual accepted escape not Glowgill voice")
a:OnCaptureView(view(active,now),actor);ck(#played==2)
now+=.80;a:OnCaptureView(view(active,now-.8),actor);ck(#played==2,"stale packet silent")
a:Stop();now=1000;local missing=newAudio();reg.Fish_ZebraTell:SetAttribute("TT_VerifiedCue",false)
missing:OnCaptureView(view(tell,now),actor);ck(#played==2 and missing.missingReason["Fish.ZebraTell"]=="AmbiguousOrInvalidTemplate","missing exact cue never uses available Glowgill")
reg.Fish_ZebraTell:SetAttribute("TT_VerifiedCue",true);now=start+.01;reg.Fish_ZebraFlee.SoundId=reg.Fish_GlowSignal.SoundId
missing:OnCaptureView(view(active,now),actor);ck(#played==2 and missing.missingReason["Fish.ZebraFlee"]=="DuplicateAssetId","duplicate native ID not a species sound")
missing:Stop();Fish.ZebraEnabled=false;print("V12 actual Zebra passive/escape audio identity: "..n.." assertions")
