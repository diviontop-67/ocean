-- Actual server creature snapshots through the real native-shaped cosmetic
-- module, plus hard pool/boundary checks. No native Studio render claim.
local rb=require("@lune/roblox");local fs=require("@lune/fs");local luau=require("@lune/luau");local serde=require("@lune/serde");local process=require("@lune/process")
local V,CF=rb.Vector3,rb.CFrame
local Cook=require("../src/subcapture/CreatureRules")
local Catalog=require("../src/subcapture/CreatureCatalog")
local R=require("../src/subcapture/CreatureReactionVfxRules")
local Attack=require("../src/subcapture/CreatureAttackRules")
local ns={WaitForChild=function(_,x)return x end};local rs={WaitForChild=function()return ns end}
local fxModule=luau.load(fs.readFile("src/subcapture/CreatureReactionVfxClient.luau"),{environment={game={GetService=function(_,name)assert(name=="ReplicatedStorage");return rs end},require=function()return R end,Instance=rb.Instance,Vector3=V,Vector2=rb.Vector2,UDim2=rb.UDim2,CFrame=CF,Color3=rb.Color3,Enum=rb.Enum}})()
local n=0;local function check(x,m)n+=1;assert(x,m or tostring(n))end
local folder=rb.Instance.new("Folder")
local fx=fxModule.new(folder,{Mobile=false})
local phone=fxModule.new(folder,{Mobile=true})
local frames={};local function arr(v)return {v.X,v.Y,v.Z}end
local function visible(set)
 local out={};for _,p in ipairs(set.Parts)do if p.Transparency<.99 then table.insert(out,p)end end;return out
