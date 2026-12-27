-- Actual canonical world + research/event services, approximate scan adapter.
-- Stubbed lease-backed owner view/vehicle only, no Roblox or live store access.
local rb=require("@lune/roblox")
Vector3,CFrame=rb.Vector3,rb.CFrame
local World=require("../src/overhaul_world/WorldConfig")
local Encounter=require("../src/subcapture/CreatureEncounterService")
local Service=require("../src/subcapture/SubCaptureService")
local Research=require("../src/aquarium/ResearchProgressionService")
local Environment=require("../src/aquarium/EnvironmentalEventService")
local V=Vector3
local n=0;local function check(x,m)assert(x,m);n+=1 end
local function vec(p)return typeof(p)=="Vector3" and p or V.new(p.X,p.Y,p.Z)end
local now=100
local who=403
local actor={OwnerUserId=who,WorldSessionId="actual-sonar",VehicleId="actual-sonar:403:1",ExpeditionId="actual-sonar:403:1:trip:1",Generation=1,FrameId="GUPPY-01",Phase="Flight",Hull=100,WaterType="Freshwater",RegionId="StormglassBasin",Velocity=V.zero,SonarRange=90}
local function put(p)
 actor.Position=p;actor.Pose=CFrame.new(p)
 local region=assert(World.RegionAt(p));actor.WaterType=region.WaterType;actor.RegionId=region.Id
end
local site=vec(World.DeepSurveyPoint)
put(site+V.new(11,3,7))
local vehicle={}
function vehicle:GetState(uid)return uid==who and actor or nil end
function vehicle:GetPlotGeneration()return 5 end
function vehicle:IsActive(uid,g)return uid==who and g==actor.Generation and actor.Phase=="Flight"end
local owner={Generation=5,ActiveFrame="GUPPY-01",Tier=3,Surveys={},PodCount=0,PodCapacity=3}
local aquarium={}
function aquarium:GetAdmission(uid)return uid==who and {Generation=5}or nil end
function aquarium:GetOwnerState(uid)return uid==who and owner or nil end
local research=Research.new({Aquarium=aquarium,Vehicle=vehicle,World=World,WorldId=actor.WorldSessionId,Now=function()return now end})
local event=Environment.new({World=World,WorldId=actor.WorldSessionId,Now=function()return now end,Seed=7,GetActors=function()return {actor}end})
local encounter=Encounter.new({Now=function()return now end,WorldId=actor.WorldSessionId,ClearPath=function()return true end})
encounter:ConfigureWorld(World)
local proof,override=nil,nil
local capture=Service.new({Now=function()return now end,Vehicle=vehicle,Aquarium=aquarium,Encounter=encounter,ClearPath=function()return true end,
 Environment=function()return event:Snapshot()end,
 SonarSites=function(uid)return override or research:Snapshot(uid)end,
 OnSonar=function(_,p)proof=p;return true end})
