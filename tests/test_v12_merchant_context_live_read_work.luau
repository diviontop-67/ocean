--!nonstrict
-- Scope: read-only storefront/room presentation facts. A fresh marker,
-- owner, generation and current position are consulted on every call.
local fs=require('@lune/fs')
local luau=require('@lune/luau')
local rb=require('@lune/roblox')
local proc=require('@lune/process')
local V=rb.Vector3
local function toV(p)return V.new(p.X,p.Y,p.Z)end
local function module(path,environment)
 return luau.load(fs.readFile(path),{environment=environment or {},injectGlobals=true})()
end
local W=module('src/overhaul_world/WorldConfig.luau',{Vector3=V})
local M=module('src/aquarium/MerchantCatalog.luau')
local contextPath=proc.args[1] or 'src/submarine/SubmarineInteractionContext.luau'
local function readContext(path)return module(path,{require=function()return M end})end
local C=readContext(contextPath)
local predecessor=if proc.args[2] then readContext(proc.args[2])else nil
local work={Position=0,Attribute=0,Children=0,Find=0}
local function reset()for k in pairs(work)do work[k]=0 end end
local function calls()return table.clone(work)end
local checks=0
local function eq(a,b,msg)checks+=1;assert(a==b,(msg or 'mismatch')..': '..tostring(a)..' vs '..tostring(b))end
local methods={}
function methods:FindFirstChild(name)work.Find+=1;return self.Map[name]end
function methods:GetChildren()work.Children+=1;return table.clone(self.List)end
function methods:GetAttribute(k)work.Attribute+=1;return self.Attrs[k]end
function methods:IsA(k)return self.Class==k or (k=='BasePart' and self.Class=='Part')end
function methods:FindFirstChildOfClass(k)
 for _,v in ipairs(self.List)do if v.Class==k then return v end end
 return nil
end
local function node(name,kind,attrs,pos,parent)
 local p=setmetatable({Name=name,Class=kind,Attrs=attrs or {},Map={},List={},LivePosition=pos,Parent=parent},{
  __index=function(t,k)if k=='Position'then work.Position+=1;return t.LivePosition end;return methods[k]end})
 if parent then parent.Map[name]=p;table.insert(parent.List,p)end
 return p
end
local function remove(p)
 local parent=p.Parent;assert(parent)
 parent.Map[p.Name]=nil;local i=table.find(parent.List,p);table.remove(parent.List,assert(i));p.Parent=nil
end
local function marker(parent,name,pos,attrs)return node(name,'Part',attrs,pos,parent)end
local function avatar(parent,id,healthy)
 local a=node('MerchantAvatar_'..id,'Model',{TT_GenuineMerchant=true,MerchantId=id},nil,parent)
 local root=marker(a,'HumanoidRootPart',V.zero);root.Anchored=true;root.CanCollide=false
 marker(a,'Head',V.zero)
 local hum=node('Humanoid','Humanoid',nil,nil,a);hum.Health=if healthy then 100 else 0;hum.RigType={Name='R15'}
 return a
