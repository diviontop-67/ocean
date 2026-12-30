--!nonstrict
-- Independent actual presentation source + existing project theme mounted into
-- headless GUI doubles. Source-only; no Studio, no remote or native FPS claim.
local R=require("../src/overhaul_ui/OverhaulLiftLoadingRules")
local rb=require("@lune/roblox")
local fs=require("@lune/fs")
local n=0;local function ck(ok,msg)n+=1;assert(ok,msg or ("assertion "..n))end
local function eq(a,b,msg)ck(a==b,(msg or "").." expected "..tostring(b).." got "..tostring(a))end
local s=R.new();eq(s.Visible,false);eq(s.Token,nil)
local function apply(v,t,f,ok,changed)
 local a,b=R.apply(s,v,t,f);eq(a,ok);eq(b,changed)
end
apply(false,7,"F03",true,false);eq(s.Token,7);eq(s.Floor,"F03");ck(not s.Closed)
apply(true,6,"F03",false,false);apply(true,7,"F04",false,false);eq(s.Visible,false)
apply(true,7,"F03",true,true);eq(s.Visible,true)
apply(true,7,"F03",true,false);eq(s.Visible,true)
apply(false,7,"F03",true,true);eq(s.Closed,false);eq(s.Visible,false)
apply(true,7,"F03",true,true);eq(s.Visible,true) -- legitimate readiness revocation
apply(false,7,"F03",true,true);eq(s.Closed,false)
ck(R.retire(s,7));apply(true,7,"F03",false,false);eq(s.Visible,false)
apply(false,7,"F03",true,false);eq(s.Closed,true)
apply(false,8,"F01",true,false);ck(not s.Closed)
ck(R.retire(s,8));eq(s.Visible,false);eq(s.Closed,true);apply(true,8,"F01",false,false)
apply(true,9,"F05",true,true);eq(s.Visible,true)
apply(false,8,"F01",false,false);eq(s.Visible,true)
apply(true,10,"F02",true,true);eq(s.Token,10);eq(s.Floor,"F02");eq(s.Visible,true)
local malformedTokens:{any}={0,-1,1.5,math.huge,-math.huge,0/0,9007199254740992,"11",true,{}}
for _,bad in ipairs(malformedTokens)do
 apply(false,bad,"F02",false,false);eq(s.Token,10);eq(s.Visible,true)
end
apply(nil,11,"F01",false,false);apply(1,11,"F01",false,false)
local malformedFloors:{any}={"F00","F06","F5","f01","","F03\n",1,true,{}}
for _,bad in ipairs(malformedFloors)do
 apply(false,11,bad,false,false);eq(s.Token,10);eq(s.Visible,true)
end
ck(not R.retire(s,9));eq(s.Visible,true);ck(R.retire(s,10));eq(s.Visible,false)
apply(false,11,"F04",true,false);apply(true,11,"F04",true,true)
for i=1,5 do eq(R.floorNumber(("F%02d"):format(i)),tostring(i))end
eq(R.floorNumber("F09"),nil)
-- Large monotonic token sequence and duplicated callbacks do not resurrect old sessions.
for t=12,401 do
 apply(false,t,"F01",true,s.Visible)
 apply(true,t,"F01",true,true);apply(true,t,"F01",true,false)
 apply(false,t,"F01",true,true);apply(true,t,"F01",true,true);apply(false,t,"F01",true,true);ck(R.retire(s,t));apply(true,t,"F01",false,false)
 apply(true,t-1,"F01",false,false);eq(s.Visible,false)
end
eq(R.textExtra(-20),0);eq(R.textExtra(120),12);eq(R.textExtra(0/0),0);eq(R.textExtra(4.9),4);eq(R.textExtra("4"),0)
local function overlap(a,b)return a.X<b.X+b.W+6 and a.X+a.W>b.X-6 and a.Y<b.Y+b.H+6 and a.Y+a.H>b.Y-6 end
local function verifyLayout(rect,blocks,extra)
 local z=R.layout(rect,blocks,extra);ck(z,"expected feasible layout")
 local o=z.Rect
 ck(o.X>=rect.X and o.Y>=rect.Y and o.X+o.W<=rect.X+rect.W and o.Y+o.H<=rect.Y+rect.H)
 for _,b in ipairs(blocks or {})do ck(not overlap(o,b),"layout must keep clear of controls")end
 return z
