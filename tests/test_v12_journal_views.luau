--!nonstrict
-- Actual standalone source GUI widgets + real canonical rules/Research
-- producer. The explicit service double is identical in shape to the repo
-- source renderer; no native Roblox Studio/real input-device claim.
-- Executable headless UI fixture: runs the production screen controller, theme,
-- reducer and view modules against a small Roblox GUI/service double. Exports
-- actual instantiated widget tree/styles. Not a Roblox Studio renderer.
local fs=require('@lune/fs');local serde=require('@lune/serde');local rb=require('@lune/roblox')
local NativeRequire=require
local CreatureCatalog=require('../src/subcapture/CreatureCatalog')
local WorldConfig=require('../src/overhaul_world/WorldConfig');local MapRules=require('../src/overhaul_ui/OverhaulUIMapRules')
local Layout=require('../src/overhaul_ui/OverhaulUILayout');local Model=require('../src/overhaul_ui/OverhaulUIModel')
local Catalog=require('../src/aquarium/AquariumCatalog');local Profile=require('../src/aquarium/AquariumProfile');local Rules=require('../src/aquarium/AquariumRules')
local Vector2,Vector3,UDim,UDim2,Color3,ColorSequence,CFrame=rb.Vector2,rb.Vector3,rb.UDim,rb.UDim2,rb.Color3,rb.ColorSequence,rb.CFrame
local NumberSequence,NumberSequenceKeypoint=rb.NumberSequence,rb.NumberSequenceKeypoint
local cf=assert(loadstring(fs.readFile("src/submarine/SubmarineConfig.luau")));local configEnv:any=setmetatable({Vector3=Vector3},{__index=getfenv()});setfenv(cf,configEnv);local Config=cf()
local navCode=assert(loadstring(fs.readFile("src/submarine/SubmarineMapNavigation.luau")))
local navEnv:any=setmetatable({Vector3=Vector3,require=function(path)if path=='./SubmarineConfig' then return Config elseif path=='../overhaul_world/WorldConfig' then return WorldConfig elseif path=='../overhaul_ui/OverhaulUIMapRules' then return MapRules else return NativeRequire(path)end end},{__index=getfenv()});setfenv(navCode,navEnv);local Navigation=navCode()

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
local mods={OverhaulUILayout=Layout,OverhaulUIModel=Model,CreatureCatalog=CreatureCatalog,WorldConfig=WorldConfig,OverhaulUIJournalRules=require('../src/overhaul_ui/OverhaulUIJournalRules')}
local parent={};for _,key in ipairs({'OverhaulUILayout','OverhaulUIModel','OverhaulUITheme','OverhaulUIIconArt','OverhaulUIViews','OverhaulUICollectionViews','OverhaulUIMapRules','OverhaulUIMapView','OverhaulUIMiniMapRules','OverhaulUIMiniMapView','OverhaulUIHudComponents','OverhaulUIHudIconArt','OverhaulDockReceiptRules','OverhaulDockReceiptView','OverhaulUIJournalRules','OverhaulUIJournalViews','OverhaulUIController'})do parent[key]=key end
local function localRequire(key)
 if mods[key] then return mods[key]end
 local code=fs.readFile('src/overhaul_ui/'..key..'.luau');local chunk=assert(loadstring(code,key));local env:any={game=game,workspace=world,script={Parent=parent},require=localRequire,Instance=Instance,Enum=Enum,Vector2=Vector2,Vector3=Vector3,UDim=UDim,UDim2=UDim2,Color3=Color3,ColorSequence=ColorSequence,NumberSequence=NumberSequence,NumberSequenceKeypoint=NumberSequenceKeypoint,CFrame=CFrame,TweenInfo=rb.TweenInfo or {new=function(...)return {...}end}}
 setmetatable(env,{__index=getfenv()});setfenv(chunk,env);local result=chunk();mods[key]=result;return result
