--!nonstrict
-- Actual standalone Garage loadout view and original Theme/Art. Explicit
-- native-shaped GUI signals for sources, not a Studio runtime claim.
local fs=require('@lune/fs');local serde=require('@lune/serde');local rb=require('@lune/roblox')
local Vector2,Vector3,UDim,UDim2,Color3,ColorSequence,CFrame=rb.Vector2,rb.Vector3,rb.UDim,rb.UDim2,rb.Color3,rb.ColorSequence,rb.CFrame
local NumberSequence,NumberSequenceKeypoint=rb.NumberSequence,rb.NumberSequenceKeypoint
local Profile=require('../src/aquarium/AquariumProfile');local Gear=require('../src/aquarium/GearCatalog');local Rules=require('../src/aquarium/AquariumRules')
local function signal()local s={Functions={}};function s:Connect(fn)table.insert(self.Functions,fn);return {Disconnect=function()for i,c in ipairs(self.Functions)do if c==fn then table.remove(self.Functions,i);break end end end}end;function s:Fire(...)for _,fn in ipairs(table.clone(self.Functions))do fn(...)end end;return s end
local classes={Frame={GuiObject=true},ImageLabel={GuiObject=true},TextLabel={GuiObject=true},TextButton={GuiObject=true,GuiButton=true},TextBox={GuiObject=true},ScrollingFrame={GuiObject=true},ViewportFrame={GuiObject=true},Model={PVInstance=true},Part={PVInstance=true,BasePart=true},MeshPart={PVInstance=true,BasePart=true}}
local signals={InputBegan=true,InputEnded=true,InputChanged=true,Activated=true,SelectionGained=true,SelectionLost=true,MouseEnter=true,MouseLeave=true,Changed=true}
local random=0;local fixtureSize=Vector2.new(1366,768)
local methods={};local mt={}
methods.PerfMeter=nil -- optional counters, only enabled in the render-budget regression
function methods:IsA(c)return self.ClassName==c or (classes[self.ClassName] and classes[self.ClassName][c])==true end
function methods:GetChildren()return table.clone(self._children)end
function methods:GetDescendants()local a={};local function rec(n)for _,c in ipairs(n._children)do table.insert(a,c);rec(c)end end;rec(self);if methods.PerfMeter and self.Name=="HUD"then methods.PerfMeter.HudVisits+=#a end;return a end
function methods:FindFirstChild(n,recursive)for _,x in ipairs(if recursive then self:GetDescendants() else self._children)do if x.Name==n then return x end end end
function methods:FindFirstChildOfClass(c)for _,x in ipairs(self._children)do if x.ClassName==c then return x end end end
function methods:IsDescendantOf(o)local p=self.Parent;while p do if p==o then return true end;p=p.Parent end;return false end
function methods:GetPropertyChangedSignal(k)return signal()end
function methods:GetAttribute(k)return self._attributes[k] end
function methods:SetAttribute(k,v)self._attributes[k]=v end
function methods:WaitForChild(n)return assert(self:FindFirstChild(n),n)end
function methods:Destroy()for _,x in ipairs(table.clone(self._children))do x:Destroy()end;self.Parent=nil end
function methods:ClearAllChildren()for _,x in ipairs(self:GetChildren())do x:Destroy()end end
function methods:Clone()local c=setmetatable({_children={},_attributes=table.clone(self._attributes),_props=table.clone(self._props),_signals={}},mt);c._props.Parent=nil;for _,d in ipairs(self._children)do d:Clone().Parent=c end;return c end
function methods:GetBoundingBox()return CFrame.new(),Vector3.new(6.5,6,12)end
function methods:GetPivot()return CFrame.new()end
function methods:PivotTo()end
mt.__index=function(self,key)
 if methods[key] then return methods[key]end
 if key=='AbsoluteSize' then return fixtureSize-Vector2.new(8,48) end
 if key=='AbsolutePosition' then return Vector2.zero end
 if signals[key] then self._signals[key]=self._signals[key] or signal();return self._signals[key]end
 return self._props[key]
end
mt.__newindex=function(self,key,value)
 if methods.PerfMeter and key=='Visible' and self._props[key]~=value then methods.PerfMeter.VisibilityChanges+=1 end
 if key=='Parent' then local old=self._props.Parent;if old then for i,x in ipairs(old._children)do if x==self then table.remove(old._children,i);break end end end;if value then table.insert(value._children,self)end end
 self._props[key]=value
end
local function instance(c)
 local d={ClassName=c,Name=c,Visible=true,Enabled=true,Size=UDim2.fromOffset(100,100),Position=UDim2.new(),AnchorPoint=Vector2.zero,Rotation=0,BackgroundColor3=Color3.fromRGB(255,255,255),BackgroundTransparency=0,ZIndex=1,LayoutOrder=0,CanvasPosition=Vector2.zero}
 return setmetatable({_children={},_attributes={},_props=d,_signals={}},mt)