local sequence=0
local function scan()
 sequence+=1
 research:Step({who});encounter:SetActors({actor})
 check(capture:Handle(who,{Action="Sonar",SessionId=actor.ExpeditionId,Sequence=sequence}),"accepted manual sonar")
 local view=capture:Snapshot(who)
 local specialCount=0;local emittedCreatures=0
 for _,row in ipairs(view.Sonar)do if row.SignalKind=="Creature"then emittedCreatures+=1 else specialCount+=1 end end
 local real=encounter:Search(who,actor.Pose.Position,actor.WaterType,actor.SonarRange,128,false)
 local acceptedOrdinary=math.min(#real,8-specialCount)
 check(proof.Count==acceptedOrdinary and proof.Count==emittedCreatures,"only actual displayed creature echoes count; special echoes never count")
 local has=false;for i=1,acceptedOrdinary do if real[i].SpeciesId=="PEBBLEFIN"then has=true end end
 check(proof.HasPebblefin==has,"no false or over-cap discovery")
 check(#view.Sonar<=8 and specialCount<=2,"same bounded accepted contacts on every platform")
 for _,row in ipairs(view.Sonar)do
  check(row.Id==nil and row.TargetId==nil and row.Position==nil and row.ExpiresAt==now+6,"anonymous approximate DTO, no selectable point")
  local reach=if row.SignalKind=="Creature"then actor.SonarRange else math.min(65,actor.SonarRange)
  check(row.Distance<=reach and math.abs(row.Bearing.Magnitude-row.Distance)<.0001 and row.ReturnAt>=now and row.ReturnAt<=now+.95,
   "range-bounded approximate return at the accepted pulse without extending TTL")
 end
 return view.Sonar
end
local function find(rows,kind)
 for _,row in ipairs(rows)do if row.SignalKind==kind then return row end end
 return nil
end
local rows=scan();local special=assert(find(rows,"Research"))
check(rows[1]==special and special.SizeHint=="Research echo" and special.Distance%8==0,"actual available nearby site gets first distinct quantised clue")
check((actor.Position+special.Bearing-site).Magnitude>.2,"not exact site coordinates")
check(not find(rows,"Event"),"no invented environmental event")
owner.Tier=2;now+=5.1;check(not find(scan(),"Research"),"locked research site not revealed")
owner.Tier=3;owner.Surveys.DeepGrottoSurvey=true
now+=5.1;check(not find(scan(),"Research"),"completed site suppressed")
owner.Surveys.DeepGrottoSurvey=nil
research:Step({who})
override=research:Snapshot(who);override.OwnerUserId=999
now+=5.1;check(not find(scan(),"Research"),"foreign snapshot cannot leak")
override=nil
put(site+V.new(-80,0,0))
now+=5.1;check(not find(scan(),"Research"),"remote site outside close echo range")
-- Actual event scheduler creates its own canonical signed Y cylinder. At
-- warning stage no active ping, then actual active reveal when nearby.
put(V.new(435,-27,201))
now=146;event:Step()
local warning=event:Snapshot()
check(warning.Phase=="Warning" and warning.Kind=="Stormfront" and warning.DepthMin<0 and warning.DepthMax<0,"actual scheduler signed-Y storm snapshot")
put(warning.Center+V.new(13,2,8))
check(not find(scan(),"Event"),"warning is not mislabeled as active sonar event")
now=warning.StartsAt+.1;event:Step()
local active=event:Snapshot()
check(active.Phase=="Active" and active.Kind=="Stormfront","canonical event active")
check(encounter:EventAt(actor.Position,actor.WaterType,actor.RegionId)=="Stormfront","production signed Y scope matches actual event")
check(encounter:EventAt(V.new(actor.Position.X,active.DepthMin-1,actor.Position.Z),actor.WaterType,actor.RegionId)==nil,"too deep excluded")
check(encounter:EventAt(V.new(actor.Position.X,active.DepthMax+.5,actor.Position.Z),actor.WaterType,actor.RegionId)==nil,"too shallow excluded")
check(encounter:EventAt(active.Center+V.new(active.Radius+1,0,0),actor.WaterType,actor.RegionId)==nil,"outside radius excluded")
rows=scan();local ev=find(rows,"Event")
check(ev and ev.Threat=="Event" and ev.SizeHint=="Stormfront" and ev.Distance%16==0,"actual event clue and storm coarse echo")
check((actor.Position+ev.Bearing-active.Center).Magnitude>.2,"not exact event center")
for _,x in ipairs(rows)do local reach=if x.SignalKind=="Creature"then actor.SonarRange else math.min(65,actor.SonarRange);check(x.Distance%16==0 or x.Distance==reach,"actual storm coarse bins clamped to exact scan boundary") end
now+=6.1
check(#capture:Snapshot(who).Sonar==0,"all clues expire")
put(active.Center+V.new(100,0,0))
check(not find(scan(),"Event"),"event out of close range")
put(V.new(265,-15,-240));now+=5.1
check(not find(scan(),"Event"),"wrong water/region never exposes event")
put(active.Center+V.new(12,2,7))
now=active.EndsAt+.1;event:Step()
check(not find(scan(),"Event"),"expired event cue removed")
print("V12 real research/event sonar hints and signed-depth parity:",n)
