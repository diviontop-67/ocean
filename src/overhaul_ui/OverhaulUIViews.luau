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
local function note(parent,a,b,clr)local f=block(parent,if b then 90 else 52);title(f,a,17,5);if b then desc(f,b,34,48,clr)end;return f end
local function button(p,name,label,enabled,fn,style,x,y,w,h)
 local b=T.button(p,name,label,style or 'primary',nil,fn);b.Object.Position=UDim2.new(x or 0,if x then 4 else 14,0,y or 0);b.Object.Size=UDim2.new(w or 1,if w then -8 else -28,0,h or 46);b:set(label,enabled,style);return b.Object
end
local function row(parent,name,detail,action,enabled,fn,style)
 local f=block(parent,if action then 126 else 78,name);title(f,name,18);desc(f,detail,35,38)
 if action then button(f,'Action',action,enabled,fn,style,nil,79,nil,44)end;return f
end
local function owner(s,action,data)return function()s:owner(action,data)end end
local function redraw(s,fn)return function()fn();s:refreshModal()end end
local function realOwner(s,action,payload)return s.Model:canOwnerAction(action,payload) and s.Model.Pending==nil and type(s.Actions.owner)=='function' end
local function species(s,id)return s.Catalog and s.Catalog.Species and s.Catalog.Species[id] end
local function speciesName(s,id)local d=species(s,id);return d and d.Name or pretty(id)end
local function requirements(rows)
 local parts={}
 for _,d in ipairs(rows or {})do local name=pretty(d.Id or d.Kind);if d.Current~=nil and d.Required~=nil then name=name.." "..tostring(d.Current).."/"..tostring(d.Required)end;table.insert(parts,name)end
 return table.concat(parts," · ")
end
local function wallet(s,cost)return type(cost)=='number' and s.Model.Private and type(s.Model.Private.Coins)=='number' and s.Model.Private.Coins>=cost end
local function allQuests(s,body)
 local p=s.Model.Private;if not p or type(p.Quests)~='table' then return note(body,'Quest log unavailable','Wait for your private collection profile.')end
 local kind=s.QuestKind or 'Daily';header(body,'Your expeditions','Daily tasks, weekly journeys and lifetime milestones.')
 local tabs=block(body,56);for i,k in ipairs({'Daily','Weekly','Achievements'})do button(tabs,k,k,true,redraw(s,function()s.QuestKind=k end),if kind==k then 'primary' else 'paper',(i-1)/3,6,1/3,44)end
 for _,q in ipairs(p.Quests[kind] or {})do
  local f=block(body,138,q.Id);title(f,q.Name,17);local progress=math.max(0,math.min(q.Progress or 0,q.Goal or 0));desc(f,string.format('%d / %d    •    %s',progress,q.Goal or 0,if (q.Coins or 0)>0 then U.coins(q.Coins)..' Coins' else tostring(q.XP or 0)..' aquarium XP'),34,26)
  local b=T.bar(f,'Progress',P.Teal,9);b.Object.Position=UDim2.fromOffset(14,65);b.Object.Size=UDim2.new(1,-28,0,9);b:set(if (q.Goal or 0)>0 then progress/q.Goal else 0)
  button(f,'Claim',if q.Claimed then 'CLAIMED' elseif progress>=q.Goal then 'CLAIM REWARD' else 'IN PROGRESS',not q.Claimed and progress>=q.Goal and realOwner(s,'ClaimQuest'),owner(s,'ClaimQuest',{Kind=kind,PeriodKey=q.PeriodKey,QuestId=q.Id}),'gold',nil,84,nil,44)
 end