end
local Instance={new=instance};local Enum=rb.Enum
local page=instance('PlayerGui');local player=instance('Player');player.UserId=7;page.Parent=player
local supportInput={LastInputTypeChanged=signal(),InputEnded=signal(),InputChanged=signal(),InputBegan=signal(),WindowFocusReleased=signal()}
local mode='Keyboard';function supportInput:GetFocusedTextBox()return nil end;function supportInput:GetLastInputType()return if mode=='Touch' then Enum.UserInputType.Touch elseif mode=='Gamepad' then Enum.UserInputType.Gamepad1 else Enum.UserInputType.Keyboard end
local gui={SelectedObject=nil};function gui:GetGuiInset()return Vector2.new(4,36),Vector2.new(4,12)end
local time=1000;local world={CurrentCamera={ViewportSize=fixtureSize}};function world:GetServerTimeNow()return time end
local function serviceNode(name)local a={};function a:WaitForChild(k)if k=='CreatureCatalog' then return k end;return serviceNode(k)end;return a end
local services={ReplicatedStorage=serviceNode('ReplicatedStorage'),Players={LocalPlayer=player},UserInputService=supportInput,RunService={RenderStepped=signal()},GuiService=gui,HttpService={GenerateGUID=function()random+=1;return 'fixture-'..random end},TweenService={Create=function()return {Play=function()end}end}}
local game={};function game:GetService(k)return assert(services[k],k)end
local mods={};local parent={OverhaulUITheme='OverhaulUITheme',OverhaulUIIconArt='OverhaulUIIconArt'}
local function localRequire(key)
 if mods[key]then return mods[key]end
 local chunk=assert(loadstring(fs.readFile('src/overhaul_ui/'..key..'.luau'),key))
 local env:any={game=game,workspace=world,script={Parent=parent},require=localRequire,Instance=Instance,Enum=Enum,Vector2=Vector2,Vector3=Vector3,UDim=UDim,UDim2=UDim2,Color3=Color3,ColorSequence=ColorSequence,NumberSequence=NumberSequence,NumberSequenceKeypoint=NumberSequenceKeypoint,CFrame=CFrame,TweenInfo=rb.TweenInfo or {new=function(...)return {...}end}}
 setmetatable(env,{__index=getfenv()});setfenv(chunk,env);local mod=chunk();mods[key]=mod;return mod
end
local T=localRequire('OverhaulUITheme');local G=localRequire('OverhaulUIGarageViews')
local n=0;local function check(v,msg)n+=1;assert(v,msg or 'check '..n)end
local function eq(a,b,msg)check(a==b,(msg or '')..' got '..tostring(a)..' expected '..tostring(b))end
local function convert(v)
 local ty=typeof(v);if ty=='UDim2' then return {v.X.Scale,v.X.Offset,v.Y.Scale,v.Y.Offset} elseif ty=='UDim' then return {v.Scale,v.Offset} elseif ty=='Vector2' then return {v.X,v.Y} elseif ty=='Color3' then return {v.R,v.G,v.B} elseif ty=='ColorSequence' then local arr={};for _,k in ipairs(v.Keypoints)do table.insert(arr,{k.Time,k.Value.R,k.Value.G,k.Value.B})end;return arr elseif ty=='NumberSequence' then local arr={};for _,k in ipairs(v.Keypoints)do table.insert(arr,{k.Time,k.Value,k.Envelope})end;return arr elseif ty=='EnumItem' then return tostring(v):match('([^%.]+)$') elseif type(v)=='string' or type(v)=='number' or type(v)=='boolean' then return v end;return nil
end
local keys={'ClassName','Name','Visible','Enabled','Size','Position','AnchorPoint','Rotation','BackgroundColor3','BackgroundTransparency','ZIndex','LayoutOrder','CornerRadius','Thickness','Color','Transparency','Text','Font','TextSize','TextColor3','TextStrokeColor3','TextStrokeTransparency','TextWrapped','TextScaled','MinTextSize','MaxTextSize','Image','ScaleType','AspectRatio','AspectType','DominantAxis','TextTruncate','TextXAlignment','TextYAlignment','Padding','PaddingLeft','PaddingRight','PaddingTop','PaddingBottom','CanvasPosition','ClipsDescendants','Selectable','Active','Scale'}
local function serialize(o)
 local props={};for _,k in ipairs(keys)do local value=convert(o[k]);if value~=nil then props[k]=value end end;if o:GetAttribute('MobileFraming')==true then props.MobileFraming=true end
 local children={};for _,c in ipairs(o:GetChildren())do table.insert(children,serialize(c))end;props.Children=children;return props
