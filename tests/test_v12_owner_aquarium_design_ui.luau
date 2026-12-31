--!nonstrict
-- Source-only actual builder controller, view/theme and ghost tests. Uses
-- sanitized owner DTOs, no native Studio, no client economy or game changes.
local fs=require("@lune/fs");local rb=require("@lune/roblox")
local Rules=require("../src/overhaul_ui/OverhaulAquariumDesignRules")
local n=0;local function ck(v,l)n+=1;assert(v,l or("check "..n))end
local function eq(a,b,l)ck(a==b,(l or "").." expected "..tostring(b).." got "..tostring(a))end
local function deep(v)if type(v)~="table"then return v end;local t={};for k,x in pairs(v)do t[k]=deep(x)end;return t end
local function sourceModule(name,env)
 local f=assert(loadstring(fs.readFile("src/overhaul_ui/"..name..".luau")))
 setfenv(f,setmetatable(env,{__index=getfenv()}));return f()
end
local Controller=sourceModule("OverhaulAquariumDesignController",{task={delay=function(seconds,callback)assert(seconds==12 and type(callback)=="function")end},script={Parent={OverhaulAquariumDesignRules="Rules"}},require=function(k)eq(k,"Rules");return Rules end})
local function opt(id,aid,name,kind,hw,hd,extra)
 local p={ObjectId=id,AssetId=aid,Name=name,Kind=kind,FootprintHalfX=hw,FootprintHalfZ=hd}
 for k,v in pairs(extra or{})do p[k]=v end
 return p
end
local function pos(id,aid,x,z,yaw)return{ObjectId=id,AssetId=aid,X=x,Z=z,Yaw=yaw or 0}end
local A="TankStarterA";local B="TankStarterB";local C="TankStarterC";local D="Decor_StarterHall_01";local Bad="Decor_StarterHall_02"
local a="Fixture:"..A;local b="Fixture:"..B;local c="Fixture:"..C;local d="Fixture:ViewingBench";local bad="Fixture:ReefCoral"
local function snapshot(lrev,prev)
 return {FloorId="F01",LayoutRevision=lrev or 0,ProfileRevision=prev or 3,GridStepUnits=4,UnitsPerStud=2,CoordinateLimitUnits=200,SourceOnly=true,NativeActivationAllowed=false,
 Options={opt(A,a,"Starter Tank","Tank",14,12),opt(B,b,"Round Tank","Tank",14,12),opt(C,c,"Future Tank","Tank",14,12,{ReservationOnly=true}),opt(D,d,"Viewing Bench","Decoration",6,6),opt(Bad,bad,"Fixed Display","Decoration",4,4,{Movable=false,BlockReason="ImmutableSourceOrUnknownAsset"})},
 Positions={pos(A,a,-44,-48),pos(B,b,56,-48),pos(C,c,-48,44),pos(D,d,-92,-80),pos(Bad,bad,92,80)}}
