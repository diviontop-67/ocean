-- Actual canonical profile rules + headless production collection view.
-- GUI-service doubles expose real widget construction/callbacks, not Studio.
local rb=require('@lune/roblox');local fs=require('@lune/fs');local serde=require('@lune/serde');local process=require('@lune/process')
local Cat=require('../src/aquarium/AquariumCatalog');local Rules=require('../src/aquarium/AquariumRules');local Profile=require('../src/aquarium/AquariumProfile')
local Creature=require('../src/subcapture/CreatureCatalog');local UI=require('../src/overhaul_ui/OverhaulUIModel');local V=require('../src/overhaul_ui/OverhaulUICollectionViews');local ViewRules=require('../src/overhaul_ui/OverhaulUICollectionViewRules');local Layout=require('../src/overhaul_ui/OverhaulUILayout')
local n=0;local function check(x,l)n+=1;assert(x,l)end
local now=1798317600;local trip='fixture:7:2:trip:1';local nextTrip='fixture:7:2:trip:2';local p=Profile.New(7,now);p.Generation=1;p.PlotId='Plot01';p.Tutorial.Skipped=true
local function view(raw)return Rules.View(raw,now+100)end
local function catch(sp,size,count,quality,frame,hist,exp)
 if frame then p.OwnedFrames[frame]=p.OwnedFrames[frame] or Profile.Copy(p.OwnedFrames['GUPPY-01']);p.ActiveFrame=frame end
 local ok,r=Rules.SecureSpecimen(p,sp,size,p.ActiveFrame,count,quality,now+2,hist,exp);check(ok,'real secure '..tostring(r));return r.SpecimenId