end
local a=verifyLayout({X=12,Y=24,W=762,H=328},{},0);ck(not a.Compact)
local c=verifyLayout({X=8,Y=10,W=218,H=299},{},4);ck(c.Compact)
local b=verifyLayout({X=11,Y=15,W=390,H=310},{},12);ck(b.Compact)
for _,dims in ipairs({{W=800,H=360},{W=1280,H=720},{W=360,H=640},{W=320,H=240}})do
 for _,extra in ipairs({0,4,8,12})do
  local safe={X=10,Y=9,W=dims.W,H=dims.H}
  local low={X=10,Y=safe.Y+safe.H*.58,W=safe.W,H=safe.H*.39}
  verifyLayout(safe,{low},extra)
 end
end
eq(R.layout({X=0,Y=0,W=120,H=300},{},0),nil)
eq(R.layout({X=0,Y=0,W=500,H=45},{},0),nil)
eq(R.layout({X=0,Y=0,W=math.huge,H=250},{},0),nil)
eq(R.layout({X=0,Y=.5,W=320,H=70},{},0),nil)
eq(R.layout({X=0,Y=0,W=200,H=260},{},12),nil)
eq(R.layout({X=0,Y=0,W=400,H=300},{{X=0,Y=0,W=400,H=300}},0),nil)
eq(R.layout({X=0,Y=0,W=400,H=300},{{X=0,Y=0,W=-1,H=10}},0),nil)
-- Actual project theme and actual overlay module rendered into benign GUI doubles.
local writes=0
local mt={};local methods={}
local guiClasses={Frame=true,TextLabel=true,TextButton=true,ImageLabel=true}
function methods:IsA(k)return self.ClassName==k or (k=="GuiObject" and guiClasses[self.ClassName]==true)end
function methods:GetChildren()return table.clone(self.Children)end
function methods:GetDescendants()
 local all={};local function rec(o)for _,z in ipairs(o.Children)do table.insert(all,z);rec(z)end end;rec(self);return all
end
function methods:FindFirstChildOfClass(k)for _,z in ipairs(self.Children)do if z:IsA(k)then return z end end;return nil end
function methods:SetAttribute(k,v)self.Attrs[k]=v end
function methods:GetAttribute(k)return self.Attrs[k]end
function methods:Destroy()for _,z in ipairs(table.clone(self.Children))do z:Destroy()end;self.Parent=nil;self.Props.Destroyed=true end
mt.__index=function(o,k)return methods[k] or o.Props[k]end
mt.__newindex=function(o,k,v)
 if o.Props[k]~=v then writes+=1 end
 if k=="Parent" then
  if o.Props.Parent then local p=o.Props.Parent;for i,other in ipairs(p.Children)do if o==other then table.remove(p.Children,i);break end end end
  if v then table.insert(v.Children,o)end
 end
 o.Props[k]=v
end
local function inst(c)
 return setmetatable({Children={},Attrs={},Props={Name=c,ClassName=c,Visible=true,Active=true,Selectable=true,Interactable=true,
  ZIndex=1,Size=rb.UDim2.fromOffset(100,100),Position=rb.UDim2.new(),AnchorPoint=rb.Vector2.zero}},mt)