end
local ss=snapshot();ck(Rules.snapshot(ss));eq(Rules.snap(-47.99,Rules.snapshot(ss)),-48);eq(Rules.snap(42,Rules.snapshot(ss)),44);eq(Rules.snap(-42,Rules.snapshot(ss)),-40)
eq(Rules.snap(math.huge,Rules.snapshot(ss)),nil);eq(Rules.snap(200.1,Rules.snapshot(ss)),nil)
local function badSnap(fn)local p=deep(ss);fn(p);eq(Rules.snapshot(p),nil)end
badSnap(function(s)s.Coins=99999 end)
badSnap(function(s)s.Options[1].Owned=true end)
badSnap(function(s)s.Positions[1].X=-43 end)
badSnap(function(s)s.Options[1].Name="bad\nname"end)
badSnap(function(s)s.Options[1].FootprintHalfX=0 end)
badSnap(function(s)s.Options[1].ObjectId="a b"end)
badSnap(function(s)s.GridStepUnits=2 end)
badSnap(function(s)s.Positions[1].AssetId="unverified"end)
badSnap(function(s)s.Positions[2].ObjectId=A end)
badSnap(function(s)s.Options[1].ReservationOnly=true;s.Options[2].ObjectId=A end)
badSnap(function(s)s.Options[4].ReservationOnly=true end)
badSnap(function(s)s.Options[1].BlockReason="FakeReason"end)
badSnap(function(s)s.LayoutRevision=math.huge end)
badSnap(function(s)s.FloorId="F06"end)
badSnap(function(s)s.Options[2]=nil end)
local calls={};local updates={};local ghosts={};local commits=0;local refreshes=0
local ctrl=Controller.new({RequestPreview=function(q,cb)
 table.insert(calls,{Req=deep(q),Callback=cb})
 local fields=0;for k in pairs(q)do fields+=1;ck(k=="ExpectedLayoutRevision"or k=="ExpectedProfileRevision"or k=="Moves","only exact server request fields")end;eq(fields,3)
 for _,m in ipairs(q.Moves)do local k=0;for key in pairs(m)do k+=1;ck(key=="ObjectId"or key=="AssetId"or key=="X"or key=="Z"or key=="Yaw","only exact move fields")end;eq(k,5);eq(m.X%4,0);eq(m.Z%4,0)end
 end,RequestCommit=function()commits+=1;error("uncommissioned placement is forbidden")end,NativeCommitEnabled=true,
 RequestRefresh=function()refreshes+=1;return true end,OnChanged=function(state)table.insert(updates,state)end,
 SetGhost=function(g)table.insert(ghosts,g or false)end})
local function response(call,ok,reason,reservations,mutate)
 local q=call.Req;local v={Ok=ok,Reason=reason,FloorId="F01",PriorLayoutRevision=q.ExpectedLayoutRevision,ExpectedProfileRevision=q.ExpectedProfileRevision,
 Moves=deep(q.Moves),SourceOnly=true,NativeActivationAllowed=false,ReservationOnlyObjectIds=reservations}
 if mutate then mutate(v)end
 return call.Callback(v)