end
local p=Profile.New(7,1735689600,{Version=1,Status='Complete'});check(Profile.Validate(p,7))
local gear=Gear.View(p);local frame='GUPPY-01';local v=G.Project(gear,frame)
eq(v.EnergyUsed,4);eq(v.EnergyCapacity,4);eq(v.EnergyValid,true);eq(v.Slots[1].Name,'Bubble Repeater');eq(v.Slots[1].Icon,'BubbleRepeater');eq(v.Slots[1].Level,1);eq(v.Slots[1].EnergyCost,2);eq(v.Slots[2].State,'Equipped');check(v.Slots[1].ItemId~=v.Slots[2].ItemId)
check(G.Project(gear,'NOT-A-FRAME')==nil);check(G.Project({},frame)==nil);local out={}
for _,w in ipairs({178,198,240,284,340,360,460,620})do
 for _,m in ipairs({'Select','Summary','Compact'})do
  for _,selected in ipairs({1,2})do
   local root=instance('ScreenGui');local pane=T.make('Frame',root,{Name='GarageFixture',BackgroundColor3=T.Colors.PanelBottom,Size=UDim2.fromOffset(w+2,300)});pane:SetAttribute('ContentWidth',w)
   local selectedBy={};local r=G.BuildLoadout(pane,T,gear,frame,{Mode=m,SelectedSlot=selected,OnSelect=function(i)table.insert(selectedBy,i)end})
   check(r);eq(r.View.Slots[1].Name,'Bubble Repeater');eq(r.Mode,if m=='Select'then 'Summary'else m);eq(r.Energy.Fill.Size.X.Scale,1);local title=r.Object:FindFirstChild("EnergyTitle");local val=r.Object:FindFirstChild("EnergyValue");eq(title.Text,"GEAR ENERGY");eq(val.Text,"4 / 4");check(title.Position.X.Offset+title.Size.X.Offset<val.Position.X.Offset);check(val.Position.X.Offset+val.Size.X.Offset<=w-2)
   local right=0;for i,s in ipairs(r.SlotCards)do local b=s.Object;check(b.Size.X.Offset>=44 and b.Size.Y.Offset>=44);check(b.Position.X.Offset>=0 and b.Position.X.Offset+b.Size.X.Offset<=w);check(b.Position.Y.Offset+b.Size.Y.Offset<r.Object.Size.Y.Offset)
    local ic=s.Icon;local detail=s.Text;check(ic.Position.X.Offset+ic.Size.X.Offset<detail.Position.X.Offset);check(detail.Position.X.Offset+detail.Size.X.Offset<=b.Size.X.Offset)
    eq(s.Row.State,'Equipped');eq(b:GetAttribute('TT_GarageSlotSelected'),false)
    check(detail.Text:find('Bubble Repeater',1,true)~=nil and detail.Text:find('2E',1,true)~=nil);eq(ic:GetAttribute('TT_IconArtKey'),'BubbleRepeater')
    eq(b.ClassName,'Frame');eq(b.Active,false);eq(b.Interactable,false)
    if i==2 and r.Columns==1 then check(b.Position.Y.Offset>right)end;right=b.Position.Y.Offset+b.Size.Y.Offset
   end
   eq(#selectedBy,0);eq(#r.SlotButtons,0)
   if w==240 and selected==1 then out[m]={Size={w+24,300},Tree=serialize(root)}end
   root:Destroy()
  end
 end
end
-- The actual Theme scroll lane consumes left/right padding before the
-- card's Size.X Offset; verify numeric, bar and slot geometry with native-
-- shaped UIPadding/UILayout rather than only the plain Frame fixture.
for _,w in ipairs({178,198,240,264,284,360,460,620})do
 for _,modeId in ipairs({'Select','Summary','Compact'})do
  local root=instance('ScreenGui');local pane=T.scroller(root,'FrameDetails',{X=0,Y=0,W=w,H=274})
  local pad=pane:FindFirstChildOfClass('UIPadding');local presses=0
  local card=G.BuildLoadout(pane,T,gear,frame,{Mode=modeId,SelectedSlot=1,OnSelect=function()presses+=1 end});check(card)
  local contentW=w-pad.PaddingLeft.Offset-pad.PaddingRight.Offset;local cardW=contentW+card.Object.Size.X.Offset
  eq(card.Object.Size.X.Scale,1);eq(cardW,w-13)
  local title=card.Object:FindFirstChild('EnergyTitle');local value=card.Object:FindFirstChild('EnergyValue');eq(value.Text,'4 / 4')
  eq(value.Position.X.Offset+value.Size.X.Offset,cardW-12,'capacity stays in its proper right inset')
  eq(card.Energy.Object.Position.X.Offset+card.Energy.Object.Size.X.Offset,cardW-12,'bar stays inside content')
  check(title.Position.X.Offset+title.Size.X.Offset<value.Position.X.Offset)
  for _,slot in ipairs(card.SlotCards)do local r=slot.Object;check(r.Position.X.Offset+r.Size.X.Offset<=cardW-8,'slot contained in exact padded card lane');eq(r.ClassName,'Frame');eq(r.Interactable,false) end
  eq(presses,0)
  if w==264 and modeId=='Select'then out.PaddedSelect={Size={w+24,310},Tree=serialize(root)}end
  root:Destroy()
 end
end
local root=instance('ScreenGui');local pane=T.scroller(root,'ScaledPadding',{X=0,Y=0,W=300,H=274});local pad=pane:FindFirstChildOfClass('UIPadding');pad.PaddingLeft=UDim.new(.025,3);pad.PaddingRight=UDim.new(.05,6)
local card=G.BuildLoadout(pane,T,gear,frame,{Mode='Summary'});check(card);local actualW=math.floor(300-10.5-21-2)
local value=card.Object:FindFirstChild('EnergyValue');eq(value.Position.X.Offset+value.Size.X.Offset,actualW-12);check(card.SlotCards[1].Object.Position.X.Offset+card.SlotCards[1].Object.Size.X.Offset<=actualW-8);root:Destroy()
local unusable=instance('ScreenGui');local narrow=T.scroller(unusable,'TooNarrow',{X=0,Y=0,W=140,H=274});eq(G.BuildLoadout(narrow,T,gear,frame,{Mode='Select'}),nil);unusable:Destroy()
local missing=table.clone(gear);missing.Inventory={};eq(G.Project(missing,frame).Slots[1].State,'Unavailable');eq(G.Project(missing,frame).Slots[2].State,'Unavailable')
local bad=table.clone(gear);bad.Loadouts=table.clone(gear.Loadouts);bad.Loadouts[frame]=table.clone(gear.Loadouts[frame]);bad.Loadouts[frame].EnergyUsed=0/0;eq(G.Project(bad,frame).EnergyUsed,nil)
local invalid=table.clone(gear);invalid.Loadouts=table.clone(gear.Loadouts);invalid.Loadouts[frame]=table.clone(gear.Loadouts[frame]);invalid.Loadouts[frame].EnergyUsed=9;invalid.Loadouts[frame].Valid=false;eq(G.Project(invalid,frame).EnergyValid,false)
local badAssignment=table.clone(gear);badAssignment.Inventory=table.clone(gear.Inventory);local id=gear.Loadouts[frame].Slot1;badAssignment.Inventory[id]=table.clone(gear.Inventory[id]);badAssignment.Inventory[id].EquippedSlot=2;eq(G.Project(badAssignment,frame).Slots[1].State,'Unavailable')
local fixed={{'MANTA-02','BubbleRepeater','SonicDisruptor'},{'TORTOISE-03','SonicDisruptor','TetherHarpoon'},{'KRAKEN-04','TetherHarpoon','ArcLance'}}
for _,spec in ipairs(fixed)do
 local view=G.Project(gear,spec[1]);check(view and not view.Owned and not view.EnergyUsed)
 for i=1,2 do local v=view.Slots[i];eq(v.State,'Included');eq(v.WeaponId,spec[i+1]);eq(v.ItemId,nil);eq(v.Level,nil);eq(v.Upgradeable,false)end
 local parent=instance('ScreenGui');local pane=T.scroller(parent,'FixedFramePreview',{X=0,Y=0,W=220,H=274});local card=G.BuildLoadout(pane,T,gear,spec[1],{Mode='Select',OnSelect=function()error('fixed frame offered selection')end});check(card and card.Mode=='Summary');for _,slot in ipairs(card.SlotCards)do check(slot.Text.Text:find('INCLUDED',1,true)~=nil and slot.Object.Interactable==false)end;parent:Destroy()
end
local stale=table.clone(gear);stale.FixedLoadout=nil;eq(G.Project(stale,frame),nil)
local dup=table.clone(gear);dup.Loadouts=table.clone(gear.Loadouts);dup.Loadouts[frame]=table.clone(gear.Loadouts[frame]);dup.Loadouts[frame].Slot2=dup.Loadouts[frame].Slot1;eq(G.Project(dup,frame).Slots[1].State,'Unavailable');eq(G.Project(dup,frame).Slots[2].State,'Unavailable')
local process=require('@lune/process');if process.env.TT_GARAGE_LOADOUT_EXPORT then fs.writeFile(process.env.TT_GARAGE_LOADOUT_EXPORT,serde.encode('json',out))end
print('Actual Garage loadout source view: '..n..' checks passed')