end
local gui={PreferredTextSize="Normal",PreferredTransparency=1,ReducedMotionEnabled=true}
local game={GetService=function(_,name)assert(name=="GuiService","unexpected service "..name);return gui end}
local parent={OverhaulUIIconArt="OverhaulUIIconArt",OverhaulUITheme="OverhaulUITheme",OverhaulLiftLoadingRules="OverhaulLiftLoadingRules"}
local cache={OverhaulLiftLoadingRules=R,OverhaulUIIconArt={Draw=function()error("No external or action icon should be painted")end}}
local function load(key)
 if cache[key]~=nil then return cache[key]end
 local path="src/overhaul_ui/"..key..".luau"
 if not fs.isFile(path) and key=="OverhaulUITheme" then
  path="../ocean_nonmodel_combined_candidate/src/overhaul_ui/OverhaulUITheme.luau"
 end
 local chunk=assert(loadstring(fs.readFile(path)))
 local env:{[string]:any}={script={Parent=parent},require=load,game=game,Instance={new=inst},Enum=rb.Enum,UDim=rb.UDim,UDim2=rb.UDim2,
  Vector2=rb.Vector2,Vector3=rb.Vector3,Color3=rb.Color3,ColorSequence=rb.ColorSequence,TweenInfo=rb.TweenInfo}
 local dynamicEnvironment:any=setmetatable(env,{__index=getfenv()});setfenv(chunk,dynamicEnvironment);local result=chunk();cache[key]=result;return result
end
local V=load("OverhaulLiftLoadingView")
local screen=inst("ScreenGui")
local safe={X=20,Y=18,W=780,H=342}
local v=V.new(screen,{SafeRect=safe,Blocked={},TextExtra=0})
eq(v.Object.Visible,false);ck(v.LayoutReady);eq(#screen.Children,1);eq(v.Object.Active,false);eq(v.Object.Selectable,false);eq(v.Object.Interactable,false)
for _,o in ipairs(v.Object:GetDescendants())do
 if o:IsA("GuiObject")then eq(o.Active,false);eq(o.Selectable,false);eq(o.Interactable,false)end
 ck(not o:IsA("TextButton"),"presentation cannot claim player input")
end
local callback=v.SetLiftLoadingVisible
ck(callback(false,41,"F02"));eq(v.Object.Visible,false);eq(v.Floor.Text,"")
ck(callback(true,41,"F02"));eq(v.Object.Visible,true);eq(v.Floor.Text,"2")
eq(v.Title.Text,"Loading floor");eq(v.Subtitle.Text,"Preparing exhibits")
local before=writes;for i=1,1000 do ck(callback(true,41,"F02"))end;eq(writes,before,"duplicate actual readiness callbacks have zero GUI writes")
ck(not callback(false,40,"F01"));eq(v.Object.Visible,true);eq(v.Floor.Text,"2")
ck(not callback(true,41,"F03"));eq(v.Object.Visible,true)
ck(v:layout(safe,{},0));eq(writes,before,"unchanged actual layout produces zero writes")
local blocked={{X=20,Y=18,W=780,H=342}};ck(not v:layout(safe,blocked,0));eq(v.Object.Visible,false);eq(v.State.Visible,true)
ck(v:layout(safe,{},12));eq(v.Object.Visible,true);eq(v.Subtitle.Visible,false);eq(v.Title.TextSize,28);eq(v.Floor.Text,"2")
ck(callback(false,41,"F02"));eq(v.Object.Visible,false);ck(callback(true,41,"F02"));eq(v.Object.Visible,true)
ck(callback(false,41,"F02"));eq(v.Object.Visible,false);ck(v.RetireLiftLoading(41));ck(not callback(true,41,"F02"));eq(v.Object.Visible,false)
ck(callback(false,42,"F04"));eq(v.Object.Visible,false);ck(v.RetireLiftLoading(42));ck(not callback(true,42,"F04"))
ck(callback(true,43,"F01"));eq(v.Object.Visible,true);eq(v.Floor.Text,"1");ck(callback(true,44,"F05"));eq(v.Object.Visible,true);eq(v.Floor.Text,"5")
v:Destroy();eq(#screen.Children,0);ck(not callback(true,45,"F02"));ck(not v.RetireLiftLoading(44));v:Destroy()
local d=V.new(screen,{TextExtra=4});eq(d.Object.Visible,false);ck(d.LayoutReady)
ck(d.SetLiftLoadingVisible(true,1,"F03"));eq(d.Floor.Text,"3");eq(d.Object.Visible,true);eq(d.Subtitle.Visible,false);ck(d:layout(safe,{},4));eq(d.Subtitle.Visible,true)
d:Destroy();eq(#screen.Children,0)
print("PASS owner lift local loading presentation",n,"assertions; 1000 repeated callbacks zero GUI writes")
