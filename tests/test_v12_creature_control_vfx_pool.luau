-- Execute actual VFX source against native-shaped Instances and server-clock
-- accepted cosmetic records. No assets, engine rendering or gameplay mutation.
local fs=require("@lune/fs")
local luau=require("@lune/luau")
local rb=require("@lune/roblox")
local V=rb.Vector3
local now=1800000000
local timing=require("../src/subcapture/CreatureVfxTiming")
local checks=0
local function check(ok,msg) checks+=1;assert(ok,msg) end
local function count(t) local n=0;for _ in pairs(t) do n+=1 end;return n end
local function fixture(mobile)
	local namespace={WaitForChild=function(_,name)return name end}
	local player={UserId=18,GetAttribute=function()return nil end}
	local services={ReplicatedStorage={WaitForChild=function()return namespace end},Players={LocalPlayer=player},UserInputService={TouchEnabled=mobile,KeyboardEnabled=not mobile}}
	local Vfx=luau.load(fs.readFile("src/subcapture/CreatureVfxClient.luau"),{environment={
		game={GetService=function(_,name)return assert(services[name])end},require=function(name)assert(name=="CreatureVfxTiming");return timing end,
		Instance=rb.Instance,Enum=rb.Enum,Vector3=rb.Vector3,Color3=rb.Color3,CFrame=rb.CFrame}})()
	local root=rb.Instance.new("Folder");root.Name="PrivateFixture"
	local events={}
	local vfx=Vfx.new(root,{GetControlOrigin=function(slot,owner,vehicle,cue)
		if slot==1 and owner==18 and vehicle=="vehicle-18" then return V.new(0,0,-8) end
	end,OnEffect=function(fx)events[fx.Id]=(events[fx.Id]or 0)+1 end})
	return root,vfx,events
end
local function record(id,starts,ends,owner,kind,phase)
	owner=owner or 18
	return {Id=id,StartsAt=starts,EndsAt=ends,OwnerUserId=owner,VehicleId="vehicle-"..owner,Slot=1,Kind=kind or"PaddedTether",Phase=phase or"Impact",Position=V.new(1,2,-20),Origin=V.new(0,0,-8),WaterType="Freshwater"}
end
local root,vfx,events=fixture(false)
local first,second={},{}
for i=1,8 do first[i]=record("a"..i,now-.05,now+1.1) end
vfx:Update(first,now,false)
local allocation=#vfx.Folder:GetChildren()
check(allocation<=160 and count(vfx.Active)==8,"initial desktop budget 8 cosmetic sets")
for i=1,8 do second[i]=record("b"..i,now+.12,now+.48,23,"Bubble") end
local combined={};for _,r in ipairs(first)do table.insert(combined,r)end;for _,r in ipairs(second)do table.insert(combined,r)end
-- Actual prior implementation selects freshest all; force a whole replacement
-- with another valid snapshot, then restore still-live original records.
vfx:Update(second,now+.15,false)
print("replacement allocation:",allocation,"=>",#vfx.Folder:GetChildren())
check(#vfx.Folder:GetChildren()<=160,"retire before allocate; replacement cannot double part budget")
vfx:Update(first,now+.6,false)
check(events.a1==1,"same still-live evicted cue does not replay accepted event callback")
vfx:Update({},now+1.2,false)
check(count(vfx.Active)==0 and #vfx.Pool<=8,"expiry hides/retires all")
for _,p in ipairs(vfx.Folder:GetChildren())do check(p.Transparency==1,"pooled geometry inert when expired") end
local own=record("local",now+1.3,now+1.66)
local others={own}
for i=1,8 do others[#others+1]=record("r"..i,now+1.31,now+1.67,90+i,"Bubble")end
vfx:Update(others,now+1.35,false)
check(vfx.Active["local"]~=nil,"own accepted cue priority over newer observer effects")
local future=record("future",now+2,now+2.36)
local malformed=record("bad",now+1.4,now+6);malformed.Kind="unknown"
local invalid=record("nan",now+1.4,now+1.8);invalid.Position=V.new(0/0,1,2)
local expired=record("expired",now+.1,now+.2)
local duplicate=record("dup",now+1.4,now+1.76,18,"Bubble")
vfx:Update({future,malformed,invalid,expired,duplicate,duplicate},now+1.5,false)
check(count(vfx.Active)==1 and vfx.Active.dup~=nil and events.dup==1,"future, malformed, nonfinite, expired rejected and duplicate cue only once")
check(events.future==nil and events.bad==nil and events.nan==nil and events.expired==nil,"no false accepted callback")
vfx:Destroy()
check(#root:GetChildren()==0,"destroy removes all owned effect instances")
vfx:Destroy()
local root2,mobile,ev2=fixture(true)
mobile:Update(first,now,false)
check(count(mobile.Active)<=4 and #mobile.Folder:GetChildren()<=44,"mobile cap 4 sets x11 parts")
mobile:Update(second,now+.16,true)
check(#mobile.Folder:GetChildren()<=44 and count(mobile.Active)<=4,"mobile churn retains bounded allocation")
mobile:Update({},now+3,true)
for _,p in ipairs(mobile.Folder:GetChildren())do check(p.Transparency==1,"expired mobile pool hidden") end
mobile:Destroy();check(#root2:GetChildren()==0,"mobile teardown complete")
print("V12 accepted control cosmetic pool checks:",checks)
