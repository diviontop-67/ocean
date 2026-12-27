-- Independent geometric oracle and camera lifecycle cases. This verifies the
-- real helper's conservative decisions; it does not claim native raster FPS.
local rb=require("@lune/roblox")
local F=require("../src/overhaul_world/VisualFrustum")
local V,V2,CF=rb.Vector3,rb.Vector2,rb.CFrame
local n,sleep,wake,swept=0,0,0,0
local function check(ok,msg)n+=1;assert(ok,msg or ("check "..n))end
local function diag(fov,aspect)
 return math.deg(2*math.atan(math.tan(math.rad(fov)*.5)*math.sqrt(1+aspect^2)))
end
local function camera(cf,fullX,fullY,safeX,safeY,vfov)
 return {CFrame=cf,ViewportSize=V2.new(safeX,safeY),FieldOfView=vfov,DiagonalFieldOfView=diag(vfov,fullX/fullY),
  FieldOfViewMode={Name="Vertical"},ProjectionType={Name="Perspective"},ViewStretch=1}
end
-- Use the hull of four original corner rays to form exact unit separating
-- plane normals (not the tested implementation's padded tangent masks).
local function planes(vfov,aspect)
 local y=math.tan(math.rad(vfov)*.5);local x=y*aspect
 local rays={V.new(-x,-y,-1),V.new(x,-y,-1),V.new(x,y,-1),V.new(-x,y,-1)}
 local p={V.zAxis}
 for i=1,4 do
  local normal=rays[i]:Cross(rays[i%4+1]).Unit
  if normal:Dot(-V.zAxis)>0 then normal=-normal end
  p[#p+1]=normal
 end
 return p,rays
end
-- Exact Euclidean distance to the unpadded infinite perspective cone.
-- Candidate closest points are interior, face projections, the four edge
-- rays, or the apex. A widened separating plane need not be identical to
-- one original face, so requiring the same original face for both segment
-- endpoints would incorrectly reject safe sleep behind a frustum corner.
local function distanceToCone(normals,rays,p)
 local function contains(q)
  for _,normal in ipairs(normals)do if normal:Dot(q)>.0002 then return false end end
  return true
 end
 if contains(p)then return 0 end
 local best=p.Magnitude
 for _,normal in ipairs(normals)do
  local d=normal:Dot(p);local q=p-normal*d
  if contains(q)then best=math.min(best,math.abs(d))end
 end
 for _,ray in ipairs(rays)do
  local t=math.max(0,p:Dot(ray)/ray:Dot(ray));best=math.min(best,(p-ray*t).Magnitude)
 end
 return best
end
local function sweptClear(normals,rays,a,ra,b,br)
 -- Distance to a convex set minus linearly varying radius is convex in t.
 -- Locate its minimum independently of the production plane masks, with
 -- additional endpoints for a closest point at the segment boundary.
 local function d(t)return distanceToCone(normals,rays,a+(b-a)*t)-ra-(br-ra)*t end
 local lo,hi=0,1
 for _=1,22 do
  local t1=(2*lo+hi)/3;local t2=(lo+2*hi)/3
  if d(t1)<d(t2)then hi=t2 else lo=t1 end
 end
 return math.min(d(0),d(1),d((lo+hi)*.5))>.001
end
local seed=93745621
local function rand()seed=(seed*16807)%2147483647;return seed/2147483647 end
local function between(a,b)return a+(b-a)*rand()end
local layouts={
 {1920,1080,1920,1080},{844,390,808,390},{720,320,673,320},{640,360,608,338},
 {390,844,390,808},{360,640,338,608},{768,1024,768,982},{2560,1080,2340,1010},
 {3440,1440,3440,1440},{1000,1000,940,1000},{3840,1080,3630,1080},
}
for _,row in ipairs(layouts)do
 for _,fov in ipairs({10,35,56,70,90,119})do
  local normals,rays=planes(fov,row[1]/row[2])
  local pose=CF.new(between(-470,470),between(-120,10),between(-470,470))*CF.Angles(between(-1.2,1.2),between(-math.pi,math.pi),between(-.7,.7))
  local cam=camera(pose,row[1],row[2],row[3],row[4],fov)
  local view=F.Capture(cam,false);check(view~=nil,"ordinary native projection should be supported")
  for i=1,120 do
   -- Mix exact optical planes, near-origin/camera-behind, corner overlap,
   -- ordinary school or giant bounds and long swept motion.
   local d=between(-300,400)
   local tanY=math.tan(math.rad(fov)*.5);local tanX=tanY*row[1]/row[2]
   local p=if i%4==0 then V.new(math.abs(d)*tanX*between(.86,1.15),math.abs(d)*tanY*between(-1.15,1.15),-d)
    elseif i%4==1 then V.new(between(-25,25),between(-25,25),between(-25,25))
    else V.new(between(-550,550),between(-350,350),-d)
   local rad=if i%6==0 then between(12,48)else between(0,8)
   if F.DefinitelyOutside(view,pose:PointToWorldSpace(p),rad)then
    sleep+=1;check(distanceToCone(normals,rays,p)>rad+.001,"real unpadded sphere intersects optical cone")
    check(p.Magnitude>18+rad,"default near visual guard")
   else wake+=1 end
   local p2=p+V.new(between(-240,240),between(-180,180),between(-240,240));local rad2=between(0,38)
   if F.CanSleep(view,pose:PointToWorldSpace(p),rad,pose:PointToWorldSpace(p2),rad2)then
    swept+=1;check(sweptClear(normals,rays,p,rad,p2,rad2),"whole linearly swept sphere intersects optical cone")
    local delta=p2-p;local dot=delta:Dot(delta)
    local nearest=if dot>1e-8 then math.clamp(-p:Dot(delta)/dot,0,1)else 0
    check((p+delta*nearest).Magnitude>18+math.max(rad,rad2),"swept near visual guard")
   end
  end
 end
end
-- True current camera frame must be used. Changes in yaw, pitch, roll, safe
-- aspect, FOV and missing current cameras cannot reuse old masks.
local center=V.new(0,-14,0);local fish=center+V.new(0,0,-140)
local first=camera(CF.new(center),844,390,808,390,70)
for i=1,360 do
 local side=i%2==0
 local cf=CF.new(center)*CF.Angles(0,if side then math.pi else 0,0)
 local row=layouts[(i-1)%#layouts+1]
 local c=camera(cf,row[1],row[2],row[3],row[4],if i%3==0 then 40 else 75)
 local view=F.Capture(c,false)
 check(view~=nil,"current changing viewport view")
 check(F.DefinitelyOutside(view,fish,3)==side,"180 degree yaw must wake on first visible frame")
 check(F.CanSleep(view,fish,3,fish,3)==side,"same-phase old pose cannot keep actual visible fish asleep")
end
-- Cross-view and near-plane paths remain awake even when both endpoints
-- individually qualify as wholly outside, including differing sphere sizes.
local view=assert(F.Capture(first,false))
local left=center+V.new(-200,0,-20);local right=center+V.new(200,0,-20)
check(F.DefinitelyOutside(view,left,1)and F.DefinitelyOutside(view,right,1))
check(not F.CanSleep(view,left,1,right,28),"opposite-side crossing")
check(not F.CanSleep(view,left,1,center+V.new(-4,0,4),1),"near previously rendered pose")
check(not F.CanSleep(view,left,1,nil,nil),"stream-in without stable prior pose")
check(not F.DefinitelyOutside(view,center+V.new(0,0,20),5),"near rear sphere must remain awake")
check(not F.DefinitelyOutside(view,center+V.new(0,0,70),62),"large giant near spanning sphere must remain awake")
-- Unknown settings, VR and unavailable engine fields all fail open. Camera
-- replacement whose property access throws models stream/engine transition.
local unsupported={
 {FieldOfViewMode={Name="MaxAxis"}},{FieldOfViewMode={Name="Diagonal"}},{ProjectionType={Name="Orthographic"}},
 {ViewStretch=1.0001},{ViewportSize=V2.new(1,500)},{ViewportSize=V2.new(9000,5)},
 {FieldOfView=math.huge},{FieldOfView=0/0},{DiagonalFieldOfView=0/0},{DiagonalFieldOfView=10},
 {CFrame=CF.new(0/0,0,0)},
}
for _,bad in ipairs(unsupported)do
 local c=table.clone(first);for k,val in pairs(bad)do c[k]=val end
 local v=F.Capture(c,false);check(v==nil,"invalid projection must not be trusted")
 check(not F.DefinitelyOutside(v,fish,3));check(not F.CanSleep(v,fish,3,fish,3))
end
for _,key in ipairs({"CFrame","ViewportSize","FieldOfView","DiagonalFieldOfView","FieldOfViewMode","ProjectionType","ViewStretch"})do
 local incomplete=table.clone(first);incomplete[key]=nil
 check(F.Capture(incomplete,false)==nil,"missing engine property")
end
local vanished=setmetatable({},{__index=function()error("camera is being replaced")end})
check(F.Capture(vanished,false)==nil)
check(F.Capture(nil,false)==nil)
check(F.Capture(first,true)==nil,"VR must fail open")
check(F.Capture(first,nil)==nil,"unknown VR state must fail open")
for _,radius in ipairs({-1,0/0,math.huge,1000001})do
 check(not F.DefinitelyOutside(view,fish,radius));check(not F.CanSleep(view,fish,radius,fish,1))
end
check(not F.DefinitelyOutside(view,fish,1,0/0));check(not F.CanSleep(view,fish,3,fish,3,-1))
check(sleep>100 and wake>100 and swept>100)
print("V12 independent frustum corner-plane/whole-sweep/yaw/VR adversarial:",n,"assertions;",sleep,"outside;",wake,"awake;",swept,"swept")