end
local function index(s,body)
 local p=s.Model.Private;header(body,'Discovery index','Your actual discoveries, not a list of fabricated sightings.')
 if not p or type(p.FishIndex)~='table' then return note(body,'Your index is loading')end
 for _,id in ipairs(ordered(s.Catalog and s.Catalog.Species or {}))do local d=species(s,id);local e=p.FishIndex[id]
  local f=block(body,88,id);local ic=T.icon(f,'Fish',if e then (T.Rarity[d.Rarity] or P.Teal) else P.Steel);ic.Position=UDim2.fromOffset(15,18);ic.Size=UDim2.fromOffset(52,52)
  local l=T.label(f,if e then d.Name else 'Undiscovered species',18,{Bold=true});l.Position=UDim2.fromOffset(78,10);l.Size=UDim2.new(1,-90,0,28)
  local sub=T.label(f,if e then string.format('%s • %s • %s',d.Water,d.Rarity,tostring(e.BestSize or 'Discovered')) else 'Explore its habitat to discover it',14,{Wrap=true,Color=P.Muted});sub.Position=UDim2.fromOffset(78,40);sub.Size=UDim2.new(1,-90,0,38)
 end
end
local function plots(s,body)
 header(body,'The harbor','Six shared-island plots. Other aquariums are visit-only.')
 local rows=s.Model.PublicPlots;if not rows then return note(body,'Finding neighboring aquariums…')end
 for _,p in ipairs(rows)do
  local mine=p.OwnerUserId==s.UserId;local name=if p.Occupied then p.Name else 'Available plot';local tanks=0;local featured=nil
  for _,t in pairs(p.Tanks or {})do if t.Specimen then tanks+=1;if t.Specimen.Featured then featured=t.Specimen.SpeciesId end end end
  local detail=if p.Occupied then (if mine then 'YOUR AQUARIUM' else 'VISITOR ACCESS')..'  •  '..tanks..' exhibits'..(featured and ('  •  '..speciesName(s,featured)) or '') elseif p.Loading then 'Opening soon' else 'Unoccupied'
  row(body,name,detail,if mine then 'FIND HOME' else 'FIND PLOT '..p.PlotId,p.Occupied and type(s.Actions.visit)=='function',function()s:visit(p.PlotId)end,if mine then 'primary' else 'paper')
 end