end
local world=node('World','Model')
marker(world,'BoardingPoint',toV(W.BoardingPoint))
marker(world,'ServicesPoint',toV(W.ServicesPoint))
local merchants=node('Merchants','Folder',nil,nil,world)
local sample={}
for _,m in ipairs(W.Merchants)do
 local vendor=node(m.Id,'Model',{MerchantId=m.Id},nil,merchants)
 local inter=marker(vendor,'Interact',toV(m.Interact),{MerchantId=m.Id,MerchantVisualReady=true})
 avatar(vendor,m.Id,true)
 sample[#sample+1]=inter.LivePosition
end
local plots=node('Plots','Folder',nil,nil,world)
local own={}
local function slotPos(slot,delta)
 local d=toV(delta)
 if slot.Yaw==180 then d=V.new(-d.X,d.Y,-d.Z)end
 return toV(slot.Position)+d
end
for i=1,6 do
 local id=string.format('Plot%02d',i);local slot=W.GetPlot(id)
 local p=node(id,'Model',{PlotId=id,OwnerUserId=i,PlotGeneration=11,TT_GranularConstruction=true,TT_ConstructionInstalled=true},nil,plots)
 own[i]=p
 local markers=node('Markers','Folder',nil,nil,p)
 local function mp(name,point,attrs)return marker(markers,name,slotPos(slot,point),attrs)end
 mp('Register',V.new(10.4,.18,-27));mp('BuildTerminal',V.new(-9.25,.18,-30.75))
 mp('AquariumContractor',toV(W.Contractor.Interact),{MerchantId='AquariumContractor',MerchantVisualReady=true})
 avatar(p,'AquariumContractor',true)
 local rooms=node('Rooms','Folder',nil,nil,p)
 for j,rid in ipairs(W.RoomOrder)do
  local r=W.Rooms[rid];local room=node(rid,'Model',{RoomId=rid,Unlocked=j%3~=0},nil,rooms)
  local center=toV(r.Center)
  marker(room,'ExpansionPad',slotPos(slot,center),{IsExpansionPad=true,Locked=true,RoomId=rid})
  local rm=node('Markers','Folder',nil,nil,room)
  if rid=='StarterHall'then marker(rm,'Register',slotPos(slot,center+V.new(10,.15,-8)))end
  for _,socket in ipairs(W.DecorationSockets(rid))do marker(rm,socket.Id,slotPos(slot,center+toV(socket.Position)),{SocketId=socket.Id})end
  for _,tid in ipairs(r.Tanks)do
   local tank=node(tid,'Model',{TankId=tid},nil,room)
   marker(tank,'Interact',slotPos(slot,center+toV(W.Tanks[tid].Position)),{TankId=tid})
  end
  if rid=='StarterHall'then local x=node('OptionalTankPad_TankStarterC','Model',nil,nil,room);marker(x,'SnapPad',slotPos(slot,center+V.new(1,0,0)))end
  sample[#sample+1]=slotPos(slot,center)
  for _,socket in ipairs(W.DecorationSockets(rid))do sample[#sample+1]=slotPos(slot,center+toV(socket.Position))end
 end
 for x=-32,32,8 do for z=-40,40,8 do sample[#sample+1]=slotPos(slot,V.new(x,1,z))end end
end
local function resolve(ctx,p,user,generation,visual)
 return ctx.Resolve(world,W,p,user,string.format('Plot%02d',user),generation,visual)
end
local candidateTotal={Position=0,Attribute=0,Children=0,Find=0}
local originalTotal=table.clone(candidateTotal)
local function add(t,c)for k,x in pairs(c)do t[k]+=x end end
local function parity(p,user,generation,visual)
 reset();local new=resolve(C,p,user,generation,visual);add(candidateTotal,calls())
 if predecessor then
  reset();local old=resolve(predecessor,p,user,generation,visual);add(originalTotal,calls())
  for k,v in pairs(old)do eq(new[k],v,k)end
  for k,v in pairs(new)do eq(old[k],v,k)end
 end
 return new
end
for _,p in ipairs(sample)do
 for owner=1,6 do
  local result=parity(p,owner,11,true)
  if result.ViewedPlotId~=nil and result.ViewedPlotId~=string.format('Plot%02d',owner)then eq(result.OwnPlot,nil,'visitor own plot')end
 end
end
-- Dynamic changes must be seen on the very next call: never cache marker coordinates,
-- room eligibility, identity, or avatar validity across repeated proximity checks.
local p=own[1];local markers=p.Map.Markers;local reg=markers.Map.Register
local oldPos=reg.LivePosition
eq(parity(oldPos,1,11,true).NearRegister,true)
reg.LivePosition=oldPos+V.new(50,0,0)
eq(parity(oldPos,1,11,true).NearRegister,false)
reg.LivePosition=oldPos
p.Attrs.PlotGeneration=12
eq(parity(oldPos,1,11,true).OwnPlot,nil)
eq(parity(oldPos,1,12,true).OwnPlot,true)
p.Attrs.PlotGeneration=11
local merchant=markers.Map.AquariumContractor;local at=merchant.LivePosition
eq(parity(at,1,11,true).NearMerchantId,'AquariumContractor')
local model=p.Map.MerchantAvatar_AquariumContractor
remove(model)
eq(parity(at,1,11,true).NearMerchantUnavailableId,'AquariumContractor')
avatar(p,'AquariumContractor',true)
eq(parity(at,1,11,true).NearMerchantId,'AquariumContractor')
remove(merchant)
eq(parity(at,1,11,true).NearMerchantId,nil)
marker(markers,'AquariumContractor',at,{MerchantId='AquariumContractor',MerchantVisualReady=true})
eq(parity(at,1,11,true).NearMerchantId,'AquariumContractor')
local room=p.Map.Rooms.Map.RiverGallery
local pad=room.Map.ExpansionPad;room.Attrs.Unlocked=false
eq(parity(pad.LivePosition,1,11,true).NearExpansionRoomId,'RiverGallery')
pad.Attrs.IsExpansionPad=false
eq(parity(pad.LivePosition,1,11,true).NearExpansionRoomId,nil)
-- Independent minimum-source regression: one actual BasePart position read,
-- zero reads of room contents for another owner's plot.
reset();local b=world.Map.BoardingPoint
local tiny=node('Tiny','Model');marker(tiny,'BoardingPoint',b.LivePosition)
reset();local observed=C.Resolve(tiny,W,V.new(0,0,0),1,'Plot01',11,true)
eq(observed.NearDock,false);eq(work.Position,1,'one read of current marker Position')
if predecessor then
 eq(candidateTotal.Children,originalTotal.Children,'no removed topology resolution')
 assert(candidateTotal.Position<originalTotal.Position and candidateTotal.Attribute<originalTotal.Attribute)
 print('Exact current-source output parity',checks,'actual check comparisons; sample centers',#sample,'owner resolutions',#sample*6)
 print('Candidate vs before: Position reads',candidateTotal.Position,originalTotal.Position,'Attribute reads',candidateTotal.Attribute,originalTotal.Attribute,'GetChildren',candidateTotal.Children,originalTotal.Children,'FindFirstChild',candidateTotal.Find,originalTotal.Find)
end
print('PASS merchant context live-marker and plot-generation work regression',checks,'checks; mock Instance reads, native FPS not measured')
