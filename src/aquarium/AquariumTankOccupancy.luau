--!nonstrict
-- Shared pure multi-specimen occupancy and physical wet-cell planning.
-- Existing V3/V4 singular saves remain byte-compatible. SpecimenIds exists
-- only for two or more independent durable specimens, never with SpecimenId.
-- Count includes every school member; no extra income/currency authority.
local O={}
local MAX=24
local function spec(x,y,z,nx,ny,nz)return table.freeze({X=x,Y=y,Z=z,NX=nx,NY=ny,NZ=nz,Capacity=nx*ny*nz})end
-- Exact empty wet prisms from existing authored and revised native source
-- contracts. Capacity is bounded by explicit non-overlapping visual cells,
-- not tank exterior dimension, fake fish/loot or client assertion.
local starter=spec(7.2,4,4.2,2,2,2)
local medium=spec(9.6,5.1,5.2,3,2,2)
local specs=table.freeze({TankStarterA=starter,TankStarterB=starter,TankStarterC=starter,
 TankReefA=medium,TankReefB=medium,TankBrineA=medium,TankBrineB=medium,
 TankRiverA=spec(12.9,5.7,7.7,3,2,3),TankDeepA=spec(13.3,7.2,8.2,4,2,3),
 TankApexA=spec(18.9,9.5,27.4,1,1,1)})
-- Explicit new unified-only source art wet prism, exact final both-tier
-- actual raw reimport manifest 58700a13... and proof 3f385978... . The
-- original legacy geometry/capacity remains untouched and no native
-- activation is inferred from source art proof.
local expandedApex=table.freeze({X=20,Y=11,Z=28.8,NX=1,NY=1,NZ=1,Capacity=1,UnifiedApex=true})
function O.UnifiedWetSpec(tankId)return if tankId=='TankApexA'then expandedApex else specs[tankId]end
-- Exact approved unified 68x70 authored tank-center/yaw contract.
-- Ordinary local wet floor 1.45, art origin .12; actual expanded Apex lower7.55/upper18.55.
-- Geometry authority of the legacy WorldConfig remains byte-identical.
local function wetPose(x,y,z,yaw)return table.freeze({X=x,Y=y,Z=z,Yaw=yaw})end
local wetOrigins=table.freeze({
 TankStarterA=wetPose(-8.8,3.57,-12.8,-90),TankStarterB=wetPose(8.8,3.57,-12.8,90),TankStarterC=wetPose(-8.8,3.57,-25.6,-90),
 TankReefA=wetPose(-24.5,4.12,-12.25,0),TankReefB=wetPose(-24.5,4.12,-26.75,180),
 TankBrineA=wetPose(24.5,4.12,-12.25,0),TankBrineB=wetPose(24.5,4.12,-26.75,180),
 TankRiverA=wetPose(-23,4.42,18.2,90),TankDeepA=wetPose(25,5.17,18.2,0),TankApexA=wetPose(0,13.17,13,0),
})
function O.WetOrigin(tankId)return wetOrigins[tankId]end
function O.MatchesWetMarker(tankId,bounds,expected,unified)
 local w=if unified==true then O.UnifiedWetSpec(tankId)else specs[tankId];if not w or typeof(expected)~='CFrame'or not bounds then return false end
 local ok,valid=pcall(function()
  local cf=bounds.CFrame
  if typeof(cf)~='CFrame'then return false end
  local delta=(cf.Position-expected.Position).Magnitude;if delta~=delta or delta>.03 then return false end
  for _,d in ipairs({cf.RightVector:Dot(expected.RightVector),cf.UpVector:Dot(expected.UpVector),cf.LookVector:Dot(expected.LookVector)})do if d~=d or d<.99995 then return false end end
  for _,axis in ipairs({'X','Y','Z'})do
   local actual=bounds:GetAttribute('Bounds'..axis)
   if type(actual)~='number'or actual~=actual or math.abs(actual-w[axis])>.03 then return false end
  end
  return true
 end)
 return ok and valid==true
end
function O.Spec(tankId)return specs[tankId]end
function O.Capacity(tankId)local s=specs[tankId];return s and s.Capacity or 0 end
local function id(v)return type(v)=='string'and #v>=1 and #v<=128 and string.match(v,'^[%w_%.:/%-]+$')~=nil end
function O.ReadIds(tank)
 if type(tank)~='table'then return nil end
 local singular,multi=tank.SpecimenId,tank.SpecimenIds
 if singular~=nil then return if multi==nil and id(singular)then {singular}else nil end
 if multi==nil then return {}end
 if type(multi)~='table'or #multi<2 or #multi>MAX then return nil end
 local n=0;for k in pairs(multi)do n+=1;if type(k)~='number'or k%1~=0 or k<1 or k>#multi then return nil end end
 if n~=#multi then return nil end
 local out={};local prior=nil
 for i=1,#multi do local v=multi[i];if not id(v)or prior and v<=prior then return nil end;out[i]=v;prior=v end
 return out
