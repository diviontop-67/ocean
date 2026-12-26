--!nonstrict
-- All menu content is derived from the actual private owner/public visitor DTOs
-- and shared catalogs. No optimistic inventory, rewards or gear grants.
local T=require(script.Parent.OverhaulUITheme)
local U=require(script.Parent.OverhaulUIModel)
local P=T.Colors
local V={}
local function pretty(s)if type(s)~='string' then return '—' end;return (s:gsub('(%l)(%u)','%1 %2'):gsub('_',' '))end
local function ordered(map)local out={};for k in pairs(map or {})do table.insert(out,k)end;table.sort(out);return out end
local function block(parent,h,name)
 local o=T.panel(parent,name or 'Card');o.Size=UDim2.new(1,-2,0,h);o.LayoutOrder=#parent:GetChildren();return o
end
local function title(p,text,size,y)
 local o=T.label(p,text,size or 18,{Bold=true});o.Position=UDim2.fromOffset(14,y or 6);o.Size=UDim2.new(1,-28,0,28);return o
end
local function desc(p,text,y,h,color)
 local o=T.label(p,text,14,{Wrap=true,Color=color or P.Muted});o.Position=UDim2.fromOffset(14,y or 36);o.Size=UDim2.new(1,-28,0,h or 35);return o
end
local function header(parent,a,b)
 local f=T.make('Frame',parent,{BackgroundTransparency=1,BorderSizePixel=0,Size=UDim2.new(1,-2,0,if b then 58 else 36),LayoutOrder=#parent:GetChildren(),ZIndex=4});title(f,a,21,0);if b then desc(f,b,27,30)end;return f
end
local function note(parent,a,b,clr)local extra=T.textExtra();local f=block(parent,(if b then 90 else 52)+extra*2);title(f,a,17,5);if b then desc(f,b,34+extra,48+extra,clr)end;return f end
local function button(p,name,label,enabled,fn,style,x,y,w,h)
 local b=T.button(p,name,label,style or 'primary',nil,fn);b.Object.Position=UDim2.new(x or 0,if x then 4 else 14,0,y or 0);b.Object.Size=UDim2.new(w or 1,if w then -8 else -28,0,h or 46);b:set(label,enabled,style);return b.Object
end
local function row(parent,name,detail,action,enabled,fn,style)
 local extra=T.textExtra();local f=block(parent,(if action then 126 else 78)+extra*2,name);title(f,name,18);desc(f,detail,35+extra,38+extra)
 if action then button(f,'Action',action,enabled,fn,style,nil,79+extra*2,nil,44)end;return f
end
local function owner(s,action,data)return function()s:owner(action,data)end end
local function selectionKey(s)
 return table.concat({tostring(s.QuestKind),tostring(s.AnimalFilter),tostring(s.AnimalPage),tostring(s.Model.SelectedSpecimen),tostring(s.Model.SelectedSlot),tostring(s.SaleConfirm),tostring(s.SkipConfirm),tostring(s.DecorSocket),tostring(s.ShowFullAnimals)},'|')
end
local function redraw(s,fn)return function()local before=selectionKey(s);fn();if before~=selectionKey(s) then s:uiCue('UI.Select')end;s:refreshModal()end end
local function realOwner(s,action,payload)return s.Model:canOwnerAction(action,payload) and s.Model.Pending==nil and type(s.Actions.owner)=='function' end
local function species(s,id)return s.Catalog and s.Catalog.Species and s.Catalog.Species[id] end
local function speciesName(s,id)local d=species(s,id);return d and d.Name or pretty(id)end
local function requirements(rows)
 local parts={}
 for _,d in ipairs(rows or {})do local name=pretty(d.Id or d.Kind);if d.Current~=nil and d.Required~=nil then name=name.." "..tostring(d.Current).."/"..tostring(d.Required)end;table.insert(parts,name)end
 return table.concat(parts," · ")
end
local function wallet(s,cost)return type(cost)=='number' and s.Model.Private and type(s.Model.Private.Coins)=='number' and s.Model.Private.Coins>=cost end
local function artClone(template,world)
 if not template or not (template:IsA('Model') or template:IsA('BasePart')) then return nil end
 local clone=template:Clone()
 if clone:IsA('BasePart') then local m=T.make('Model',world,{Name='PreviewModel'});clone.Parent=m;clone=m else clone.Parent=world end
 local parts=0
 for _,d in ipairs(clone:GetDescendants())do
  if d:IsA('Script') or d:IsA('LocalScript') or d:IsA('ModuleScript') then d:Destroy()
  elseif d:IsA('BasePart') then parts+=1;d.Anchored=true;d.CanCollide=false;d.CanTouch=false;d.CanQuery=false end
 end
 if parts==0 then clone:Destroy();return nil end
 return clone
end
local function thumbnail(s,parent,id,x,y,size,discovered)
 local shell=T.make('Frame',parent,{Name='SpecimenMedallion',Position=UDim2.fromOffset(x,y),Size=UDim2.fromOffset(size,size),BackgroundColor3=P.Foam,BorderSizePixel=0,ZIndex=5});T.round(shell,12);T.edge(shell,P.Edge,1,.3)
 local template=discovered and type(s.Actions.getCreatureTemplate)=='function' and s.Actions.getCreatureTemplate(id) or nil
 if template then
  local v=T.make('ViewportFrame',shell,{Name='SpeciesPreview_'..id,BackgroundTransparency=1,Size=UDim2.fromScale(1,1),Ambient=Color3.fromRGB(145,183,187),LightColor=P.White,LightDirection=Vector3.new(-.7,-1,-.6),ZIndex=6});T.round(v,12)
  local world=T.make('WorldModel',v,{Name='PreviewWorld'});local clone=artClone(template,world)
  if clone then local cf,bounds=clone:GetBoundingBox();clone:PivotTo(CFrame.new(-cf.Position)*clone:GetPivot());local cam=T.make('Camera',v,{FieldOfView=33});local radius=math.max(bounds.X,bounds.Y,bounds.Z,.5);cam.CFrame=CFrame.lookAt(Vector3.new(radius*.12,radius*.20,radius*2),Vector3.new());v.CurrentCamera=cam;return shell end
  v:Destroy()
 end
 local ic=T.icon(shell,'Fish',if discovered then P.Teal else P.Steel);ic.Position=UDim2.fromScale(.18,.18);ic.Size=UDim2.fromScale(.64,.64);return shell
end
local function allQuests(s,body)
 local p=s.Model.Private;if not p or type(p.Quests)~='table' then note(body,'Quest log unavailable','Wait for your private collection profile.');return end
 local kind=s.QuestKind or 'Daily';local complete,ready,total=0,0,0;for _,q in ipairs(p.Quests[kind] or {})do total+=1;if (q.Progress or 0)>=(q.Goal or 1) then complete+=1;if not q.Claimed then ready+=1 end end end;header(body,'Your expeditions',tostring(complete)..' / '..tostring(total)..' completed'..(if ready>0 then ' · '..ready..' ready to claim' else ''))
 local tutorial=s.Model:tutorial();if tutorial then row(body,'First expedition · '..tutorial.Step..' / '..tutorial.Total,tutorial.Title,if tutorial.CanSkip then (if s.SkipConfirm then 'CONFIRM SKIP' else 'SKIP TUTORIAL…') else nil,tutorial.CanSkip and realOwner(s,'SkipTutorial'),if s.SkipConfirm then owner(s,'SkipTutorial',{})else redraw(s,function()s.SkipConfirm=true end),'paper')end
 local tabs=block(body,56);for i,k in ipairs({'Daily','Weekly','Achievements'})do button(tabs,k,k,true,redraw(s,function()s.QuestKind=k end),if kind==k then 'primary' else 'paper',(i-1)/3,6,1/3,44)end
 for _,q in ipairs(p.Quests[kind] or {})do
  local f=block(body,138,q.Id);title(f,q.Name,17);local progress=math.max(0,math.min(q.Progress or 0,q.Goal or 0));desc(f,string.format('%d / %d    •    %s',progress,q.Goal or 0,if (q.Coins or 0)>0 then U.coins(q.Coins)..' Coins' else tostring(q.XP or 0)..' aquarium XP'),34,26)
  local b=T.bar(f,'Progress',P.Teal,9);b.Object.Position=UDim2.fromOffset(14,65);b.Object.Size=UDim2.new(1,-28,0,9);b:set(if (q.Goal or 0)>0 then progress/q.Goal else 0)
  button(f,'Claim',if q.Claimed then 'CLAIMED' elseif progress>=q.Goal then 'CLAIM REWARD' else 'IN PROGRESS',not q.Claimed and progress>=q.Goal and realOwner(s,'ClaimQuest'),owner(s,'ClaimQuest',{Kind=kind,PeriodKey=q.PeriodKey,QuestId=q.Id}),'gold',nil,84,nil,44)
 end
end
local function index(s,body)
 local p=s.Model.Private;header(body,'Discovery index','Species recorded in your collection.')
 if p and p.Trophies and p.Trophies.MiremawKeeper then note(body,'Miremaw Keeper','Trophy earned after a successful return.',P.GoldDark)end
 if not p or type(p.FishIndex)~='table' then note(body,'Your index is loading');return end
 for _,id in ipairs(ordered(s.Catalog and s.Catalog.Species or {}))do local d=species(s,id);local e=p.FishIndex[id]
  local f=block(body,88,id);thumbnail(s,f,id,14,14,60,e~=nil)
  local l=T.label(f,if e then d.Name else 'Undiscovered species',18,{Bold=true});l.Position=UDim2.fromOffset(78,10);l.Size=UDim2.new(1,-90,0,28)
  local sub=T.label(f,if e then string.format('%s • %s • %s',d.Water,d.Rarity,tostring(e.BestSize or 'Discovered')) else 'Explore its habitat to discover it',14,{Wrap=true,Color=P.Muted});sub.Position=UDim2.fromOffset(78,40);sub.Size=UDim2.new(1,-90,0,38)
 end
end
local function plots(s,body)
 header(body,'The harbor','Six shared-island plots. Other aquariums are visit-only.')
 local rows=s.Model.PublicPlots;if not rows then note(body,'Finding neighboring aquariums…');return end
 for _,p in ipairs(rows)do
  local mine=p.OwnerUserId==s.UserId;local name=if p.Occupied then p.Name else 'Available plot';local tanks=0;local featured=nil
  for _,t in pairs(p.Tanks or {})do if t.Specimen then tanks+=1;if t.Specimen.Featured then featured=t.Specimen.SpeciesId end end end
  local detail=if p.Occupied then (if mine then 'YOUR AQUARIUM' else 'VISITOR ACCESS')..'  •  '..tanks..' exhibits'..(featured and ('  •  '..speciesName(s,featured)) or '') elseif p.Loading then 'Opening soon' else 'Unoccupied'
  row(body,name,detail,if mine then 'FIND HOME' else 'FIND PLOT '..p.PlotId,p.Occupied and type(s.Actions.visit)=='function',function()s:visit(p.PlotId)end,if mine then 'primary' else 'paper')
 end
end
local function animals(s,body)
 local p=s.Model.Private;local a=p and p.Aquarium
 if not a then note(body,'Collection unavailable');return end
 local tutorial=s.Model:tutorial();local near=s.Model.Context.NearTankId
 if tutorial and (tutorial.Id=='Choose' or (tutorial.Id=='Income' and tutorial.Target=='OwnAquarium')) and near and not s.ShowFullAnimals then
  local tank=a.Tanks[near];local selected=nil
  if tank and not tank.SpecimenId then for _,e in ipairs(U.specimens(p))do if e.Location=='Stored' and s.Catalog.Compatible(e.SpeciesId,e.SizeClass,near,tank.WaterType) then selected=e;break end end end
  if selected then
   header(body,'Exhibit your fish',nil);local f=block(body,144,selected.Id);thumbnail(s,f,selected.SpeciesId,12,10,70,true);local name=T.label(f,speciesName(s,selected.SpeciesId),20,{Bold=true});name.Position=UDim2.fromOffset(94,7);name.Size=UDim2.new(1,-106,0,40);local sub=T.label(f,selected.SizeClass..' · '..selected.Rarity,15,{Color=P.Muted});sub.Position=UDim2.fromOffset(94,44);sub.Size=UDim2.new(1,-106,0,30)
   button(f,'TutorialExhibit','EXHIBIT FISH',realOwner(s,'Exhibit',{SpecimenId=selected.Id,TankId=near}),owner(s,'Exhibit',{SpecimenId=selected.Id,TankId=near}),'gold',nil,88,nil,48)
   local other=block(body,56);button(other,'AllFish','VIEW COLLECTION',true,redraw(s,function()s.ShowFullAnimals=true end),'paper',nil,6,nil,44);return
  end
 end
 header(body,'Animals','Exhibit, store and manage your own collected specimens.')
 local filter=s.AnimalFilter or 'All';local filters=block(body,56)
 for i,k in ipairs({'All','Stored','Exhibited','Pod'})do button(filters,k,k,true,redraw(s,function()s.AnimalFilter=k;s.AnimalPage=1;s.Model.SelectedSpecimen=nil;s.SaleConfirm=nil end),if filter==k then 'primary' else 'paper',(i-1)/4,6,1/4,44)end
 local page=U.animalPage(p,filter,s.AnimalPage,s.Model.SelectedSpecimen);s.AnimalPage=page.Page;s.Model.SelectedSpecimen=page.Selected
 if page.Pages>1 then
  local controls=block(body,56,'CollectionPagination');button(controls,'PreviousPage','‹ PREV',page.Page>1,redraw(s,function()s.Model.SelectedSpecimen=nil;s.AnimalPage=math.max(1,page.Page-1)end),'paper',0,6,.30,44)
  local label=T.label(controls,tostring(page.Page)..' / '..tostring(page.Pages)..' · '..tostring(page.Total),14,{Bold=true,X=Enum.TextXAlignment.Center});label.Name='PageLabel';label.Position=UDim2.new(.30,2,0,6);label.Size=UDim2.new(.40,-4,0,44)
  button(controls,'NextPage','NEXT ›',page.Page<page.Pages,redraw(s,function()s.Model.SelectedSpecimen=nil;s.AnimalPage=math.min(page.Pages,page.Page+1)end),'paper',.70,6,.30,44)
 end
 for _,e in ipairs(page.Items)do
  local f=block(body,140,e.Id);thumbnail(s,f,e.SpeciesId,12,10,70,true)
  local name=T.label(f,speciesName(s,e.SpeciesId)..(e.Favourite and '  ★' or ''),18,{Bold=true});name.Position=UDim2.fromOffset(86,6);name.Size=UDim2.new(1,-98,0,30)
  local sub=T.label(f,e.Rarity..' • '..e.SizeClass..' • '..e.WaterType..' • '..tostring(e.Location),13,{Wrap=true,Color=T.Rarity[e.Rarity] or P.Muted});sub.Position=UDim2.fromOffset(88,34);sub.Size=UDim2.new(1,-100,0,29)
  local info=T.label(f,(if e.SaleCoins then U.coins(e.SaleCoins)..' Coins' else 'Collection specimen')..(if e.AttractionPoints then ' · '..e.AttractionPoints..' attraction' else '')..(if e.MassKg then string.format(' · %.1fkg',e.MassKg) else ''),12,{Bold=true,Color=P.Muted,Wrap=true});info.Position=UDim2.fromOffset(88,64);info.Size=UDim2.new(1,-100,0,24)
  local detail=redraw(s,function()s.Model.SelectedSpecimen=if s.Model.SelectedSpecimen==e.Id then nil else e.Id;s.SaleConfirm=nil end)
  local tankId=s.Model.Context.NearTankId;local tank=tankId and a.Tanks[tankId]
  local exhibit=e.Location=='Stored' and tank and not tank.SpecimenId and s.Catalog.Compatible(e.SpeciesId,e.SizeClass,tankId,tank.WaterType) and realOwner(s,'Exhibit',{SpecimenId=e.Id,TankId=tankId})
  local store=e.Location=='Exhibited' and realOwner(s,'Store',{SpecimenId=e.Id})
  button(f,'Details',if e.Count>1 then 'DETAILS ×'..tostring(e.Count) else 'DETAILS',true,detail,'paper',if exhibit or store then 0 else nil,90,if exhibit or store then .5 else nil,44)
  if exhibit then button(f,'QuickExhibit','EXHIBIT',true,owner(s,'Exhibit',{SpecimenId=e.Id,TankId=tankId}),'gold',.5,90,.5,44)elseif store then button(f,'QuickStore','STORE',true,owner(s,'Store',{SpecimenId=e.Id}),'primary',.5,90,.5,44)end
  if s.Model.SelectedSpecimen==e.Id then
   if e.Location=='Pod' then note(body,'Still in a capture pod','Return and unload your submarine at the dock first.')else
    for _,tankId in ipairs(ordered(a.Tanks))do local tank=a.Tanks[tankId];local compat=s.Catalog.Compatible(e.SpeciesId,e.SizeClass,tankId,tank.WaterType)
     if compat and (not tank.SpecimenId or tank.SpecimenId==e.Id) then row(body,pretty(tankId),tank.WaterType..'  •  '..tank.SizeClass,if tank.SpecimenId==e.Id then 'CURRENT EXHIBIT' else 'EXHIBIT HERE',realOwner(s,'Exhibit',{SpecimenId=e.Id,TankId=tankId}) and tank.SpecimenId~=e.Id,owner(s,'Exhibit',{SpecimenId=e.Id,TankId=tankId}))end
    end
    if e.Location=='Exhibited' then row(body,'Exhibit actions','Keep this specimen in storage or make it your attraction centerpiece.', 'STORE SPECIMEN',realOwner(s,'Store',{SpecimenId=e.Id}),owner(s,'Store',{SpecimenId=e.Id}),'paper');row(body,'Featured specimen','Highlight it for harbor visitors.',if a.FeaturedSpecimenId==e.Id then 'FEATURED' else 'FEATURE THIS',a.FeaturedSpecimenId~=e.Id and realOwner(s,'Feature',{SpecimenId=e.Id}),owner(s,'Feature',{SpecimenId=e.Id}))end
    row(body,'Favorite','Protect and identify a favorite specimen.',if e.Favourite then 'REMOVE FAVORITE' else 'FAVORITE',realOwner(s,'FavouriteSpecimen'),owner(s,'FavouriteSpecimen',{SpecimenId=e.Id,Favourite=not e.Favourite}),'paper')
    if type(e.SaleCoins)=='number' and e.SaleCoins>0 then
     local confirm=s.SaleConfirm==e.Id;local warn=e.Rarity=='Rare' or e.Favourite or a.FeaturedSpecimenId==e.Id
     row(body,if confirm then 'Confirm permanent sale' else 'Sell specimen',U.exactCoins(e.SaleCoins)..' Coins · '..(if warn then 'Rare, favored or featured specimen' else 'Removes the specimen from your collection'),if confirm then 'CONFIRM SALE' else 'SELL…',realOwner(s,'Sell'),if confirm then owner(s,'Sell',{SpecimenId=e.Id,Confirm=true}) else redraw(s,function()s.SaleConfirm=e.Id end),'danger')
     if confirm then row(body,'Keep your specimen','Cancel this sale.','CANCEL',true,redraw(s,function()s.SaleConfirm=nil end),'paper')end
    end
   end
  end
 end
 if page.Total==0 then note(body,'No specimens here','Capture fish, then unload at your dock to start a collection.')end
end
local function roomExpansion(s,body,id,withBack)
 local p=s.Model.Private;local a=p and p.Aquarium;local r=s.Catalog.Rooms[id];local req=p and p.RoomRequirements and p.RoomRequirements[id]
 if not (p and a and r and req) then note(body,'Expansion loading','Wait for your aquarium data.');return end
 local name=pretty(id);local price=req.Cost or r.Cost
 header(body,name,'Aquarium level '..tostring(req.Level or r.Level)..' · '..tostring(#r.Tanks)..' new tank sockets')
 if req.Owned then note(body,'Already built');return end
 if req.Preview or r.Preview then note(body,'Future expansion');return end
 if #req.Missing>0 then note(body,'Requirements',requirements(req.Missing));return end
 local can=req.CanBuy==true and wallet(s,price) and realOwner(s,'BuyRoom',{RoomId=id})
 if req.WaterChoice==true then
  note(body,'Choose the water',U.exactCoins(price)..' Coins · Select a single water type for your new dome.')
  for _,water in ipairs(req.WaterTypes or {})do row(body,water,'Build '..name..' · '..U.exactCoins(price)..' Coins','BUILD '..string.upper(water),can,function()if realOwner(s,'BuyRoom',{RoomId=id,WaterType=water}) and s:owner('BuyRoom',{RoomId=id,WaterType=water}) then s:open('Build')end end,'gold')end
 else
  row(body,name,U.exactCoins(price)..' Coins · One-time expansion','CONFIRM '..U.exactCoins(price),can,function()if s:owner('BuyRoom',{RoomId=id}) then s:open('Build')end end,'gold')
 end
 if not can then note(body,'Unavailable',if not wallet(s,price) then 'Earn more Coins' else 'Speak to your Aquarium Contractor')end
 if withBack then row(body,'Other upgrades',nil,'BACK',true,function()s:open('Build',true)end)end
end
local function expansion(s,body)
 if s.ExpansionTank then
  local id=s.ExpansionTank;local p=s.Model.Private;local a=p and p.Aquarium;local tank=a and a.TankRequirements and a.TankRequirements[id]
  if not tank then note(body,'Tank unavailable');return end
  header(body,'New tank',pretty(id)..' · '..U.exactCoins(tank.Cost)..' Coins')
  row(body,'Install tank','Permanent tank socket · Level '..tostring(tank.Level),'CONFIRM '..U.exactCoins(tank.Cost),tank.CanBuy==true and not tank.Owned and wallet(s,tank.Cost) and realOwner(s,'BuyTank',{TankId=id}),function()if s:owner('BuyTank',{TankId=id}) then s:open('Build')end end,'gold')
  return
 end
 roomExpansion(s,body,s.ExpansionRoom,true)
end
local function purchase(s,body)
 local d=s.Purchase;local p=s.Model.Private;if not d or not p then note(body,'Purchase unavailable');return end
 local valid=false
 if d.Action=='BuyFrame' then
  local req=p.FrameRequirements and p.FrameRequirements[d.Payload.FrameId];local def=s.Catalog.Frames[d.Payload.FrameId]
  valid=def~=nil and def.Price==d.Price and (not req or (req.Unlocked==true and not req.Owned)) and wallet(s,d.Price) and realOwner(s,d.Action,d.Payload)
 elseif d.Action=='BuyAccreditation' then
  local q=p.Aquarium and p.Aquarium.AccreditationView
  valid=q~=nil and q.CanBuy==true and q.Cost==d.Price and q.NextTier==d.Payload.ExpectedTier and wallet(s,d.Price) and realOwner(s,d.Action,d.Payload)
 end
 header(body,d.Title or d.Payload.FrameId,if d.Action=='BuyFrame' then 'One submarine · Permanent ownership' else 'Permanent aquarium accreditation')
 row(body,U.exactCoins(d.Price)..' Coins','Balance '..U.exactCoins(p.Coins),'CONFIRM PURCHASE',valid,function()s:commitPurchase()end,'gold')
 row(body,'Keep your Coins',nil,'BACK',true,function()s.Purchase=nil;s:open(d.Back,true)end)
end
local accreditation
local function build(s,body)
 local p=s.Model.Private;local a=p and p.Aquarium;if not a then return end
 local tutorial=s.Model:tutorial();if tutorial and tutorial.Id=='Upgrade' and (tutorial.Target=='OwnAquariumContractor' or tutorial.Target=='OwnBuildTerminal') and s.Model:merchantValid('AquariumContractor') then
  local room=p.RoomRequirements and p.RoomRequirements.ReefWing;local tank=a.TankRequirements and a.TankRequirements.TankStarterC;local f
  if room and room.CanBuy then f=row(body,'Open Reef Wing',U.coins(room.Cost)..' Coins','OPEN REEF WING',realOwner(s,'BuyRoom',{RoomId='ReefWing'}),owner(s,'BuyRoom',{RoomId='ReefWing'}),'gold')elseif tank and tank.CanBuy then f=row(body,'Buy a tank',U.coins(tank.Cost)..' Coins','INSTALL TANK',realOwner(s,'BuyTank',{TankId='TankStarterC'}),owner(s,'BuyTank',{TankId='TankStarterC'}),'gold')end
  if f then local b=f:FindFirstChild('Action');if b then b.Name='TutorialUpgrade'end end
 end
 header(body,'Aquarium contractor','Unlock room modules, tanks and decoration sockets.');accreditation(s,body,a,true)
 for _,id in ipairs({'StarterHall','ReefWing','RiverGallery','BrineGallery','DeepDome','ApexHall'})do local r=s.Catalog.Rooms[id];local own=a.Rooms and a.Rooms[id];if r then
  local req=p.RoomRequirements and p.RoomRequirements[id]
  local why=if own then 'Unlocked' elseif r.Preview then 'Future room preview' elseif req and #req.Missing>0 then requirements(req.Missing) elseif not req and a.Level<r.Level then 'Aquarium level '..r.Level..' required' elseif r.Boss then 'Requires the Miremaw milestone' else nil
  row(body,pretty(id),#r.Tanks..' tank sockets • '..(why or U.coins(r.Cost)..' Coins'),if own then 'OPEN' elseif why then 'LOCKED' else 'BUILD · '..U.coins(r.Cost),not why and (not req or req.CanBuy==true) and wallet(s,r.Cost) and realOwner(s,'BuyRoom',{RoomId=id}),function()s.ExpansionRoom=id;s.ExpansionTank=nil;s:open('Expansion',true)end)
 end end
 local tankReq=a.TankRequirements
 if type(tankReq)=='table' and next(tankReq) then
  header(body,'Optional tanks','Expand an actual included room socket, or remove an empty optional tank.')
  for _,id in ipairs(ordered(tankReq))do local d=tankReq[id];row(body,pretty(id),pretty(d.RoomId)..' · '..U.coins(d.Cost)..' Coins · '..(if d.Owned then 'Installed' else 'Level '..d.Level),if d.Owned then (if d.CanRemove then 'REMOVE EMPTY TANK' else 'OCCUPIED') else 'INSTALL TANK',realOwner(s,if d.Owned then 'RemoveTank' else 'BuyTank',{TankId=id}) and (if d.Owned then d.CanRemove else d.CanBuy),owner(s,if d.Owned then 'RemoveTank' else 'BuyTank',{TankId=id}),if d.Owned then 'paper' else 'gold')end
 end
 header(body,'Decoration sockets','Choose a real unlocked socket and a decoration to place.')
 for _,id in ipairs(ordered(s.Catalog.DecorationSockets))do local room=s.Catalog.DecorationSockets[id];if a.Rooms and a.Rooms[room] then
  local d=a.Decorations and a.Decorations[id];local f=block(body,120,id);title(f,pretty(id),16);desc(f,d and (pretty(d.DecorId)..' • '..tostring(d.Rotation)..'°') or 'Empty socket',34,28)
  button(f,'Pick',if s.DecorSocket==id then 'SELECTED' else 'CHOOSE SOCKET',true,redraw(s,function()s.DecorSocket=if s.DecorSocket==id then nil else id end),'paper',nil,70,nil,44)
  if s.DecorSocket==id then
   if d then row(body,'Rotate decoration','Current rotation '..d.Rotation..'°','ROTATE 90°',realOwner(s,'RotateDecoration',{SocketId=id}),owner(s,'RotateDecoration',{SocketId=id,Rotation=(d.Rotation+90)%360}));row(body,'Remove decoration','This does not refund Coins.','REMOVE',realOwner(s,'RemoveDecoration',{SocketId=id}),owner(s,'RemoveDecoration',{SocketId=id}),'danger')
   else for _,did in ipairs(ordered(s.Catalog.Decorations))do local def=s.Catalog.Decorations[did];row(body,def.Name,(def.Theme or 'Harbor decor')..' • '..U.coins(def.Price)..' Coins','PLACE',wallet(s,def.Price) and realOwner(s,'BuyDecoration',{SocketId=id}),owner(s,'BuyDecoration',{SocketId=id,DecorId=did,Rotation=0}))end end
  end
 end end
end
local function supplies(s,body)
 local p=s.Model.Private;local a=p and p.Aquarium;if not a then return end
 header(body,'Supplies','Optional treats briefly boost attraction. Your fish never need paid upkeep.')
 local t=s.Catalog.Treat;row(body,'Visitor treat',tostring(a.Treats or 0)..' owned • '..t.Seconds..'s effect • '..U.coins(t.Price)..' Coins','BUY ONE',wallet(s,t.Price) and (a.Treats or 0)<t.MaxOwned and realOwner(s,'BuyTreat'),owner(s,'BuyTreat',{}))
 for _,e in ipairs(U.specimens(p))do if e.Location=='Exhibited' then local expiry=a.TreatUntil and a.TreatUntil[e.Id];local active=type(expiry)=='number' and expiry>s:now();row(body,speciesName(s,e.SpeciesId),if active then 'Attraction boost active' else 'Exhibited specimen',if active then 'ACTIVE' else 'GIVE TREAT',not active and (a.Treats or 0)>0 and realOwner(s,'UseTreat',{SpecimenId=e.Id}),owner(s,'UseTreat',{SpecimenId=e.Id}))end end
end
accreditation=function(s,body,a,atContractor)
 local q=a.AccreditationView;if type(q)~='table' or type(q.Tier)~='number' then return end
 header(body,'Aquarium accreditation',q.Name..' · '..tostring(q.Tier)..' / '..tostring(q.MaxTier))
 note(body,U.exactCoins(q.Ticket)..' Coins / visitor','Earn higher admission through a developed aquarium.')
 if not q.NextTier then return end
 local missing={};for _,d in ipairs(q.Missing or {})do table.insert(missing,pretty(d.Kind)..'  '..U.exactCoins(d.Current)..' / '..U.exactCoins(d.Required))end
 local info=U.exactCoins(q.Cost)..' Coins · '..U.exactCoins(q.NextTicket)..' per visitor'
 if atContractor then row(body,q.NextName,info,if q.CanBuy then 'UPGRADE' else 'LOCKED',q.CanBuy==true and wallet(s,q.Cost) and realOwner(s,'BuyAccreditation'),function()s:confirmPurchase('BuyAccreditation',{ExpectedTier=q.NextTier},q.Cost,q.NextName,'Build')end,'gold')else row(body,q.NextName,info,'FIND CONTRACTOR',type(s.Actions.guideStation)=='function',function()if s.Actions.guideStation('Merchant','AquariumContractor')~=false then s:open(nil,true)end end,'paper')end
 if #missing>0 then local card=block(body,44+#missing*24,'AccreditationRequirements');title(card,'Next tier requirements',17);for i,line in ipairs(missing)do desc(card,line,34+(i-1)*24,22)end end
end
local function manage(s,body)
 local p=s.Model.Private;local a=p and p.Aquarium;if not a then return end
 header(body,a.Name or 'My aquarium','Your harbor attraction · private owner tools.')
 note(body,'Level '..tostring(a.Level or '—')..'  •  '..tostring(a.XP or '—')..' XP',tostring(a.VisitorsToday or '—')..' visitors today • '..tostring(a.VisitorsPerMin or '—')..'/min • '..tostring(a.CoinsPerMin or '—')..' Coins/min')
 row(body,'Collection register',U.coins(a.UnclaimedCoins)..' Coins waiting', 'COLLECT',s.Model.Context.NearRegister==true and (a.UnclaimedCoins or 0)>0 and realOwner(s,'CollectIncome'),owner(s,'CollectIncome',{}),'gold');accreditation(s,body,a,false)
 local f=block(body,142,'Rename');title(f,'Aquarium name');local field=T.make('TextBox',f,{Name='NameField',Text=a.Name or '',PlaceholderText='Choose a name',TextColor3=P.Ink,PlaceholderColor3=P.Muted,BackgroundColor3=P.White,Font=Enum.Font.BuilderSansMedium,TextSize=16,ClearTextOnFocus=false,Position=UDim2.fromOffset(14,38),Size=UDim2.new(1,-28,0,44),ZIndex=5,TextXAlignment=Enum.TextXAlignment.Left});T.round(field,12);T.edge(field,P.Edge)
 button(f,'Rename','SAVE NAME',realOwner(s,'RenameAquarium'),function()local n=field.Text:sub(1,40);if #n>0 then s:owner('RenameAquarium',{Name=n})end end,'primary',nil,90,nil,44)
end
local function visit(s,body)
 local p=s.Model.ViewedPlot;if not p then return end
 header(body,p.Name,'VISITOR MODE · Browse exhibits. Only the owner can change them.')
 if p.TrophyTitle then note(body,p.TrophyTitle,'Owner trophy',P.GoldDark)end;if p.AccreditationName then note(body,p.AccreditationName,'Aquarium accreditation')end
 if p.VisitorsPerMin then note(body,tostring(p.VisitorsPerMin)..' visitors/min','Public aquarium activity')end
 for _,id in ipairs(ordered(p.Tanks))do local t=p.Tanks[id];local d=t.Specimen
  local f=block(body,96,id);thumbnail(s,f,d and d.SpeciesId or '',12,12,70,d~=nil)
  local name=T.label(f,if d then speciesName(s,d.SpeciesId) else pretty(id),18,{Bold=true});name.Position=UDim2.fromOffset(94,8);name.Size=UDim2.new(1,-106,0,30)
  local text=T.label(f,(d and d.Featured and 'FEATURED  •  ' or '')..tostring(t.WaterType)..'  •  '..(d and (d.SizeClass..' specimen') or 'No exhibit'),14,{Wrap=true,Color=if d and d.Featured then P.GoldDark else P.Muted});text.Position=UDim2.fromOffset(94,39);text.Size=UDim2.new(1,-106,0,46)
 end
end
local function viewport(s,p,frameId)
 local v=T.make('ViewportFrame',p,{Name='FramePreview_'..frameId,BackgroundTransparency=1,Position=UDim2.fromScale(0,0),Size=UDim2.fromScale(1,1),Ambient=Color3.fromRGB(145,196,205),LightColor=Color3.fromRGB(255,245,215),LightDirection=Vector3.new(-.7,-1,-.6),ZIndex=5});T.round(v,16)
 local template=type(s.Actions.getFrameTemplate)=='function' and s.Actions.getFrameTemplate(frameId) or nil
 if not template or not (template:IsA('Model') or template:IsA('BasePart')) then v:Destroy();local ico=T.icon(p,'Sub',P.Teal);ico.Position=UDim2.new(.5,-40,.5,-48);ico.Size=UDim2.fromOffset(80,70);local msg=T.label(p,'3D model not loaded',14,{Color=P.Muted,X=Enum.TextXAlignment.Center});msg.Position=UDim2.new(0,0,1,-32);msg.Size=UDim2.new(1,0,0,28);return end
 local world=T.make('WorldModel',v,{Name='PreviewWorld'});local clone=artClone(template,world);if not clone then v:Destroy();return end
 local mounted=nil;if s.Model.Private and type(s.Actions.attachHangarPreview)=='function' then mounted=s.Actions.attachHangarPreview(clone,frameId,s.Model.Private.Gear,s.Model.SelectedSlot or 1)end
 local cf,size=clone:GetBoundingBox();clone:PivotTo(CFrame.new(-cf.Position)*clone:GetPivot());local cam=T.make('Camera',v,{FieldOfView=38});v.CurrentCamera=cam
 local radius=math.max(size.X,size.Y,size.Z,1);local a,elevation,distance=.65,.28,1.57
 local function angle()cam.CFrame=CFrame.lookAt(Vector3.new(math.sin(a)*math.cos(elevation)*radius*distance,math.sin(elevation)*radius*distance,math.cos(a)*math.cos(elevation)*radius*distance),Vector3.new())end
 angle();local orbit=T.button(p,'RotatePreview','','hud','RollRight',function()a=(a+math.pi/3)%(2*math.pi);angle();s:uiCue('UI.Select')end);orbit.Object.Position=UDim2.new(1,-54,0,8);orbit.Object.Size=UDim2.fromOffset(44,44);orbit.Object.ZIndex=8;orbit.Text.Visible=false;orbit.Icon.Position=UDim2.fromScale(.20,.20);orbit.Icon.Size=UDim2.fromScale(.60,.60);orbit.Icon.ZIndex=9;for _,d in ipairs(orbit.Icon:GetDescendants())do if d:IsA('GuiObject') then d.ZIndex+=5 end end
 local function zoom(delta)distance=math.clamp(distance+delta,1.10,3.2);angle()end
 for _,d in ipairs({{'ZoomOut','−',.20,0,8},{'ZoomIn','+',-.20,1,-52}})do local btn=T.button(p,d[1],d[2],'hud',nil,function()local before=distance;zoom(d[3]);if distance~=before then s:uiCue('UI.Select')end end);btn.Object.Position=UDim2.new(d[4],d[5],1,-52);btn.Object.Size=UDim2.fromOffset(44,44);btn.Object.ZIndex=8;btn.Text.ZIndex=10;btn.Text.TextSize=22 end
 -- Drag rotates the actual Viewport camera, never the gameplay camera.
 -- Own these two temporary input connections and tear them down whenever
 -- the modal is rebuilt/closed, including device changes and crash.
 local UIS=game:GetService('UserInputService');local dragging=nil;local pos=nil;v.Active=true
 local connections={};local function connect(sig,fn)table.insert(connections,sig:Connect(fn))end
 connect(v.InputBegan,function(input)if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then dragging=input;pos=input.Position end end)
 connect(UIS.InputChanged,function(input)
  if not dragging or not pos then return end
  if input==dragging or (dragging.UserInputType==Enum.UserInputType.MouseButton1 and input.UserInputType==Enum.UserInputType.MouseMovement)then local delta=input.Position-pos;pos=input.Position;a=(a-delta.X*.009)%(2*math.pi);elevation=math.clamp(elevation-delta.Y*.006,-.62,.85);angle()end
 end)
 connect(UIS.InputEnded,function(input)if input==dragging then dragging=nil;pos=nil end end)
 connect(v.InputChanged,function(input)if input.UserInputType==Enum.UserInputType.MouseWheel then zoom(-input.Position.Z*.20)end end)
 s.PreviewCleanup=function()for _,c in ipairs(connections)do c:Disconnect()end;table.clear(connections);if mounted and type(mounted.Destroy)=='function' then mounted:Destroy()end;dragging=nil end

end
local function gear(s,body,frameId,own)
 local p=s.Model.Private;local g=p and p.Gear
 if not own or type(g)~='table' or type(g.Loadouts)~='table' or type(g.Inventory)~='table' or type(g.Catalog)~='table' then return end
 local load=g.Loadouts[frameId];if not load then return end
 header(body,'AquaForge gear','Two control slots · Energy is loadout capacity, not a combat fuel meter.')
 local budget=block(body,138,'EnergyBudget');title(budget,'ENERGY  '..tostring(load.EnergyUsed)..' / '..tostring(load.EnergyCapacity),18)
 local bar=T.bar(budget,'Capacity',P.Teal,12);bar.Object.Position=UDim2.fromOffset(14,36);bar.Object.Size=UDim2.new(1,-28,0,12);bar:set(if (load.EnergyCapacity or 0)>0 then load.EnergyUsed/load.EnergyCapacity else 0,if load.Valid then P.Teal else P.Coral)
 local slots={};for i=1,2 do local id=load['Slot'..i];local item=id and g.Inventory[id];slots[i]=item
  local label=if item then ('SLOT '..i..' · '..item.Name..' · '..item.EnergyCost..'E') else ('SLOT '..i..' · EMPTY')
  button(budget,'Slot_'..i,label,true,redraw(s,function()s.Model.SelectedSlot=i end),if s.Model.SelectedSlot==i then 'primary' else 'paper',(i-1)/2,58,1/2,64)
 end
 local chosen=s.Model.SelectedSlot or 1;local equipped=slots[chosen]
 if equipped then row(body,'Selected slot '..chosen,equipped.Name..' · Level '..equipped.Level..' · '..equipped.EnergyCost..' Energy','REMOVE FROM SLOT',realOwner(s,'RemoveWeapon'),owner(s,'RemoveWeapon',{FrameId=frameId,Slot=chosen}),'paper')end
 header(body,'Owned control gear','Choose an exact owned item and inspect the proposed Energy total.')
 for _,itemId in ipairs(ordered(g.Inventory))do local item=g.Inventory[itemId];local energy=U.energy(load.EnergyCapacity,slots,chosen,item.EnergyCost);local same=item.EquippedFrameId==frameId and item.EquippedSlot==chosen;local elsewhere=item.EquippedFrameId~=nil and not same
  local info=if elsewhere then ('Equipped: '..item.EquippedFrameId..' slot '..item.EquippedSlot..' · Remove there first') else (item.EnergyCost..' Energy · Level '..item.Level..' · '..energy.Label)
  local label=if same then 'EQUIPPED' elseif elsewhere then 'IN USE' elseif not energy.Valid then 'OVER CAPACITY' elseif equipped then 'REPLACE SLOT '..chosen else 'EQUIP SLOT '..chosen
  row(body,item.Name,info,label,not same and not elsewhere and energy.Valid and realOwner(s,'EquipWeapon'),owner(s,'EquipWeapon',{FrameId=frameId,Slot=chosen,ItemId=itemId}))
  if item.NextUpgradeCost~=nil then local needed=item.NextProficiencyRequired or math.huge;row(body,item.Name..' · Upgrade',tostring(item.Proficiency)..' / '..tostring(needed)..' mastery · '..U.coins(item.NextUpgradeCost)..' Coins','UPGRADE TO LEVEL '..tostring(item.Level+1),item.Proficiency>=needed and wallet(s,item.NextUpgradeCost) and realOwner(s,'UpgradeWeapon'),owner(s,'UpgradeWeapon',{ItemId=itemId}),'gold')end
 end
 header(body,'Research catalog','Every item is earned with Coins and actual discovery progression.')
 for _,id in ipairs(U.WeaponOrder)do local d=g.Catalog[id];if d then
  row(body,d.Name,d.EnergyCost..' Energy · '..U.coins(d.Price)..' Coins · '..(if d.Unlocked then tostring(d.OwnedCount)..' owned' else d.Requirement),if d.Unlocked then 'BUY' else 'RESEARCH LOCKED',d.Unlocked==true and wallet(s,d.Price) and realOwner(s,'BuyWeapon'),owner(s,'BuyWeapon',{WeaponId=id}),'gold')
 end end
end
local function utilities(s,body,frameId,own,def,req)
 if not own then return end
 local installed=own.Modules or {};local paid=own.OwnedModules or installed;local used=0;for _ in pairs(installed)do used+=1 end
 local capacity=req and req.UtilitySlots or own.Rank+1;header(body,'Utility modules',used..' / '..capacity..' installed slots · Paid grades remain yours when removed.')
 local tuning=req and req.Tuning or (s.Catalog.GetUtilityModifiers and s.Catalog.GetUtilityModifiers(frameId,own))
 local function describe(id,grade)
  if not tuning or not s.Catalog.GetUtilityModifiers then return ''end
  local proposal=table.clone(own);proposal.Modules=table.clone(installed);proposal.Modules[id]=grade>0 and grade or nil;local nextTune=s.Catalog.GetUtilityModifiers(frameId,proposal);if not nextTune then return '' end
  local function delta(key,scale,unit)local v=(nextTune[key]-tuning[key])*(scale or 1);return string.format('%+.0f%s',v,unit or '')end
  local labels={DriveFin='Acceleration '..delta('AccelerationScale',100,'%'),ShieldCapacitor='Shield '..delta('ShieldBonus'),SonarLens='Sonar range '..delta('SonarRange',1,' studs'),PodRack='Pods '..delta('OrdinaryPodBonus')..(if type(def.PodRackMassGrams)=='number' then string.format(' · %+.1f kg',(grade-(installed[id] or 0))*def.PodRackMassGrams/1000) else '')..' · turning '..delta('TurnScale',100,'%'),PressureSeal='Pressure resistance '..delta('PressureResistance',100,'%'),HullReinforcement='Hull '..delta('HullBonus')}
  return labels[id] or ''
 end
 for _,id in ipairs(ordered(s.Catalog.Utility))do local d=s.Catalog.Utility[id]
  if (not d.Pressure or def.Pressure) and (not d.FrameId or d.FrameId==frameId) then
   local grade=paid[id] or 0;local current=installed[id] or 0;local nextGrade=grade+1;local cost=d.GradePrices[nextGrade];local canBuy=type(cost)=='number' and nextGrade<=own.Rank and wallet(s,cost) and realOwner(s,'BuyModule')
   local willInstall=current>0 or used<capacity;local descText='Owned '..grade..' · '..(if current>0 then 'Installed '..current else 'Not installed')
   local label=if not cost then 'MAX GRADE' elseif nextGrade>own.Rank then 'RANK REQUIRED' elseif willInstall then 'BUY GRADE '..nextGrade else 'BUY & STORE'
   row(body,d.Name or pretty(id),descText..' · '..(cost and U.coins(cost)..' Coins' or 'Maximum')..(willInstall and cost and (' · '..describe(id,nextGrade)) or ''),label,canBuy,owner(s,'BuyModule',{FrameId=frameId,ModuleId=id}),'gold')
   if current>0 then local locked=frameId==s.Model.Private.ActiveFrame and id=='PodRack' and ((s.Model.Private.PodCount or 0)>def.Pods or (type(s.Model.Private.PodMassKg)=='number' and type(def.PodMassGrams)=='number' and s.Model.Private.PodMassKg*1000>def.PodMassGrams));row(body,'Installed grade '..current,if locked then 'Unload ordinary pods / excess kg first' else ('Retain owned grade · '..describe(id,0)), 'REMOVE TO STORAGE',not locked and realOwner(s,'RemoveModule'),owner(s,'RemoveModule',{FrameId=frameId,ModuleId=id}),'paper')
   elseif grade>0 then row(body,'Owned grade '..grade,if used>=capacity then 'All slots occupied · remove a module first' else describe(id,grade),'INSTALL MODULE',used<capacity and realOwner(s,'EquipModule'),owner(s,'EquipModule',{FrameId=frameId,ModuleId=id}))end
  end
 end
end
local function tutorialUpgrade(s,body,frameId,own)
 local t=s.Model:tutorial();if not t or t.Id~='Upgrade' or (t.Target~='UtilityDealer' and t.Target~='GarageButton' and t.Target~='ServicesPoint') or not own or frameId~=s.Model.Private.ActiveFrame then return end
 local paid=own.OwnedModules or own.Modules or {};local def=s.Catalog.Frames[frameId]
 for _,id in ipairs({'SonarLens','DriveFin','ShieldCapacitor','PodRack','PressureSeal','HullReinforcement'})do local u=s.Catalog.Utility[id];local grade=(paid[id] or 0)+1;local cost=u and u.GradePrices[grade]
  if u and def and grade<=math.min(own.Rank,3) and (not u.Pressure or def.Pressure) and (not u.FrameId or u.FrameId==frameId) and type(cost)=='number' and wallet(s,cost) then local f=row(body,'Buy an upgrade',(u.Name or pretty(id))..' · '..U.coins(cost)..' Coins','BUY '..string.upper(u.Name or pretty(id)),realOwner(s,'BuyModule'),owner(s,'BuyModule',{FrameId=frameId,ModuleId=id}),'gold');local b=f:FindFirstChild('Action');if b then b.Name='TutorialUpgrade'end;break end
 end
end
local function carousel(s,preview,frameId)
 local order=table.find(U.FrameOrder,frameId) or 1
 local plate=T.label(preview,frameId,20,{Bold=true,Color=P.HudText,Z=8});plate.Position=UDim2.fromOffset(12,7);plate.Size=UDim2.new(1,-74,0,30)
 for _,d in ipairs({{-1,'PreviousFrame','‹'},{1,'NextFrame','›'}})do
  local b=T.button(preview,d[2],d[3],'hud',nil,function()s.Model:cycleFrame(d[1]);s:uiCue('UI.Select');s:refreshModal()end);b.Object.Position=if d[1]<0 then UDim2.new(0,8,.5,-24) else UDim2.new(1,-56,.5,-24);b.Object.Size=UDim2.fromOffset(48,48);b.Object.ZIndex=8;b.Text.ZIndex=10;b.Text.TextSize=32
 end
 local status=T.label(preview,string.format('%d / %d',order,#U.FrameOrder),13,{Bold=true,Color=P.HudText,X=Enum.TextXAlignment.Center,Z=9});status.Position=UDim2.new(.5,-42,1,-31);status.Size=UDim2.fromOffset(84,20)
 for j=1,#U.FrameOrder do local dot=T.make('Frame',preview,{BackgroundColor3=if j==order then P.Gold else P.HudEdge,BackgroundTransparency=if j==order then 0 else .43,BorderSizePixel=0,Position=UDim2.new(.5,-25+(j-1)*14,1,-12),Size=UDim2.fromOffset(7,7),ZIndex=9});T.round(dot,8)end
end
local function buyFrame(s,frameId,def)
 return function()s:confirmPurchase('BuyFrame',{FrameId=frameId},def.Price,frameId,'Hangar')end
end
local function capacityText(s,frameId,def,own,req)
 local grams=def.PodMassGrams;local giant=def.LargePodMassGrams
 if own and type(s.Catalog.GetPodMassCapacity)=='function' then grams,giant=s.Catalog.GetPodMassCapacity(frameId,own)end
 if req then if type(req.PodMassCapacityKg)=='number' then grams=req.PodMassCapacityKg*1000 end;if type(req.LargePodMassCapacityKg)=='number' then giant=req.LargePodMassCapacityKg*1000 end end
 local pods=req and req.PodCapacity or def.Pods+(req and req.Tuning and req.Tuning.OrdinaryPodBonus or 0)
 return tostring(pods)..' pods'..(if type(grams)=='number' then string.format(' · %g kg',grams/1000) else '')..(if type(giant)=='number' and giant>0 then string.format(' + giant %g kg',giant/1000) else '')
end
local garageTop=Color3.fromRGB(19,43,55)
local garageDeep=Color3.fromRGB(7,19,30)
local garageLine=Color3.fromRGB(73,114,125)
local garageText=Color3.fromRGB(225,237,233)
local function showroomFrame(parent,h,name)
 local f=T.make('Frame',parent,{Name=name or 'GarageSection',BackgroundTransparency=1,BorderSizePixel=0,Size=UDim2.new(1,-2,0,h),LayoutOrder=#parent:GetChildren(),ZIndex=4});return f
end
local function showroomHero(preview)
 local grad=preview:FindFirstChildOfClass('UIGradient');if grad then grad.Color=ColorSequence.new(garageTop,garageDeep)end
 local edge=preview:FindFirstChildOfClass('UIStroke');if edge then edge.Color=garageLine;edge.Transparency=.15;edge.Thickness=1.4 end
 -- Broken brass horizon line and native curved stage rim. The actual model
 -- is from the authoritative Viewport clone above this original decor.
 local stage=T.make('Frame',preview,{Name='ShowroomRim',AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.73),Size=UDim2.fromScale(.72,.14),BackgroundColor3=garageDeep,BackgroundTransparency=.38,BorderSizePixel=0,ZIndex=3});T.round(stage,100);T.edge(stage,P.HudEdge,1,.57)
 local stripe=T.make('Frame',preview,{Name='ShowroomAccent',Position=UDim2.fromOffset(12,40),Size=UDim2.fromOffset(56,2),BackgroundColor3=P.Gold,BorderSizePixel=0,ZIndex=7});T.round(stripe,2)
end
local function showroomStats(s,body,frameId,def,spec,own,req)
 local titleFrame=showroomFrame(body,78,'RoleHeading')
 local role=T.label(titleFrame,U.FrameNames[frameId],22,{Bold=true,Color=garageText,Wrap=true});role.Position=UDim2.fromOffset(2,0);role.Size=UDim2.new(1,-4,0,29)
 local state=T.label(titleFrame,if own then (if s.Model.Private.ActiveFrame==frameId then 'ACTIVE · ' else 'OWNED · ')..'RANK '..own.Rank..' / LV '..own.Level else 'LOCKED · TIER '..def.Tier,12,{Bold=true,Color=if own then P.Mint else P.Gold});state.Position=UDim2.fromOffset(2,29);state.Size=UDim2.new(1,-4,0,18)
 local brief=T.label(titleFrame,U.FrameRoles[frameId],13,{Color=P.HudMuted,Wrap=true});brief.Position=UDim2.fromOffset(2,49);brief.Size=UDim2.new(1,-4,0,25)
 if not spec then return end
 local tuning=req and req.Tuning;local caps={
  {'HULL',spec.Hull+(tuning and tuning.HullBonus or 0),180,P.Mint},
  {'SHIELD',spec.Shield+(tuning and tuning.ShieldBonus or 0),100,P.Cyan},
  {'SPEED',spec.ForwardSpeed,42,P.Gold},
  {'DEPTH',spec.Depth,160,P.Cyan,'m'},
 }
 local stats=showroomFrame(body,190,'InstrumentStats')
 for i,d in ipairs(caps)do local y=(i-1)*38;local name=T.label(stats,d[1],12,{Bold=true,Color=P.HudMuted});name.Position=UDim2.fromOffset(2,y);name.Size=UDim2.new(.5,-2,0,20)
  local value=T.label(stats,string.format('%g%s',d[2],d[5] or ''),17,{Bold=true,Color=garageText,X=Enum.TextXAlignment.Right});value.Position=UDim2.new(.5,0,0,y-2);value.Size=UDim2.new(.5,-3,0,22)
  local b=T.bar(stats,'Stat_'..d[1],d[4],4);b.Object.Position=UDim2.fromOffset(2,y+23);b.Object.Size=UDim2.new(1,-5,0,4);b.Object.BackgroundColor3=garageLine;b:set(d[2]/d[3],d[4])
 end
 local cargo=T.label(stats,capacityText(s,frameId,def,own,req),14,{Bold=true,Color=garageText,Wrap=true});cargo.Position=UDim2.fromOffset(2,153);cargo.Size=UDim2.new(1,-4,0,35)
 local waters={};for _,id in ipairs(ordered(def.Waters))do table.insert(waters,id)end
 local traits=showroomFrame(body,72,'RoleMechanics')
 local a=T.label(traits,pretty(spec.Ability or spec.Tool)..'  ·  '..pretty(spec.Tool),15,{Bold=true,Color=P.Gold,Wrap=true});a.Position=UDim2.fromOffset(2,0);a.Size=UDim2.new(1,-4,0,30)
 local w=T.label(traits,table.concat(waters,' / ')..(if tuning then string.format(' · Sonar %gm',tuning.SonarRange) else ''),13,{Color=P.HudMuted,Wrap=true});w.Position=UDim2.fromOffset(2,33);w.Size=UDim2.new(1,-4,0,28)
 local line=T.make('Frame',traits,{BackgroundColor3=garageLine,BorderSizePixel=0,Position=UDim2.new(0,0,1,-2),Size=UDim2.new(1,0,0,1),ZIndex=4});line.BackgroundTransparency=.32
end
function V.garageTheme(root)
 for _,node in ipairs(root:GetDescendants())do
  if node:IsA('TextLabel') then
   local c=node.TextColor3;local button=node.Parent
   if not (button and button:IsA('TextButton')) then if c==P.Ink or c==P.Text then node.TextColor3=garageText elseif c==P.Muted then node.TextColor3=P.HudMuted elseif c==P.Teal or c==P.Green then node.TextColor3=P.Mint elseif c==P.GoldDark then node.TextColor3=P.Gold end end
  elseif node:IsA('Frame') and node.BackgroundTransparency<1 then
   local grad=node:FindFirstChildOfClass('UIGradient');if grad and grad.Color.Keypoints[1].Value==P.White then grad.Color=ColorSequence.new(garageTop,garageDeep);node.BackgroundTransparency=.24;local edge=node:FindFirstChildOfClass('UIStroke');if edge then edge.Color=garageLine;edge.Transparency=.62;edge.Thickness=1 end end
  elseif node:IsA('TextButton') then
   local g=node:FindFirstChildOfClass('UIGradient');if g and (g.Color.Keypoints[1].Value==P.White or g.Color.Keypoints[1].Value==Color3.fromRGB(227,233,225)) then
    local enabled=node.Interactable~=false;g.Color=ColorSequence.new(garageTop,garageDeep);local edge=node:FindFirstChildOfClass('UIStroke');if edge then edge.Color=garageLine;edge.Transparency=if enabled then .20 else .64 end
    local text=node:FindFirstChild('ButtonText');if text then text.TextColor3=if enabled then garageText else P.HudMuted end
   end
  end
 end
end
-- Same original 3D showroom and carousel, with category-specific actions.
-- Dealership never contains an engineer, utility or gear mutation shortcut.
local showroomName={Hangar='Submarine dealer',FrameEngineer='Frame engineer',Utility='Module specialist',Gear='Gear specialist'}
local function dealerActions(s,body,kind,frameId,def,own,req,wide)
 local p=s.Model.Private;local tutorial=s.Model:tutorial();local guideEngineer=tutorial and tutorial.Id=='Upgrade' and tutorial.Target=='FrameEngineer' and frameId==p.ActiveFrame
 if kind=='Hangar' then
  if not own then row(body,'Unlock frame',(if req and #req.Missing>0 then requirements(req.Missing) else 'Tier '..def.Tier..' required')..' · '..U.coins(def.Price)..' Coins','UNLOCK FRAME',(if req then req.Unlocked else p.Tier>=def.Tier) and wallet(s,def.Price) and realOwner(s,'BuyFrame'),buyFrame(s,frameId,def),'gold')
  elseif frameId~=p.ActiveFrame then row(body,'Select frame','Docked, with empty pods only.','EQUIP FRAME',(p.PodCount or 0)+(p.LargePodCount or 0)==0 and realOwner(s,'SelectFrame'),owner(s,'SelectFrame',{FrameId=frameId}))else note(body,'Active frame','Ready at your dock')end
 elseif not own then note(body,'Frame not owned','Talk to the submarine dealer to unlock this frame first.')
 elseif kind=='FrameEngineer' then
  if own.Level<5 then local xp=s.Catalog.FrameLevelXP[own.Level];local cost=s.Catalog.FrameLevelCost[own.Level];local f=block(body,133,'LevelProgress');title(f,'Level '..own.Level..' / 5',18);desc(f,own.XP..' / '..xp..' XP • '..U.coins(cost)..' Coins',33,26);local xpbar=T.bar(f,'XP',P.Teal,9);xpbar.Object.Position=UDim2.fromOffset(14,63);xpbar.Object.Size=UDim2.new(1,-28,0,9);xpbar:set(own.XP/xp);button(f,if guideEngineer then 'TutorialUpgrade' else 'Level','LEVEL UP',own.XP>=xp and wallet(s,cost) and realOwner(s,'LevelFrame'),owner(s,'LevelFrame',{FrameId=frameId}),'gold',nil,81,nil,44)
  elseif own.Rank<3 then local cost=s.Catalog.RankCost[own.Rank+1];local f=row(body,'Rank promotion','Rank '..(own.Rank+1)..' • '..U.coins(cost)..' Coins','PROMOTE',p.Tier>=def.Tier and p.ResearchStars>=s.Catalog.TierStars[def.Tier] and wallet(s,cost) and realOwner(s,'PromoteFrame'),owner(s,'PromoteFrame',{FrameId=frameId}),'gold');if guideEngineer then local b=f:FindFirstChild('Action');if b then b.Name='TutorialUpgrade'end end else note(body,'Maximum frame rank')end
 elseif kind=='Utility' then tutorialUpgrade(s,body,frameId,own);if not wide then utilities(s,body,frameId,own,def,req)end
 elseif kind=='Gear' and not wide then gear(s,body,frameId,own)end
end
local function hangar(s,body,l)
 local p=s.Model.Private;if not p then note(body,'Fleet data unavailable');return end;local kind=s.Model.Panel
 local frameId=s.Model.SelectedFrame;if not (s.Catalog.Frames and s.Catalog.Frames[frameId]) then frameId=p.ActiveFrame or U.FrameOrder[1] end
 header(body,showroomName[kind] or 'Submarine','Browse your fleet')
 if kind=='Hangar' and p.Miremaw and not p.Miremaw.Completed then note(body,'Deepwater contract',if p.Miremaw.Eligible then 'Miremaw expedition available' else requirements(p.Miremaw.Missing))end
 local def=s.Catalog.Frames[frameId];if not def then return end;local req=p.FrameRequirements and p.FrameRequirements[frameId];local spec=s.Frames and s.Frames[frameId];local own=p.OwnedFrames and p.OwnedFrames[frameId]
 local preview=T.panel(body,'Preview','dark');preview.Size=UDim2.new(1,-2,0,if l and l.Safe.H<380 then 178 else 258);preview.LayoutOrder=#body:GetChildren();preview.BackgroundTransparency=0;showroomHero(preview);viewport(s,preview,frameId);carousel(s,preview,frameId)
 header(body,frameId,U.FrameNames[frameId]..' · '..(if own then ('Rank '..own.Rank..' / Lv '..own.Level) else 'Tier '..def.Tier))
 if spec then note(body,U.FrameRoles[frameId],string.format('Hull %d · Shield %d · %dm · Speed %g',spec.Hull+(req and req.Tuning and req.Tuning.HullBonus or 0),spec.Shield+(req and req.Tuning and req.Tuning.ShieldBonus or 0),spec.Depth,spec.ForwardSpeed)..'\n'..capacityText(s,frameId,def,own,req)..' · '..pretty(spec.Ability))end
 dealerActions(s,body,kind,frameId,def,own,req,false)
end
function V.renderHangarWide(s,parent,l,kind)
 local p=s.Model.Private;if not p then return nil end;kind=kind or s.Model.Panel
 local frameId=s.Model.SelectedFrame or p.ActiveFrame;local def=s.Catalog.Frames[frameId];if not def then return nil end
 local own=p.OwnedFrames and p.OwnedFrames[frameId];local req=p.FrameRequirements and p.FrameRequirements[frameId];local spec=s.Frames[frameId]
 local preview=T.panel(parent,'HeroViewport','dark');T.place(preview,l.Preview);preview.BackgroundTransparency=0;showroomHero(preview);viewport(s,preview,frameId);carousel(s,preview,frameId)
 if l.Equipment and own then local equip=T.scroller(parent,'EquipmentColumn',l.Equipment);if kind=='Utility' then utilities(s,equip,frameId,own,def,req)elseif kind=='Gear' then gear(s,equip,frameId,own)end end
 local detail=T.scroller(parent,'FrameDetails',l.Detail);showroomStats(s,detail,frameId,def,spec,own,req)
 if s.Model.Pending then row(detail,'Saving change','The same request may be retried safely.','RETRY',true,function()s:retryOwner()end,'gold')end
 dealerActions(s,detail,kind,frameId,def,own,req,true)
 if kind=='Hangar' and p.Miremaw and not p.Miremaw.Completed then note(detail,'Deepwater contract',if p.Miremaw.Eligible then 'Expedition available' else requirements(p.Miremaw.Missing))end
 return preview
end
local function merchants(s,body)
 header(body,'Harbor merchants','Speak to the right person to open their shop.')
 for _,id in ipairs({'FrameDealer','FrameEngineer','UtilityDealer','GearDealer','AquariumContractor'})do
  local desc=({FrameDealer='Purchase or select submarines',FrameEngineer='Frame level and rank',UtilityDealer='Utility modules and upgrades',GearDealer='Control gear and loadout',AquariumContractor='Your rooms, tanks, decor and accreditation'})[id]
  row(body,U.MerchantNames[id],desc,'FIND',type(s.Actions.guideStation)=='function',function()if s.Actions.guideStation('Merchant',id)~=false then s:open(nil,true)end end,'paper')
 end
end
local function status(s,body)
 local v=s.Model.Vehicle;header(body,'Submarine status','Actual flight and capture state. Refits require the appropriate harbor specialist.')
 if not v then note(body,'No active submarine');return end
 note(body,v.FrameId or 'Submarine',tostring(v.RegionId or 'Region unknown')..' • '..tostring(v.WaterType or 'Water unknown'))
 note(body,'Hull '..tostring(math.floor(v.Hull or 0))..' / '..tostring(v.HullMax or '—')..'   •   Shield '..tostring(math.floor(v.Shield or 0))..' / '..tostring(v.ShieldMax or '—'),string.format('Depth %dm  •  %s',math.floor(v.DepthMeters or 0),if v.AutoStabilise then 'Auto-level enabled' else 'Free 360° attitude'))
 row(body,'Auto-stabilise','Optional leveling; free pitch and roll remain available.',if v.AutoStabilise then 'DISABLE' else 'ENABLE',type(s.Actions.invoke)=='function',function()s:invoke('AutoStabilise',not v.AutoStabilise)end,'paper')
 if type(v.SearchLightBright)=='boolean' then row(body,'Searchlight',if v.SearchLightBright then 'Bright · some creatures may flee' else 'Dimmed · approach shy creatures',if v.SearchLightBright then 'DIM LIGHT' else 'BRIGHTEN',type(s.Actions.invoke)=='function',function()s:invoke('SearchLight',not v.SearchLightBright)end,'paper')end
 row(body,'Re-level','Restore the vehicle to level attitude without rotating automatically during normal flight.','RE-LEVEL',type(s.Actions.invoke)=='function',function()s:invoke('ReLevel')end,'paper')
end
local function research(s,body)
 local r=s.Model.Research;header(body,'Research surveys','Approach the actual marked site, use Sonar, and hold position.')
 if not r then note(body,'Research data unavailable');return end
 for _,d in ipairs(r.Sites)do local v=s.Model.Vehicle;local dist=nil
  if v and typeof(v.Position)=='Vector3' and typeof(d.Position)=='Vector3' then dist=(v.Position-d.Position).Magnitude end
  local detail=(d.Hint or tostring(d.WaterType))..(dist and (' · '..math.floor(dist+.5)..' studs away') or '')
  if d.Completed then row(body,d.Name or pretty(d.Id),detail..' · Recorded')elseif not d.Available then row(body,d.Name or pretty(d.Id),detail..' · Locked')
  else row(body,d.Name or pretty(d.Id),detail,if d.Near then 'AT SITE' else 'FIND MARKER',not d.Near and type(s.Actions.guideSite)=='function',function()s.Actions.guideSite(d.Id);s:open(nil,true)end)end
 end
end
local function inventory(s,body)
 local p=s.Model.Private;if not p then note(body,'Cargo loading');return end
 local c=s.Model.Capture;local used=c and c.PodCount or p.PodCount;local capacity=c and c.PodCapacity or p.PodCapacity;local mass=c and c.PodMassKg or p.PodMassKg;local maxMass=c and c.PodMassCapacityKg or p.PodMassCapacityKg
 local stats=tostring(used or '—')..' / '..tostring(capacity or '—')..' pods';local n=c and c.PodFishCount or p.PodFishCount;if type(n)=='number' then stats..=' · '..n..' fish'end
 if type(mass)=='number' and type(maxMass)=='number' then stats..=string.format(' · %.1f / %g kg',mass,maxMass)end
 header(body,'Sealed expedition cargo',stats);local giantCap=c and c.LargePodMassCapacityKg or p.LargePodMassCapacityKg;local giant=c and c.LargePodMassKg or p.LargePodMassKg;if type(giantCap)=='number' and giantCap>0 and type(giant)=='number' then note(body,'Giant capsule',string.format('%.1f / %g kg',giant,giantCap))end
 local count=0
 for _,e in ipairs(U.specimens(p))do if e.Location=='Pod' then
  count+=1;local d=species(s,e.SpeciesId);local f=block(body,90,e.Id);thumbnail(s,f,e.SpeciesId,14,10,68,true)
  local name=T.label(f,d.Name..' ×'..e.Count,18,{Bold=true,Color=T.Rarity[d.Rarity] or P.Ink});name.Position=UDim2.fromOffset(92,9);name.Size=UDim2.new(1,-106,0,27)
  local school='';if e.Count>1 and type(s.Catalog.SchoolHistogram)=='function' then local h=s.Catalog.SchoolHistogram(e.SizeClass,e.Count,e.SchoolSizes);if h then school=string.format(' · S%d / M%d / L%d',h[1],h[2],h[3])end end
  local detail=e.Rarity..' · '..e.SizeClass..school..(if e.MassKg~=nil then string.format(' · %.1f kg',e.MassKg) else '')..(if e.SpeciesId=='MIREMAW' then ' · Giant capsule' else '')
  local l=T.label(f,detail,14,{Wrap=true,Color=P.Muted});l.Position=UDim2.fromOffset(92,40);l.Size=UDim2.new(1,-106,0,40)
 end end
 if count==0 then note(body,'No sealed fish yet','Capture fish to fill your pods.')end
 note(body,'Return to your dock','Exhibit or sell after unloading. Cargo is read-only at sea.')
end
local function events(s,body)
 local e=s.Model.WorldEvent;header(body,'Ocean events','Live regional hazards and discoveries. No reward until real participation is confirmed.')
 if not e or e.Phase=='Idle' or e.Phase=='Ended' then note(body,'No active major event');return end
 local remaining=math.max(0,(if e.Phase=='Warning' then e.StartsAt else e.EndsAt)-s:now());row(body,pretty(e.Kind),pretty(e.RegionId)..' · '..tostring(e.Phase)..' · '..math.ceil(remaining)..'s remaining',nil)
end
local function dailyRewards(s,body)
 local p=s.Model.Private;local d=p and p.DailyRewards;header(body,'Daily rewards','A seven-visit track with no streak loss. Claim once per server day.')
 if not d then note(body,'Daily rewards unavailable');return end
 for _,r in ipairs(d.Rows or {})do row(body,'Reward '..tostring(r.TrackIndex),U.coins(r.Coins)..' Coins'..(if r.Claimed then ' · Collected' elseif r.Current then ' · Available next' else ''),if r.Current then 'CLAIM REWARD' else nil,r.Current and d.CanClaim==true and realOwner(s,'ClaimDailyReward'),owner(s,'ClaimDailyReward',{DayKey=d.DayKey,TrackIndex=d.NextIndex}),'gold')end
 if d.ClaimedToday then note(body,'Today’s reward is confirmed','Visit again on the next server day.')end
end
local function settings(s,body)
 header(body,'Controls & comfort','Free six-axis flight. Capture aim and vehicle motion are separate contexts.')
 local binds=s.Model.Private and s.Model.Private.ControlBindings or s.Catalog.BindingDefaults or {};local function key(action)return binds[action] or '—'end
 note(body,'Keyboard',string.format('%s/%s/%s/%s move · %s/%s depth · %s/%s roll · RMB steer · %s capture · Alt+wheel reach · %s scan · %s interact · %s level · %s menu',key('Forward'),key('Reverse'),key('StrafeLeft'),key('StrafeRight'),key('Rise'),key('Dive'),key('RollLeft'),key('RollRight'),key('CaptureToggle'),key('Sonar'),key('Ability'),key('ReLevel'),key('Menu')))
 note(body,'Touch','Left thumb moves the vehicle. Right thumb looks or aims in capture. Hold RISE/DIVE and roll to change attitude. In AIM, FAR/NEAR change capture reach.')
 note(body,'Gamepad','Sticks move/look · triggers depth · shoulders roll · X select · Y capture · A action · D-pad ↑ scan, ↓ ability · shoulders select gear in AIM. Hold L2 + aim stick to change reach. Press steer-stick to steer.')
 if type(s.Settings)=='table' and s.Model.Private and type(s.Model.Private.Preferences)=='table' then
  local prefs=s.Model.Private.Preferences;local can=realOwner(s,'UpdatePreferences')
  local function numeric(key,name,value,lo,hi,step)
   if prefs[key]==nil then return end;local f=block(body,104,key);title(f,name,18);desc(f,string.format('%.2f',value),34,24)
   button(f,'Decrease','−',can and value>lo,function()s:changeSetting(key,math.max(lo,value-step))end,'paper',0,54,.5,44);button(f,'Increase','+',can and value<hi,function()s:changeSetting(key,math.min(hi,value+step))end,'paper',.5,54,.5,44)
  end
  numeric('CameraSensitivity','Camera sensitivity',s.Settings.Sensitivity or 1,.25,2,.25)
  numeric('HudScale','HUD text scale',s.Settings.HudScale or 1,1,1.15,.05)
  numeric('MusicVolume','Music volume',s.Settings.MusicVolume or .7,0,1,.1)
  numeric('SfxVolume','Effects volume',s.Settings.SfxVolume or .8,0,1,.1)
  numeric('AmbienceVolume','Ambience volume',s.Settings.AmbienceVolume or .7,0,1,.1)
  local settings={{'RollFollow','Camera roll follow','Follow the submarine roll'},{'ReducedShake','Reduced camera shake','Stay comfortable during impacts'},{'ReducedMotion','Reduced motion','Limit optional motion effects'},{'AimAssist','Capture guidance','Larger dashed guide only. Catch zone unchanged.'},{'HighContrast','High contrast','Opaque instrument backgrounds'},{'AutoStabilise','Auto-stabilise default','Default when launching'},{'Subtitles','Subtitles','Show dialogue captions when available'}}
  for _,d in ipairs(settings)do local k=d[1];if prefs[k]~=nil then local v=s.Settings[k]==true;row(body,d[2],d[3],if v then 'ON' else 'OFF',can,function()s:changeSetting(k,not v)end,'paper')end end
  if prefs.GamepadPreset then row(body,'Gamepad sticks','Southpaw swaps movement and steering/aim sticks.',if prefs.GamepadPreset=='Southpaw' then 'SOUTHPAW' else 'STANDARD',can,function()s:changeSetting('GamepadPreset',if prefs.GamepadPreset=='Southpaw' then 'Standard' else 'Southpaw')end,'paper')end
  if type(s.Actions.captureBinding)=='function' and type(s.Model.Private.ControlBindings)=='table' then
   header(body,'Advanced keyboard controls','Select Change, then press a key. If used, its existing action swaps with this one.')
   for _,action in ipairs({'Forward','Reverse','StrafeLeft','StrafeRight','Rise','Dive','RollLeft','RollRight','ReLevel','SearchLight','CaptureToggle','Sonar','Ability','Menu'})do
    row(body,pretty(action),key(action),'CHANGE',realOwner(s,'RemapControl'),function()if s.Actions.captureBinding(action)==true then s:refreshModal()end end,'paper')
   end
   row(body,'Restore original keys','Reverts the saved keyboard map.','RESET KEYS',realOwner(s,'ResetControls'),owner(s,'ResetControls',{}),'paper')
  end
  note(body,'Text & transparency','Roblox accessibility preferences are also respected.')
 else note(body,'Preferences loading','Wait for your private player settings.')end
end
function V.render(s,body,kind,l)
 local f=({Quests=allQuests,Index=index,Plots=plots,Animals=animals,Build=build,Inventory=inventory,Expansion=expansion,Purchase=purchase,Supplies=supplies,Manage=manage,Hangar=hangar,FrameEngineer=hangar,Utility=hangar,Gear=hangar,Merchants=merchants,Status=status,Settings=settings,Visit=visit,Research=research,Events=events,DailyRewards=dailyRewards})[kind]
 if f then f(s,body,l)else header(body,kind,'This feature is not available in the current session.')end
end
return V
