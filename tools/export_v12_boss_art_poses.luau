-- Export actual runtime scalar bone angles for the independent Blender reimport
-- geometry check. No native Studio/asset mutation and no animation upload.
local fs=require("@lune/fs");local serde=require("@lune/serde");local process=require("@lune/process")
local Motion=require("../src/subcapture/CreatureMotion")
local manifest=require("../src/subcapture/CreatureArtManifest")
local rows={}
local modes={
 {State="CRUISE",Mode="CRUISE"}, {State="RECOVERY",Mode="RECOVERY"}, {State="STUNNED",Mode="STUNNED"},
 {State="TELL",Mode="TELL"}, {State="ACTIVE",Mode="ACTIVE"},
 {State="HOLDING",Mode="Clamp"},{State="HOLDING",Mode="Lift"},{State="HOLDING",Mode="Roll"},{State="HOLDING",Mode="Dive"},
 {State="RECOVERY",Mode="Release"},{State="CAPTURE",Mode=nil},{State="ESCAPE",Mode=nil},
}
for _,m in ipairs(modes)do
 for i=0,31 do
  local t=(i*13%32)/17.3;local phase=math.pi*2*i/32
  local speed=if i%4==0 then 0 else 2;local reduced=i%5==0
  local p=if m.Mode then {Mode=m.Mode,Progress=i/31}else nil
  local angles={};local jaw,lure=Motion.BossAngles(t,phase,p,reduced)
  for name in pairs(manifest.Creature_Miremaw_A.Joints)do
   local k,index,side=Motion.Classify(name)
   if k then angles[name]={Axis=if k=="Fin"then "Fin"else "Up",Angle=Motion.Angle("MIREMAW",k,index,side,t,phase,m.State,speed,reduced,true)}
   elseif name=="Jaw"then angles[name]={Axis="Jaw",Angle=jaw}
   elseif name=="Lure"then angles[name]={Axis="Up",Angle=lure}end
  end
  table.insert(rows,{State=m.State,Mode=m.Mode or "Neutral",Angles=angles})
 end
end
fs.writeFile(assert(process.args[1],"output JSON path required"),serde.encode("json",rows))
print("Exported "..#rows.." actual runtime boss poses")