end
local function animals(s,body)
 local p=s.Model.Private;local a=p and p.Aquarium
 if not a then return note(body,'Collection unavailable')end
 header(body,'Animals','Exhibit, store and manage your own collected specimens.')
 local filter=s.AnimalFilter or 'All';local f=block(body,56)
 for i,k in ipairs({'All','Stored','Exhibited','Pod'})do button(f,k,k,true,redraw(s,function()s.AnimalFilter=k;s.Model.SelectedSpecimen=nil;s.SaleConfirm=nil end),if filter==k then 'primary' else 'paper',(i-1)/4,6,1/4,44)end
 local specimens=U.specimens(p);local found=0
 for _,e in ipairs(specimens)do if filter=='All' or filter==e.Location then found+=1
  local f=block(body,122,e.Id);title(f,speciesName(s,e.SpeciesId)..(e.Favourite and '  ★' or ''),19);desc(f,e.Rarity..' • '..e.SizeClass..' • '..e.WaterType..' • '..tostring(e.Location),33,35,T.Rarity[e.Rarity] or P.Muted)
  button(f,'Details',if e.Count>1 then 'DETAILS  ×'..tostring(e.Count) else 'DETAILS',true,redraw(s,function()s.Model.SelectedSpecimen=if s.Model.SelectedSpecimen==e.Id then nil else e.Id;s.SaleConfirm=nil end),'paper',nil,73,nil,44)
  if s.Model.SelectedSpecimen==e.Id then
   if e.Location=='Pod' then note(body,'Still in a capture pod','Return and unload your submarine at the dock first.')else
    local ready=realOwner(s,'Exhibit');for _,tankId in ipairs(ordered(a.Tanks))do local tank=a.Tanks[tankId];local compat,why=s.Catalog.Compatible(e.SpeciesId,e.SizeClass,tankId)
     if compat and (not tank.SpecimenId or tank.SpecimenId==e.Id) then row(body,pretty(tankId),tank.WaterType..'  •  '..tank.SizeClass,if tank.SpecimenId==e.Id then 'CURRENT EXHIBIT' else 'EXHIBIT HERE',ready and tank.SpecimenId~=e.Id,owner(s,'Exhibit',{SpecimenId=e.Id,TankId=tankId}))end
    end
    if e.Location=='Exhibited' then row(body,'Exhibit actions','Keep this specimen in storage or make it your attraction centerpiece.', 'STORE SPECIMEN',realOwner(s,'Store'),owner(s,'Store',{SpecimenId=e.Id}),'paper');row(body,'Featured specimen','Highlight it for harbor visitors.',if a.FeaturedSpecimenId==e.Id then 'FEATURED' else 'FEATURE THIS',a.FeaturedSpecimenId~=e.Id and realOwner(s,'Feature'),owner(s,'Feature',{SpecimenId=e.Id}))end
    row(body,'Favorite','Protect and identify a favorite specimen.',if e.Favourite then 'REMOVE FAVORITE' else 'FAVORITE',realOwner(s,'FavouriteSpecimen'),owner(s,'FavouriteSpecimen',{SpecimenId=e.Id,Favourite=not e.Favourite}),'paper')
    if type(e.SaleCoins)=='number' and e.SaleCoins>0 then
     local confirm=s.SaleConfirm==e.Id;local warn=e.Rarity=='Rare' or e.Favourite or a.FeaturedSpecimenId==e.Id
     row(body,if confirm then 'Confirm permanent sale' else 'Sell specimen',U.coins(e.SaleCoins)..' Coins · '..(if warn then 'Rare, favored or featured specimen' else 'Removes the specimen from your collection'),if confirm then 'CONFIRM SALE' else 'SELL…',realOwner(s,'Sell'),if confirm then owner(s,'Sell',{SpecimenId=e.Id,Confirm=true}) else redraw(s,function()s.SaleConfirm=e.Id end),'danger')
     if confirm then row(body,'Keep your specimen','Cancel this sale.','CANCEL',true,redraw(s,function()s.SaleConfirm=nil end),'paper')end
    end
   end
  end
 end end
 if found==0 then note(body,'No specimens here','Capture fish, then unload at your dock to start a collection.')end
