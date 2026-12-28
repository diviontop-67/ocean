-- Pure exact actual shared current Luau callbacks; only source-only artist
-- candidate fallback and geometry fit. No code or gameplay modifications.
local serde=require('@lune/serde')
local fs=require('@lune/fs')
local Motion=require('../../../ocean_v12_ambient_integrated/src/subcapture/CreatureMotion')
local Rules=require('../../../ocean_v12_ambient_integrated/src/overhaul_world/AquariumExhibitRules')
local base='ocean_art_work/starter_fish_original'
local ids={'NEON_TETRA','FANCY_GUPPY','ZEBRA_DANIO','SUNSET_PLATY','SAILFIN_MOLLY','TIGER_BARB','BRONZE_CORYDORAS','HONEY_GOURAMI','CROWNFAN_BETTA','BOESEMAN_RAINBOWFISH','RUBY_DISCUS'}
local keys={'Fish_NeonTetra_A','Fish_FancyGuppy_A','Fish_ZebraDanio_A','Fish_SunsetPlaty_A','Fish_SailfinMolly_A','Fish_TigerBarb_A','Fish_BronzeCorydoras_A','Fish_HoneyGourami_A','Fish_CrownfanBetta_A','Fish_BoesemanRainbowfish_A','Fish_RubyDiscus_A'}
local bones={'Spine_02','Spine_03','Spine_04','Tail_01','Tail_02','Tail_03','Dorsal','Anal','Pectoral_L','Pectoral_R','Pelvic_L','Pelvic_R'}
local states={'CRUISE','EXHIBIT','POD','TELL','ACTIVE','ESCAPE','RECOVERY','STUNNED','RESTRAINED','HOLDING','CAPTURE'}
local samples={}
for _,state in ipairs(states)do
 local sampleN=if state=="EXHIBIT"then 192 else 32
 for j=0,sampleN-1 do
  local phase=math.pi*2*j/sampleN;local t=(j*13%sampleN)/17.3;local speed=if state=='EXHIBIT'then .45 elseif j%4==0 then 0 else 2;local reduced=j%5==0;local reaction=state~='EXHIBIT'and j%3==0
  local pose={State=state,Phase=phase,Time=t,Speed=speed,Reduced=reduced,Reaction=reaction,Angles={}}
  for _,name in ipairs(bones)do
   local k,i,side=Motion.Classify(name);assert(k)
   local angle=Motion.Angle(ids[1],k,i,side,t,phase,state,speed,reduced,reaction)
   for _,id in ipairs(ids)do assert(Motion.Profiles[id]==nil and Motion.Angle(id,k,i,side,t,phase,state,speed,reduced,reaction)==angle)end
   pose.Angles[name]={Axis=if k=='Fin'then 'Fin'else'Up',Angle=angle}
  end
  table.insert(samples,pose)
 end
end
local fits={}
for i,key in ipairs(keys)do
 local variants={}
 for j=0,2 do
  local file=key..(if j==0 then ''else'_LOD'..j)
  local p=base..'/models/'..key..'/'..file..'_stats.json'
  if fs.isFile(p)then
   local data=serde.decode('json',fs.readFile(p));local D=data.restBounds.dimensions
   local body={X=D[1],Y=D[3],Z=D[2]};local tank={X=7.2,Y=4.0,Z=4.2};local rows={}
   for _,sizeClass in ipairs({'Small','Standard','Large'})do
    local fit=Rules.Fit(body,tank,ids[i],sizeClass);assert(fit)
    for j=0,1440 do local phase=math.pi*2*j/1440;assert(Rules.Contained(fit,Rules.Sample(fit,0,phase,0,false)))end
    rows[sizeClass]=fit
   end
   variants[file]={SHA=data.sha256,Fits=rows}
  end
 end
 fits[ids[i]]=variants
end
fs.writeFile(base..'/ACTUAL_CURRENT_FALLBACK_AND_TANK_FITS.json',serde.encode('json',{SourceOnly=true,NativeStudioVerified=false,NewIdsCurrentlyUnintegrated=true,SampleCount=#samples,Samples=samples,Fits=fits},true))
print('ACTUAL CURRENT LUAU FALLBACK',#samples,'POSES, PROPOSED FISH',#ids)
