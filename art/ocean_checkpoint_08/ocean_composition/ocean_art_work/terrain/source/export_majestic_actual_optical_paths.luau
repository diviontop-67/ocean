-- Native-shaped source optical beam anchors, original actual developer art
-- only. Blender clips to real proposed terrain meshes before rendering.
local W=require("../../../ocean_v12_ambient_integrated/src/overhaul_world/WorldConfig")
local O=require("../../../ocean_v12_ambient_integrated/src/overhaul_world/WorldOpticsRules")
local fs=require("@lune/fs");local serde=require("@lune/serde")
local D=serde.decode("json",fs.readFile("ocean_art_work/terrain/source/majestic_review_views_final_candidate.json"))
local rb=require("@lune/roblox");local V=rb.Vector3
local sun=V.new(.38,.87,-.31).Unit
local ray,elev=O.RefractedSunDirection(sun);ray=V.new(ray.X,ray.Y,ray.Z)
local arr=function(v)return {v.X,v.Y,v.Z}end
local rows={};local n=0
for _,q in ipairs(D.Views)do
 local c=q.Camera;local cp=V.new(c[1],c[2],c[3]);local R=W.RegionAt(cp);local Z=W.ZoneAt(cp);local depth=math.max(0,-cp.Y)
 local tr=O.LightTransmission(depth,elev,nil,0);local paths={}
 if R and cp.Y<-.15 and depth<52 and tr>.035 and (not Z or Z.Id~="DeepGrotto")then
  local gx,gz=math.floor(cp.X/18+.5)*18,math.floor(cp.Z/18+.5)*18
  for i=1,8 do
   local a=i*2.399;local rad=8+(i%3)*8
   local bx,bz=gx+math.cos(a)*rad,gz+math.sin(a)*rad
   local water=W.RegionFootprintAt(bx,bz);local floor=water and W.FloorAt(bx,bz)
   if water and water.Id==R.Id and floor then
    local endY=math.max(floor+.3,-54);local bot=V.new(bx,endY,bz);local dist=(endY-.25)/ray.Y;local top=bot-ray*dist
    local tr0,br0=W.RegionFootprintAt(top),W.RegionAt(bot);local h=V.new(math.abs(top.X-bot.X)*.5,0,math.abs(top.Z-bot.Z)*.5)
    if tr0 and br0 and tr0.Id==R.Id and br0.Id==R.Id and W.RegionContainsBox(R.Id,(top+bot)*.5,h)then
     local trans=math.clamp(.985-.37*tr,.64,.98)
     table.insert(paths,{Id=i,Top=arr(top),Bottom=arr(bot),WidthTop=.85+(i%3)*.29,WidthBottom=5.7+(i%3)*1.3,Brightness=.80*tr+.15,BodyOpacity=1-trans,EndOpacity=1-math.min(.985,trans+.12),Transmission=tr,SourceRayUnclipped=true})
     n+=1
    end
   end
  end
 end
 table.insert(rows,{View=q.Name,Depth=depth,SourceTransmission=tr,SourceRayPaths=paths})
end
fs.writeFile("ocean_art_work/terrain/source/MajesticActualReviewOpticalRayPaths.json",serde.encode("json",{SunDirectionWorld=arr(sun),RefractedSunDirection=arr(ray),SourcePathCount=n,Views=rows,Note="Exact retained source optical rule endpoints before actual Blender proposed scene geometry clipping; render only original runtime texture, not native verification."},true))
print("Actual source optical paths",n,"views",#rows)