end
local first=catch('PEBBLEFIN','Small',1,'Secure',nil,nil,trip);local second=catch('PEBBLEFIN','Standard',1,'Perfect',nil,nil,trip)
check(Rules.Unload(p,now+4,trip),'real unload');check(Rules.ApplyOwner(p,'Sell',{SpecimenId=first,Confirm=true},now+5),'actual sale');check(Rules.ApplyOwner(p,'Exhibit',{SpecimenId=second,TankId='TankStarterA'},now+6),'actual exhibit')
check(#V.tripRows(view(p),Cat,{[first]=true})==0,'sold catch absent')
check(#V.tripRows(view(p),Cat,{[first]=true,[second]=true})==1,'current receipt IDs only')
do
 local dto=view(p);dto.Aquarium.FeaturedSpecimenId=second
 local show=V.showcase(dto,Cat)
 check(show.Species==1 and show.Feature.Id==second,'showcase counts matching tank once')
 dto.Specimens[second].Location='Stored'
 check(not V.showcase(dto,Cat).Feature,'no stale feature')
end
local idx=V.indexRows(view(p),Cat);check(idx.Total==6 and idx.Count==1 and not idx.ApexDiscovered and #idx.Rows==7,'six regular and one undiscovered apex')
local row=idx.Rows[1];check(row.Name=='Pebblefin'and row.Lifetime==2 and row.Owned==1 and row.Displayed==1 and row.BestSize=='Standard' and row.FirstAt==now+2,'lifetime != owned or exhibited, sold discovery persists')
check(idx.Rows[2].Name==nil and idx.Rows[2].Rarity==nil and idx.Rows[2].Zones==nil and idx.Rows[7].Name==nil,'no undiscovered detail leak')
check(V.date(now+2):find('UTC')~=nil and V.date(100)=='Date unavailable','truthful first date real vs relative time')
local currentExhibit=V.specimenRows(view(p),Cat)[1];local exhibitIncome=V.income(view(p),currentExhibit,Cat);local actualForecast=Rules.Forecast(p,now+100,true)
check(exhibitIncome.Displayed and exhibitIncome.EstimatedCoinsPerMin==actualForecast.EstimatedCoinsPerMin[second] and exhibitIncome.SpecimenCoinsPerSecond==actualForecast.EstimatedCoinsPerMin[second]/60 and exhibitIncome.PoolCoinsPerMin==actualForecast.CoinsPerMin,'exact server-apportioned base estimate, not an invented client payout')
local shareSum=0;for _,item in ipairs(V.specimenRows(view(p),Cat))do local inc=V.income(view(p),item,Cat);shareSum+=inc.EstimatedCoinsPerMin or 0 end;check(shareSum==actualForecast.CoinsPerMin,'visible authoritative shares sum exactly to base pool')
local fake=table.clone(currentExhibit);fake.Location='Stored';fake.EstimatedCoinsPerMin=999;local actual=V.income(view(p),fake,Cat);check(actual.Displayed and actual.EstimatedCoinsPerMin==exhibitIncome.EstimatedCoinsPerMin,'old gallery row cannot override exact current exhibit')
local bad=table.clone(currentExhibit);bad.TankId='TankStarterB';check(V.income(view(p),bad,Cat).Displayed,'look up current confirmed assignment by identity, never trust row claim')
local conflicting=view(p);conflicting.Specimens[second].TankId='TankStarterB';local uncertain=V.income(conflicting,bad,Cat);check(uncertain.Status=='Updating'and uncertain.EstimatedCoinsPerMin==nil,'truly contradictory current assignment cannot show fake zero/rate')
check(exhibitIncome.Text:find('Coins/s',1,true)and exhibitIncome.Text:find('/min',1,true)and exhibitIncome.Text:find('Est. base',1,true),'both true displayed rate and exact base-minute estimate')
check(V.poolRateText(3)=='Aquarium avg: 5 Coins/s (300/min)' and V.poolRateText(2)=='Aquarium avg: ~3.33 Coins/s (200/min)' and V.poolRateText(60)=='Aquarium avg: 100 Coins/s' and V.poolRateText(nil)=='Aquarium income updating','average rate exact when terminating, otherwise labeled approx and true per-minute')
local kinds={};for _,id in ipairs(V.SpeciesOrder)do local k=V.symbolKind(id,true);check(k~='Unknown'and not kinds[k],'all seven known silhouettes distinct');kinds[k]=true;check(V.symbolKind(id,false)=='Unknown','undiscovered always hides silhouette')end
local mixed=catch('BRISTLEBACK','Small',2,'Perfect','TORTOISE-03','1/0/1',nextTrip)
local dto=view(p)
do
 local all=V.specimenRows(dto,Cat)
 local fish=all[1]
 local found=V.filtered(all,dto,Cat,{Search='  '..fish.Name:upper()..' '})
 check(found[1].Id==fish.Id,'case-insensitive common name search')
 check(#V.filtered(all,dto,Cat,{Search='[%.'})==0,'literal search, no malformed patterns')
 local many={Specimens={}}
 for i=1,140 do local item=table.clone(dto.Specimens[fish.Id]);item.CapturedAt=if i%2==0 then i else nil;many.Specimens[tostring(i)]=item end
 local large=V.specimenRows(many,Cat,{Search=fish.Name})
 check(#large==140 and large[1].Id=='140' and V.page(large,1,'2').Page==6,'140 stable rows with missing dates and retained focus')
end
local rows=V.specimenRows(dto,Cat,{Species='BRISTLEBACK'})
check(#rows==1 and rows[1].Id==mixed and rows[1].Count==2 and rows[1].BestSize=='Large'and rows[1].Histogram[1]==1 and rows[1].Histogram[3]==1 and rows[1].Quality=='Perfect','real mixed school identity')
check(rows[1].MassKg==assert(Cat.SpecimenMassGrams('BRISTLEBACK','Small',2,'1/0/1'),'canonical mixed mass')/1000,'exact authoritative mixed mass')
local schoolIncome=V.income(dto,rows[1],Cat);check(not schoolIncome.Displayed and schoolIncome.SpecimenCoinsPerSecond==0 and schoolIncome.BaseAppeal==14,'one school token base appeal, zero income while sealed')
check(V.formatKg(rows[1].MassKg)=='9.225 kg'and V.formatKg(1.5)=='1.5 kg'and V.formatKg(nil)=='—'and V.formatKg(0)=='0 kg','grams preserved, no spurious precision')
check(Cat.Compatible('BRISTLEBACK','Small','TankStarterB','Freshwater') and not V.compatible(Cat,rows[1],'TankStarterB','Freshwater') and V.compatible(Cat,rows[1],'TankReefA','Freshwater'),'largest real school member governs tank fit')
check(Rules.Unload(p,now+7,nextTrip),'real second unload');check(not Rules.ApplyOwner(p,'Exhibit',{SpecimenId=mixed,TankId='TankStarterB'},now+8),'server agrees too-small tank')
check(#V.specimenRows(view(p),Cat,{Water='Freshwater',Rarity='Rare',Species='BRISTLEBACK',Location='Stored'})==1,'combined filters')
check(#V.specimenRows(view(p),Cat,{Water='Saltwater',Rarity='Rare',Species='BRISTLEBACK'})==0,'mutually exclusive filters exclude')
local needle=catch('NEEDLEFIN','Large',1,'Secure','MANTA-02',nil,'fixture:7:2:trip:3');check(Rules.Unload(p,now+9,'fixture:7:2:trip:3'),'salt catch banked')
check(#V.specimenRows(view(p),Cat,{Water='Saltwater'})==1 and V.specimenRows(view(p),Cat,{Water='Saltwater'})[1].Id==needle,'salt filter real')
-- Full storage bounded native list page, not load-all 1000 model clones.
local many={Specimens={}};for i=1,Cat.SpecimenCap do local id='fish_'..i;many.Specimens[id]={SpeciesId='PEBBLEFIN',Location='Stored',SizeClass='Standard',Count=1,CapturedAt=now+i,Quality='Secure',MassGrams=2000}end
local all=V.specimenRows(many,Cat);local visited={};local firstPage=V.page(all,1)
check(#all==1000 and #firstPage.Items==12 and firstPage.Pages==84,'configured page bound')
for i=1,firstPage.Pages do local q=V.page(all,i);check(#q.Items<=12,'bounded page');for _,e in ipairs(q.Items)do check(not visited[e.Id],'no duplicate pages');visited[e.Id]=true end end
local chosen=V.page(all,1,'fish_1');check(chosen.Hero.Id=='fish_1' and chosen.Page==84,'selection stable exact record')
check(V.page({},999,'fish_1').Selected==nil,'missing selection clears')
local pflight=Profile.New(7,now);pflight.Generation=1;pflight.PlotId='Plot01';pflight.Tutorial.Skipped=true
local ok,r=Rules.SecureSpecimen(pflight,'PEBBLEFIN','Standard','GUPPY-01',1,'Perfect',now+2,nil,trip);check(ok,'native sealed cargo fixture')
local capView=Rules.CaptureView(pflight);capView.SessionId=trip;capView.ExpeditionId=trip;capView.ServerTime=now+2
local vehicle={OwnerUserId=7,WorldSessionId='fixture',VehicleId='sub',Generation=2,Revision=1,ExpeditionId=trip,Phase='Flight',FrameId='GUPPY-01'}
local cargo=V.cargo(view(pflight),vehicle,capView,Cat)
check(cargo.Active and cargo.Ready and not cargo.Syncing and cargo.PodCount==1 and cargo.PodCapacity==3 and cargo.MassKg==2 and cargo.CapacityKg==18 and cargo.FishCount==1 and #cargo.Rows==1 and cargo.Rows[1].Id==r.SpecimenId,'actual pod vs mass vs fish count from one trip')
local stale=table.clone(vehicle);stale.ExpeditionId=nextTrip
local foreign=V.cargo(view(pflight),stale,capView,Cat);check(foreign.Syncing and foreign.PodCount==nil and #foreign.Rows==0,'never show previous trip manifest')
local bogus=table.clone(vehicle);bogus.OwnerUserId=8;check(not V.cargo(view(pflight),bogus,capView,Cat).Ready,'wrong owner fails closed')
local empty=Profile.New(7,now);local newer=V.cargo(view(empty),vehicle,capView,Cat);check(newer.Syncing and #newer.Rows==0 and newer.PodCount==1,'no fake row before durable manifest replication')
local dock=table.clone(vehicle);dock.Phase='Docked';check(not V.cargo(view(pflight),dock,capView,Cat).Active,'not in active vessel')
check(Rules.PrepareCrashCargo(pflight,'escrow_fixture',trip,now+10),'actual crash escrow');local after=V.cargo(view(pflight),vehicle,nil,Cat);check(#after.Rows==0 and after.PodCount==0,'no crashed fish still in active manifest')
local recovery=V.specimenRows(view(pflight),Cat,{Location='CrashEscrow'});check(#recovery==1 and not recovery[1].Sellable,'escrow cannot sell')
local crashIndex=V.indexRows(view(pflight),Cat);check(crashIndex.Rows[1].Discovered and crashIndex.Rows[1].Lifetime==1 and crashIndex.Rows[1].Owned==0 and crashIndex.Rows[1].Displayed==0,'unresolved recoverable crash cargo is not owned stock; lifetime discovery stays')
-- Execute actual native theme and collection view source with a small instance
-- double. Captures real layout, buttons, clone gate, and real mutation callbacks.
local Vec2,Vec3,UDim,UDim2,Color3,ColorSequence,CF=rb.Vector2,rb.Vector3,rb.UDim,rb.UDim2,rb.Color3,rb.ColorSequence,rb.CFrame
local Enum=rb.Enum;local function signal()local s={Fns={}};function s:Connect(fn)table.insert(self.Fns,fn);return {Disconnect=function()end}end;function s:Fire(...)for _,fn in ipairs(table.clone(self.Fns))do fn(...)end end;return s end
local guiClasses={Frame=true,TextLabel=true,TextButton=true,ViewportFrame=true,ScrollingFrame=true,ImageLabel=true}
local signals={FocusLost=true,Activated=true,SelectionGained=true,SelectionLost=true};local methods,mt={},{}
function methods:IsA(c)return self.ClassName==c or c=='GuiObject'and guiClasses[self.ClassName]==true or c=='GuiButton'and self.ClassName=='TextButton'or c=='BasePart'and(self.ClassName=='Part'or self.ClassName=='MeshPart')end
function methods:GetChildren()return table.clone(self.Children)end
function methods:GetDescendants()local a={};local function rec(o)for _,x in ipairs(o.Children)do table.insert(a,x);rec(x)end end;rec(self);return a end
function methods:FindFirstChild(name,deep)for _,x in ipairs(if deep then self:GetDescendants()else self.Children)do if x.Name==name then return x end end;return nil end
function methods:FindFirstChildOfClass(name)for _,x in ipairs(self.Children)do if x:IsA(name)then return x end end;return nil end
function methods:FindFirstChildWhichIsA(name,deep)for _,x in ipairs(if deep then self:GetDescendants()else self.Children)do if x:IsA(name)then return x end end;return nil end
function methods:GetAttribute(key)return self.Attrs[key]end;function methods:SetAttribute(key,value)self.Attrs[key]=value end
function methods:Destroy()for _,x in ipairs(table.clone(self.Children))do x:Destroy()end;self.Parent=nil end
function methods:Clone()local q=setmetatable({Children={},Attrs=table.clone(self.Attrs),Props=table.clone(self.Props),Signals={}},mt);q.Props.Parent=nil;for _,x in ipairs(self.Children)do x:Clone().Parent=q end;return q end
function methods:GetBoundingBox()return CF.new(),Vec3.new(4,2,1.5)end;function methods:GetPivot()return CF.new()end;function methods:PivotTo()end
mt.__index=function(o,k)if methods[k]then return methods[k]end;if signals[k]then o.Signals[k]=o.Signals[k]or signal();return o.Signals[k]end;return o.Props[k]end
mt.__newindex=function(o,k,v)if k=='Parent'then local old=o.Props.Parent;if old then for i,x in ipairs(old.Children)do if x==o then table.remove(old.Children,i);break end end end;if v then table.insert(v.Children,o)end end;o.Props[k]=v end
local function inst(c)return setmetatable({Attrs={},Children={},Signals={},Props={ClassName=c,Name=c,Visible=true,Enabled=true,Archivable=true,Size=UDim2.fromOffset(100,100),Position=UDim2.new(),AnchorPoint=Vec2.zero,BackgroundColor3=Color3.new(1,1,1),BackgroundTransparency=0,Rotation=0,ZIndex=1,LayoutOrder=0,CanvasPosition=Vec2.zero}},mt)end
local player=inst('Player');player:SetAttribute('TT_ReducedMotion',true)
local gui={PreferredTransparency=1,ReducedMotionEnabled=true,PreferredTextSize='Normal'};local rs={WaitForChild=function(_,name)return if name=='SubcaptureShared'then {WaitForChild=function(_,n2)return n2 end}else nil end}
local services={Players={LocalPlayer=player},GuiService=gui,ReplicatedStorage=rs,TweenService={Create=function()return {Play=function()end}end}}
local game={GetService=function(_,key)return assert(services[key],key)end}
local cache:{[string]:any}={CreatureCatalog=Creature,OverhaulUIModel=UI,OverhaulUICollectionViewRules=ViewRules};local parent={OverhaulUITheme='OverhaulUITheme',OverhaulUIModel='OverhaulUIModel',OverhaulUIIconArt='OverhaulUIIconArt',OverhaulUICollectionViewRules='OverhaulUICollectionViewRules'}
local function load(key)
 if cache[key]then return cache[key]end
 local code=assert(loadstring(fs.readFile('src/overhaul_ui/'..key..'.luau')));local env:any={script={Parent=parent},game=game,Instance={new=inst},require=load,Enum=Enum,Vector2=Vec2,Vector3=Vec3,CFrame=CF,UDim=UDim,UDim2=UDim2,Color3=Color3,ColorSequence=ColorSequence,TweenInfo=rb.TweenInfo}
 setfenv(code,setmetatable(env,{__index=getfenv()}));local result=code();cache[key]=result;return result
end
local Native=load('OverhaulUICollectionViews');local Theme=load('OverhaulUITheme');local screen=inst('ScreenGui');local model=UI.new(7);model:setSession('fixture');vehicle.Phase='Docked';model:vehicle(vehicle);model:profile(view(p));model:viewPlot({PlotId='Plot01',OwnerUserId=7,Generation=1,Occupied=true});model:setContext({OwnPlot=true,NearTankId='TankStarterB'})
local s:any={Model=model,Catalog=Cat,Actions={owner=function()end},Panel='Animals',Commands={},Guides={},Cue=0,Width=366,Height=790,ShowFullAnimals=true}
local approved=inst('Model');approved.Name=Creature.Get('PEBBLEFIN').Model;local mesh=inst('MeshPart');mesh.MeshId='rbxassetid://1';mesh.Parent=approved;inst('Bone').Parent=mesh
s.Actions.getCreatureTemplate=function(id)if id=='PEBBLEFIN'then return approved end;return nil end
function s:uiCue()self.Cue+=1 end
function s:owner(action,data)table.insert(self.Commands,{Action=action,Data=data});return true end
function s:guideCollectionTank(id)table.insert(self.Guides,id);return true end
function s:refreshModal()
 if self.Body then self.Body:Destroy()end
 local r={X=12,Y=12,W=self.Width-24,H=self.Height-24}
 if self.RealModal then local m=Layout.modal(self.Width,self.Height,{Left=4,Right=4,Top=20,Bottom=8},self.Panel,{Touch=true});r={X=m.Panel.X+m.Body.X,Y=m.Panel.Y+m.Body.Y,W=m.Body.W,H=m.Body.H}end
 self.Body=Theme.scroller(screen,'Content',r);Native[string.lower(self.Panel)](self,self.Body)
end
local function widgets(name)local a={};for _,o in ipairs(s.Body:GetDescendants())do if o.Name==name then table.insert(a,o)end end;return a end
local function button(name,parentName)for _,o in ipairs(widgets(name))do if not parentName or o.Parent.Name==parentName then return o end end;return nil end
local function click(name,parentName)local b=assert(button(name,parentName),name);b.Activated:Fire();return b end
local function textContains(needle)for _,o in ipairs(s.Body:GetDescendants())do if type(o.Text)=='string'and o.Text:find(needle,1,true)then return true end end;return false end
local function viewports()local q=0;for _,o in ipairs(s.Body:GetDescendants())do if o:IsA('ViewportFrame')then q+=1 end end;return q end
local function checkBounds(root,w,h)
 for _,o in ipairs(root:GetChildren())do if o:IsA('GuiObject')then
  local ow=o.Size.X.Scale*w+o.Size.X.Offset;local oh=o.Size.Y.Scale*h+o.Size.Y.Offset;local x=o.Position.X.Scale*w+o.Position.X.Offset-o.AnchorPoint.X*ow;local y=o.Position.Y.Scale*h+o.Position.Y.Offset-o.AnchorPoint.Y*oh
  if o:IsA('GuiButton')and o.Active==true then check(ow>=44 and oh>=44,'touch bounds: '..o.Name)end
  if not root:IsA('ScrollingFrame') and o.Name~='Fill' then check(x>=-.1 and y>=-.1 and x+ow<=w+.1 and y+oh<=h+.1 and ow>=0 and oh>=0,'relative card bounds '..o.Name..' in '..root.Name..' '..tostring(ow)..' '..tostring(oh))end
  checkBounds(o,ow,oh)
 end end
end
do
 local old=model.Private;local ctx=model.Context
 model.Private=Profile.Copy(old);model.Private.Specimens=many.Specimens;model.Panel='Animals';model:setContext({OwnPlot=true})
 s.AnimalWater='Freshwater'
 for _,dim in ipairs({{320,590},{640,360},{844,390},{900,400},{1366,768}})do
  gui.PreferredTextSize='Largest'
  s.Width=dim[1];s.Height=dim[2];s:refreshModal()
  local field=assert(button('SpeciesQuery'));local go=assert(button('FindFish'))
  field.Text='pebble';local before=s.Cue
  field.FocusLost:Fire(true);go.Activated:Fire()
  check(s.Cue==before+1 and s.AnimalSearch=='pebble','Enter + stale Find submits once')
  click('ClearFishSearch')
  check(not s.AnimalSearch and s.AnimalWater=='Freshwater','clear preserves category')
 end
 gui.PreferredTextSize='Normal'
 model.Private=old;model.Panel=nil;model:setContext(ctx);s.AnimalWater='All';s.Width=366;s.Height=790
end
s:refreshModal();check(viewports()==0,'no unapproved row clones');check(not textContains('9.225 kg') and not textContains('Sale:') and textContains('On display')and textContains('Stored') and textContains('Coins/s') and #widgets('IncomeEstimateBadge')==1,'gallery keeps rarity/location, one actual estimate badge, sale detail separate');check(#widgets('FishSymbol_PEBBLEFIN')==1 and #widgets('RoundBody')==1 and #widgets('FishSymbol_BRISTLEBACK')==1 and #widgets('DorsalSpine1')==1 and #widgets('NeedleSnout')==1,'distinct native known silhouettes actually rendered');checkBounds(s.Body,s.Body.Size.X.Offset,s.Body.Size.Y.Offset)
click('Details',mixed);check(textContains('1 small · 0 standard · 1 large') and textContains('9.225 kg') and textContains('Perfect') and textContains('Sale: 37,000 Coins') and textContains('Income: 0 Coins/s') and textContains('Base appeal: 14')and not button('Details'),'contextual exact detail without gallery, mixed histogram, mass, price, zero stored income and once-counted appeal');check(not button('ExhibitHere') or button('ExhibitHere').Active==false,'no impossible tank action');check(viewports()==0,'unapproved detail still glyph')
click('CloseSpecimen');check(model.SelectedSpecimen==nil,'detail closes')
click('FilterMenu_AnimalWater');click('Option_3');check(s.AnimalWater=='Saltwater'and textContains('Needlefin')and not textContains('Bristleback'),'actual water filter callback')
click('FilterMenu_AnimalWater');click('Option_1');click('FilterMenu_AnimalRarity');click('Option_4');check(s.AnimalRarity=='Rare'and textContains('Bristleback')and textContains('Needlefin')and not textContains('Pebblefin'),'actual rarity callback')
click('FilterMenu_AnimalRarity');click('Option_1');click('FilterMenu_AnimalSpecies');click('Option_3');check(s.AnimalSpecies=='BRISTLEBACK' and textContains('Bristleback'),'actual species filter callback')
click('FilterMenu_AnimalSpecies');click('Option_1');click('Details',second);check(viewports()==0,'selected draft still rejected');approved:SetAttribute('TT_CollectionArtApproved',true);s:refreshModal();check(viewports()==1,'one exact approved hero viewport, not list clones');mesh.MeshId='';s:refreshModal();check(viewports()==0,'tagged empty mesh rejected');mesh.MeshId='rbxassetid://1';approved.Name='WrongTemplate';s:refreshModal();check(viewports()==0,'wrong species template rejected even tagged');approved.Name=Creature.Get('PEBBLEFIN').Model;approved:SetAttribute('TT_CollectionArtApproved',false)
local cmds=#s.Commands;s:refreshModal();click('FavouriteSpecimen');check(#s.Commands==cmds+1 and s.Commands[#s.Commands].Action=='FavouriteSpecimen'and s.Commands[#s.Commands].Data.SpecimenId==second,'exact owner favourite callback')
check(not button('StoreSpecimen')or button('StoreSpecimen').Active==false,'cannot store through distant tank')
model:setContext({OwnPlot=true});s:refreshModal();local guide=assert(button('GuideCompatibleTank'));local guideCount=#s.Guides;guide.Activated:Fire();check(#s.Guides==guideCount+1 and s.Guides[#s.Guides]=='TankStarterA','actual current displayed tank guide')
model:setContext({OwnPlot=true,NearTankId='TankStarterA'});guide.Activated:Fire();check(#s.Guides==guideCount+1,'old guide callback no longer valid on arrival')
s:refreshModal();click('StoreSpecimen');check(s.Commands[#s.Commands].Action=='Store'and s.Commands[#s.Commands].Data.SpecimenId==second,'exact nearby store')
cmds=#s.Commands;click('SellSpecimen');check(#s.Commands==cmds and button('ConfirmPermanentSale')and not button('SellSpecimen')and not button('FavouriteSpecimen'),'sale requires explicit exclusive confirmation');local confirm=button('ConfirmPermanentSale');model:setContext({OwnPlot=false});confirm.Activated:Fire();check(#s.Commands==cmds,'stale sale callback revalidates real owner context');model:setContext({OwnPlot=true,NearTankId='TankStarterA'});local oldPrivate=model.Private;local fakeGeneration=Profile.Copy(oldPrivate);fakeGeneration.Generation=oldPrivate.Generation+1;model.Private=fakeGeneration;confirm.Activated:Fire();check(#s.Commands==cmds,'stale sale callback rejects newly admitted generation');model.Private=oldPrivate;model:setContext({OwnPlot=true,NearTankId='TankStarterA'})
local changedQuote=Profile.Copy(oldPrivate);changedQuote.Specimens[second].SalePreviewCoins=80;model.Private=changedQuote;confirm.Activated:Fire();check(#s.Commands==cmds,'stale sale quote callback does not confirm changed preview')
model.Private=oldPrivate;s:refreshModal();click('ConfirmPermanentSale');check(#s.Commands==cmds+1 and s.Commands[#s.Commands].Action=='Sell'and s.Commands[#s.Commands].Data.Confirm==true and s.Commands[#s.Commands].Data.SpecimenId==second,'exact approved confirm payload')
local fields={'ClassName','Name','Visible','Enabled','Size','Position','AnchorPoint','Rotation','BackgroundColor3','BackgroundTransparency','ZIndex','LayoutOrder','CornerRadius','Thickness','Color','Transparency','Text','Font','TextSize','TextColor3','TextStrokeColor3','TextStrokeTransparency','TextWrapped','TextTruncate','TextXAlignment','TextYAlignment','Padding','PaddingLeft','PaddingRight','PaddingTop','PaddingBottom','CanvasPosition','ClipsDescendants','Selectable','Active','Scale','Image','ScaleType'}
local function convert(v)
 local ty=typeof(v);if ty=='UDim2' then return {v.X.Scale,v.X.Offset,v.Y.Scale,v.Y.Offset}elseif ty=='UDim'then return {v.Scale,v.Offset}elseif ty=='Vector2' then return {v.X,v.Y}elseif ty=='Color3' then return {v.R,v.G,v.B}elseif ty=='ColorSequence'then local a={};for _,k in ipairs(v.Keypoints)do table.insert(a,{k.Time,k.Value.R,k.Value.G,k.Value.B})end;return a elseif ty=='EnumItem'then return tostring(v):match('([^%.]+)$')elseif type(v)=='string' or type(v)=='number'or type(v)=='boolean'then return v end
 return nil
end
local function serial(o)local t={};for _,k in ipairs(fields)do local val=convert(o[k]);if val~=nil then t[k]=val end end;t.Children={};for _,x in ipairs(o:GetChildren())do table.insert(t.Children,serial(x))end;return t end
local shots={};local function shot(name,w,h)
 s.Width=w;s.Height=h;s:refreshModal();checkBounds(s.Body,s.Body.Size.X.Offset,s.Body.Size.Y.Offset);shots[name]={Size={w,h},Tree=serial(screen)}
end
s.SaleConfirm=nil;s.Model.SelectedSpecimen=nil;s.Panel='Index';s:refreshModal()
check(textContains('3 / 6 species') and not textContains('Dartfin')and textContains('Undiscovered')and #widgets('FishSymbol_DARTFIN')==0 and #widgets('FishSymbol_MIREMAW')==0,'actual discovery summary and hidden entries without species symbol')
check(#widgets('UnknownArtwork')==4 and #widgets('CollectionArtwork_PEBBLEFIN')==1 and #widgets('ArtPending')==3,'known fallback art region and undiscovered generic tiles')
check(viewports()==0,'no per-cell 3D clone')
local firstGrid=Native.galleryLayout(960,550,0);check(firstGrid.Columns==5 and Native.galleryLayout(620,220,0).Columns==4 and Native.galleryLayout(344,800,0).Columns==2,'actual responsive desktop/landscape/portrait columns')
shot('collection_index_native_fallback_landscape',844,390)
-- Explicitly simulated import, using a private fixture-only URI with no
-- production ID. Runtime code never supplies invented IDs. The PNG renderer
-- reads independent original card artwork by the actual discovered node key.
local holders={}
for _,id in ipairs(Native.SpeciesOrder)do local o=inst('ImageLabel');o.Name=id;o.Image='rbxassetid://1';o:SetAttribute('TT_VerifiedCollectionPreview',true);holders[id]=o end
s.Actions.getCreatureImage=function(id)return holders[id]end
s:refreshModal();check(#widgets('CollectionImage_PEBBLEFIN')==1 and #widgets('CollectionImage_BRISTLEBACK')==1 and #widgets('CollectionImage_NEEDLEFIN')==1 and #widgets('CollectionImage_DARTFIN')==0 and #widgets('CollectionImage_MIREMAW')==0 and #widgets('UnknownArtwork')==4 and #widgets('ArtPending')==0,'exact image references only on discovered tiles')
local peb=holders.PEBBLEFIN
peb:SetAttribute('TT_VerifiedCollectionPreview',false);s:refreshModal();check(#widgets('CollectionImage_PEBBLEFIN')==0 and #widgets('ArtPending')==1,'unverified holder rejected')
peb:SetAttribute('TT_VerifiedCollectionPreview',true);peb.Image='rbxassetid://0';s:refreshModal();check(#widgets('CollectionImage_PEBBLEFIN')==0,'zero ID rejected');peb.Image='rbxassetid://1';peb.Name='Wrong';s:refreshModal();check(#widgets('CollectionImage_PEBBLEFIN')==0,'wrong named holder rejected');peb.Name='PEBBLEFIN'
shot('collection_index_phone',390,844);shot('collection_index_landscape',844,390);shot('collection_index_landscape_small',720,320);shot('collection_index_landscape_640',640,360);shot('collection_index_desktop',1024,650)
click('IndexFilter_Found');check(#widgets('UnknownArtwork')==0 and #widgets('CollectionImage_PEBBLEFIN')==1,'found filter only reveals records');click('IndexFilter_All')
s.Body.CanvasPosition=Vec2.new(0,72);click('InspectDiscovery','Discovery_PEBBLEFIN');check(textContains('Lifetime: 2') and textContains('1 owned') and textContains('1 displayed')and textContains('UTC')and #widgets('InspectDiscovery')==0,'actual contextual index record only')
click('CloseDiscovery');check(s.Body.CanvasPosition.Y==72 and #widgets('InspectDiscovery')==3,'back restores actual gallery scroll')
click('InspectDiscovery','Discovery_PEBBLEFIN');shot('collection_index_detail_phone',390,844);shot('collection_index_detail_small',280,653);shot('collection_index_detail_landscape',844,390);s.IndexSelectedSpecies=nil
do
 model.Catalog=Cat;s.IndexSelectedSpecies='PEBBLEFIN';s:refreshModal()
 click('ChooseRecord');check(model.Goal and model.Goal.Id=='PEBBLEFIN' and button('Untrack'),'index Track actually updates progress')
 click('Untrack');check(not model.Goal,'goal clears locally')
 s.IndexSelectedSpecies=nil
end
s.Panel='Animals';s.Model.SelectedSpecimen=nil;shot('collection_animals_phone',390,844);shot('collection_animals_small',280,653)
s.Model.SelectedSpecimen=second;shot('collection_display_income_phone',390,844);check(textContains('Est. base income:'),'displayed specimen detail explicitly estimated base share');s.Model.SelectedSpecimen=mixed
shot('collection_animals_detail_phone',390,844);shot('collection_animals_detail_small',280,653);shot('collection_animals_detail_desktop',900,650);shot('collection_animals_detail_landscape',844,390);gui.PreferredTextSize='Largest';shot('collection_animals_detail_large_text',390,844);shot('collection_animals_detail_landscape_large_text',844,390);gui.PreferredTextSize='Normal'
-- Use the actual production modal body size, not the generous standalone
-- scroller. The contextual physical action and Back precede all metadata.
local function firstFold(name)
 local b=assert(button(name),name);check(b.Parent.Parent==s.Body and b.Position.Y.Offset+4+b.Size.Y.Offset<=s.Body.Size.Y.Offset,'first-fold actual modal action '..name)
end
s.RealModal=true;model:setContext({OwnPlot=true,NearTankId='TankStarterA'});s.Model.SelectedSpecimen=second
for _,size in ipairs({{640,360},{720,320},{844,390},{1366,768}})do
 shot('collection_action_first_'..size[1],size[1],size[2]);firstFold('CloseSpecimen');firstFold('StoreSpecimen');firstFold('FeatureSpecimen')
end
model:setContext({OwnPlot=true});shot('collection_find_current_tank_landscape',720,320);firstFold('GuideCompatibleTank');firstFold('CloseSpecimen')
s.Model.SelectedSpecimen=mixed;shot('collection_no_fit_actions_landscape',640,360);firstFold('SellSpecimen');firstFold('FavouriteSpecimen');firstFold('CloseSpecimen')
click('SellSpecimen');shot('collection_sale_confirm_landscape',720,320);firstFold('ConfirmPermanentSale');firstFold('CancelSale');check(not button('SellSpecimen')and not button('FavouriteSpecimen')and not button('StoreSpecimen'),'no unrelated actions under destructive confirmation');local priorConfirm=assert(button('ConfirmPermanentSale'));local beforeKeep=#s.Commands;click('CancelSale');priorConfirm.Activated:Fire();check(#s.Commands==beforeKeep,'retired sale confirmation cannot send after explicit Keep')
gui.PreferredTextSize='Largest';shot('collection_no_fit_large_actual',640,360);firstFold('CloseSpecimen');firstFold('SellSpecimen');gui.PreferredTextSize='Normal'
s.Model.SelectedSpecimen=second;model:setContext({OwnPlot=true,NearTankId='TankStarterB'});shot('collection_move_here_actual_landscape',720,320);firstFold('ExhibitHere')
s.RealModal=false;model:setContext({OwnPlot=true,NearTankId='TankStarterA'});s.Model.SelectedSpecimen=nil;s.AnimalFilterMenu='AnimalSpecies';shot('collection_species_filter_phone',390,844);s.AnimalFilterMenu=nil
-- Build a genuinely varied, full 12-item gallery through canonical capture
-- and bank rules; no hand-constructed DTOs or imaginary ownership.
for i=1,11 do
 local id=Creature.Order[(i-1)%#Creature.Order+1];local frame=if id=='NEEDLEFIN'or id=='GLOWGILL'then 'MANTA-02'else 'TORTOISE-03'
 local key='fixture:7:2:trip:'..(i+3);catch(id,if i%3==0 then 'Small' elseif i%3==1 then 'Standard' else 'Large',1,if i%3==0 then 'Perfect'else 'Secure',frame,nil,key);check(Rules.Unload(p,now+20+i,key),'actual diverse gallery bank')
end
check(model:profile(view(p)),'accepted new real profile')
s.AnimalFilter='All';s.AnimalSpecies='All';s.AnimalRarity='All';s.AnimalWater='All';s.AnimalPage=1
s:refreshModal();check(#widgets('Details')==12 and viewports()==0,'full page of 12 real image tiles, zero viewports')
shot('collection_animals_landscape',844,390);shot('collection_animals_landscape_small',720,320);shot('collection_animals_landscape_640',640,360);shot('collection_animals_desktop',1024,650)
s.Width=844;s.Height=390;s:refreshModal();s.Body.CanvasPosition=Vec2.new(0,170);shots.collection_animals_landscape_scrolled={Size={s.Width,s.Height},Tree=serial(screen)}
click('NextPage');check(s.AnimalPage==2 and #widgets('Details')==2,'native pagination beyond complete 12-image page');click('PreviousPage');check(s.AnimalPage==1 and #widgets('Details')==12,'previous page restored')
s.Panel='Index';s.IndexSelectedSpecies=nil;shot('collection_index_full_desktop',1024,650);shot('collection_index_full_landscape',844,390)
check(#widgets('UnknownArtwork')==1 and #widgets('CollectionImage_MIREMAW')==0,'six actual ordinary species discovered, giant hidden')
-- Endgame-only visual fixture: satisfy actual eligibility, execute real
-- secure/unload, then show that the Apex artwork/trophy is genuinely unlocked.
local apex=Profile.Copy(p);apex.Tier=4;apex.ActiveFrame='KRAKEN-04';apex.OwnedFrames['KRAKEN-04']=Profile.Copy(apex.OwnedFrames['GUPPY-01'])
apex.OwnedFrames['KRAKEN-04'].Modules.HullReinforcement=1;apex.OwnedFrames['KRAKEN-04'].Modules.PressureSeal=1;apex.Milestones.DeepGrottoSurvey=true
check(Rules.CanStartMiremaw(apex),'actual complete endgame fixture eligibility');local apTrip='fixture:7:2:trip:50'
local bossOK,bossReceipt=Rules.SecureSpecimen(apex,'MIREMAW','Standard','KRAKEN-04',1,'Perfect',now+80,nil,apTrip)
check(bossOK and bossReceipt.SpeciesId=='MIREMAW','actual Apex secure')
check(Rules.Unload(apex,now+85,apTrip),'actual Apex bank')
check(model:profile(view(apex)),'accepted banked Apex profile')
shot('collection_index_completed_desktop',1024,650);shot('collection_index_completed_landscape',844,390)
check(#widgets('CollectionImage_MIREMAW')==1 and #widgets('UnknownArtwork')==0 and textContains('Apex: recorded'),'the seventh picture only reveals after actual Apex secure')
click('InspectDiscovery','Discovery_MIREMAW');check(textContains('Miremaw Keeper · trophy banked'),'banked trophy proof, not guessed');shot('collection_index_apex_detail_desktop',1024,650);s.IndexSelectedSpecies=nil

-- Actual neighboring public profile, two genuinely banked exhibits.
local neighbor=Profile.New(8,now);neighbor.Generation=1;neighbor.PlotId='Plot02'
local nTrip='fixture:8:2:trip:1';local okA,nA=Rules.SecureSpecimen(neighbor,'PEBBLEFIN','Standard','GUPPY-01',1,'Secure',now+2,nil,nTrip);local okB,nB=Rules.SecureSpecimen(neighbor,'DARTFIN','Small','GUPPY-01',1,'Perfect',now+3,nil,nTrip)
check(okA and okB and Rules.Unload(neighbor,now+4,nTrip),'actual neighbor captures and bank')
check(Rules.ApplyOwner(neighbor,'Exhibit',{SpecimenId=nA.SpecimenId,TankId='TankStarterA'},now+5)and Rules.ApplyOwner(neighbor,'Exhibit',{SpecimenId=nB.SpecimenId,TankId='TankStarterB'},now+6),'actual neighbor exhibits')
check(Rules.ApplyOwner(neighbor,'Feature',{SpecimenId=nB.SpecimenId},now+7),'actual featured public fish')
local public=Rules.PublicPlotView(neighbor,now+100,now+100);public.PlotId='Plot02';public.Generation=1;public.Occupied=true;public.Coins=9876543;public.Tanks.TankStarterA.Specimen.Id='PRIVATE';public.Tanks.TankStarterA.Specimen.SaleCoins=444444
check(model:viewPlot(public),'actual accepted public neighbor');s.Panel='Visit';s.RealModal=true
shot('collection_public_visit_landscape',844,390);shot('collection_public_visit_small',720,320);shot('collection_public_visit_desktop',1000,600)
check(#widgets('CollectionImage_PEBBLEFIN')==1 and #widgets('CollectionImage_DARTFIN')==1 and #widgets('CollectionImage_MIREMAW')==0 and textContains('Featured')and textContains('READ ONLY'),'public only actual displayed species/art')
check(not textContains('PRIVATE')and not textContains('9876543')and not textContains('444444')and not textContains('Coins/s')and not textContains('Sale:')and #widgets('IncomeEstimateBadge')==0,'public gallery never reads own or foreign private income/IDs')
for _,w in ipairs(s.Body:GetDescendants())do check((not w:IsA('GuiButton')or w.Name:match('^Hunt_')or w.Name=='VisitHome')and not w:IsA('ViewportFrame'),'only local quiz and home actions on public artwork')end
do
 local sent=#s.Commands;model.Panel='Visit'
 click('Hunt_DARTFIN');check(button('Hunt_Next'),'featured public answer')
 click('Hunt_Next');click('Hunt_PEBBLEFIN')
 check(button('Hunt_Next') and #s.Commands==sent,'public rotation without owner writes')
 model.Panel=nil
end
-- Same actual tank, two independent catches, both public visual rows.
check(Rules.ApplyOwner(neighbor,'Exhibit',{SpecimenId=nB.SpecimenId,TankId='TankStarterA'},now+8));neighbor.Revision+=1
local multiPublic=Rules.PublicPlotView(neighbor,now+100,now+100);multiPublic.PlotId='Plot02';multiPublic.Generation=1;multiPublic.Occupied=true
check(model:viewPlot(multiPublic),'two actual independent public displays in one tank')
shot('collection_public_multi_tank',844,390);check(#widgets('CollectionImage_PEBBLEFIN')==1 and #widgets('CollectionImage_DARTFIN')==1 and textContains('READ ONLY'),'both public fish, separate cards')
checkBounds(s.Body,s.Body.Size.X.Offset,s.Body.Size.Y.Offset)
s.RealModal=false;check(model:viewPlot({PlotId='Plot01',OwnerUserId=7,Generation=1,Occupied=true}),'back own plot')
do
 local own=Profile.New(7,now);own.Generation=1;own.PlotId='Plot01';own.Tutorial.Skipped=true
 local newTrip='fixture:7:2:trip:61'
 local got1,y1=Rules.SecureSpecimen(own,'PEBBLEFIN','Small','GUPPY-01',1,'Secure',now+2,nil,newTrip)
 local got2,y2=Rules.SecureSpecimen(own,'DARTFIN','Small','GUPPY-01',1,'Perfect',now+3,nil,newTrip)
 local got3,y3=Rules.SecureSpecimen(own,'PEBBLEFIN','Standard','GUPPY-01',1,'Secure',now+4,nil,newTrip)
 check(got1 and got2 and got3 and Rules.Unload(own,now+5,newTrip),'real independent catches')
 check(Rules.ApplyOwner(own,'Exhibit',{SpecimenId=y1.SpecimenId,TankId='TankStarterA'},now+6))
 check(Rules.ApplyOwner(own,'Exhibit',{SpecimenId=y2.SpecimenId,TankId='TankStarterA'},now+7))
 own.Revision=model.Private.Revision+1;check(model:profile(view(own)),'accepted multi owner profile')
 model:setContext({OwnPlot=true,NearTankId='TankStarterA'})
 s.Panel='Animals';s.Model.SelectedSpecimen=nil;s.ShowFullAnimals=true;s.AnimalFilter='Exhibited';s.AnimalTankFilter='TankStarterA';s.AnimalAcceptTank=nil
 s.AnimalWater='All';s.AnimalSpecies='All';s.AnimalRarity='All';s.RealModal=true
 shot('collection_owner_multi_tank_landscape',844,390);check(textContains('2 fish · 2 / 8 space')and #widgets('Details')==2,'real exact count and space in current tank')
 checkBounds(s.Body,s.Body.Size.X.Offset,s.Body.Size.Y.Offset)
 -- Global category already Exhibited: selecting a tank changes only the
 -- contextual filter; that must still repaint the real native gallery.
 s.AnimalTankFilter=nil;s.AnimalAcceptTank=nil;s.AnimalFilter='Exhibited';s.AnimalPage=1
 s:refreshModal();check(button('FilterMenu_AnimalWater')~=nil,'global exhibited filter before tank view')
 local priorTankBody=s.Body
 click('TankViewFish');check(s.Body~=priorTankBody and s.AnimalTankFilter=='TankStarterA' and not button('FilterMenu_AnimalWater'),'tank scope-only change refreshes displayed fish gallery')
 -- Global category already Stored: Add Fish must apply its actual compatible
 -- tank filter and refresh even if the category and page are unchanged.
 s.AnimalTankFilter=nil;s.AnimalAcceptTank=nil;s.AnimalFilter='Stored';s.AnimalPage=1;s:refreshModal()
 local priorStoredBody=s.Body
 click('TankAddFish');check(s.Body~=priorStoredBody and #widgets('Details')==1 and s.AnimalAcceptTank=='TankStarterA' and not button('FilterMenu_AnimalWater'),'actual tank add filter scope change repaints compatible stored fish')
 click('Details',y3.SpecimenId);local earlier=#s.Commands;click('ExhibitHere')
 check(#s.Commands==earlier+1 and s.Commands[#s.Commands].Action=='Exhibit'and s.Commands[#s.Commands].Data.SpecimenId==y3.SpecimenId and s.Commands[#s.Commands].Data.TankId=='TankStarterA','exact independently caught fish callback')
 check(Rules.ApplyOwner(own,'Exhibit',{SpecimenId=y3.SpecimenId,TankId='TankStarterA'},now+8));own.Revision+=1
 check(model:profile(view(own)));s:refreshModal();click('TankViewFish')
 shot('collection_owner_multi_tank_640',640,360);check(textContains('3 fish · 3 / 8 space')and #widgets('Details')==3,'all three actual displayed fish independently manageable')
 checkBounds(s.Body,s.Body.Size.X.Offset,s.Body.Size.Y.Offset)
 check(not button('FilterMenu_AnimalWater')and not textContains('entries ·'),'contextual tank images take precedence over redundant filters')
 click('TankAllFish');check(s.AnimalTankFilter==nil and s.AnimalAcceptTank==nil and s.AnimalFilter=='All'and button('FilterMenu_AnimalWater')~=nil,'clear actual full collection escape')
 -- Actual full independently caught eight-slot tank: truthful explicit
 -- full marker and unavailable add action, not fabricated inventory.
 for i=1,5 do
  local got,receipt=Rules.SecureSpecimen(own,'PEBBLEFIN','Small','GUPPY-01',1,'Secure',now+9,nil,nil)
  check(got and Rules.Unload(own,now+9,nil));check(Rules.ApplyOwner(own,'Exhibit',{SpecimenId=receipt.SpecimenId,TankId='TankStarterA'},now+9))
 end
 own.Revision+=1;check(model:profile(view(own)));s:refreshModal();click('TankViewFish')
 shot('collection_owner_multi_tank_full_640',640,360)
 check(textContains('8 fish · 8 / 8 space · FULL')and textContains('TANK FULL')and not button('TankAddFish').Active,'full weighted tank explicitly disabled')
 checkBounds(s.Body,s.Body.Size.X.Offset,s.Body.Size.Y.Offset)
 s.RealModal=false;s.Model.SelectedSpecimen=nil;s.AnimalTankFilter=nil;s.AnimalAcceptTank=nil
end

-- Native cargo buttons cannot mutate owner data even with a forged action call.
local full=Profile.New(7,now);full.Generation=1;full.PlotId='Plot01';full.Tutorial.Skipped=true;full.Revision=model.Private.Revision+1;local ok2,r2=Rules.SecureSpecimen(full,'PEBBLEFIN','Standard','GUPPY-01',1,'Perfect',now+2,nil,trip);check(ok2 and r2.SpecimenId,'new real cargo render')
vehicle.Phase='Flight';vehicle.Revision=2;model:vehicle(vehicle);model:profile(view(full));local cv=Rules.CaptureView(full);cv.SessionId=trip;cv.ExpeditionId=trip;cv.Phase='IDLE';cv.ServerTime=now+2;model:capture(cv);s.Panel='Inventory';s:refreshModal()
check(textContains('1 / 3 pods') and textContains('2 / 18 kg') and textContains('1 fish in ordinary pods')and textContains('READ ONLY'),'native separate live cargo limits')
for _,o in ipairs(s.Body:GetDescendants())do check(not o:IsA('GuiButton'),'cargo no mutating or fake controls')end
check(#widgets('CargoArtwork_PEBBLEFIN')==1 and #widgets('CargoCountMass')==1 and textContains('1 fish · 2 kg')and not textContains('no income')and not textContains('Sale:'),'picture-first current trip card exact individual count/mass; no repeated income/sale')
checkBounds(s.Body,s.Body.Size.X.Offset,s.Body.Size.Y.Offset)
shot('collection_cargo_phone',390,844);shot('collection_cargo_landscape',640,360)
local ok3,r3=Rules.SecureSpecimen(full,'DARTFIN','Small','GUPPY-01',1,'Secure',now+3,nil,trip)
local ok4,r4=Rules.SecureSpecimen(full,'PEBBLEFIN','Small','GUPPY-01',1,'Secure',now+4,nil,trip)
check(ok3 and ok4 and r3.SpecimenId~=r4.SpecimenId,'actual three distinct sealed records')
full.Revision+=1;check(model:profile(view(full)),'actual confirmed three-pod manifest');cv=Rules.CaptureView(full);cv.SessionId=trip;cv.ExpeditionId=trip;cv.Phase='IDLE';cv.ServerTime=now+4;check(model:capture(cv),'actual same-trip aggregate')
for _,dims in ipairs({{620,460},{844,390},{640,360},{390,844}})do
 s.Width=dims[1];s.Height=dims[2];s:refreshModal()
 check(#widgets('CargoName')==3 and #widgets('CargoArtwork_PEBBLEFIN')==2 and #widgets('CargoArtwork_DARTFIN')==1 and textContains('3 / 3 pods')and textContains('3 fish in ordinary pods'),'actual visual grid of distinct sealed physical records and real aggregate')
 check(not textContains('Coins/s')and not textContains('Sale:') and #widgets('IncomeEstimateBadge')==0 and viewports()==0,'cargo no income or model clone')
 local seen={};for _,node in ipairs(widgets('CargoName'))do local tile=node.Parent;check(tile.Active==false and tile.Interactable==false and tile.Selectable==false,'passive individual cargo tile');local row=tile.Parent;local list=seen[row]or {};for _,other in ipairs(list)do check(tile.Position.X.Offset>=other.Position.X.Offset+other.Size.X.Offset or other.Position.X.Offset>=tile.Position.X.Offset+tile.Size.X.Offset,'actual horizontally separated grid tiles')end;list[#list+1]=tile;seen[row]=list end
 checkBounds(s.Body,s.Body.Size.X.Offset,s.Body.Size.Y.Offset)
 shot('collection_cargo_grid_'..dims[1],dims[1],dims[2])
end
gui.PreferredTextSize='Largest';shot('collection_cargo_grid_large_text',640,360);checkBounds(s.Body,s.Body.Size.X.Offset,s.Body.Size.Y.Offset);gui.PreferredTextSize='Normal'
-- An actual certified Kraken and secured Apex plus an ordinary pod.
-- Never merge the giant capsule into ordinary slot/mass limits.
do
 local giant=Profile.Copy(p);giant.Tier=4;giant.ActiveFrame='KRAKEN-04';giant.OwnedFrames['KRAKEN-04']=Profile.Copy(giant.OwnedFrames['GUPPY-01'])
 giant.OwnedFrames['KRAKEN-04'].Modules.HullReinforcement=1;giant.OwnedFrames['KRAKEN-04'].Modules.PressureSeal=1;giant.Milestones.DeepGrottoSurvey=true
 local newTrip='fixture:7:2:trip:51';check(Rules.CanStartMiremaw(giant),'actual giant capsule eligibility')
 local okBoss=Rules.SecureSpecimen(giant,'MIREMAW','Standard','KRAKEN-04',1,'Perfect',now+90,nil,newTrip)
 local okFish=Rules.SecureSpecimen(giant,'PEBBLEFIN','Small','KRAKEN-04',1,'Secure',now+91,nil,newTrip);check(okBoss and okFish,'actual giant and ordinary sealed specimens')
 giant.Revision=full.Revision+1;vehicle=table.clone(vehicle);vehicle.Revision+=1;vehicle.FrameId='KRAKEN-04';vehicle.ExpeditionId=newTrip;check(model:vehicle(vehicle)and model:profile(view(giant)),'actual next giant voyage owner state')
 local capture=Rules.CaptureView(giant);capture.SessionId=newTrip;capture.ExpeditionId=newTrip;capture.Phase='IDLE';capture.ServerTime=now+91;check(model:capture(capture),'actual distinct giant and ordinary capacity snapshot')
 for _,dims in ipairs({{620,460},{844,390},{640,360}})do
  shot('collection_cargo_giant_'..dims[1],dims[1],dims[2])
  check(#widgets('CargoArtwork_MIREMAW')==1 and #widgets('CargoArtwork_PEBBLEFIN')==1 and #widgets('GiantCapsule')==1 and textContains('1 / 1 capsules')and textContains('1 fish in ordinary pods')and textContains(V.formatKg(capture.LargePodMassKg)),'actual separate giant pod, fish count and kg visible')
  checkBounds(s.Body,s.Body.Size.X.Offset,s.Body.Size.Y.Offset)
 end
end
-- Separate gated extension: native-shaped actual gallery cannot reveal its
-- illustration before real discovery, and a compatible disabled server
-- continues to show a genuine stored/displayed/owned specimen after rollout.
do
 check(Creature.ZebraEnabled==false,'release default still disabled')
 local z=Profile.New(7,now);z.Generation=1;z.PlotId='Plot01';z.Tutorial.Skipped=true
 z.Revision=model.Private.Revision+1
 vehicle=table.clone(vehicle);vehicle.Revision+=1;vehicle.Phase='Docked';vehicle.FrameId='GUPPY-01';check(model:vehicle(vehicle)and model:profile(view(z)),'actual extension gallery scope')
 local h=inst('ImageLabel');h.Name='ZEBRAANGELFISH';h.Image='rbxassetid://1';h:SetAttribute('TT_VerifiedCollectionPreview',true);holders.ZEBRAANGELFISH=h
 Creature.ZebraEnabled=true;s.Panel='Index';s.IndexSelectedSpecies=nil;s.IndexFilter='All';s.RealModal=true
 shot('collection_zebra_enabled_unknown_landscape',844,390)
 check(not textContains('Zebra Angelfish')and #widgets('CollectionImage_ZEBRAANGELFISH')==0 and #widgets('FishSymbol_ZEBRAANGELFISH')==0 and #widgets('UnknownArtwork')==8,'enabled new species remains unidentified until actual capture')
 local eTrip='fixture:7:2:trip:70'
 local got,receipt=Rules.SecureSpecimen(z,'ZEBRAANGELFISH','Standard','GUPPY-01',1,'Secure',now+2,nil,eTrip)
 check(got and Rules.Unload(z,now+4,eTrip),'actual extension specimen banked')
 Creature.ZebraEnabled=false;z.Revision+=1
 check(model:profile(view(z)),'compatibility-disabled accepts genuine persisted discovery')
 shot('collection_zebra_index_landscape',844,390);check(textContains('Zebra Angelfish')and #widgets('CollectionImage_ZEBRAANGELFISH')==1 and viewports()==0,'actual discovered image only, no per-row viewport')
 click('InspectDiscovery','Discovery_ZEBRAANGELFISH')
 shot('collection_zebra_index_detail_landscape',844,390);check(textContains('Zebra Angelfish') and textContains('1 owned'),'actual distinct lifetime/ownership detail');click('CloseDiscovery')
 h:SetAttribute('TT_VerifiedCollectionPreview',false);s:refreshModal();check(#widgets('CollectionImage_ZEBRAANGELFISH')==0 and #widgets('FishSymbol_ZEBRAANGELFISH')==1,'missing verified image truthful distinct diamond fallback');h:SetAttribute('TT_VerifiedCollectionPreview',true)
 s.Panel='Animals';s.Model.SelectedSpecimen=nil;s.AnimalPage=1;s.AnimalFilter='All';s.AnimalSpecies='All';s.AnimalWater='All';s.AnimalRarity='All'
 model:setContext({OwnPlot=true,NearTankId='TankStarterA'})
 shot('collection_zebra_animals_landscape',844,390);check(#widgets('CollectionImage_ZEBRAANGELFISH')==1 and #widgets('Details')==1,'actual stored item uses verified image')
 click('Details',receipt.SpecimenId);shot('collection_zebra_specimen_detail_landscape',844,390);check(textContains('Zebra Angelfish') and textContains('2.4 kg')and textContains('Sale: 8,300 Coins')and textContains('Display · est. aquarium gain +20 Coins/s'),'real extension specimen action detail, mass/price and possible display gain')
 check(button('ExhibitHere')~=nil,'actual compatible tank action');local before=#s.Commands;click('ExhibitHere');check(#s.Commands==before+1 and s.Commands[#s.Commands].Action=='Exhibit'and s.Commands[#s.Commands].Data.SpecimenId==receipt.SpecimenId,'actual exact stored specimen callback')
 check(Creature.ZebraEnabled==false,'fixture leaves release disabled')
end
if process.args[1]then fs.writeFile(process.args[1],serde.encode('json',shots))end
print('V12 collection UI authoritative rows, callbacks and geometry checks:',n,'fixtures:',(function()local total=0;for _ in pairs(shots)do total+=1 end;return total end)())
do
 local rare=Profile.New(16,now)
 local ok,res=Rules.SecureSpecimen(rare,'BRISTLEBACK','Small','GUPPY-01',1,'Secure',now)
 assert(ok,tostring(res))
 assert(Rules.Unload(rare,now+10))
 assert(Rules.ApplyOwner(rare,'Exhibit',{SpecimenId=res.SpecimenId,TankId='TankStarterA'},now+11))
 local coins=rare.Coins
 for _=1,2 do assert(Rules.ApplyOwner(rare,'Feature',{SpecimenId=res.SpecimenId},now+12))end
 assert(rare.Quests.Achievements.Counters.FeaturedRare==2 and rare.Coins==coins)
end
