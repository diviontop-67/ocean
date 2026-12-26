--!nonstrict
-- Visible cargo only. The real durable profile/server owns count and kg
-- limits, specimen identity, and capture grants. Existing artist markers
-- are authoritative for presentation placement, never gameplay capacity.
local Pods={}
local Base={["GUPPY-01"]=3,["MANTA-02"]=2,["TORTOISE-03"]=7,["KRAKEN-04"]=2}
Pods.MaxOrdinary=10
local function integer(x,lo,hi)return type(x)=="number"and x==x and x>=lo and x<=hi and x==math.floor(x)end
local function parentFrame(root)
 return root and root.Parent and root.Parent:GetAttribute("TT_V12FrameId")
end
local function actual(root,slot)
 if not root then return nil end
 local name=if slot=="Boss"then "MonsterCapsule_01_SpecimenCenter"else string.format("Pod_%02d_SpecimenCenter",slot)
 local a=root:FindFirstChild(name)
 return if a and a:IsA("Attachment")and a.Parent==root then a else nil
end
local function serverCapacity(root,profile)
 local frame=parentFrame(root);local base=Base[frame]
 if not base or type(profile)~="table"or profile.ActiveFrame~=frame then return 0,0 end
 local owned=profile.OwnedFrames and profile.OwnedFrames[frame]
 if type(owned)~="table"then return 0,0 end
 local grade=owned.Modules and owned.Modules.PodRack
 local rank=owned.Rank
 grade=if integer(grade,1,3)and integer(rank,1,3)and grade<=rank then grade else 0
 local cap=base+grade
 if integer(profile.PodCapacity,0,Pods.MaxOrdinary)then cap=math.min(cap,profile.PodCapacity)end
 local large=if frame=="KRAKEN-04"then 1 else 0
 if integer(profile.LargePodCapacity,0,1)then large=math.min(large,profile.LargePodCapacity)end
 return cap,large
end
local function clientCapacity(root)
 local frame=parentFrame(root);local base=Base[frame]
 if not base then return 0,0 end
 local model=root.Parent
 local grade=model:GetAttribute("TT_V12UtilityPodRack")
 grade=if integer(grade,1,3)then grade else 0
 local published=root:GetAttribute("TT_V12VisualPodCapacity")
 -- If optional capacity has not replicated, show only actual base markers.
 -- Never infer an extra marker from mass, current cargo count, or artwork.
 local cap=if integer(published,0,Pods.MaxOrdinary)then math.min(published,base+grade)else base
 local pLarge=root:GetAttribute("TT_V12VisualLargePodCapacity")
 local large=if frame=="KRAKEN-04"then (if integer(pLarge,0,1)then pLarge else 1)else 0
 return cap,large
end
function Pods.Marker(root,slot)
 local cap,large=clientCapacity(root)
 if slot=="Boss"then return if large>0 then actual(root,slot)else nil end
 if not integer(slot,1,cap)then return nil end
 return actual(root,slot)
end
function Pods.MarkerPose(root,slot)
 local a=Pods.Marker(root,slot)
 -- Markers are regenerated directly on the actual native SubRoot.
 return if a then root.CFrame*a.CFrame else nil,a
end
function Pods.Slots(root)
 local cap,large=clientCapacity(root);local out={}
 for i=1,cap do if actual(root,i)then out[#out+1]=i end end
 if large>0 and actual(root,"Boss")then out[#out+1]="Boss"end
 return out
end
function Pods.NextEmpty(root,large)
 if not root then return nil end
 if large then
  local a=Pods.Marker(root,"Boss")
  return if a and root:GetAttribute("TT_PodSpecies_Boss")==nil then "Boss"else nil
 end
 for _,i in ipairs(Pods.Slots(root))do
  if i~="Boss"and root:GetAttribute("TT_PodSpecies_"..i)==nil then return i end
 end
 return nil
end
local function validSample(s)
 return type(s)=="table"and s.Location=="Pod"and type(s.Id)=="string"
  and type(s.SpeciesId)=="string"and type(s.SizeClass)=="string"
  and integer(s.Count,1,1000)
end
local function sortTime(s)
 local t=s.CapturedAt;return if type(t)=="number"and t==t and math.abs(t)<1e15 then t else 0
end
local function write(root,slot,sample)
 root:SetAttribute("TT_PodSpecies_"..slot,sample and sample.SpeciesId)
 root:SetAttribute("TT_PodSize_"..slot,sample and sample.SizeClass)
 root:SetAttribute("TT_PodCount_"..slot,sample and sample.Count)
end
-- Server-only caller invokes with the actual authorized durable owner
-- DTO. Missing optional artist markers count as display overflow, not
-- lost cargo. No fake Attachment, physical pod, or inventory edit.
function Pods.Publish(root,profile)
 if not root then return nil end
 local cap,large=serverCapacity(root,profile)
 local ordinary,boss={},{}
 if cap>0 or large>0 then
  for _,s in pairs(profile.Specimens or {})do
   if validSample(s)then table.insert(if s.SpeciesId=="MIREMAW"then boss else ordinary,s)end
  end
 end
 local function less(a,b)
  local t1,t2=sortTime(a),sortTime(b)
  if t1~=t2 then return t1<t2 end
  return a.Id<b.Id
 end
 table.sort(ordinary,less);table.sort(boss,less)
 local represented,markerCount=0,0
 for i=1,Pods.MaxOrdinary do
  -- Existing, correctly named direct-root authored slot only. If an
  -- earlier marker is absent, pack oldest visible cargo into the next
  -- valid slot. This matches first-free-slot retrieval presentation.
  local a=if i<=cap then actual(root,i)else nil
  local sample=nil
  if a then
   markerCount+=1;sample=ordinary[represented+1]
   if sample then represented+=1 end
  end
  write(root,i,sample)
 end
 local bossMarker=if large>0 then actual(root,"Boss")else nil
 local bossSample=if bossMarker then boss[1]else nil
 write(root,"Boss",bossSample)
 local overflow=math.max(0,#ordinary-represented)
 local overflowLarge=math.max(0,#boss-(if bossSample then 1 else 0))
 root:SetAttribute("TT_V12VisualPodCapacity",cap);root:SetAttribute("TT_V12VisualLargePodCapacity",large)
 root:SetAttribute("TT_V12VisualPodMarkerCount",markerCount)
 root:SetAttribute("TT_V12OverflowPods",overflow);root:SetAttribute("TT_V12OverflowLargePods",overflowLarge)
 return {AuthorizedOrdinary=cap,AuthorizedLarge=large,ActualOrdinaryMarkers=markerCount,Represented=represented,
  OrdinaryOverflow=overflow,LargeOverflow=overflowLarge}
end
return Pods
