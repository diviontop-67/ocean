-- Exercise actual client lookup over native-shaped membership/identity signals.
-- No physics, network calls or Studio assumptions. Count scans, not fake FPS.
local fs=require("@lune/fs")
local luau=require("@lune/luau")
local src=fs.readFile("src/submarine/SubmarineClientController.luau")
local a=assert(src:find("local function matchesCarrier(",1,true))
local b=assert(src:find("function Client:hasActiveCarrier()",a,true))
local C=luau.load("local Client={};local ACTIVE={Flight=true,Capture=true}\n"..src:sub(a,b-1).."\nreturn Client")()
local checks=0
local function check(v,m)checks+=1;assert(v,m)end
local function signal()
 local funcs={}
 return {Connect=function(_,f)funcs[f]=true;return {Disconnect=function()funcs[f]=nil end}end,
 fire=function(_,...)for f in pairs(funcs)do f(...)end end,count=function()local n=0;for _ in pairs(funcs)do n+=1 end;return n end}
end
local world={}
local function folder()
 local f={Parent=world,children={},ChildAdded=signal(),ChildRemoved=signal(),scans=0}
 function f:GetChildren()self.scans+=1;return self.children end
 function f:add(m)m.Parent=self;table.insert(self.children,m);self.ChildAdded:fire(m)end
 function f:remove(m)m.Parent=nil;table.remove(self.children,assert(table.find(self.children,m)));self.ChildRemoved:fire(m)end
 return f
end
local function carrier(owner)
 local m={attrs={TT_V12VehicleId="v",TT_V12OwnerUserId=owner,TT_V12Generation=1,TT_V12FrameId="f"},signals={}}
 function m:IsA(k)return k=="Model"end
 function m:GetAttribute(k)return self.attrs[k]end
 function m:GetAttributeChangedSignal(k)self.signals[k]=self.signals[k]or signal();return self.signals[k]end
 function m:set(k,v)self.attrs[k]=v;self:GetAttributeChangedSignal(k):fire()end
 function m:FindFirstChild(k)return if k=="SubRoot"then self.root else nil end
 m.root={Parent=m,IsA=function(_,k)return k=="BasePart"end}
 return m
end
local fleet=folder();function world:FindFirstChild()return fleet end
local self=setmetatable({World=world,State={VehicleId="v",OwnerUserId=7,Generation=1,FrameId="f",Phase="Flight"},Player={},StreamBlocked=false},{__index=C})
local A=carrier(7);fleet:add(A)
check(self:getReadyRoot()==A.root,"warm A")
local B=carrier(7);fleet:add(B)
check(self:getReadyRoot()==nil,"new matching B invalidates warm A immediately")
local blockedScans=fleet.scans
for _=1,300 do check(not self:getReadyRoot(),"reject repeated ambiguous lookup")end
check(fleet.scans==blockedScans,"no scan per frame while ambiguous")
B:set("TT_V12FrameId","other")
check(self:getReadyRoot()==A.root,"ambiguity removed by matching identity edit")
local warmScans=fleet.scans
for _=1,300 do check(self:getReadyRoot()==A.root,"stable exact A")end
check(fleet.scans==warmScans,"no warm per-frame scan")
B:set("TT_V12FrameId","f");check(self:getReadyRoot()==nil,"foreign-to-matching carrier invalidates warm cache")
fleet:remove(B);check(self:getReadyRoot()==A.root,"remove twin restores A")
for _,s in pairs(B.signals)do check(s:count()==0,"removed carrier released")end
self.State.Generation=2;check(not self:getReadyRoot(),"new auth generation does not reuse old match")
A:set("TT_V12Generation",2);check(self:getReadyRoot()==A.root,"late identity recovers")
local old=fleet;fleet=folder();check(not self:getReadyRoot(),"replacement folder doesn't reuse A")
check(old.ChildAdded:count()==0 and old.ChildRemoved:count()==0,"old fleet subscriptions retired")
for _,s in pairs(A.signals)do check(s:count()==0,"old fleet member retired")end
local fresh=carrier(7);fresh.attrs.TT_V12Generation=2;fleet:add(fresh);check(self:getReadyRoot()==fresh.root,"new folder recovers")
self:_watchFleet(nil);check(fleet.ChildAdded:count()==0 and fleet.ChildRemoved:count()==0,"shutdown retires subscriptions")
print("PASS carrier lookup lifecycle",checks,"assertions")
