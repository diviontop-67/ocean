--!nonstrict
-- Cosmetic update eligibility only. Never grants authority or hides replicated geometry.
local F={}
local tag={}
local DEFAULT_NEAR=18
local MIN_NEAR=12
local ANGLE_PAD=math.rad(5)
local WORLD_PAD=1.25
local function finite(x)return type(x)=='number'and x==x and math.abs(x)<math.huge end
local function vec(v)return typeof(v)=='Vector3'and finite(v.X)and finite(v.Y)and finite(v.Z)end
local function poseOK(cf)
 if typeof(cf)~='CFrame' or not vec(cf.Position)or not vec(cf.RightVector)or not vec(cf.UpVector)or not vec(cf.LookVector)then return false end
 local x,y,z=cf.RightVector,cf.UpVector,cf.LookVector
 return math.abs(x.Magnitude-1)<.002 and math.abs(y.Magnitude-1)<.002 and math.abs(z.Magnitude-1)<.002 and math.abs(x:Dot(y))<.002 and math.abs(x:Dot(z))<.002 and math.abs(y:Dot(z))<.002 and x:Cross(y):Dot(-z)>.998
end
function F.FromParameters(cf,viewport,vertical,diagonal,fovMode,projection,stretch,vrEnabled)
 if vrEnabled~=false or fovMode~='Vertical'or projection~='Perspective'or stretch~=1 or not poseOK(cf)
  or typeof(viewport)~='Vector2'or not finite(viewport.X)or not finite(viewport.Y)or viewport.X<=1 or viewport.Y<=1
  or not finite(vertical)or vertical<1 or vertical>120 or not finite(diagonal)or diagonal<=vertical or diagonal>=179.5 then return nil end
 local aspect=viewport.X/viewport.Y
 if not finite(aspect)or aspect<.2 or aspect>8 then return nil end
 local ty=math.tan(math.rad(vertical)*.5);local td=math.tan(math.rad(diagonal)*.5)
 local squared=td*td-ty*ty
 if not finite(squared)or squared<=0 then return nil end
 local tx=math.max(math.sqrt(squared),ty*aspect)
 -- Diagonal and vertical FOV describe fullscreen, safe viewport may omit notch;
 -- max only widens, +5 degrees angular margin on each plane, then world slack.
 local ax=math.atan(tx)+ANGLE_PAD;local ay=math.atan(ty)+ANGLE_PAD
 -- A nearly hemispherical padded axis cannot have a finite separating side
 -- plane. Disable that axis rather than narrowing a legal actual frustum.
 local sx=if ax<math.pi*.5 then math.tan(ax)else nil
 local sy=if ay<math.pi*.5 then math.tan(ay)else nil
 return table.freeze({Tag=tag,Pose=cf,X=sx,Y=sy,NX=sx and 1/math.sqrt(1+sx*sx),NY=sy and 1/math.sqrt(1+sy*sy)})
end
function F.Capture(camera,vrEnabled)
 if not camera or vrEnabled~=false then return nil end
 local ok,cf,size,vertical,diagonal,mode,projection,stretch=pcall(function()
  return camera.CFrame,camera.ViewportSize,camera.FieldOfView,camera.DiagonalFieldOfView,camera.FieldOfViewMode.Name,camera.ProjectionType.Name,camera.ViewStretch
 end)
 if not ok then return nil end
 return F.FromParameters(cf,size,vertical,diagonal,mode,projection,stretch,vrEnabled)
end
local function localSphere(view,p,r)
 if type(view)~='table'or view.Tag~=tag or not vec(p)or not finite(r)or r<0 or r>1e6 then return nil end
 local q=view.Pose:PointToObjectSpace(p);if not vec(q)then return nil end
 return q,r*1.1+WORLD_PAD
end
local function nearDistance(n)
 if n==nil then return DEFAULT_NEAR end
 if not finite(n)or n<0 then return nil end
 return math.max(MIN_NEAR,n)
end
local function mask(view,p,r)
 local d=-p.Z
 local k=0
 if p.Z>r then k=bit32.bor(k,1)end -- behind camera, positive local Z
 if view.X then
  if (p.X-view.X*d)*view.NX>r then k=bit32.bor(k,2)end
  if (-p.X-view.X*d)*view.NX>r then k=bit32.bor(k,4)end
 end
 if view.Y then
  if (p.Y-view.Y*d)*view.NY>r then k=bit32.bor(k,8)end
  if (-p.Y-view.Y*d)*view.NY>r then k=bit32.bor(k,16)end
 end
 return k
end
function F.DefinitelyOutside(view,p,r,near)
 local n=nearDistance(near);local q,rad=localSphere(view,p,r)
 if not n or not q or q.Magnitude<=n+rad then return false end
 return mask(view,q,rad)~=0
end
function F.CanSleep(view,p,r,previous,previousRadius,near)
 local n=nearDistance(near);local a,ar=localSphere(view,p,r);local b,br=localSphere(view,previous,previousRadius)
 if not n or not a or not b then return false end
 local ab=b-a;local d=ab:Dot(ab)
 local t=if d>1e-8 then math.clamp(-a:Dot(ab)/d,0,1)else 0
 if (a+ab*t).Magnitude<=n+math.max(ar,br)then return false end
 return bit32.band(mask(view,a,ar),mask(view,b,br))~=0
end
return F
