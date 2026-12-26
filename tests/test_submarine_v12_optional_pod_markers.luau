-- Visual-only optional PodRack markers. Real profile-shaped durable cargo
-- including kg fields; no gameplay limit or specimen changes.
local rb=require("@lune/roblox");local serde=require("@lune/serde")
CFrame,Vector3,Instance=rb.CFrame,rb.Vector3,rb.Instance
local Pods=require("../src/submarine/SubmarinePodPresentation")
local checks=0
local function check(v,m)checks+=1;assert(v,m)end
local function fixture(frame,ids,boss)
 local model=Instance.new("Model");model.Name=frame;model:SetAttribute("TT_V12FrameId",frame)
 local root=Instance.new("Part");root.Name="SubRoot";root.CFrame=CFrame.new(7,-5,9)*CFrame.Angles(.16,.5,.12);root.Parent=model
 for _,i in ipairs(ids)do local a=Instance.new("Attachment");a.Name=string.format("Pod_%02d_SpecimenCenter",i);a.CFrame=CFrame.new(i*.1,1,i*.3);a.Parent=root end
 if boss then local a=Instance.new("Attachment");a.Name="MonsterCapsule_01_SpecimenCenter";a.CFrame=CFrame.new(0,2,1);a.Parent=root end
 return root,model
end
local function profile(frame,rank,grade,cap,large,n,boss)
 local p={ActiveFrame=frame,OwnedFrames={[frame]={Rank=rank,Modules=if grade>0 then {PodRack=grade}else {}}},PodCapacity=cap,LargePodCapacity=large,Specimens={}}
 for i=1,n do
  local id="Specimen_"..i
  p.Specimens[id]={Id=id,Location="Pod",SpeciesId=if i%2==1 then "PEBBLEFIN"else "DARTFIN",SizeClass="Medium",Count=if i==1 then 6 else 1,CapturedAt=i,MassGrams=1000*i,MassKg=i}
 end
 if boss then p.Specimens.Giant={Id="Giant",Location="Pod",SpeciesId="MIREMAW",SizeClass="Giant",Count=1,CapturedAt=99,MassGrams=600000,MassKg=600}end
 return p
