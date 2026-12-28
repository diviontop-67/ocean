-- Source-only visual candidates. No game catalogue/ownership/spawn additions.
local Motion=require("../../../ocean_v12_multifish_candidate/src/subcapture/CreatureMotion")
local R=require("../../../ocean_v12_multifish_candidate/src/overhaul_world/AquariumExhibitRules")
local fs=require("@lune/fs");local serde=require("@lune/serde")
local names={}
for j=1,8 do table.insert(names,("Spine_%02d"):format(j))end
for j=1,6 do table.insert(names,("Tail_%02d"):format(j))end
for _,n in ipairs({"Pectoral_L","Pectoral_R","Pelvic_L","Pelvic_R","Dorsal","Anal","Head"})do table.insert(names,n)end
local ids={"ARAPAIMA","SILVER_AROWANA","ALLIGATOR_GAR","RIVER_STINGRAY","RED_BELLIED_PIRANHA","ELECTRIC_EEL","LAKE_STURGEON"}
local keys={"Fish_Arapaima_A","Fish_SilverArowana_A","Fish_AlligatorGar_A","Fish_FreshwaterStingray_A","Fish_RedBelliedPiranha_A","Fish_ElectricEel_A","Fish_LakeSturgeon_A"}
local samples={};local stateSamples={};local N=128
local function row(state,t,phase,speed,reduced,reaction)
 local angles={}
 for _,name in ipairs(names)do
  local kind,index,side=Motion.Classify(name)
  if kind then
   local angle=Motion.Angle(ids[1],kind,index,side,t,phase,state,speed,reduced,reaction)
   for _,id in ipairs(ids)do assert(Motion.Profiles[id]==nil and Motion.Angle(id,kind,index,side,t,phase,state,speed,reduced,reaction)==angle)end
   angles[name]={Axis=if kind=="Fin" then "Fin" else "Up",Angle=angle,Kind=kind,Index=index}
  end
 end
 return {State=state,Time=t,Phase=phase,Speed=speed,Reduced=reduced,Reaction=reaction,Angles=angles}
end
for _,speed in ipairs({.45,.68})do for _,reduced in ipairs({false,true})do for j=0,N-1 do
 table.insert(samples,row("EXHIBIT",0,math.pi*10*j/N,speed,reduced,false))
end end end
for _,state in ipairs({"CRUISE","POD","TELL","ACTIVE","ESCAPE","RECOVERY","STUNNED","RESTRAINED","HOLDING","CAPTURE"})do
 for j=0,63 do table.insert(stateSamples,row(state,(j*13%64)/17.3,math.pi*10*j/64,if j%4==0 then 0 else 2,j%5==0,j%3==0))end
end
local root="ocean_art_work/advanced_river_fish_original"
local fits={}
for i,key in ipairs(keys)do
 local out={}
 for lod=0,2 do
  local name=key..(if lod==0 then "" else ("_LOD"..lod))
  local d=serde.decode("json",fs.readFile(root.."/models/"..key.."/"..name.."_stats.json"))
  local a=d.restBounds.dimensions;local body={X=a[1],Y=a[3],Z=a[2]};local tank={X=12.9,Y=5.7,Z=7.7}
  local sizes={}
  for _,size in ipairs({"Small","Standard","Large"})do
   sizes[size]=assert(R.Fit(body,tank,ids[i],size))
  end
  out[name]={SHA=d.sha256,Fits=sizes}
 end
 fits[ids[i]]=out
end
fs.writeFile(root.."/ACTUAL_CURRENT_RIVER_SOURCE_ANGLE_SAMPLES.json",serde.encode("json",{SourceOnly=true,NoNewSpeciesAuthority=true,RuntimeFallback="PEBBLEFIN",ExactSourceAngleSamples=samples,ExactOtherStateSamples=stateSamples,PhaseCount=N,FullJointSharedPhasePeriod=math.pi*10,Profile=Motion.Profiles.PEBBLEFIN,HypotheticalExistingRiverFitUnapprovedAdmission=fits},true))
print("ACTUAL_SOURCE_MOTION",#samples,#stateSamples)
