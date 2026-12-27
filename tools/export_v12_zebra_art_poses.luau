-- Exact original low-poly source angles for the optional species' independently
-- tuned runtime profile; no animation upload or model mutation.
local fs=require("@lune/fs");local serde=require("@lune/serde");local process=require("@lune/process")
local Motion=require("../src/subcapture/CreatureMotion");local M=require("../src/subcapture/CreatureArtManifest")
local rows={}
for _,state in ipairs({"CRUISE","EXHIBIT","POD","TELL","ACTIVE","ESCAPE","RECOVERY","STUNNED","HOLDING","CAPTURE"})do
 for i=0,31 do
  local t=(i*13%32)/17.3;local phase=2*math.pi*i/32;local speed=if i%4==0 then 0 else 2;local reduced=i%5==0
  local angles={};for name in pairs(M.Fish_ZebraAngelfish_A.Joints)do
   local kind,index,side=Motion.Classify(name)
   if kind then angles[name]={Axis=if kind=="Fin"then "Fin"else "Up",Angle=Motion.Angle("ZEBRAANGELFISH",kind,index,side,t,phase,state,speed,reduced,true)}end
  end
  table.insert(rows,{State=state,Angles=angles})
 end
end
fs.writeFile(assert(process.args[1],"output JSON required"),serde.encode("json",rows));print("Exported "..#rows.." exact Zebra motion poses")