end
local function frame(label,row,now,reduced)
 fx:Update({row},now,reduced==true);local set=fx.Active[row.Id];check(set~=nil,label.." actual visual pool")
 local parts=visible(set);check(#parts>0,label.." actual visible geometry");check(#parts<=22,label.." part budget")
 local rec={Label=label,Kind=row.Kind,Mode=row.Mode,Position=arr(row.Position),Origin=arr(row.Origin or row.Position),Target=arr(row.Target or row.Position),Radius=row.Radius or 0,Giant=row.Giant,Length=row.Length or 3,Parts={}}
 for _,p in ipairs(parts)do
  check(p.Anchored and not p.CanCollide and not p.CanQuery and not p.CanTouch and not p.CastShadow,label.." cosmetic instance only")
  check(R.Vector(p.CFrame.Position)and R.Vector(p.Size)and p.Size.Magnitude>0,label.." finite geometry");for _,component in ipairs({p.CFrame:GetComponents()})do check(R.Finite(component),label.." finite frame basis")end
  if row.Kind=="Burst"or row.Kind=="MudBurst"or row.Kind=="Sweep"then
   local function inside(q)
    if row.VerticalHalf then return Attack.SweepContains(row.Origin,row.Direction,q,row.Radius+.08,row.VerticalHalf+.08)or (function()local d=q-row.Origin;return math.abs(d.Y)<=row.VerticalHalf+.08 and V.new(d.X,0,d.Z).Magnitude<=row.Radius+.08 and V.new(d.X,0,d.Z):Dot(row.Direction)>=-.06 end)() end
    return (q-row.Origin).Magnitude<=row.Radius+.08
   end
   check(inside(p.CFrame.Position),label.." centre in exact server shape")
   if p.Shape==rb.Enum.PartType.Block then
    local a=p.CFrame.Position+p.CFrame.LookVector*p.Size.Z*.5;local b=p.CFrame.Position-p.CFrame.LookVector*p.Size.Z*.5
    check(inside(a)and inside(b),label.." true boundary endpoints")
    if row.Kind=="Sweep"then check((a-row.Origin):Dot(row.Direction)>=-.06 and (b-row.Origin):Dot(row.Direction)>=-.06,"Sweep never behind actual direction")end
   else check(p.Size.Magnitude<row.Radius*.65,label.." no giant solid sphere")end
  end
  table.insert(rec.Parts,{CFrame={p.CFrame:GetComponents()},Size=arr(p.Size),RGB={p.Color.R,p.Color.G,p.Color.B},Opacity=1-p.Transparency,Shape=tostring(p.Shape),Material=tostring(p.Material)})
 end
 table.insert(frames,rec);return parts
end
local function make(kind,counter)
 local sp=Catalog.Get(kind);local at=V.new(0,-24,0)
 local e=Cook.New({Id=kind..tostring(counter or 0),SpeciesId=kind,ZoneId=sp.Zones[1],Position=at,Center=at,HalfExtents=V.new(80,28,80),SizeClass="Standard",Seed=7},9.9)
 e.NextAttackAt=10;e.AttackCount=counter or 0
 local actor={UserId=7,Position=at+V.new(5,1,-8),WaterType=sp.WaterType,BrightLight=true,Speed=5,VehicleId="vehicle-seven",ExpeditionId="trip-seven",Generation=1}
 local callbacks={Clear=function()return true end,ValidPosition=function()return true end,Damage=function()return true end,Hold=function()return true end,HoldMotion=function()return true end}
 Cook.Step(e,10,actor,function()return actor end,callbacks)
 check(e.State=="TELL",kind.." real server TELL")
 return e,actor,callbacks
end
-- Advance through actual tell ticks. A server hitch over .45s crossing
-- TELL→ACTIVE intentionally cancels the dangerous action now.
local function advance(e,actor,cb,to)
 while e.LastAt<to-.1000001 do Cook.Step(e,e.LastAt+.1,actor,function()return actor end,cb)end
 Cook.Step(e,to,actor,function()return actor end,cb)
end
local all={}
for _,kind in ipairs({"DARTFIN","BRISTLEBACK","NEEDLEFIN","ANCHORJAW","GLOWGILL","MIREMAW"})do
 local options=kind=="MIREMAW"and {0,1,2}or {0}
 for _,c in ipairs(options)do
  local e,actor,cb=make(kind,c);local s=Cook.Snapshot(e);local t=s.Telegraph;local exact=t.Radius
  local row=R.Describe(s,t.StartsAt+(t.ActiveAt-t.StartsAt)*.52,7,actor.Position,e.Position)
  check(row and row.Radius==exact and row.Mode=="TELL"and row.Targeted,kind.." actual accepted TELL DTO")
  table.insert(all,row);frame(kind.." "..t.Kind.." tell",row,10.1,false)
  -- Even after cosmetic clock reaches scheduled activation, accepted TELL
  -- must not fabricate an ACTIVE attack without server state transition.
  local delayed=R.Describe(s,t.ActiveAt+.02,7,actor.Position,e.Position);check(delayed and delayed.Mode=="TELL","no prediction of ACTIVE")
  local now=t.ActiveAt;advance(e,actor,cb,now)
  if e.State=="ACTIVE"or e.State=="ESCAPE"then
   now+=.12;Cook.Step(e,now,actor,function()return actor end,cb)
   local active=R.Describe(Cook.Snapshot(e),now,7,actor.Position,e.Position)
   if active then
    check(active.Mode~="TELL"and active.Radius==exact,"actual active phase uses exact radius")
    if active.Mode=="HOLDING"then active.Latch=R.RootSurface(CF.new(actor.Position),V.new(4,3,5),active.Origin)end
    if active.Kind~="Dash"and active.Kind~="Hold"or active.Velocity.Magnitude>.3 then frame(kind.." "..active.Kind.." active",active,now,false)end
   end
  end
  local cutoff=t.EndsAt+12;check(R.Describe(s,cutoff,7,actor.Position)==nil,"expired telegraph gone")
 end
end
-- Actual successful Anchorjaw HOLDING, not just the lunge warning. Contact
-- follows only real server victim, visual root OBB exact non-centre endpoint.
do
 local e,a,cb=make("ANCHORJAW",0);local t=e.Telegraph.ActiveAt;advance(e,a,cb,t)
 for i=1,8 do if e.State=="HOLDING"then break end;t+=.065;Cook.Step(e,t,a,function()return a end,cb)end
 check(e.State=="HOLDING"and e.HoldOwner==a.UserId,"actual server hold occurred")
 local row=R.Describe(Cook.Snapshot(e),t,7,a.Position,e.Position);check(row and row.HoldOwner==7 and row.Mode=="HOLDING","exact accepted hold")
 -- Creature position may be very close to actor, so use accepted telegraph
 -- target geometry and an actual test root orientation, not guessed socket.
 local pose=CF.new(a.Position)*CF.Angles(.1,.5,0);local from=e.Position
 if (from-a.Position).Magnitude<.06 then from=a.Position+V.new(2,.4,1)end
 row.Origin=from;row.Latch=R.RootSurface(pose,V.new(4,3,5),from)
 check(row.Latch and (row.Latch-a.Position).Magnitude>.1,"visual latch is true OBB surface not centre")
 local localp=pose:PointToObjectSpace(row.Latch);check(math.abs(math.max(math.abs(localp.X)/2,math.abs(localp.Y)/1.5,math.abs(localp.Z)/2.5)-1)<.00001,"actual rotated root surface")
 frame("Anchorjaw confirmed hold",row,t,false)
 row.Latch=nil;fx:Update({row},t,false);check(#visible(fx.Active[row.Id])==0,"missing/obstructed actual endpoint hides line")
end
-- Real miss and interruption snapshots, no phantom late hostility.
do
 local e=Cook.New({Id="timed",SpeciesId="PEBBLEFIN",ZoneId="SunlitShelf",Position=V.new(0,-12,0),Center=V.new(0,-12,0),HalfExtents=V.new(30,10,30),SizeClass="Standard",Seed=3},0)
 Cook.OnMiss(e,V.new(0,-12,-4),4);e.Velocity=V.new(0,0,4)
 local row=R.Describe(Cook.Snapshot(e),4.1,7,V.new(0,-12,-5),e.Position);check(row and row.Mode=="FLEE","real miss initial cosmetic retreat");frame("actual missed capture wake",row,4.1,false)
 check(R.Describe(Cook.Snapshot(e),4.5,7,V.new(0,-12,-5))==nil,"short cue not perpetual")
 local threat,a,cb=make("DARTFIN",0);Cook.ApplyControl(threat,10.2,300,10,"Guard",0);check(threat.State=="STUNNED"and R.Describe(Cook.Snapshot(threat),10.2,7,a.Position)==nil,"staggered fish never leaves false warning")
end
-- Claim acceptance pins the exact first chamber even if public occupancy
-- replicates before durable result while the prior snapshot still says claimed.
do
 local root={};local a,b={},{};local slots={[1]=a,[2]=b};local empty=1;local calls=0
 local function resolve(r,slot)return slots[slot]and CF.new(slot,0,0)or nil,slots[slot]end
 local function nextEmpty()calls+=1;return empty end
 local pin,pose=R.PinClaimMarker(nil,root,50,7,"PEBBLEFIN","trip",resolve,nextEmpty)
 check(pin and pin.Slot==1 and pose.Position.X==1,"pin actual authorized claim marker")
 empty=2;local kept,still=R.PinClaimMarker(pin,root,50,7,"PEBBLEFIN","trip",resolve,nextEmpty)
 check(kept==pin and still.Position.X==1 and calls==1,"replicated occupied slot cannot redirect in-flight claim/receipt visual")
 slots[1]=nil;local old,missing=R.PinClaimMarker(pin,root,50,7,"PEBBLEFIN","trip",resolve,nextEmpty)
 check(old==pin and missing==nil and calls==1,"missing exact marker does not guess another chamber")
 local new=R.PinClaimMarker(pin,root,51,7,"PEBBLEFIN","trip",resolve,nextEmpty);check(new.Slot==2 and calls==2,"new actual claim may use next chamber")
end
-- Pure receipt marker only on actual Secured DTO, not a pending save or miss.
local receipt=R.Receipt({Outcome="Secured",ReceiptId="durable-test",SpeciesId="PEBBLEFIN",Quality="Perfect"},CF.new(1,-15,3),20,20.15)
check(receipt and receipt.Perfect and receipt.Kind=="Receipt","confirmed exact durable marker cue");frame("confirmed perfect capsule receipt",receipt,20.15,false)
check(not R.Receipt({Outcome="Miss",ReceiptId="not-caught",SpeciesId="PEBBLEFIN"},CF.new(),20,20.1),"miss no success VFX")
check(not R.Receipt({Outcome="Secured",ReceiptId="x",SpeciesId="PEBBLEFIN"},nil,20,20.1),"no guessed marker")
check(not R.Receipt({Outcome="Secured",ReceiptId="x",SpeciesId="PEBBLEFIN"},CF.new(),20,20.8),"receipt expires")
-- Mutually changing encounter sets continuously; retirement before allocation
-- is a hard measured native Part bound, independent of number of fish rows.
for i=1,90 do
 local rows={};for j=1,14 do local z=table.clone(all[j%#all+1]);z.Id=tostring(i).."/"..j;z.Distance=j;table.insert(rows,z)end
 phone:Update(rows,100+i*.1,i%2==0);fx:Update(rows,100+i*.1,i%2==0)
 check(#phone.Folder:GetChildren()<=4*22,"phone bounded allocation during total replacement")
 check(#fx.Folder:GetChildren()<=6*22,"desktop bounded allocation during total replacement")
 for _,v in pairs(phone.Active)do check(#visible(v)<=22,"phone used budget")end
end
check(phone.Allocated==4 and fx.Allocated==6,"actual allocated set limits")
phone:Clear();fx:Clear();for _,obj in ipairs(phone.Folder:GetChildren())do check(obj.Transparency==1,"terminal clear hides all cues")end
for _,obj in ipairs(fx.Folder:GetChildren())do check(obj.Transparency==1,"desktop clear hides all cues")end
fx:Destroy();phone:Destroy();check(#folder:GetChildren()==0,"complete teardown")
-- Optional atlas integration: numeric URI strings below are isolated fixture
-- tokens only; no production ID and no claim of upload/network availability.
do
 local registry=rb.Instance.new("Folder")
 local function texture(name,id,verified)local x=rb.Instance.new("Texture");x.Name=name;x.Texture=id;x:SetAttribute("TT_VerifiedVFX",verified);x.Parent=registry;return x end
 local atlas=texture("FX_CreatureWarningRipple_4x4","rbxassetid://701",true)
 local static=texture("FX_CreatureWarningRipple_Static","rbxassetid://702",true)
 local mud=texture("FX_CreatureSiltWake_4x4","rbxassetid://703",true)
 local glint=texture("FX_CaptureSecuredGlint_4x4","rbxassetid://704",true)
 local no=texture("FX_CaptureSecuredGlint_Static","rbxassetid://705",false)
 local function guiList(set)local a={};for _,p in ipairs(set.Parts)do for _,g in ipairs(p:GetChildren())do if g:IsA("BillboardGui")and g.Enabled then table.insert(a,g)end end end;return a end
 local desk=fxModule.new(folder,{Mobile=false,TextureRegistry=function()return registry end})
 local touch=fxModule.new(folder,{Mobile=true,TextureRegistry=function()return registry end})
 local e,a,cb=make("BRISTLEBACK",0);local row=R.Describe(Cook.Snapshot(e),10.85,7,a.Position,e.Position)
 desk:Update({row},10.85,false);local set=desk.Active[row.Id];local gui=guiList(set)[1];check(gui and not gui.AlwaysOnTop and gui.LightInfluence==0,"verified atlas uses depth-correct billboard")
 local img=gui:FindFirstChild("Frame");check(img.Image==atlas.Texture and img.ImageRectSize==rb.Vector2.new(128,128),"verified 4x4 cells correct")
 local fi=math.floor(row.Progress*16);check(img.ImageRectOffset==rb.Vector2.new((fi%4)*128,math.floor(fi/4)*128),"real phase samples atlas row-major frame")
 check(#visible(set)>=18,"native exact warning boundary remains with sprite")
 touch:Update({row},10.85,false);local c=guiList(touch.Active[row.Id])[1]:FindFirstChild("Frame");check(c.Image==static.Texture and c.ImageRectSize==rb.Vector2.zero,"mobile uses verified static texture")
 static:SetAttribute("TT_VerifiedVFX",false);touch:Update({row},11.90,false);c=guiList(touch.Active[row.Id])[1]:FindFirstChild("Frame");check(c.Image==atlas.Texture and c.ImageRectOffset==rb.Vector2.new(384,128),"missing static only uses fixed verified atlas frame7")
 atlas:SetAttribute("TT_VerifiedVFX",false);desk:Update({row},11.90,false);check(#guiList(desk.Active[row.Id])==0 and #visible(desk.Active[row.Id])>=20,"unverified asset cannot show and native fallback remains")
 local se,sa,sc=make("MIREMAW",1);local now=se.Telegraph.ActiveAt;advance(se,sa,sc,now);now+=.15;Cook.Step(se,now,sa,function()return sa end,sc)
 local burst=R.Describe(Cook.Snapshot(se),now,7,sa.Position,se.Position);check(burst and burst.Kind=="MudBurst"and burst.Mode=="ACTIVE","actual active MudBurst atlas fixture")
 desk:Update({burst},13.2,false);local gs=guiList(desk.Active[burst.Id]);check(#gs==2 and gs[1]:FindFirstChild("Frame").Image==mud.Texture,"only two verified short silt sprite puffs")
 local r=R.Receipt({Outcome="Secured",ReceiptId="fixture2",SpeciesId="MIREMAW",Quality="Perfect"},CF.new(1,1,1),14,14.22);touch:Update({r},14.22,true)
 local ri=guiList(touch.Active[r.Id])[1]:FindFirstChild("Frame");check(ri.Image==glint.Texture and ri.ImageRectOffset==rb.Vector2.new(256,128),"unverified static receipt skipped, reduced uses fixed verified frame6")
 touch:Clear();for _,set2 in ipairs(touch.Pool)do check(#guiList(set2)==0,"clear disables pooled optional sprite")end
 check(#desk.Folder:GetChildren()<=22 and #touch.Folder:GetChildren()<=22,"sprites reuse existing part anchors, no extra Part allocations")
 desk:Destroy();touch:Destroy();check(#folder:GetChildren()==0,"verified atlas teardown")
end
if process.args[1]then
 -- Optional video trace: independent actual server time stepping, not
 -- interpolation of static thumbnails. Freeze camera later in offline renderer.
 local sequenceFx=fxModule.new(folder,{Mobile=false});local sequences={}
 local function record(row,last,now,label)
  sequenceFx:Update(if row then {row}else {},now,false)
  local r=row or last;local result={Label=label,Kind=r.Kind,Mode=row and row.Mode or "RECOVERY",Position=arr(r.Position),Origin=arr(r.Origin or r.Position),Target=arr(r.Target or r.Position),Radius=r.Radius or 0,Giant=r.Giant,Length=r.Length or 3,Parts={}}
  local set=row and sequenceFx.Active[row.Id]
  if set then for _,p in ipairs(visible(set))do table.insert(result.Parts,{CFrame={p.CFrame:GetComponents()},Size=arr(p.Size),RGB={p.Color.R,p.Color.G,p.Color.B},Opacity=1-p.Transparency,Shape=tostring(p.Shape),Material=tostring(p.Material)})end end
  return result
 end
 local list={{"DARTFIN",0},{"BRISTLEBACK",0},{"NEEDLEFIN",0},{"ANCHORJAW",0},{"GLOWGILL",0},{"MIREMAW",0},{"MIREMAW",1},{"MIREMAW",2}}
 for _,entry in ipairs(list)do
  local name,counter=entry[1],entry[2];local e,a,cb=make(name,counter);local desc=Catalog.Get(name);local kind=e.Telegraph.Kind
  local label=if name=="MIREMAW"then "Miremaw / "..kind else desc.Name.." / "..kind
  local done=desc.Tell+desc.Active+.16+(kind=="Hold"and .4 or 0);local seq={Label=label,FPS=20,Frames={}};local last=nil
  for i=0,math.ceil(done*20)do
   local tt=10+i*.05
   -- Once an actual hold occurs, the actor moves very slightly while the
   -- server still validates its contact. This yields a true distinct latch
   -- connection from accepted fish origin to an actual test root OBB.
   if e.State=="HOLDING"then a.Position+=V.new(.15,0,.04)end
   if i>0 then Cook.Step(e,tt,a,function()return a end,cb)end
   local q=R.Describe(Cook.Snapshot(e),tt,7,a.Position,e.Position)
   if q and q.Mode=="HOLDING"then q.Latch=R.RootSurface(CF.new(a.Position),name=="MIREMAW"and V.new(12,8,20)or V.new(6.5,6,12),q.Origin)end
   if q then last=q end
   if last then local fr=record(q,last,tt,label);fr.Position=arr(e.Position);fr.Time=i/20;table.insert(seq.Frames,fr)end
  end
  table.insert(sequences,seq)
 end
 do
  local seq={Label="Durable pod confirmation (fixture)",FPS=20,Frames={}};local last=nil
  for i=0,17 do local tt=100+i*.05;local q=R.Receipt({Outcome="Secured",ReceiptId="video-fixture",SpeciesId="PEBBLEFIN",Quality="Perfect"},CF.new(1,-15,3),100,tt);if q then last=q end;if last then local fr=record(q,last,tt,seq.Label);fr.Time=i/20;table.insert(seq.Frames,fr)end end
  table.insert(sequences,seq)
 end
 sequenceFx:Destroy()
 fs.writeFile(process.args[1],serde.encode("json",{Frames=frames,Sequences=sequences,Note="Actual Luau native-shaped Part geometry from real CreatureRules snapshots and confirmed receipt fixture, offline preview not Roblox render."}))
end
print("V12 actual creature reaction VFX exact phase/geometry/rig endpoint/pool checks:",n,"preview frames:",#frames)
