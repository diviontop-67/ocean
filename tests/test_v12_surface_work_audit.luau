--!nonstrict
-- Actual generated radial water polygons and native-shaped optional crest
-- fixtures. Counter comparisons are offline work/equality, never FPS.
local fs=require("@lune/fs");local luau=require("@lune/luau");local r=require("@lune/roblox")
local n=0;local function ck(v,m)n+=1;assert(v,m or tostring(n))end
local function eq(a,b,m)ck(a==b,(m or "").." got "..tostring(a).." expected "..tostring(b))end
local root=r.Instance.new("Workspace");local templates=r.Instance.new("Folder");local vfx=r.Instance.new("Folder");vfx.Name="VFX";vfx.Parent=templates
for _,name in ipairs({"WaterSurface_Fresh_Color","WaterSurface_Salt_Color","WaterSurface_CellOverlay"})do
 local t=r.Instance.new("Texture");t.Name=name;t.Texture="fixture://verified-water-"..name;t:SetAttribute("TT_VerifiedVFX",true);t.Parent=vfx
end
local tag={AddTag=function()end,GetTagged=function()return {}end};local service={CollectionService=tag,VRService={VREnabled=false}}
local cache,names={},{}
for _,file in ipairs(fs.readDir("src/overhaul_world"))do if file:match("%.luau$")then local k=file:gsub("%.luau$","");names[k]=k end end
local function load(k)
 if cache[k]then return cache[k]end
 local fn=luau.load(fs.readFile("src/overhaul_world/"..k..".luau"),{environment={script={Parent=names},require=load,workspace=root,game={GetService=function(_,s)return service[s]end},Instance=r.Instance,Enum=r.Enum,Vector3=r.Vector3,Vector2=r.Vector2,CFrame=r.CFrame,Color3=r.Color3,NumberRange=r.NumberRange,NumberSequence=r.NumberSequence,NumberSequenceKeypoint=r.NumberSequenceKeypoint,ColorSequence=r.ColorSequence,UDim2=r.UDim2,UDim=r.UDim,task={spawn=function()end,wait=function()end}}})
 cache[k]=fn();return cache[k]