end
local function build(s,body)
 local p=s.Model.Private;local a=p and p.Aquarium;if not a then return end
 header(body,'Build your aquarium','Unlock room modules, then make the displays your own.')
 for _,id in ipairs({'StarterHall','ReefWing','RiverGallery','BrineGallery','DeepDome','ApexHall'})do local r=s.Catalog.Rooms[id];local own=a.Rooms and a.Rooms[id];if r then
  local req=p.RoomRequirements and p.RoomRequirements[id]
  local why=if own then 'Unlocked' elseif r.Preview then 'Future room preview' elseif req and #req.Missing>0 then requirements(req.Missing) elseif not req and a.Level<r.Level then 'Aquarium level '..r.Level..' required' elseif r.Boss then 'Requires the Miremaw milestone' else nil
  row(body,pretty(id),#r.Tanks..' tank sockets • '..(why or U.coins(r.Cost)..' Coins'),if own then 'OPEN' elseif why then 'LOCKED' else 'UNLOCK · '..U.coins(r.Cost),not why and (not req or req.CanBuy==true) and wallet(s,r.Cost) and realOwner(s,'BuyRoom',{RoomId=id}),owner(s,'BuyRoom',{RoomId=id}))
 end end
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
 for _,e in ipairs(U.specimens(p))do if e.Location=='Exhibited' then local expiry=a.TreatUntil and a.TreatUntil[e.Id];local active=type(expiry)=='number' and expiry>s:now();row(body,speciesName(s,e.SpeciesId),if active then 'Attraction boost active' else 'Exhibited specimen',if active then 'ACTIVE' else 'GIVE TREAT',not active and (a.Treats or 0)>0 and realOwner(s,'UseTreat'),owner(s,'UseTreat',{SpecimenId=e.Id}))end end
end
local function manage(s,body)
 local p=s.Model.Private;local a=p and p.Aquarium;if not a then return end
 header(body,a.Name or 'My aquarium','Your harbor attraction · private owner tools.')
 note(body,'Level '..tostring(a.Level or '—')..'  •  '..tostring(a.XP or '—')..' XP',tostring(a.VisitorsToday or '—')..' visitors today • '..tostring(a.VisitorsPerMin or '—')..'/min • '..tostring(a.CoinsPerMin or '—')..' Coins/min')
 row(body,'Collection register',U.coins(a.UnclaimedCoins)..' Coins waiting', 'COLLECT',s.Model.Context.NearRegister==true and (a.UnclaimedCoins or 0)>0 and realOwner(s,'CollectIncome'),owner(s,'CollectIncome',{}),'gold')
 local f=block(body,142,'Rename');title(f,'Aquarium name');local field=T.make('TextBox',f,{Name='NameField',Text=a.Name or '',PlaceholderText='Choose a name',TextColor3=P.Ink,PlaceholderColor3=P.Muted,BackgroundColor3=P.White,Font=Enum.Font.GothamMedium,TextSize=16,ClearTextOnFocus=false,Position=UDim2.fromOffset(14,38),Size=UDim2.new(1,-28,0,44),ZIndex=5,TextXAlignment=Enum.TextXAlignment.Left});T.round(field,12);T.edge(field,P.Edge)
 button(f,'Rename','SAVE NAME',realOwner(s,'RenameAquarium'),function()local n=field.Text:sub(1,40);if #n>0 then s:owner('RenameAquarium',{Name=n})end end,'primary',nil,90,nil,44)
end
local function visit(s,body)
 local p=s.Model.ViewedPlot;if not p then return end
 header(body,p.Name,'VISITOR MODE · Browse exhibits. Only the owner can change them.')
 for _,id in ipairs(ordered(p.Tanks))do local t=p.Tanks[id];local d=t.Specimen;row(body,if d then speciesName(s,d.SpeciesId) else pretty(id),(d and d.Featured and 'FEATURED • ' or '')..tostring(t.WaterType)..' • '..(d and (d.SizeClass..' specimen') or 'No exhibit'))end
end
local function viewport(s,p,frameId)
 local v=T.make('ViewportFrame',p,{Name='FramePreview',BackgroundTransparency=1,Position=UDim2.fromScale(0,0),Size=UDim2.fromScale(1,1),Ambient=Color3.fromRGB(145,196,205),LightColor=Color3.fromRGB(255,245,215),LightDirection=Vector3.new(-.7,-1,-.6),ZIndex=5});T.round(v,16)
 local template=type(s.Actions.getFrameTemplate)=='function' and s.Actions.getFrameTemplate(frameId) or nil
 if not template or not (template:IsA('Model') or template:IsA('BasePart')) then v:Destroy();local ico=T.icon(p,'Sub',P.Teal);ico.Position=UDim2.new(.5,-40,.5,-48);ico.Size=UDim2.fromOffset(80,70);local msg=T.label(p,'3D model not loaded',14,{Color=P.Muted,X=Enum.TextXAlignment.Center});msg.Position=UDim2.new(0,0,1,-32);msg.Size=UDim2.new(1,0,0,28);return end
 local clone=template:Clone();local world=T.make('WorldModel',v,{Name='PreviewWorld'});if clone:IsA('BasePart') then local m=T.make('Model',world,{Name='SubmarinePreview'});clone.Parent=m;clone=m else clone.Parent=world end
 for _,d in ipairs(clone:GetDescendants())do if d:IsA('Script') or d:IsA('LocalScript') or d:IsA('ModuleScript') then d:Destroy()elseif d:IsA('BasePart') then d.Anchored=true;d.CanCollide=false;d.CanTouch=false;d.CanQuery=false end end
 local cf,size=clone:GetBoundingBox();clone:PivotTo(CFrame.new(-cf.Position)*clone:GetPivot());local cam=T.make('Camera',v,{FieldOfView=38});v.CurrentCamera=cam;local radius=math.max(size.X,size.Y,size.Z,1);local function angle(a)cam.CFrame=CFrame.lookAt(Vector3.new(math.sin(a)*radius*1.65,radius*.47,math.cos(a)*radius*1.65),Vector3.new())end
 local a=.65;angle(a);local orbit=T.button(p,'RotatePreview','ROTATE','paper',nil,function()a+=math.pi/3;angle(a)end);orbit.Object.Position=UDim2.new(1,-100,1,-50);orbit.Object.Size=UDim2.fromOffset(88,44)
end
local function hangar(s,body,l)
 local p=s.Model.Private;if not p then return note(body,'Fleet data unavailable')end
 local frameId=s.Model.SelectedFrame;if not (s.Catalog.Frames and s.Catalog.Frames[frameId]) then frameId=p.ActiveFrame or U.FrameOrder[1] end
 header(body,'Your fleet','Choose a frame. Upgrade by playing, exploring and exhibiting fish.')
 if p.Miremaw and not p.Miremaw.Completed then note(body,'Deepwater contract',if p.Miremaw.Eligible then 'Miremaw expedition available' else requirements(p.Miremaw.Missing))end
 local fleet=block(body,56,'Fleet');for i,id in ipairs(U.FrameOrder)do local short=id:match('^([^-]+)') or id;button(fleet,id,short,true,redraw(s,function()s.Model.SelectedFrame=id;s.Model.SelectedSlot=1 end),if frameId==id then 'primary' else 'paper',(i-1)/4,6,1/4,44)end
 local def=s.Catalog.Frames[frameId];if not def then return end;local req=p.FrameRequirements and p.FrameRequirements[frameId];local spec=s.Frames and s.Frames[frameId];local own=p.OwnedFrames and p.OwnedFrames[frameId]
 local preview=block(body,if l and l.Safe.H<380 then 156 else 258,'Preview');viewport(s,preview,frameId)
 header(body,frameId,U.FrameNames[frameId]..' · '..(if own then ('Rank '..own.Rank..'  /  Lv '..own.Level) else 'Tier '..def.Tier))
 if spec then local waters={};for _,id in ipairs(ordered(def.Waters))do table.insert(waters,id)end;note(body,table.concat(waters,' / '),string.format('Hull %d • Shield %d • %dm rating • %d pods',spec.Hull,spec.Shield,spec.Depth,def.Pods))end
 if not own then row(body,'Unlock frame',(if req and #req.Missing>0 then requirements(req.Missing) else 'Tier '..def.Tier..' required')..' · '..U.coins(def.Price)..' Coins','UNLOCK FRAME',(if req then req.Unlocked else p.Tier>=def.Tier) and wallet(s,def.Price) and realOwner(s,'BuyFrame'),owner(s,'BuyFrame',{FrameId=frameId}),'gold')else
  row(body,'Active submarine',if frameId==p.ActiveFrame then 'Currently equipped' else 'Select at your dock, with empty pods.',if frameId==p.ActiveFrame then 'ACTIVE' else 'SELECT FRAME',frameId~=p.ActiveFrame and (p.PodCount or 0)+(p.LargePodCount or 0)==0 and realOwner(s,'SelectFrame'),owner(s,'SelectFrame',{FrameId=frameId}))
  if own.Level<5 then local xp=s.Catalog.FrameLevelXP[own.Level];local cost=s.Catalog.FrameLevelCost[own.Level];row(body,'Frame level',string.format('%d / %d XP • %s Coins',own.XP,xp,U.coins(cost)),'LEVEL UP',own.XP>=xp and wallet(s,cost) and realOwner(s,'LevelFrame'),owner(s,'LevelFrame',{FrameId=frameId}),'gold')elseif own.Rank<3 then local cost=s.Catalog.RankCost[own.Rank+1];row(body,'Rank promotion','Rank '..(own.Rank+1)..' • '..U.coins(cost)..' Coins','PROMOTE',p.Tier>=def.Tier and p.ResearchStars>=s.Catalog.TierStars[def.Tier] and wallet(s,cost) and realOwner(s,'PromoteFrame'),owner(s,'PromoteFrame',{FrameId=frameId}),'gold')else note(body,'Maximum frame rank')end
  header(body,'Utility modules','Grade upgrades on your actual owned frame.')
  local used=0;for _ in pairs(own.Modules or {})do used+=1 end
  for _,id in ipairs(ordered(s.Catalog.Utility))do local d=s.Catalog.Utility[id];if (not d.Pressure or def.Pressure) and (not d.FrameId or d.FrameId==frameId) then local grade=(own.Modules and own.Modules[id]) or 0;local cost=d.GradePrices[grade+1];local able=type(cost)=='number' and grade<own.Rank and (grade>0 or used<own.Rank+1) and wallet(s,cost) and realOwner(s,'BuyModule');row(body,d.Name or pretty(id),'Grade '..grade..' • '..(cost and U.coins(cost)..' Coins' or 'Maximum grade'),if cost then 'UPGRADE' else 'MAX',able,owner(s,'BuyModule',{FrameId=frameId,ModuleId=id}))end end
 end
 -- No fake weapon slots or energy numbers: second-stage loadout is rendered
 -- exclusively from the actual gear adapter + catalog, once available.
 if type(s.Actions.renderGear)=='function' then s.Actions.renderGear(s,body,frameId,own)end
end
local function status(s,body)
 local v=s.Model.Vehicle;header(body,'Submarine status','Actual flight and capture state. Refits happen at the dock.')
 if not v then return note(body,'No active submarine')end
 note(body,v.FrameId or 'Submarine',tostring(v.RegionId or 'Region unknown')..' • '..tostring(v.WaterType or 'Water unknown'))
 note(body,'Hull '..tostring(math.floor(v.Hull or 0))..' / '..tostring(v.HullMax or '—')..'   •   Shield '..tostring(math.floor(v.Shield or 0))..' / '..tostring(v.ShieldMax or '—'),string.format('Depth %dm  •  %s',math.floor(v.DepthMeters or 0),if v.AutoStabilise then 'Auto-level enabled' else 'Free 360° attitude'))
 row(body,'Auto-stabilise','Optional leveling; free pitch and roll remain available.',if v.AutoStabilise then 'DISABLE' else 'ENABLE',type(s.Actions.invoke)=='function',function()s:invoke('AutoStabilise',not v.AutoStabilise)end,'paper')
 row(body,'Re-level','Restore the vehicle to level attitude without rotating automatically during normal flight.','RE-LEVEL',type(s.Actions.invoke)=='function',function()s:invoke('ReLevel')end,'paper')
end
local function settings(s,body)
 header(body,'Controls & comfort','Free six-axis flight. Capture aim and vehicle motion are separate contexts.')
 note(body,'Keyboard','WASD thrust/strafe • Space/Ctrl rise/dive • Q/E roll • mouse aim • X re-level')
 note(body,'Touch','Left thumb moves the vehicle. Right thumb looks or aims in capture. Hold RISE/DIVE and roll to change attitude.')
 note(body,'Gamepad','Sticks move and look; triggers change depth in flight; shoulder roll. Capture uses its own aiming and action context.')
 if type(s.Actions.setSetting)=='function' and type(s.Settings)=='table' then
  for _,k in ipairs({'ReducedMotion','HighContrast','LargeText'})do local v=s.Settings[k]==true;row(body,pretty(k),'Accessibility preference',if v then 'ON' else 'OFF',true,function()s.Actions.setSetting(k,not v);s:refreshModal()end,'paper')end
 end
end
function V.render(s,body,kind,l)
 local f=({Quests=allQuests,Index=index,Plots=plots,Animals=animals,Build=build,Supplies=supplies,Manage=manage,Hangar=hangar,Status=status,Settings=settings,Visit=visit})[kind]
 if f then f(s,body,l)else header(body,kind,'This feature is not available in the current session.')end
end
return V
