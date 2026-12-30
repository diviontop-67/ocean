-- Headless source-shaped Gui test only. No native Studio/drawing claim.
local rb=require('@lune/roblox');local fs=require('@lune/fs');local Rules=require('../src/overhaul_ui/OverhaulAquariumSpecimenStatusRules')
local writes=0;local creates=0;local destroys=0;local objects={}
local function make(class)
 creates+=1;local props={ClassName=class};local proxy={}
 function props:IsA(c)return self.ClassName==c end
 function props:Destroy()destroys+=1;self.Parent=nil;self.Destroyed=true end
 setmetatable(proxy,{__index=props,__newindex=function(_,k,v)writes+=1;props[k]=v end});objects[proxy]=true;return proxy
end
local f=assert(loadstring(fs.readFile('src/overhaul_ui/OverhaulAquariumSpecimenStatusView.luau')))
local env:{[string]:any}={script={Parent={OverhaulAquariumSpecimenStatusRules='Rules'}},require=function()return Rules end,Instance={new=make},Color3=rb.Color3,UDim=rb.UDim,UDim2=rb.UDim2,Vector3=rb.Vector3,Enum=rb.Enum,typeof=function(v)return if objects[v]then'Instance'else typeof(v)end};local dynamicEnvironment:any=setmetatable(env,{__index=getfenv()});setfenv(f,dynamicEnvironment);local View=f()
local n=0;local function ck(v)n+=1;assert(v,'view check '..n)end
local c={PlotId='P1',PlotGeneration=1,PresentationRevision=2,FloorId='F01'};local names={GUPPY='Guppy'};local root=make('Folder');local rows,adorn={},{}
for i=1,12 do local a=table.clone(c);a.VisualKey='v'..i;a.SpeciesId='GUPPY';a.Visible=true;a.Featured=true;rows[i]=a;local p=make('BasePart');p.Parent=root;adorn[a.VisualKey]=p end
local inactive=View.new(root);ck(inactive:setContext(c,1));local ok,count=inactive:update(c,rows,names,adorn,true,nil,1);ck(not ok and #inactive.Slots==0);inactive:destroy()
local v=View.new(root,{Enabled=true,Mobile=true});ck(v:setContext(c,3));ok,count=v:update(c,rows,names,adorn,true,nil,3);ck(ok and count==6 and #v.Slots==6)
for _,s in ipairs(v.Slots)do ck(s.Gui.Enabled and s.Gui.AlwaysOnTop==false and s.Gui.MaxDistance==24 and s.Track.Visible==false and s.Fill.Size==rb.UDim2.fromScale(0,1))end
local w,k=writes,creates;for i=1,1000 do ck(v:update(c,rows,names,adorn,true,nil,3))end;ck(writes==w and creates==k)
local old=table.clone(c);old.PlotGeneration=0;ck(not v:setContext(old,2));ck(not v:update(old,rows,names,adorn,true,nil,2));ck(v.Slots[1].Gui.Enabled)
ck(v:update(c,rows,names,adorn,false,nil,3)==false);for _,s in ipairs(v.Slots)do ck(s.Gui.Enabled==false and s.Gui.Adornee==nil)end
ck(v:update(c,rows,names,adorn,true,nil,3));ck(creates==k)
local new=table.clone(c);new.FloorId='F02';new.PresentationRevision=3;ck(v:setContext(new,4));ck(not v:update(c,rows,names,adorn,true,nil,3));for _,s in ipairs(v.Slots)do ck(s.Gui.Enabled==false)end
ck(v:update(new,rows,names,adorn,true,nil,4));ck(v.Slots[1].Gui.Enabled==false)
ck(v:setContext(c,5));ck(v:update(c,rows,names,adorn,true,nil,5));ck(creates==k)
local bad=table.clone(adorn);bad.v1=nil;ck(v:update(c,rows,names,bad,true,nil,5));ck(v.Slots[6].Gui.Enabled==false)
v:destroy();ck(#v.Slots==0 and destroys>=6);ck(not v:update(c,rows,names,adorn,true,nil,5));v:destroy()
local ftr=View.new(root,{Enabled=true,Mobile=true,CareHealthEnabled=true});ck(ftr:setContext(c,1));local a=table.clone(c);a.VisualKey='v1';a.SpeciesId='GUPPY';a.Authority='AquariumCareHealthV1';a.CurrentHealth=12;a.MaxHealth=60
ck(ftr:update(c,{rows[1]},names,adorn,true,{v1=a},1));local s=ftr.Slots[1];ck(s.Track.Visible and s.Percent.Text=='20%' and s.Fill.Size==rb.UDim2.fromScale(.2,1));ck(ftr:update(c,{rows[1]},names,adorn,true,nil,1));ck(not s.Track.Visible and s.Percent.Text=='');ftr:destroy()
print('Aquarium specimen status source view PASS',n)