end
local Theme=localRequire('OverhaulUITheme');local Journal=localRequire('OverhaulUIJournalViews');local JR=require('../src/overhaul_ui/OverhaulUIJournalRules')
local function convert(v)
 local ty=typeof(v);if ty=='UDim2' then return {v.X.Scale,v.X.Offset,v.Y.Scale,v.Y.Offset} elseif ty=='UDim' then return {v.Scale,v.Offset} elseif ty=='Vector2' then return {v.X,v.Y} elseif ty=='Color3' then return {v.R,v.G,v.B} elseif ty=='ColorSequence' then local arr={};for _,k in ipairs(v.Keypoints)do table.insert(arr,{k.Time,k.Value.R,k.Value.G,k.Value.B})end;return arr elseif ty=='NumberSequence' then local arr={};for _,k in ipairs(v.Keypoints)do table.insert(arr,{k.Time,k.Value,k.Envelope})end;return arr elseif ty=='EnumItem' then return tostring(v):match('([^%.]+)$') elseif type(v)=='string' or type(v)=='number' or type(v)=='boolean' then return v end;return nil
end
local keys={'ClassName','Name','Visible','Enabled','Size','Position','AnchorPoint','Rotation','BackgroundColor3','BackgroundTransparency','ZIndex','LayoutOrder','CornerRadius','Thickness','Color','Transparency','Text','Font','TextSize','TextColor3','TextStrokeColor3','TextStrokeTransparency','TextWrapped','TextScaled','MinTextSize','MaxTextSize','Image','ScaleType','AspectRatio','AspectType','DominantAxis','TextTruncate','TextXAlignment','TextYAlignment','Padding','PaddingLeft','PaddingRight','PaddingTop','PaddingBottom','CanvasPosition','ClipsDescendants','Selectable','Active','Scale'}
local function serialize(o)
 local props={};for _,k in ipairs(keys)do local value=convert(o[k]);if value~=nil then props[k]=value end end;if o:GetAttribute('MobileFraming')==true then props.MobileFraming=true end
 local children={};for _,c in ipairs(o:GetChildren())do table.insert(children,serialize(c))end;props.Children=children;return props