end
-- Guppy has actual base1/2 and future optional4/5, but marker3 absent.
-- It must not invent marker3, use optional without grade, or hide overflow.
local root,model=fixture("GUPPY-01",{1,2,4,5},false)
local grade2=profile("GUPPY-01",2,2,5,0,5,false)
local serialized=serde.encode("json",grade2)
model:SetAttribute("TT_V12UtilityPodRack",2)
local r=Pods.Publish(root,grade2)
check(r.AuthorizedOrdinary==5 and r.ActualOrdinaryMarkers==4 and r.Represented==4 and r.OrdinaryOverflow==1,"exact missing marker and actual optional grade capacity")
check(root:GetAttribute("TT_PodCount_1")==6,"school/cargo count not expanded into extra visual records")
check(root:GetAttribute("TT_PodSpecies_3")==nil and Pods.Marker(root,3)==nil,"no fake missing marker")
check(root:GetAttribute("TT_PodSpecies_4")=="PEBBLEFIN"and root:GetAttribute("TT_PodSpecies_5")=="DARTFIN","pack oldest actual visible cargo into actual optional slots")
check(Pods.NextEmpty(root)==nil,"no unoccupied real marker even if durable overflow")
check(serde.encode("json",grade2)==serialized,"presentation does not mutate mass/cargo ownership")
local pose,marker=Pods.MarkerPose(root,4)
check(marker and(pose.Position-(root.CFrame*marker.CFrame).Position).Magnitude<1e-6,"actual authored marker world pose")
-- Actual public capacity is trusted, but optional grade must also have
-- replicated. Missing grade or capacity can never expand visuals.
model:SetAttribute("TT_V12UtilityPodRack",nil)
check(Pods.Marker(root,4)==nil,"optional hidden until installed grade replicates")
model:SetAttribute("TT_V12UtilityPodRack",2)
root:SetAttribute("TT_V12VisualPodCapacity",nil)
check(Pods.Marker(root,4)==nil,"optional hidden until actual public cap replicates")
Pods.Publish(root,grade2)
-- Grade removed / capacity shrinks. All optional stale records cleared.
local grade0=profile("GUPPY-01",1,0,3,0,3,false)
model:SetAttribute("TT_V12UtilityPodRack",0)
r=Pods.Publish(root,grade0)
check(r.AuthorizedOrdinary==3 and r.Represented==2 and r.OrdinaryOverflow==1,"grade removal does not synthesize marker")
check(root:GetAttribute("TT_PodSpecies_4")==nil and root:GetAttribute("TT_PodSpecies_5")==nil,"optional stale public rows removed")
check(#Pods.Slots(root)==2 and Pods.Marker(root,4)==nil,"base exact visible slots only")
local one=profile("GUPPY-01",1,0,3,0,1,false)
Pods.Publish(root,one);check(Pods.NextEmpty(root)==2,"first exact available authorized marker")
-- Even a wrong class or nested attachment is not a real authored socket.
local fake=Instance.new("Part");fake.Name="Pod_03_SpecimenCenter";fake.Parent=root
local nested=Instance.new("Attachment");nested.Name="Pod_06_SpecimenCenter";nested.Parent=fake
check(Pods.Marker(root,3)==nil and Pods.Marker(root,6)==nil,"not a direct root Attachment, no inferred pod")
-- Tortoise at grade3 has actual 10 separately numbered slots, unlike
-- legacy visual limit7. This does not grant mass or cargo capacity.
local t,tm=fixture("TORTOISE-03",{1,2,3,4,5,6,7,8,9,10},false)
tm:SetAttribute("TT_V12UtilityPodRack",3)
local tp=profile("TORTOISE-03",3,3,10,0,10,false)
r=Pods.Publish(t,tp)
check(#Pods.Slots(t)==10 and r.Represented==10 and r.OrdinaryOverflow==0,"ten true upgraded markers and public identities")
check(t:GetAttribute("TT_PodSpecies_8")=="DARTFIN"and t:GetAttribute("TT_PodSpecies_10")=="DARTFIN","ordinary slot8/10 independent from Boss")
check(Pods.Marker(t,"Boss")==nil,"no invented boss chamber on collector")
local lower=profile("TORTOISE-03",3,3,8,0,9,false)
r=Pods.Publish(t,lower)
check(r.AuthorizedOrdinary==8 and Pods.Marker(t,9)==nil and t:GetAttribute("TT_PodSpecies_9")==nil and r.OrdinaryOverflow==1,"exact lower actual DTO cap overrides installed art maximum")
-- Separate large capsule on KRAKEN with optional ordinary pods.
local k,km=fixture("KRAKEN-04",{1,2,3,4,5},true)
km:SetAttribute("TT_V12UtilityPodRack",3)
local kp=profile("KRAKEN-04",3,3,5,1,5,true)
r=Pods.Publish(k,kp)
check(r.Represented==5 and r.LargeOverflow==0 and #Pods.Slots(k)==6,"five ordinary upgrade markers plus separate actual boss capsule")
check(k:GetAttribute("TT_PodSpecies_Boss")=="MIREMAW"and k:GetAttribute("TT_PodSpecies_5")=="PEBBLEFIN","independent actual ordinary/boss identities")
check(Pods.NextEmpty(k,true)==nil,"occupied actual boss capsule")
kp.Specimens.Giant=nil;Pods.Publish(k,kp)
check(Pods.NextEmpty(k,true)=="Boss","available actual boss marker")
-- No boss marker? Honest large overflow, not a fake capsule or slot.
local kb,kbm=fixture("KRAKEN-04",{1,2},false);kbm:SetAttribute("TT_V12UtilityPodRack",0)
local kbase=profile("KRAKEN-04",1,0,2,1,2,true)
r=Pods.Publish(kb,kbase)
check(r.LargeOverflow==1 and Pods.Marker(kb,"Boss")==nil and kb:GetAttribute("TT_PodSpecies_Boss")==nil,"missing actual boss capsule marker remains durable cargo, no false art")
-- Stale profile from different frame clear all public visual attributes.
r=Pods.Publish(k,one)
check(r.AuthorizedOrdinary==0 and r.AuthorizedLarge==0 and #Pods.Slots(k)==0 and k:GetAttribute("TT_PodSpecies_1")==nil,"wrong active frame does not display another frame cargo")
for _,m in ipairs({model,tm,km,kbm})do m:Destroy()end
print(string.format("V1.2 OPTIONAL AUTHORED POD MARKERS %d checks; exact installed capacity, missing/invalid markers, dynamic slots1..10, separate large capsule, honest overflow and kilogram data unchanged",checks))