end
function O.WriteIds(tank,ids)
 if type(tank)~='table'or type(ids)~='table'or #ids>MAX then return false end
 local out={};local seen={};local n=0
 for k,v in pairs(ids)do n+=1;if not id(v)or seen[v]or type(k)~='number'or k%1~=0 or k<1 or k>#ids then return false end;seen[v]=true;out[#out+1]=v end
 if n~=#ids then return false end
 table.sort(out);tank.SpecimenId=if #out==1 then out[1]else nil
 tank.SpecimenIds=if #out>=2 then out else nil
 return true
end
function O.Contains(tank,specimenId)
 local ids=O.ReadIds(tank);return ids~=nil and table.find(ids,specimenId)~=nil
end
function O.Remove(tank,specimenId)
 local ids=O.ReadIds(tank);local i=ids and table.find(ids,specimenId)
 if not i then return false end
 table.remove(ids,i);return O.WriteIds(tank,ids)
end
local sizeNames={'Small','Standard','Large'}
local function pack(spec,fish)
 -- Larger specimens reserve contiguous X cells (1/2/3 size units). Search
 -- a bounded adaptive integer grid; keep the largest usable clear cell,
 -- then deterministic smaller grids. All cells remain in the true wet box.
 local best=nil
 for nx=1,spec.NX do for ny=1,spec.NY do for nz=1,spec.NZ do
  local cap=nx*ny*nz;local used=table.create(ny*nz,0);local placements={};local ok=true;local score=math.huge
  local dx,dy,dz=spec.X/nx,spec.Y/ny,spec.Z/nz
  for _,fishRow in ipairs(fish)do
   local w=fishRow.Weight;local choose=nil
   for i=1,#used do if used[i]+w<=nx then choose=i;break end end
   if not choose then ok=false;break end
   local col=used[choose];used[choose]+=w
   local layer=(choose-1)%ny;local depth=math.floor((choose-1)/ny)
   -- Each fish receives an exclusive rectangular prism. Cell endpoints
   -- touch but the visual fit retains additional positive interior margin.
   local cell={X=dx*w,Y=dy,Z=dz,CenterX=-spec.X*.5+(col+w*.5)*dx,CenterY=-spec.Y*.5+(layer+.5)*dy,CenterZ=-spec.Z*.5+(depth+.5)*dz}
   local p=table.clone(fishRow);p.Cell=cell;placements[#placements+1]=p
   score=math.min(score,cell.X*.5,cell.Z*.5,cell.Y*1.15)
  end
  if ok and(not best or score>best.Score+1e-8 or math.abs(score-best.Score)<=1e-8 and cap<best.Cells)then best={Fish=placements,Score=score,Cells=cap,NX=nx,NY=ny,NZ=nz}end
 end end end
 return best
end
function O.PlanEntries(tankId,water,entries,catalog,unified)
 local s=if unified==true then O.UnifiedWetSpec(tankId)else specs[tankId];if not s or type(entries)~='table'or #entries>MAX or type(catalog)~='table'then return nil,'InvalidTankOccupancy'end
 local fish={};local realWeight=0;local seen=0
 for key in pairs(entries)do seen+=1;if type(key)~='number'or key%1~=0 or key<1 or key>#entries then return nil,'InvalidTankOccupancy'end end
 if seen~=#entries then return nil,'InvalidTankOccupancy'end
 for i,e in ipairs(entries)do
  if type(e)~='table'or type(e.SpeciesId)~='string'or not catalog.Species[e.SpeciesId]then return nil,'InvalidSpecimen'end
  local histogram=catalog.SchoolHistogram(e.SizeClass,e.Count,e.SchoolSizes)
  if not histogram or(e.SpeciesId=='MIREMAW'or e.SpeciesId=='ZEBRAANGELFISH')and e.Count~=1 then return nil,'InvalidSchool'end
  local individual=0
  for rank,size in ipairs(sizeNames)do
   if histogram[rank]>0 then
    local ok,why=catalog.Compatible(e.SpeciesId,size,tankId,water);if not ok then return nil,why end
    local w=if tankId=='TankApexA'then 1 else catalog.SpecimenSize(e.SpeciesId,size)
    if type(w)~='number'or w<1 or w>3 then return nil,'InvalidSpecimen'end
    for _=1,histogram[rank]do
     individual+=1;realWeight+=w;fish[#fish+1]={EntryIndex=i,IndividualIndex=individual,SpeciesId=e.SpeciesId,SizeClass=size,Weight=w}
    end
   end
  end
 end
 local total=#fish
 if total>s.Capacity then return nil,'TankFull'end
 -- Existing legal single school of up to seven may have a weighted total
 -- greater than the new allowance. Preserve it as a whole school; it
 -- occupies the complete tank, and no additional independent specimen is
 -- allowed beyond the true weighted/contiguous capacity.
 local overflow=#entries==1 and total>1 and realWeight>s.Capacity
 if realWeight>s.Capacity and not overflow then return nil,'TankFull'end
 table.sort(fish,function(a,b)if a.Weight~=b.Weight then return a.Weight>b.Weight end;if a.EntryIndex~=b.EntryIndex then return a.EntryIndex<b.EntryIndex end;return a.IndividualIndex<b.IndividualIndex end)
 if total==0 then return {Fish={},FishCount=0,UsedUnits=0,Capacity=s.Capacity,FreeUnits=s.Capacity,EntryCount=0,FullWet=s}end
 if total==1 then
  fish[1].Cell={X=s.X,Y=s.Y,Z=s.Z,CenterX=0,CenterY=0,CenterZ=0}
  return {Fish=fish,FishCount=1,UsedUnits=realWeight,Capacity=s.Capacity,FreeUnits=s.Capacity-realWeight,EntryCount=1,FullWet=s,LegacySingle=true}
 end
 local packed=if overflow then nil else pack(s,fish)
 if not packed and #entries==1 and total<=7 then
  overflow=true;for _,row in ipairs(fish)do row.Weight=1 end;packed=pack(s,fish)
 end
 if not packed then return nil,'TankLayoutFull'end
 local used=if overflow then s.Capacity else realWeight
 return {Fish=packed.Fish,FishCount=total,UsedUnits=used,Capacity=s.Capacity,FreeUnits=s.Capacity-used,EntryCount=#entries,FullWet=s,LegacySchoolOverflow=overflow,Grid={packed.NX,packed.NY,packed.NZ}}
end
function O.Plan(tankId,tank,specimens,catalog,unified)
 local ids=O.ReadIds(tank);if not ids or type(specimens)~='table'then return nil,'InvalidTankOccupancy'end
 local entries={}
 for _,v in ipairs(ids)do local e=specimens[v];if type(e)~='table'or e.Id~=v then return nil,'InvalidAssignment'end;entries[#entries+1]=e end
 local plan,why=O.PlanEntries(tankId,tank.WaterType,entries,catalog,unified)
 if plan then plan.Ids=ids end
 return plan,why
end
function O.CanAccept(tankId,tank,specimens,specimen,catalog)
 local ids=O.ReadIds(tank)
 if not ids or type(specimen)~='table'or not id(specimen.Id)or specimens[specimen.Id]~=specimen then return false,'InvalidTankOccupancy'end
 if table.find(ids,specimen.Id)then local ok,why=O.Plan(tankId,tank,specimens,catalog);return ok~=nil,why end
 if #ids>=MAX then return false,'TankFull'end
 ids[#ids+1]=specimen.Id;local probe=table.clone(tank)
 if not O.WriteIds(probe,ids)then return false,'InvalidTankOccupancy'end
 local plan,why=O.Plan(tankId,probe,specimens,catalog);return plan~=nil,why
end
-- Bounded public presentation only, never private IDs or grants.
-- Server emits exact confirmed display rows, never accepts a client roster.
function O.EncodeDisplay(entries)
 if type(entries)~='table'or #entries<1 or #entries>MAX then return nil end
 local rows={}
 for i,e in ipairs(entries)do
  if type(e)~='table'or type(e.SpeciesId)~='string'or #e.SpeciesId>40 or not e.SpeciesId:match('^[A-Z0-9_]+$')or not table.find(sizeNames,e.SizeClass)or type(e.Count)~='number'or e.Count%1~=0 or e.Count<1 or e.Count>7 then return nil end
  local hist=e.SchoolSizes or '-'
  if type(hist)~='string'or(hist~='-'and not hist:match('^[0-7]/[0-7]/[0-7]$'))then return nil end
  local expiry=e.TreatEndsAt or 0
  if type(expiry)~='number'or expiry~=expiry or expiry<0 or expiry>1e12 then return nil end
  rows[i]=table.concat({e.SpeciesId,e.SizeClass,tostring(e.Count),hist,tostring(math.floor(expiry)),e.Featured==true and '1'or '0'},'|')
 end
 return table.concat(rows,';')
end
function O.DecodeDisplay(raw)
 if type(raw)~='string'or #raw<1 or #raw>2048 then return nil end
 local entries={}
 for row in raw:gmatch('[^;]+')do
  local species,size,count,hist,expiry,featured=row:match('^([A-Z0-9_]+)|([A-Za-z]+)|([1-7])|([0-7/%-]+)|(%d+)|([01])$')
  if not species then return nil end
  entries[#entries+1]={SpeciesId=species,SizeClass=size,Count=tonumber(count),SchoolSizes=if hist~='-'then hist else nil,TreatEndsAt=tonumber(expiry),Featured=featured=='1'}
  if #entries>MAX then return nil end
 end
 -- Reject malformed separators, extra fields, noncanonical numbers.
 if O.EncodeDisplay(entries)~=raw then return nil end
 return entries
end
function O.StructuralDisplayKey(entries)
 local stable={}
 for i,e in ipairs(entries)do stable[i]={SpeciesId=e.SpeciesId,SizeClass=e.SizeClass,Count=e.Count,SchoolSizes=e.SchoolSizes}end
 return O.EncodeDisplay(stable)
end
return O