end
local W,B,S,O,F=load("WorldConfig"),load("WorldBuilder"),load("WorldSurfacePresentation"),load("WorldOpticsRules"),load("VisualFrustum")
local V=r.Vector3;local function v(x,y,z)return V.new(x,y,z)end
local world=assert(B.Build(root,{templates=templates,catalog=require("../src/aquarium/AquariumCatalog"),allowFallback=true}))
local cam={CFrame=r.CFrame.new(245,4,95)};local clock=1000
local s=S.new({mobile=true,cameraProvider=function()return cam end,worldProvider=function()return world end,templatesProvider=function()return templates end,now=function()return clock end})
s:_scanSurfaces();eq(#s.tileList,333,"actual generated radial tile count")
local originalNearest=O.NearestXZ;local actualNearest,coldNearest=0,0
O.NearestXZ=function(...)actualNearest+=1;return originalNearest(...)end
local ref={tiles={},dirty=true,grid=nil,next=nil}
local function resetRef()
 ref.tiles={}
 for _,tile in ipairs(s.tileList)do ref.tiles[#ref.tiles+1]=table.clone(tile)end
 ref.dirty=true;ref.grid=s.tileGrid;ref.next=s.tileNext
end
resetRef();s.tileDirty=true
-- Uncached, old cadence oracle uses actual polygon geometry and identical
-- highlight weights/ordering, never a guessed center-only nearest list.
local function coldPick(cp,now)
 local grid=math.floor(cp.X/18)..":"..math.floor(cp.Z/18)
 if not ref.dirty and ref.grid==grid and now<(ref.next or 0)then return end
 ref.dirty=false;ref.grid=grid;ref.next=now+.38
 local all={}
 for _,e in ipairs(ref.tiles)do local _,_,d2=originalNearest(e.Vertices,cp.X,cp.Z);coldNearest+=1;if d2 then all[#all+1]={Tile=e,D=d2}end;e.Active=false end
 for _,tile in ipairs(ref.tiles)do if tile.Radial and tile.HighlightWanted then
  local d=math.sqrt((tile.Center.X-cp.X)^2+(tile.Center.Z-cp.Z)^2)
  local a=math.clamp(((s.highlightEnd or 138)-d)/math.max(1,(s.highlightEnd or 138)-(s.highlightStart or 100)),0,1)
  local w=a*a*(3-2*a);if math.abs((tile.HighlightWeight or 0)-w)>.006 then tile.HighlightWeight=w;tile.HighlightDirty=true end
 end end
 table.sort(all,function(a,b)return a.D<b.D or a.D==b.D and a.Tile.Name<b.Tile.Name end)
 for i=1,math.min(7,#all)do all[i].Tile.Active=true end
end
local function compare(cp,t)
 clock=t;s:_pickActive(cp,t);coldPick(cp,t)
 eq(s.tileGrid,ref.grid,"original spatial cell selection");eq(s.tileNext,ref.next,"same deadline")
 for i,e in ipairs(s.tileList)do
  eq(e.Name,ref.tiles[i].Name);eq(e.Active,ref.tiles[i].Active,"active tile unchanged")
  eq(e.HighlightWeight,ref.tiles[i].HighlightWeight,"exact highlight weight");eq(e.HighlightDirty,ref.tiles[i].HighlightDirty)
 end
end
for i=1,240 do
 local cp=if i<180 then v(245,3+i%2,95)elseif i<210 then v(245+(i-180)*.3,4,95)else v(285,4,-260)
 if i==80 then s.tileDirty=true;ref.dirty=true end
 compare(cp,1000+i*.1)
end
ck(actualNearest<coldNearest/4,"stationary horizontal view must not rescan unchanged polygons")
print("actual 333-tile native-shaped route: cold polygon queries",coldNearest,"candidate queries",actualNearest,"exact selection/timing parity")
-- Force a stream change at an unchanged position. This is a disposable
-- source-generated test object, not an edit to any approved model.
local cp=v(285,4,-260);cam.CFrame=r.CFrame.new(cp)
local streamed=world.WaterSurfaces:GetChildren()[1];streamed.Parent=nil;s:_scanSurfaces();eq(#s.tileList,332);resetRef();local before=actualNearest
compare(cp,1024.1);eq(actualNearest-before,332,"stream change invalidates same-position cache")
streamed.Parent=world.WaterSurfaces;s:_scanSurfaces();eq(#s.tileList,333);resetRef();before=actualNearest
compare(cp,1024.2);eq(actualNearest-before,333,"returning geometry recomputes actual active set")
O.NearestXZ=originalNearest;s:Stop()
-- Update's visual-only crest frustum bridge should do no camera work when
-- no art could use it, including missing assets and deep-water inspection.
local captured=0;local originalCapture=F.Capture
F.Capture=function(...)captured+=1;return originalCapture(...)end
local noCrestCam={CFrame=r.CFrame.new(245,-45,95)}
local empty=S.new({mobile=true,cameraProvider=function()return noCrestCam end,worldProvider=function()return nil end,templatesProvider=function()return nil end,now=function()return clock end})
for _=1,15 do clock+=.12;empty:Update(.12)end
noCrestCam.CFrame=r.CFrame.new(245,4,95)
for _=1,15 do clock+=.12;empty:Update(.12)end
eq(captured,0,"empty/deep-water crest pool never captures frustum")
empty:Stop()
-- The actual optional crest presenter preserves its old pose, scale, alpha,
-- sleeping and wake results when there are real visible retained spheres.
local eye=v(245,5,95);local function camera(dir)
 local vertical=64;local size=r.Vector2.new(1600,900)
 local diagonal=math.deg(2*math.atan(math.tan(math.rad(vertical)*.5)*math.sqrt(1+(size.X/size.Y)^2)))
 return {CFrame=r.CFrame.lookAt(eye,eye+dir),FieldOfView=vertical,DiagonalFieldOfView=diagonal,ViewportSize=size,FieldOfViewMode={Name="Vertical"},ProjectionType={Name="Perspective"},ViewStretch=1}
end
local function fakeCrest(_,_,scale)
 local p=r.Instance.new("Part");p.LocalTransparencyModifier=1
 local model={Writes=0,Pose=nil,Scale=nil,GetDescendants=function()return {p}end,Destroy=function()p:Destroy()end}
 function model:ScaleTo(q)self.Scale=q end
 function model:PivotTo(q)self.Pose=q;self.Writes+=1 end
 return {Rest=r.CFrame.new(),Scale=scale,Extent=2,TestPart=p,Model=model}
end
local eager,lazy=S.new({mobile=false}),S.new({mobile=false});eager._art=fakeCrest;lazy._art=fakeCrest
local region=W.RegionAt(v(eye.X,0,eye.Z));local eagerCaptures,lazyCaptures=0,0
for i=1,40 do
 local c=camera(if i<=20 then v(1,0,0)else v(-1,0,0));local t=200+i*.05
 local c0=captured;eager:_crests(eye,region,t,nil,0,false,F.Capture(c,false));eagerCaptures+=captured-c0
 c0=captured;lazy:_crests(eye,region,t,nil,0,false,nil,c);lazyCaptures+=captured-c0
 eq(#lazy.crests,#eager.crests)
 for j,e in pairs(eager.crests)do local l=lazy.crests[j];eq(l.LastPivotPosition,e.LastPivotPosition);eq(l.LastRadius,e.LastRadius);eq(l.Model.Pose,e.Model.Pose);eq(l.Model.Scale,e.Model.Scale);eq(l.Model.Writes,e.Model.Writes);eq(l.TestPart.LocalTransparencyModifier,e.TestPart.LocalTransparencyModifier)end
end
eq(eagerCaptures,40);ck(lazyCaptures<eagerCaptures and lazyCaptures>0,"lazy frustum skips initial no-last-pose capture but still checks real crests")
print("retained crest eager captures",eagerCaptures,"lazy captures",lazyCaptures,"actual optional pose/alpha/wake equality")
F.Capture=originalCapture;eager:Stop();lazy:Stop();world:Destroy()
print("PASS world visual-work audit",n,"offline equality/work assertions; no native FPS claim")
