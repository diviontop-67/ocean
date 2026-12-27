--!nonstrict
-- Exact staged convex union from verified original terrain proxy vertices.
-- Entirely opt-in source query. Not native physics; never activated by a
-- camera, client setting, exposed attribute or an incomplete import.
-- Indexed AABB/disk are broadphase only. GJK returns clear only when an
-- actual support plane separates the convex hull and swept world-axis box.
local Index=if script and script.Parent then require(script.Parent.TerrainGeometryIndex)else require("./TerrainGeometryIndex")
local Loader=if script and script.Parent then require(script.Parent.TerrainDataLoader)else require("./TerrainDataLoader")
local V=Vector3 or require("@lune/roblox").Vector3
local Convex={};Convex.__index=Convex
local PAD=.012 -- covers Q256 rounding + measured near proxy vertex tolerance; no coarse radius.
local MAX_HALF=128
local MAX_ITERS=28
local ALPHABET="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local map={}
for i=1,#ALPHABET do map[string.byte(ALPHABET,i)]=i-1 end
local function finite(x)return type(x)=="number"and x==x and math.abs(x)<math.huge end
local function xyz(p)
 local ok,x,y,z=pcall(function()return p.X,p.Y,p.Z end)
 if ok and finite(x)and finite(y)and finite(z)then return x,y,z end
 return nil
end
local function validBox(b)
 if type(b)~="table"or #b~=6 then return false end
 for i=1,3 do if not finite(b[i])or not finite(b[i+3])or b[i]>b[i+3]then return false end end
 return true
end
local function broad(a,b)
 return a[1]<=b[4]and a[4]>=b[1]and a[2]<=b[5]and a[5]>=b[2]and a[3]<=b[6]and a[6]>=b[3]
end
local function decode(s,count)
 if type(s)~="string"or type(count)~="number"or count%1~=0 or count<4 or count>256 then return nil end
 local n=count*6;local words=n/3 -- Vertex triplets i16; exactly divisible, no Base64 pad.
 if #s~=words*4 then return nil end
 local out=buffer.create(n);local at=0
 for i=1,#s,4 do
  local a,b,c,d=map[string.byte(s,i)],map[string.byte(s,i+1)],map[string.byte(s,i+2)],map[string.byte(s,i+3)]
  if a==nil or b==nil or c==nil or d==nil then return nil end
  local x=((a*64+b)*64+c)*64+d
  buffer.writeu8(out,at,math.floor(x/65536));buffer.writeu8(out,at+1,math.floor(x/256)%256);buffer.writeu8(out,at+2,x%256);at+=3
 end
 return out