end
eq(ctrl:open(ss,1),true);eq(ctrl:view().Opened,true);eq(#calls,0)
ck(ctrl:open(deep(ss),1));eq(#calls,0)
local badS=deep(ss);badS.Options[1].Name="Changed while same revision";ck(not ctrl:open(badS,1))
ck(ctrl:select(A,a));eq(ctrl:view().Ghost.State,"Unchecked");eq(#calls,0)
ck(ctrl:point(-48,-48));eq(#calls,1);eq(ctrl:view().Ghost.State,"Pending");eq(ctrl:view().Ghost.X,-48)
local nowU=#updates;local nowG=#ghosts
for i=1,1000 do ck(ctrl:point(-48.1,-47.9))end
eq(#calls,1);eq(#updates,nowU);eq(#ghosts,nowG)
ck(ctrl:point(-52,-48));ck(ctrl:rotate(1));ck(ctrl:point(-56,-44));eq(#calls,1,"coalesce while one preview is in-flight")
ck(not response(calls[1],true,nil));eq(#calls,2);eq(calls[2].Req.Moves[1].X,-56);eq(calls[2].Req.Moves[1].Yaw,1)
eq(ctrl:view().Ghost.State,"Pending");ck(response(calls[2],true,nil));eq(ctrl:view().Ghost.State,"Valid");eq(ctrl:view().CanCommit,false)
ck(not ctrl:commit());eq(commits,0)
ck(not response(calls[1],true,nil));eq(ctrl:view().Ghost.State,"Valid")
ck(not ctrl:point(900,0));eq(ctrl:view().Ghost,nil);eq(ctrl:view().CanCommit,false);eq(#calls,2)
ck(ctrl:point(-56,-44));eq(#calls,3);ck(not response(calls[3],false,"ProtectedCirculation"));eq(ctrl:view().Ghost.State,"Invalid");eq(ctrl:view().StatusText,Rules.reasonText("ProtectedCirculation"))
ck(ctrl:select(B,b));eq(#calls,4);ck(ctrl:point(-44,-48));eq(#calls,4)
ck(not response(calls[4],false,"PlacementOverlap"));eq(#calls,5);eq(#calls[5].Req.Moves,2)
ck(response(calls[5],true,nil));eq(ctrl:view().DraftCount,2)
ck(ctrl:select(C,c));eq(ctrl:view().Ghost.FootprintOnly,true);ck(ctrl:view().Ghost.ReservationOnly)
ck(ctrl:point(-52,44));eq(#calls,6);eq(#calls[6].Req.Moves,3)
-- The authoritative reservation classification must be present and exact.
ck(not response(calls[6],true,nil,{}));eq(ctrl:view().Status,"PreviewUnavailable");eq(ctrl:view().CanCommit,false)
ck(ctrl:retry());eq(#calls,7);ck(response(calls[7],true,nil,{C}));eq(ctrl:view().Ghost.State,"Valid");eq(ctrl:view().Ghost.FootprintOnly,true);eq(ctrl:view().StatusText,"Future space fits. Not built.");eq(commits,0)
ck(not ctrl:select(Bad,bad));eq(ctrl:view().Ghost,nil);eq(ctrl:view().Status,"ImmutableSourceOrUnknownAsset");eq(ctrl:view().CanRotate,false)
ck(ctrl:select(D,d));eq(#calls,8);ck(ctrl:point(-96,-80));eq(#calls,8)
ck(not response(calls[8],true,nil,{C}));eq(#calls,9);ck(response(calls[9],true,nil,{C}));eq(ctrl:view().DraftCount,4);eq(ctrl:view().Ghost.ReservationOnly,false)
-- Wrong replies, even valid-looking, cannot bless a different request or revision.
ck(ctrl:rotate(1));eq(#calls,10);ck(not response(calls[10],true,nil,{C},function(r)r.Moves[1].X+=4 end));eq(ctrl:view().Status,"PreviewUnavailable")
ck(ctrl:retry());eq(#calls,11);ck(not response(calls[11],true,nil,{C},function(r)r.PriorLayoutRevision+=1 end))
ck(ctrl:retry());eq(#calls,12);ck(not response(calls[12],true,nil,{C},function(r)r.Preview={Profile={Coins=999}} end))
ck(ctrl:retry());eq(#calls,13);ck(not response(calls[13],false,"StaleLayoutRevision"));eq(ctrl:view().NeedsRefresh,true);eq(ctrl:view().CanEdit,false)
ck(not ctrl:point(20,24));ck(ctrl:refresh());eq(refreshes,1);ck(not ctrl:refresh());eq(refreshes,1);eq(ctrl:view().RefreshPending,true);eq(ctrl:view().Ghost,nil)
ck(not ctrl:open(snapshot(0,2),1))
ck(ctrl:open(snapshot(1,4),1));eq(ctrl:view().NeedsRefresh,false);eq(ctrl:view().DraftCount,0)
ck(ctrl:select(A,a));ck(ctrl:point(-60,-48));eq(#calls,14);ck(ctrl:cancel());eq(ctrl:view().DraftCount,0);eq(ctrl:view().Ghost,nil)
ck(not response(calls[14],true,nil));eq(ctrl:view().DraftCount,0)
ck(ctrl:close());ck(not ctrl:open(snapshot(1,4),1));ck(ctrl:open(snapshot(1,4),2));ck(ctrl:select(A,a));ck(ctrl:point(-60,-48));eq(#calls,15)
ck(ctrl:close());ck(not response(calls[15],true,nil));eq(ctrl:view().Opened,false);ck(not ctrl:open(snapshot(2,5),1))
ctrl:Destroy();ck(not ctrl:open(snapshot(2,5),3));eq(commits,0)
-- No stale source false success even if a mock response lies about commissioning.
local c2=Controller.new({NativeCommitEnabled=true,RequestCommit=function()commits+=1 end,
 RequestPreview=function(q,cb)cb({Ok=true,FloorId="F01",PriorLayoutRevision=q.ExpectedLayoutRevision,ExpectedProfileRevision=q.ExpectedProfileRevision,Moves=q.Moves,SourceOnly=false,NativeActivationAllowed=true})end})
local fake=snapshot();fake.SourceOnly=false;fake.NativeActivationAllowed=true
ck(c2:open(fake,1));ck(c2:select(A,a));ck(c2:point(-60,-48));ck(not c2:canCommit());ck(not c2:commit());eq(commits,0)
-- Eight staged moves maximum; exact stable deterministic batch.
local slots=snapshot();slots.Options={};slots.Positions={}
for i=1,9 do local oid="Decor_Slot_"..i;local aid="Fixture:Bench_"..i
 table.insert(slots.Options,opt(oid,aid,"Bench "..i,"Decoration",4,4));table.insert(slots.Positions,pos(oid,aid,-80+i*4,-80))
end
local model=Rules.snapshot(slots);local draft=Rules.newDraft()
local forged=pos("Decor_Slot_1","Fixture:Bench_1",3,4);local staged,reason=Rules.stage(draft,model,forged);eq(staged,false);eq(reason,"InvalidSnappedPlacement");eq(Rules.count(draft),0)
for i=9,2,-1 do local o=Rules.option(model,"Decor_Slot_"..i,"Fixture:Bench_"..i);ck(Rules.stage(draft,model,Rules.placement(o,20+i*4,40,1,model)))end
eq(Rules.count(draft),8)
local o=Rules.option(model,"Decor_Slot_1","Fixture:Bench_1");local ok,why=Rules.stage(draft,model,Rules.placement(o,64,44,0,model));eq(ok,false);eq(why,"TooManyChanges")
local q=Rules.request(model,draft);eq(#q.Moves,8);eq(q.Moves[1].ObjectId,"Decor_Slot_2");eq(q.Moves[8].ObjectId,"Decor_Slot_9")
-- Actual GUI theme and local ghost source against headless Roblox-shaped doubles.
local writes=0;local clones=0;local cloneInjectedClass=nil;local rejectedClone=nil
local gui={Frame=true,TextLabel=true,TextButton=true,ScrollingFrame=true,ImageLabel=true}
local signalNames={Activated=true,SelectionGained=true,SelectionLost=true,MouseEnter=true,MouseLeave=true}
local methods,mt={},{}
local function signal()local s={Fns={}};function s:Connect(fn)table.insert(self.Fns,fn);return {Disconnect=function()end}end;function s:Fire(...)for _,fn in ipairs(table.clone(self.Fns))do fn(...)end end;return s end
function methods:IsA(k)
 if k=="Instance"then return true end
 if k=="GuiObject"then return gui[self.ClassName]==true end
 if k=="BasePart"then return self.ClassName=="Part"or self.ClassName=="MeshPart"or self.ClassName=="Seat"or self.ClassName=="VehicleSeat"or self.ClassName=="SpawnLocation"end
 if k=="JointInstance"then return self.ClassName=="Motor6D"or self.ClassName=="Weld"end
 if k=="Constraint"then return self.ClassName=="HingeConstraint"or self.ClassName=="AlignPosition"end
 if k=="BodyMover"then return self.ClassName=="BodyVelocity"or self.ClassName=="BodyGyro"end
 if k=="Light"then return self.ClassName=="PointLight"or self.ClassName=="SpotLight"or self.ClassName=="SurfaceLight"end
 if k=="DataModelMesh"then return self.ClassName=="SpecialMesh"end
 if k=="LuaSourceContainer"then return self.ClassName=="Script"or self.ClassName=="LocalScript"or self.ClassName=="ModuleScript"end
 return self.ClassName==k
end
function methods:GetChildren()return table.clone(self.Children)end
function methods:GetDescendants()local out={};local function rec(o)for _,z in ipairs(o.Children)do table.insert(out,z);rec(z)end end;rec(self);return out end
function methods:FindFirstChildOfClass(k)for _,z in ipairs(self.Children)do if z:IsA(k)then return z end end;return nil end
function methods:SetAttribute(k,v)self.Attrs[k]=v end
function methods:GetAttribute(k)return self.Attrs[k]end
function methods:Destroy()for _,o in ipairs(table.clone(self.Children))do o:Destroy()end;self.Parent=nil;self.Props.Destroyed=true end
function methods:Clone()
 clones+=1
 local q=setmetatable({Children={},Attrs=table.clone(self.Attrs),Props=table.clone(self.Props),Signals={}},mt);q.Props.Parent=nil
 for _,v in ipairs(self.Children)do v:Clone().Parent=q end
 if cloneInjectedClass and self.ClassName=="Model"then
  local injected=setmetatable({Children={},Attrs={},Signals={},Props={Name=cloneInjectedClass,ClassName=cloneInjectedClass}},mt);injected.Parent=q;rejectedClone=q
 end
 return q
end
function methods:PivotTo(cf)self.Pivot=cf end
mt.__index=function(o,k)if methods[k]then return methods[k]end;if signalNames[k]then o.Signals[k]=o.Signals[k]or signal();return o.Signals[k]end;return o.Props[k]end
mt.__newindex=function(o,k,v)
 if o.Props[k]~=v then writes+=1 end
 if k=="Parent"then
  if o.Props.Parent then local p=o.Props.Parent;for i,a in ipairs(p.Children)do if a==o then table.remove(p.Children,i);break end end end
  if v then table.insert(v.Children,o)end
 end
 o.Props[k]=v
end
local function inst(c)
 return setmetatable({Children={},Attrs={},Signals={},Props={Name=c,ClassName=c,Visible=true,Active=true,Selectable=true,Interactable=true,
  ZIndex=1,Size=rb.UDim2.fromOffset(100,100),Position=rb.UDim2.new(),AnchorPoint=rb.Vector2.zero,CanvasPosition=rb.Vector2.zero,LocalTransparencyModifier=0}},mt)
end
local player=inst("Player");player:SetAttribute("TT_ReducedMotion",true)
local service={GuiService={PreferredTextSize="Normal",PreferredTransparency=1,ReducedMotionEnabled=true},Players={LocalPlayer=player}}
local game={GetService=function(_,name)return assert(service[name],name)end}
local parent={OverhaulUIIconArt="OverhaulUIIconArt",OverhaulUITheme="OverhaulUITheme",OverhaulAquariumDesignRules="OverhaulAquariumDesignRules",OverhaulAquariumDesignController="OverhaulAquariumDesignController"}
local cache={OverhaulAquariumDesignRules=Rules,OverhaulUIIconArt={Draw=function()error("No action/weapon icons should be used")end},OverhaulAquariumDesignController=Controller}
local function load(key)
 if cache[key]then return cache[key]end
 local path="src/overhaul_ui/"..key..".luau"
 if not fs.isFile(path) and key=="OverhaulUITheme"then path="../ocean_pdf_lighting_candidate/src/overhaul_ui/OverhaulUITheme.luau"end
 local c=assert(loadstring(fs.readFile(path)))
 local env:{[string]:any}={script={Parent=parent},require=load,game=game,Instance={new=inst},Enum=rb.Enum,UDim=rb.UDim,UDim2=rb.UDim2,Vector2=rb.Vector2,Vector3=rb.Vector3,CFrame=rb.CFrame,Color3=rb.Color3,ColorSequence=rb.ColorSequence,TweenInfo=rb.TweenInfo,
 typeof=function(v)if type(v)=="table"and v.IsA==methods.IsA then return "Instance"end;return typeof(v)end}
 local dynamicEnvironment:any=setmetatable(env,{__index=getfenv()});setfenv(c,dynamicEnvironment);local result=c();cache[key]=result;return result
end
local View=load("OverhaulAquariumDesignView")
local screen=inst("ScreenGui");local renderedGhosts={}
local v=View.new(screen,{RequestPreview=function(q,cb)
 local reservation={};for _,m in ipairs(q.Moves)do if m.ObjectId==C then table.insert(reservation,C)end end
 cb({Ok=true,FloorId="F01",PriorLayoutRevision=q.ExpectedLayoutRevision,ExpectedProfileRevision=q.ExpectedProfileRevision,Moves=q.Moves,SourceOnly=true,NativeActivationAllowed=false,ReservationOnlyObjectIds=reservation})
 end,SetGhost=function(g)table.insert(renderedGhosts,g or false)end},{SafeRect={X=20,Y=18,W=780,H=342},Touch=true,TextExtra=0})
eq(v.Object.Visible,false);ck(v.LayoutReady)
ck(v:open(snapshot(),7));eq(v.Object.Visible,true);ck(v.Title.Text:find("1")~=nil);eq(#v.Rows,3)
-- Readable rows, no active purchase control.
local row
for _,r in ipairs(v.Rows)do if r.Option.ObjectId==C then row=r;ck(r.Label:find("FUTURE SPACE",1,true)~=nil)end end
ck(row);row.Button.Object.Activated:Fire();ck(v.Controller:view().Ghost.FootprintOnly)
ck(v:HandleWorldPoint(-60,44,"Touch",false));eq(v.Controller:view().Ghost.State,"Valid");eq(v.Status.Text,"Future space fits. Not built.");eq(v.Apply.Enabled,false)
ck(not v:HandleWorldPoint(20,20,"Touch",true))
ck(not v:HandleDesktopKey("R",true,false));ck(not v:HandleDesktopKey("R",false,true))
local before=v.Controller:view().Ghost.Yaw;ck(v:HandleDesktopKey("R",false,false));eq(v.Controller:view().Ghost.Yaw,(before+1)%4)
ck(v:HandleDesktopKey("R",false,false,true));eq(v.Controller:view().Ghost.Yaw,before)
ck(not v:HandleDesktopKey("Return",false,false));ck(v:HandleDesktopKey("Escape",false,false));eq(v.Controller:view().DraftCount,0)
for _,dims in ipairs({{W=780,H=342,Touch=true},{W=1280,H=720,Touch=false},{W=360,H=790,Touch=true},{W=670,H=310,Touch=true}})do
 for _,ex in ipairs({0,4,8,12})do
  local safe={X=12,Y=16,W=dims.W,H=dims.H}
  ck(v:layout(safe,dims.Touch,ex),"valid readable safe area")
  local r=v.Object
  ck(r.Position.X.Offset>=safe.X and r.Position.Y.Offset>=safe.Y)
  ck(r.Position.X.Offset+r.Size.X.Offset<=safe.X+safe.W and r.Position.Y.Offset+r.Size.Y.Offset<=safe.Y+safe.H)
  for _,b in ipairs({v.Close,v.Rotate,v.Cancel,v.Apply,v.Tanks,v.Decor})do ck(b.Object.Size.X.Offset>=44 and b.Object.Size.Y.Offset>=44,"44 touch targets")end
 end
end
ck(v:setKind("Decoration"));eq(#v.Rows,2)
for _,r in ipairs(v.Rows)do if r.Option.ObjectId==Bad then r.Button.Object.Activated:Fire()end end
eq(v.Controller:view().Status,"ImmutableSourceOrUnknownAsset")
eq(v.Controller:view().Ghost,nil)
ck(not v:layout({X=0,Y=0,W=180,H=200},true,0));eq(v.Object.Visible,false);ck(not v:PointAtLocalUnits(20,20))
ck(v:layout({X=0,Y=0,W=780,H=342},true,0));eq(v.Object.Visible,true)
v:Destroy();eq(#screen.Children,0)
-- Actual local ghost: source disabled by default, explicit local preview
-- adapter, future reservation cannot call template resolver.
local Ghost=load("OverhaulAquariumDesignGhost")
local folder=inst("Folder");local resolved=0
local template=inst("Model");local part=inst("MeshPart");part.Parent=template
local function gstate(reserved,x,kind)
 return {FloorId="F01",ObjectId=A,AssetId=a,X=x or -44,Z=-48,Yaw=0,UnitsPerStud=2,FootprintHalfX=14,FootprintHalfZ=12,
 ReservationOnly=reserved,FootprintOnly=reserved,State=kind or"Pending"}
end
local function transform(_,x,z,yaw,units)return rb.CFrame.new(x/units,0,z/units)*rb.CFrame.Angles(0,yaw*math.pi/2,0)end
local disabled=Ghost.new({Parent=folder,LocalFloorTransform=transform});ck(not disabled:SetGhost(gstate(false)));eq(#folder.Children,0)
local gh=Ghost.new({Enabled=true,Parent=folder,LocalFloorTransform=transform,ResolveOwnedTemplate=function(f,oid,aid)
 resolved+=1;return{SourceVerified=true,ObjectId=oid,AssetId=aid,Model=template}
 end})
local ok,mode=gh:SetGhost(gstate(true));ck(ok);eq(mode,"FutureReservationFootprint");eq(resolved,0);eq(#folder.Children,1);eq(gh.Model,nil)
eq(gh.Foot.CanCollide,false);eq(gh.Foot.CanTouch,false);eq(gh.Foot.CanQuery,false);eq(gh.Foot.Anchored,true)
ck(gh:SetGhost(gstate(true,-48,"Valid")));eq(resolved,0);eq(#folder.Children,1)
local cloneBefore=clones;ok,mode=gh:SetGhost(gstate(false,-44,"Pending"));ck(ok);eq(mode,"OwnedVisualGhost");eq(resolved,1);ck(clones>cloneBefore)
local after=clones;ck(gh:SetGhost(gstate(false,-52,"Invalid")));eq(clones,after,"reuse cloned visual, no new clone on snapped cell")
eq(resolved,1);local mp=gh.Model:GetDescendants()[1];eq(mp.CanCollide,false);eq(mp.CanQuery,false);eq(mp.CanTouch,false);eq(mp.Anchored,true);eq(mp.LocalTransparencyModifier,.52)
ck(gh:SetGhost(nil));eq(#folder.Children,0)
local scriptObj=inst("Script");scriptObj.Parent=template
ok,mode=gh:SetGhost(gstate(false,-44,"Valid"));ck(ok);eq(mode,"OwnedFootprintFallback");eq(gh.Model,nil);eq(clones,after,"reject executable source before clone")
ck(gh:SetGhost(nil));scriptObj:Destroy()
-- Safe visual-only descendants remain supported; lighting/physics/unknown
-- future classes, including inherited classes, must fail before cloning.
for _,class in ipairs({"SpecialMesh","Decal","Texture","SurfaceAppearance","Attachment","Bone"})do inst(class).Parent=part end
ck(gh:SetGhost(gstate(false)));eq(gh.Mode,"OwnedVisualGhost");ck(gh:SetGhost(nil))
for _,class in ipairs({"Motor6D","Weld","HingeConstraint","AlignPosition","WeldConstraint","Seat","VehicleSeat","SpawnLocation","BodyVelocity","BodyGyro","PointLight","SpotLight","SurfaceLight","ObjectValue","UnknownFutureClass","Actor"})do
 local obj=inst(class);obj.Parent=part;local count=clones;ck(gh:SetGhost(gstate(false)));eq(gh.Mode,"OwnedFootprintFallback",class);eq(gh.Model,nil);eq(clones,count,"reject before clone: "..class);eq(#folder.Children,1);ck(gh:SetGhost(nil));obj:Destroy()
end
-- Simulated source mutation between precheck and cloning: detached result is
-- independently rechecked and destroyed before it can reach preview parent.
for _,class in ipairs({"Motor6D","PointLight","Seat","UnknownFutureClass"})do
 cloneInjectedClass=class;local count=clones;ck(gh:SetGhost(gstate(false)));eq(gh.Mode,"OwnedFootprintFallback");ck(clones>count);ck(rejectedClone and rejectedClone.Props.Destroyed);eq(rejectedClone.Parent,nil);eq(gh.Model,nil);ck(gh:SetGhost(nil));cloneInjectedClass=nil
end
ck(gh:SetGhost(gstate(false)));eq(gh.Mode,"OwnedVisualGhost")
gh:Destroy();eq(#folder.Children,0);ck(not gh:SetGhost(gstate(false)))
print("PASS owner aquarium design UI",n,"assertions; source-only authority, stale-preview/coalescing, reservation, real theme widgets and cached visual ghost")