end
local Research=require('../src/aquarium/ResearchProgressionService')
local Event=require('../src/aquarium/EnvironmentalEventService')
local checks=0
local function ck(x,msg)checks+=1;assert(x,msg or 'check '..checks)end
local function eq(a,b,msg)ck(a==b,(msg or '')..' expected '..tostring(b)..' got '..tostring(a))end
local function lookup(parent,name)return assert(parent:FindFirstChild(name,true),name)end
local function click(button)ck(button.Selectable and button.Size.Y.Offset>=44,'actual actionable 44px target '..button.Name);button.Activated:Fire()end
local function buttonInFirstViewport(body,b)
 local top=b;while top.Parent~=body do top=top.Parent;ck(top~=nil)end
 local before=4
 local rows={};for _,x in ipairs(body:GetChildren())do if x:IsA('GuiObject')then rows[#rows+1]=x end end
 table.sort(rows,function(a,c)return a.LayoutOrder<c.LayoutOrder end)
 for _,r in ipairs(rows)do if r==top then break end;before+=r.Size.Y.Offset+8 end
 local y=0;local node=b
 while node~=top do
  local parent=node.Parent;local ph=if parent.Size.Y.Scale==1 then top.Size.Y.Offset+parent.Size.Y.Offset else parent.Size.Y.Offset
  y+=node.Position.Y.Scale*ph+node.Position.Y.Offset;node=parent
 end
 return before+y>=0 and before+y+b.Size.Y.Offset<=body.Size.Y.Offset
end
local function point(p)return Vector3.new(p.X,p.Y,p.Z)end
local out={}
for _,device in ipairs({{1366,768,'Keyboard'},{844,390,'Touch'},{720,320,'Touch'},{640,360,'Touch'},{1280,720,'Gamepad'}})do
 fixtureSize=Vector2.new(device[1],device[2]);world.CurrentCamera.ViewportSize=fixtureSize;mode=device[3]
 supportInput.TouchEnabled=mode=='Touch';supportInput.KeyboardEnabled=mode=='Keyboard';supportInput.GamepadEnabled=mode=='Gamepad'
 gui.PreferredTextSize=if device[1]==720 then Enum.PreferredTextSize.Largest else Enum.PreferredTextSize.Medium
 time=1735689600
 local wid='journal-ui';local vid=wid..':7:1';local exp=vid..':trip:1'
 local p=Profile.New(7,time,{Version=1,Status='Complete'})
 local specimens={}
 for i,sp in ipairs({'PEBBLEFIN','DARTFIN','PEBBLEFIN'})do local ok,r=Rules.SecureSpecimen(p,sp,'Small','GUPPY-01',1,'Secure',time,nil,exp);ck(ok);specimens[i]=r.SpecimenId end
 ck(Rules.Unload(p,time,exp));ck(Rules.ApplyOwner(p,'Exhibit',{SpecimenId=specimens[1],TankId='TankStarterA'},time));ck(Rules.ApplyOwner(p,'Exhibit',{SpecimenId=specimens[2],TankId='TankStarterB'},time));ck(Rules.ApplyOwner(p,'SkipTutorial',{},time))
 p.ActiveFrame='MANTA-02';p.OwnedFrames[p.ActiveFrame]={Rank=1,Level=1,XP=0,LifetimeXP=0,Modules={},OwnedModules={}};assert(require('../src/aquarium/GearCatalog').GrantFrame(p,p.ActiveFrame));p.Tier=3;p.ResearchStars=14;ck(Profile.Validate(p,7))
 local actor={OwnerUserId=7,WorldSessionId=wid,VehicleId=vid,Generation=1,DockId='Plot01',FrameId=p.ActiveFrame,Phase='Flight',ExpeditionId=vid..':trip:2',Position=point(WorldConfig.SaltSurveyPoint),Velocity=Vector3.zero,WaterType='Saltwater',RegionId='SaltglassReach',Hull=90,DockBusy=false,Revision=1,DockPosition=Vector3.new(200,-10,-181)}
 actor.Position-=Vector3.new(30,0,0)
 local function owner()
  local v=Rules.View(p,math.floor(time));v.Generation=1;v.PlotId='Plot01';return v
 end
 local A={};function A:GetAdmission()return {UserId=7,PlotId='Plot01',Generation=1}end
 function A:GetResearchState()local r=Rules.ResearchView(p,math.floor(time));r.Generation=1;r.PlotId='Plot01';return r end
 function A:AwardMilestone(_,_,receipt,kind,value)local ok,r=Rules.Milestone(p,kind,value,math.floor(time));if ok then p.Revision+=1 end;return ok,r end
 local vehicle={};function vehicle:GetState()return actor end;function vehicle:GetPlotGeneration()return 1 end
 function vehicle:IsActive()return actor.Phase=='Flight'or actor.Phase=='Capture'end
 local queued={};local instant=false
 local research=Research.new({Aquarium=A,Vehicle=vehicle,World=WorldConfig,WorldId=wid,Now=function()return time end,Spawn=function(f)if instant then f()else queued[#queued+1]=f end end})
 local model=Model.new(7);model:setSession(wid);ck(model:vehicle(actor));ck(model:profile(owner()))
 local function sampleResearch()
  research:Step({7});local raw=research:Snapshot(7);local doc=JR.acceptResearch(raw,model,WorldConfig,time,model.Research)
  ck(doc,'real scoped production research snapshot');model.Research=doc
 end
 sampleResearch()
 local screen=instance('ScreenGui');screen.Name='JournalViewFixture';screen.ScreenInsets=Enum.ScreenInsets.CoreUISafeInsets
 local panel=Theme.panel(screen,'JournalModal','solid')
 local s={LastSurvey=nil :: {Id:string,Generation:number,Owner:number,Plot:string,Session:string}?,Model=model,Input=mode,Actions={},Catalog=Catalog,Settings={ReducedMotion=true},Player=player}
 local body=nil;local currentKind=nil;local claimCount,guideCount,mapCount,notifyCount,closeCount=0,0,0,0,0;local denyGuide=true
 function s:now()return time end
 function s:uiCue()end
 function s:_mapReady()return true end
 function s:notify()notifyCount+=1 end
 function s:refreshModal()
  if body then body:Destroy();body=nil end
  if not currentKind then return end
  local geometry=Layout.modal(fixtureSize.X-8,fixtureSize.Y-48,{},currentKind,{Touch=mode=='Touch'})
  Theme.place(panel,geometry.Panel);body=Theme.scroller(panel,'Content',geometry.Body);ck(Journal.render(self,body,currentKind))
  for _,d in ipairs(body:GetDescendants())do if d:IsA('GuiObject')then d.ZIndex+=12 end end
 end
 function s:open(kind)
  if kind=='Map'then mapCount+=1;return true end
  if kind==nil then closeCount+=1;model.Panel=nil;currentKind=nil;self:refreshModal();return true end
  if (kind=='Quests'or kind=='Research'or kind=='Events')and not JR.canOpen(model)then return false end
  model.Panel=kind;currentKind=kind;self:refreshModal();return true
 end
 function s:owner(action,payload)
  claimCount+=1
  local ok,r=Rules.ApplyOwner(p,action,payload,math.floor(time));ck(ok,tostring(r));p.Revision+=1;ck(model:profile(owner()));self:refreshModal();return true
 end
 s.Actions.owner=function()end
 s.Actions.guideSite=function(id)
  eq(id,'SaltwaterSurvey','selected real identifier, not client position');guideCount+=1
  return not denyGuide
 end
 s.Actions.setWaypoint=function()error('journal must only view actual chart')end
 local function save(name)out[name..'_'..device[1]]={Size={device[1],device[2]},Tree=serialize(screen)}end
 ck(s:open('Quests'));save('journal_tasks')
 local daily=lookup(body,'Banked3');local cb=lookup(daily,'Claim');ck(cb.Selectable);if device[1]<=844 then ck(buttonInFirstViewport(body,cb),'first landscape claim fully accessible '..device[1])end;click(cb);eq(claimCount,1);eq(lookup(lookup(body,'Banked3'),'Claim').Selectable,false)
 click(lookup(lookup(body,'QuestTabs'),'Monthly'));local aq=lookup(body,'MonthlyAquarium');ck(lookup(aq,'QuestActualProgress').Text:find('OR'));save('journal_monthly')
 click(lookup(aq,'Claim'));eq(claimCount,2)
 click(lookup(lookup(body,'QuestTabs'),'Achievements'));local stock=lookup(body,'StockAquarium');ck(lookup(stock,'QuestActualProgress').Text:find('Repeatable'));save('journal_milestones')
 click(lookup(body,'JournalSection_Research'));eq(model.Panel,'Research')
 ck(lookup(lookup(body,'SaltwaterSurvey'),'SurveyStatus').Text:find('AVAILABLE'));local locked=lookup(body,'DeepGrottoSurvey');ck(lookup(locked,'SurveyDetail').Text:find('freshwater'));ck(not lookup(locked,'SurveyAction').Selectable);save('journal_survey_available')
 if device[1]<=844 then ck(buttonInFirstViewport(body,lookup(lookup(body,'SaltwaterSurvey'),'SurveyAction')),'actual first landscape survey route 44px fully visible')end
 click(lookup(lookup(body,'SaltwaterSurvey'),'SurveyAction'));eq(guideCount,1);eq(closeCount,0);eq(notifyCount,1);ck(not s.LastSurvey)
 denyGuide=false;click(lookup(lookup(body,'SaltwaterSurvey'),'SurveyAction'));eq(guideCount,2);eq(closeCount,1);eq(s.LastSurvey.Id,'SaltwaterSurvey');eq(s.LastSurvey.Generation,model.Private.Generation)
 -- Survey interaction is actual sonar/hold, not an invented UI callback.
 actor.Position=point(WorldConfig.SaltSurveyPoint);actor.Revision+=1;ck(model:vehicle(actor));time+=.5;sampleResearch();ck(s:open('Research'));local at=lookup(body,'SaltwaterSurvey');ck(lookup(at,'SurveyDetail').Text:find('Use Sonar'));save('journal_survey_scan')
 click(lookup(at,'SurveyAction'));eq(closeCount,2)
 ck(research:OnSonar(7,{SessionId=actor.ExpeditionId,Sequence=1,Count=0,HasPebblefin=false}))
 time+=.5;sampleResearch();ck(s:open('Research'));local actual=lookup(body,'SaltwaterSurvey');ck(lookup(actual,'SurveyDetail').Text:find('Hold position'));if body.Size.Y.Offset>=250 then ck(lookup(actual,'SurveyDwell'))end;save('journal_survey_hold')
 for _=1,7 do time+=.5;sampleResearch()end;s:refreshModal();ck(lookup(lookup(body,'SaltwaterSurvey'),'SurveyStatus').Text:find('SAVING'));save('journal_survey_saving')
 for _,fn in ipairs(queued)do fn()end;queued={};instant=true;time+=.5;sampleResearch();ck(model:profile(owner()));s:refreshModal();ck(lookup(lookup(body,'SaltwaterSurvey'),'SurveyStatus').Text:find('RECORDED'));save('journal_survey_recorded')
 local b0=Journal.fingerprint(s,'Research');time+=.1;sampleResearch();eq(Journal.fingerprint(s,'Research'),b0)
 -- Actual scheduler creates public event report, not a fake personal award.
 local ev=Event.new({World=WorldConfig,WorldId=wid,Now=function()return time end,Seed=41,GetActors=function()return {actor}end})
 time+=45;ev:Step();local raw=ev:Snapshot();eq(raw.Phase,'Warning');local eventDoc=assert(JR.acceptEvent(raw,wid,WorldConfig,time,nil));model.WorldEvent=eventDoc
 click(lookup(body,'JournalSection_Events'));eq(model.Panel,'Events');local clock=lookup(body,'LiveEventClock');local text0=clock.Text;save('journal_event_warning');if device[1]<=844 then ck(buttonInFirstViewport(body,lookup(body,'EventChart')),'actual first landscape event route 44px fully visible '..device[1])end
 local oldTree=body;time+=1.2;ck(Journal.updateClock(s,body));ck(clock.Text~=text0);eq(body,oldTree);ck(not Journal.updateClock(s,body));click(lookup(body,'EventChart'));eq(mapCount,1)
 local key0=Journal.fingerprint(s,'Events');time=raw.StartsAt+.1;ev:Step();model.WorldEvent=assert(JR.acceptEvent(ev:Snapshot(),wid,WorldConfig,time,eventDoc));ck(Journal.fingerprint(s,'Events')~=key0);s:refreshModal();ck(lookup(body,'LiveEventPhase').Text:find('ACTIVE'));save('journal_event_active')
 -- Durable previous first-recorded history can be shown, no current
 -- participation progress/claim. Here use actual existing domain mutation
 -- as a known previously earned profile fixture; real director->proof->
 -- Store ownership is independently tested in test_v12_journal_rules.
 ck(Rules.Milestone(p,'Event',raw.Kind,math.floor(time)));p.Revision+=1;ck(model:profile(owner()));s:refreshModal()
 local history=lookup(body,raw.Kind);eq(lookup(history,'EventRecordStatus').Text,'Recorded before');ck(not history:FindFirstChild('Claim',true));save('journal_event_history')
 time=raw.EndsAt;ck(Journal.fingerprint(s,'Events')~=key0);s:refreshModal();ck(not body:FindFirstChild('LiveEventClock',true))
 ck(s:open('DailyRewards'));save('journal_daily_visit');local reward=lookup(body,'Day '..tostring(owner().DailyRewards.NextIndex));click(lookup(reward,'Action'));eq(claimCount,3)
 ck(owner().DailyRewards.ClaimedToday)
 screen:Destroy()
end
local process=require('@lune/process')
local directory=process.env.TT_JOURNAL_VIEW_FIXTURE_DIR
if type(directory)=='string'and #directory>0 then if not fs.isDir(directory)then fs.writeDir(directory)end;fs.writeFile(directory..'/widget_fixture.json',serde.encode('json',out))end
local count=0;for _ in pairs(out)do count+=1 end
print('V12 actual standalone Journal widget checks:',checks,'source trees:',count)