end
local function closest(points)
 -- Find the actual closest point to the origin in a simplex of <=4 support
 -- vertices. Enumerate its faces/edges, and check tetra containment first.
 -- This handles nearly parallel/degenerate simplices without an invented
 -- normal; any uncertain/nonconvergent case stays conservatively blocked.
 local count=#points;local best=points[1];local bestSq=best:Dot(best);local mask=1
 local function test(q,bits)
  local l=q:Dot(q)
  if l<bestSq then best,bestSq,mask=q,l,bits end
 end
 for i=2,count do test(points[i],2^(i-1))end
 for i=1,count do for j=i+1,count do
  local a,b=points[i],points[j];local d=b-a;local den=d:Dot(d)
  if den>1e-18 then local t=-a:Dot(d)/den;if t>0 and t<1 then test(a+d*t,2^(i-1)+2^(j-1))end end
 end end
 for i=1,count do for j=i+1,count do for k=j+1,count do
  local a,b,c=points[i],points[j],points[k];local u,v=b-a,c-a
  local aa,ab,bb=u:Dot(u),u:Dot(v),v:Dot(v);local du,dv=-a:Dot(u),-a:Dot(v)
  local den=aa*bb-ab*ab
  if den>math.max(1e-18,aa*bb*1e-12)then
   local s,t=(du*bb-dv*ab)/den,(dv*aa-du*ab)/den
   if s>0 and t>0 and s+t<1 then test(a+u*s+v*t,2^(i-1)+2^(j-1)+2^(k-1))end
  end
 end end end
 if count==4 then
  local a=points[1];local u,v,w=points[2]-a,points[3]-a,points[4]-a
  local vw=v:Cross(w);local den=u:Dot(vw)
  if math.abs(den)>math.max(1e-18,u.Magnitude*v.Magnitude*w.Magnitude*1e-12)then
   local p=-a;local s,t,r=p:Dot(vw)/den,u:Dot(p:Cross(w))/den,u:Dot(v:Cross(p))/den
   if s>=-1e-7 and t>=-1e-7 and r>=-1e-7 and s+t+r<=1+1e-7 then return V.zero,points end
  end
 end
 local reduced={}
 for i=1,count do if bit32.band(mask,2^(i-1))~=0 then reduced[#reduced+1]=points[i]end end
 return best,reduced
end
function Convex.new()
 -- Source data is lazy: DEFAULT live world never calls this constructor.
 -- Fixed metadata and exact static dispatch, no externally supplied ids.
 assert(Index.SchemaVersion==1 and Index.Quantization==256 and Index.CellStuds==80 and Index.InteriorCount==229 and Index.ComponentCount==1850 and Index.ExteriorCount==83,"TerrainGeometryDatasetMismatch")
 local self=setmetatable({Index=Index,Pages={},Decoded={},Stats={Queries=0,Cells=0,FormationTests=0,ComponentTests=0,SupportCalls=0,Indeterminate=0,DecodedBytes=0,DecodedComponents=0},minI=math.huge,maxI=-math.huge,minJ=math.huge,maxJ=-math.huge},Convex)
 local n,components=0,0
 for fid,row in pairs(Index.FormationIndex)do
  assert(type(fid)=="string"and type(row)=="table"and row[1]>=1 and row[1]<=Index.PageCount and type(row[2])=="table"and #row[2]==3 and validBox(row[3])and row[4]>0,"TerrainFormationIndexInvalid")
  for _,x in ipairs(row[2])do assert(finite(x))end
  n+=1;components+=row[4]
 end
 assert(n==Index.InteriorCount and components==Index.ComponentCount)
 for key,ids in pairs(Index.Cells)do
  local a,b=string.match(key,"^(-?%d+):(-?%d+)$");local i,j=tonumber(a),tonumber(b);assert(i and j and #ids>0)
  self.minI=math.min(self.minI,i);self.maxI=math.max(self.maxI,i);self.minJ=math.min(self.minJ,j);self.maxJ=math.max(self.maxJ,j)
  local seen={};for _,fid in ipairs(ids)do assert(Index.FormationIndex[fid]and not seen[fid]);seen[fid]=true end
 end
 return self
end
function Convex:ComponentsFor(fid)
 local m=Index.FormationIndex[fid];if not m then return nil end
 local page=self.Pages[m[1]]
 if not page then
  local ok,value=pcall(Loader.Convex,m[1]);if not ok or type(value)~="table"then return nil end
  self.Pages[m[1]]=value;page=value
 end
 local rows=page[fid]
 if type(rows)~="table"or #rows~=m[4]then return nil end
 return rows,m
end
function Convex:_buffer(c)
 local b=self.Decoded[c[1]];if b then return b end
 if not validBox(c[2])or not validBox(c[3])then return nil end
 b=decode(c[5],c[4]);if not b then return nil end
 self.Decoded[c[1]]=b;self.Stats.DecodedComponents+=1;self.Stats.DecodedBytes+=buffer.len(b)
 return b
end
function Convex:_intersect(c,m,center,half,travel)
 local b=self:_buffer(c);if not b then return nil,"TerrainComponentInvalid"end
 local anchor=V.new(m[2][1],m[2][2],m[2][3]);local shift=anchor-center;local q=Index.Quantization
 local last=buffer.len(b)-6;local st=self.Stats
 local function support(d)
  -- Convex A - B; B is an axis-aligned box Minkowski-summed with the
  -- exact segment midpoint displacement. Single continuous shape query
  -- proves the complete swept fixed-extent volume rather than endpoints.
  st.SupportCalls+=1
  local dx,dy,dz=d.X,d.Y,d.Z;local score=-math.huge;local a,x,y,z=0,0,0,0
  for i=0,last,6 do
   local ix,iy,iz=buffer.readi16(b,i),buffer.readi16(b,i+2),buffer.readi16(b,i+4)
   a=ix*dx+iy*dy+iz*dz;if a>score then score=a;x,y,z=ix,iy,iz end
  end
  local px=if dx>=0 then half.X else -half.X;local py=if dy>=0 then half.Y else -half.Y;local pz=if dz>=0 then half.Z else -half.Z
  local movement=if d:Dot(travel)>=0 then travel else -travel
  return V.new(x/q+shift.X+px,y/q+shift.Y+py,z/q+shift.Z+pz)+movement
 end
 local direction=-shift;if direction.Magnitude<1e-8 then direction=V.xAxis end
 local d=direction.Unit;local first=support(d)
 if first:Dot(d)<-1e-6 then return false end
 local points={first};local near=first
 for _=1,MAX_ITERS do
  local magnitude=near.Magnitude
  if magnitude<=1e-6 then return true end
  d=-near/magnitude;local p=support(d)
  -- Crucial certificate: no clear result without actual separating plane
  -- evaluated against ALL authored quantized convex vertices and sweep.
  if p:Dot(d)<-1e-6 then return false end
  local repeatPoint=false;for _,v in ipairs(points)do if (p-v).Magnitude<1e-6 then repeatPoint=true;break end end
  if repeatPoint then break end
  points[#points+1]=p;local old=magnitude
  near,points=closest(points)
  if near.Magnitude<=1e-6 then return true end
  if #points>3 or old-near.Magnitude<1e-8 then break end
 end
 st.Indeterminate+=1
 return true,"ConservativeNearContact"
end
function Convex:_query(from,to,extent)
 self.Stats.Queries+=1
 local ax,ay,az=xyz(from);local bx,by,bz=xyz(to);local ex,ey,ez=xyz(extent)
 if not ax or not bx or not ex or ex<0 or ey<0 or ez<0 or math.max(ex,ey,ez)>MAX_HALF
  or math.max(math.abs(ax),math.abs(ay),math.abs(az),math.abs(bx),math.abs(by),math.abs(bz))>4096 then return nil,"InvalidTerrainQuery"end
 local half=V.new(ex+PAD,ey+PAD,ez+PAD);local center=V.new((ax+bx)*.5,(ay+by)*.5,(az+bz)*.5);local travel=V.new((bx-ax)*.5,(by-ay)*.5,(bz-az)*.5)
 local a={math.min(ax,bx)-half.X,math.min(ay,by)-half.Y,math.min(az,bz)-half.Z,math.max(ax,bx)+half.X,math.max(ay,by)+half.Y,math.max(az,bz)+half.Z}
 local cell=Index.CellStuds;local i0=math.max(self.minI,math.floor((a[1]-PAD)/cell));local i1=math.min(self.maxI,math.floor((a[4]+PAD)/cell));local j0=math.max(self.minJ,math.floor((a[3]-PAD)/cell));local j1=math.min(self.maxJ,math.floor((a[6]+PAD)/cell))
 if i0>i1 or j0>j1 then return false end
 local seen={}
 for i=i0,i1 do for j=j0,j1 do
  self.Stats.Cells+=1;local candidates=Index.Cells[tostring(i)..":"..tostring(j)]
  if candidates then for _,fid in ipairs(candidates)do
   if not seen[fid]then seen[fid]=true;self.Stats.FormationTests+=1;local m=Index.FormationIndex[fid]
    if broad(a,m[3])then
     local rows=self:ComponentsFor(fid);if not rows then return nil,"TerrainFormationMissing:"..fid end
     for _,c in ipairs(rows)do
      self.Stats.ComponentTests+=1
      if broad(a,c[3])then
       local hit,why=self:_intersect(c,m,center,half,travel)
       if hit==nil then return nil,why end
       if hit then return true,fid,c[1],why end
      end
     end
    end
   end
  end end
 end end
 return false
end
function Convex:IntersectsBox(position,half)return self:_query(position,position,half)end
function Convex:IntersectsSweep(from,to,half)return self:_query(from,to,half)end
function Convex:StatsSnapshot()return table.clone(self.Stats)end
function Convex:Destroy()table.clear(self.Pages);table.clear(self.Decoded)end
Convex.Padding=PAD
return Convex
