-- Actual client visual renderer and pure accepted cosmetic cue distribution.
-- No weapon/hit/damage authority in this test.
local fs=require("@lune/fs");local luau=require("@lune/luau");local rb=require("@lune/roblox")
local Timing=require("../src/subcapture/CreatureVfxTiming")
local V=rb.Vector3;local now=1800000000
local n=0;local function check(ok,msg)n+=1;assert(ok,msg)end
local function eq(a,b,msg)check(a==b,(msg or "equal")..": "..tostring(a).." vs "..tostring(b))end
for i,speed in ipairs({0,6,12,18,24})do
 local total=Timing.BubbleBurstTotal(speed)
 eq(total,2+i,"actual accepted motion speed maps bounded bead total")
 local count=0
 for p=1,3 do local beads=Timing.BubbleBeadsForPulse(total,p);check(beads>=1 and beads<=3,"each actual accepted pulse has at least one bead");count+=beads end
 eq(count,total,"three pulses equal whole burst bead total")
end
eq(Timing.BubbleBurstTotal(100),7);eq(Timing.BubbleBurstTotal(0/0),3);eq(Timing.BubbleBurstTotal(math.huge),3);eq(Timing.BubbleBurstTotal(nil),3)
eq(Timing.BubbleBeadsForPulse(8,1),nil);eq(Timing.BubbleBeadsForPulse(7,0),nil);eq(Timing.BubbleBeadsForPulse(7,4),nil);eq(Timing.BubbleBeadsForPulse(0/0,1),nil)
eq(Timing.BubbleCueBeads({BubbleBurstTotal=7,BubblePulseIndex=3,BubblePulseCount=3}),3)
eq(Timing.BubbleCueBeads({BubbleBurstTotal=7,BubblePulseIndex=3,BubblePulseCount=7}),1,"untrusted malformed cosmetic hint cannot multiply beads")
eq(Timing.BubbleCueBeads({}),1,"older or missing cosmetic metadata safe fallback")
for count=1,3 do for i=1,count do for j=0,20 do
  local b=Timing.BubbleBeadSample(i,count,j/20,false)
  check(b.Travel>=0 and b.Travel<=1 and b.Radius>.1 and b.Radius<.2 and b.Opacity>=0 and b.Opacity<=1,"bounded visual sample")
  if i>1 then check(b.Travel<Timing.BubbleBeadSample(i-1,count,j/20,false).Travel,"distinct ordered bead positions")end
end end end
local function fixture(mobile)
 local namespace={WaitForChild=function(_,name)return name end}
 local player={UserId=18,GetAttribute=function()return nil end}
 local services={ReplicatedStorage={WaitForChild=function()return namespace end},Players={LocalPlayer=player},UserInputService={TouchEnabled=mobile,KeyboardEnabled=not mobile}}
 local VFX=luau.load(fs.readFile("src/subcapture/CreatureVfxClient.luau"),{environment={
  game={GetService=function(_,name)return services[name]end},require=function()return Timing end,
  Instance=rb.Instance,Enum=rb.Enum,Vector3=V,CFrame=rb.CFrame,Color3=rb.Color3}})()
 local root=rb.Instance.new("Folder")
 local events={}
 local origin=V.new(0,0,-3)
 local v=VFX.new(root,{GetControlOrigin=function(slot,owner,vehicle,id)
  if slot==1 and owner==18 and vehicle=="vehicle-current" and id~="missing" then return origin end
 end,OnEffect=function(fx)events[fx.Id]=(events[fx.Id]or 0)+1 end})
 return root,v,events,origin
end
local function record(id,total,index,t,phase,vehicle)
 return {Id=id,OwnerUserId=18,VehicleId=vehicle or "vehicle-current",Slot=1,Kind="Bubble",Phase=phase or "Impact",Position=V.new(1,2,-16),StartsAt=t,EndsAt=t+.36,
  BubbleBurstTotal=total,BubblePulseIndex=index,BubblePulseCount=Timing.BubbleBeadsForPulse(total,index)}
end
local function visible(set)
 local out={}
 for _,p in ipairs({set.Pulse,set.Core,set.Outer})do
  if p.Transparency<1 then table.insert(out,p)end
 end
 return out
end
for _,mobile in ipairs({false,true})do
 for _,reduced in ipairs({false,true})do
  local root,v,events,origin=fixture(mobile)
  local t=now
  for total=3,7 do
   local full=0
   for i=1,3 do
    local id=tostring(total).."-"..i
    local fx=record(id,total,i,t)
    v:Update({fx},t+.12,reduced)
    local set=v.Active[id];check(set,"accepted pulse allocated")
    local parts=visible(set);eq(#parts,Timing.BubbleBeadsForPulse(total,i),"exact visible bead count mobile/desktop")
    full+=#parts
    for a,p in ipairs(parts)do
     check(p.Shape==rb.Enum.PartType.Ball and p.CanCollide==false and p.CanQuery==false and p.CanTouch==false,"noninteracting bead only")
     check((p.CFrame.Position-origin).Magnitude>0,"bead left verified origin")
     for b=1,a-1 do check((p.CFrame.Position-parts[b].CFrame.Position).Magnitude>.05,"distinct visible bead positions")end
    end
    for _,glint in ipairs(set.Glints)do eq(glint.Transparency,1,"no misleading extra round glint bubbles")end
    eq(events[id],1,"one accepted effect callback per pulse")
    v:Update({fx,fx},t+.18,reduced);eq(events[id],1,"duplicate snapshot does not replay audio")
    v:Update({},t+.37,reduced);t+=1
   end
   eq(full,total,"whole action displays exact speed-scaled 3..7 beads")
  end
  local miss=record("miss",7,3,t,"Miss")
  v:Update({miss},t+.12,reduced)
  local missParts=visible(v.Active.miss);eq(#missParts,3,"accepted missed pulse leaves decorative source bubbles")
  for _,p in ipairs(missParts)do check((p.CFrame.Position-origin).Magnitude<.75,"miss never travels to guessed target")end
  v:Update({},t+.4,reduced);t+=1
  local missing=record("missing",7,3,t)
  v:Update({missing},t+.12,reduced);eq(#visible(v.Active.missing),0,"missing exact origin target-only, no fabricated beads")
  v:Update({},t+.4,reduced);t+=1
  local bad=record("malformed",7,3,t);bad.BubblePulseCount=99
  v:Update({bad},t+.12,reduced);eq(#visible(v.Active.malformed),1,"invalid metadata cannot add extra bubbles")
  v:Update({},t+.4,reduced);t+=1
  local interrupt=record("one-real-only",7,1,t)
  v:Update({interrupt},t+.12,reduced);local seen=0;for _,part in ipairs(visible(v.Active["one-real-only"]))do seen+=1 end
  eq(seen,2,"interrupted burst displays only actual accepted first pulse")
  v:Update({},t+1,reduced);check(next(v.Active)==nil,"no invented remaining pulses")
  check(#v.Folder:GetChildren()<=(mobile and 44 or 160),"existing hard pool budget unchanged")
  v:Destroy();eq(#root:GetChildren(),0,"clean teardown")
 end
end
print("V12 exact cosmetic bubble burst: "..n.." checks")
