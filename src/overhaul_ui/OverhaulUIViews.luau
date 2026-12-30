--!nonstrict
-- All menu content is derived from the actual private owner/public visitor DTOs
-- and shared catalogs. No optimistic inventory, rewards or gear grants.
local T=require(script.Parent.OverhaulUITheme)
local U=require(script.Parent.OverhaulUIModel)
local Collection=require(script.Parent.OverhaulUICollectionViews)
local JournalViews=require(script.Parent.OverhaulUIJournalViews)
local Garage=require(script.Parent.OverhaulUIGarageViews)
local P=T.Colors
local V={}
local function finite(n)return type(n)=='number'and n==n and math.abs(n)<math.huge end
local function pretty(s)if type(s)~='string' then return '—' end;return (s:gsub('(%l)(%u)','%1 %2'):gsub('_',' '))end
local function ordered(map)local out={};for k in pairs(map or {})do table.insert(out,k)end;table.sort(out);return out end
-- Compute wrapped label height before constructing its card. Use native
-- TextService where available, plus conservative deterministic fallback for
-- the source fixture (no dependency on delayed TextBounds/AbsoluteSize).
local function wrappedHeight(text,fontSize,width,face,minimum)
 width=math.max(72,width);local lines,used=1,0
 local function measure(token)return (utf8.len(token) or #token)*fontSize*.65 end
 for token in string.gmatch(text or '','%S+')do
  local tw=measure(token);local gap=if used>0 then measure(' ') else 0
  if used>0 and used+gap+tw>width then lines+=1;used=0;gap=0 end
  if tw>width then local chunks=math.ceil(tw/width);lines+=chunks-1;used=tw-(chunks-1)*width else used+=gap+tw end
 end
 local fallback=math.ceil(lines*fontSize*1.22+7);local measured=0
 local ok,bounds=pcall(function()return game:GetService('TextService'):GetTextSize(text,fontSize,face,Vector2.new(width,10000))end)
 if ok and typeof(bounds)=='Vector2' then measured=math.ceil(bounds.Y+8)end
 return math.max(minimum or 0,fallback,measured)
end
local function block(parent,h,name)
 local o=T.panel(parent,name or 'Card');o.Size=UDim2.new(1,-2,0,h);o.LayoutOrder=#parent:GetChildren();if parent:GetAttribute('GarageDetail') then o:SetAttribute('GarageDetail',true)end;if parent:GetAttribute('AquariumDetail')then o:SetAttribute('AquariumDetail',true)end;return o
end
local function title(p,text,size,y)
 local strong=p:GetAttribute('GarageDetail')==true or p:GetAttribute('AquariumDetail')==true;local o=T.label(p,text,(size or 18)+(if strong then 1 else 0),{Bold=true,Color=if strong then P.White else P.Ink});if strong then o.Font=Enum.Font.GothamBlack;o.TextStrokeTransparency=.10 end;o.Position=UDim2.fromOffset(14,y or 6);o.Size=UDim2.new(1,-28,0,28);return o
end
local function desc(p,text,y,h,color)
 local strong=p:GetAttribute('GarageDetail')==true or p:GetAttribute('AquariumDetail')==true;local o=T.label(p,text,if strong then 15 else 14,{Wrap=true,Bold=strong,Color=color or (if strong then P.HudText else P.Muted)});if strong then o.TextStrokeTransparency=.18 end;o.Position=UDim2.fromOffset(14,y or 36);o.Size=UDim2.new(1,-28,0,h or 35);return o
end
local function header(parent,a,b)
 local extra=T.textExtra();local strong=parent:GetAttribute('GarageDetail')==true or parent:GetAttribute('AquariumDetail')==true;local detailHeight=if strong and b then wrappedHeight(b,15+extra,(parent:GetAttribute('ContentWidth') or 198)-45,Enum.Font.GothamBold,26+extra) else 26+extra;local f=T.make('Frame',parent,{Name='Section_'..a,BackgroundTransparency=1,BorderSizePixel=0,Size=UDim2.new(1,-2,0,if b then math.max(60+extra*2,32+extra+detailHeight+2) else 40+extra),LayoutOrder=#parent:GetChildren(),ZIndex=4})
 if parent:GetAttribute('GarageDetail') then f:SetAttribute('GarageDetail',true)end;if parent:GetAttribute('AquariumDetail')then f:SetAttribute('AquariumDetail',true)end
 local accent=T.make('Frame',f,{Name='SectionRule',Position=UDim2.fromOffset(2,7),Size=UDim2.fromOffset(3,23),BackgroundColor3=P.Gold,BorderSizePixel=0,ZIndex=5});T.round(accent,2)
 local l=title(f,a,21,0);l.Position=UDim2.fromOffset(13,2);l.Size=UDim2.new(1,-26,0,32+extra)
 if b then desc(f,b,32+extra,detailHeight)end;return f
end
local function note(parent,a,b,clr)
 local extra=T.textExtra();local strong=parent:GetAttribute('GarageDetail')==true or parent:GetAttribute('AquariumDetail')==true;local detailH=if strong and b then wrappedHeight(b,15+extra,(parent:GetAttribute('ContentWidth') or 198)-45,Enum.Font.GothamBold,48+extra) else 48+extra
 local h=(if b then 84 else 50)+extra*2;if b and strong then h=math.max(h,31+extra+detailH+5)end
 local f=block(parent,h);title(f,a,17,5);if b then local d=desc(f,b,31+extra,detailH,clr);if strong then d.Name='NoteDetail'end end;return f
end
local function button(p,name,label,enabled,fn,style,x,y,w,h)
 local b=T.button(p,name,label,style or 'primary',nil,fn);b.Object.Position=UDim2.new(x or 0,if x then 4 else 14,0,y or 0);b.Object.Size=UDim2.new(w or 1,if w then -8 else -28,0,h or 46);b:set(label,enabled,style);return b.Object
end
local function row(parent,name,detail,action,enabled,fn,style)
 local extra=T.textExtra();local width=parent:GetAttribute('ContentWidth') or 0;local horizontal=action and width>=460 and extra<=4;local strong=parent:GetAttribute('GarageDetail')==true or parent:GetAttribute('AquariumDetail')==true
 local actionWidth=if horizontal then math.min(200,math.floor(width*.39)) else 0
 local detailY=33+extra;local detailH=if strong then wrappedHeight(detail or '',15+extra,width-(if horizontal then actionWidth+53 else 45),Enum.Font.GothamBold,38+extra) else 38+extra
 local actionY=if strong then math.max(70+extra*2,detailY+detailH+4) else 70+extra*2
 local cardH=(if horizontal then 82 elseif action then 120 else 72)+extra*2
 if strong then cardH=math.max(cardH,if action and not horizontal then actionY+44+6 else detailY+detailH+6)end
 local f=block(parent,cardH,name)
 local h=title(f,name,18);local d=desc(f,detail or '',detailY,detailH);if strong then d.Name='RowDetail'end
 if horizontal then
  h.Size=UDim2.new(1,-actionWidth-36,0,28);d.Size=UDim2.new(1,-actionWidth-36,0,detailH)
  local b=T.button(f,'Action',action,style or 'primary',nil,fn);b.Object.Position=UDim2.new(1,-actionWidth-12,.5,-22);b.Object.Size=UDim2.fromOffset(actionWidth,44);b:set(action,enabled,style)
 elseif action then button(f,'Action',action,enabled,fn,style,nil,actionY,nil,44)end
 return f
end
local function owner(s,action,data)return function()s:owner(action,data)end end
local function selectionKey(s)
 return table.concat({tostring(s.QuestKind),tostring(s.AnimalFilter),tostring(s.AnimalPage),tostring(s.Model.SelectedSpecimen),tostring(s.SaleConfirm),tostring(s.SkipConfirm),tostring(s.DecorSocket),tostring(s.AquariumBuildTab),tostring(s.AquariumManageTab),tostring(s.ShowFullAnimals)},'|')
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
local function plots(s,body)
 body:SetAttribute('AquariumDetail',true)
 header(body,'The harbor','Six shared-island plots. Other aquariums are visit-only.')
 local rows=s.Model.PublicPlots;if not rows then note(body,'Finding neighboring aquariums…');return end
 for _,p in ipairs(rows)do
  local mine=p.OwnerUserId==s.UserId;local name=if p.Occupied then p.Name else 'Available plot';local tanks=0;local featured=nil
  for _,t in pairs(p.Tanks or {})do local entries=if t.Specimens then t.Specimens elseif t.Specimen then {t.Specimen}else {};for _,sp in ipairs(entries)do tanks+=1;if sp.Featured then featured=sp.SpeciesId end end end
  local detail=if p.Occupied then (if mine then 'YOUR AQUARIUM' else 'VISITOR ACCESS')..'  •  '..tanks..' exhibits'..(featured and ('  •  '..speciesName(s,featured)) or '') elseif p.Loading then 'Opening soon' else 'Unoccupied'
  local v=s.Model.Vehicle;local atHarbor=v and v.Phase=='Docked'and v.DockBusy~=true;local available=p.Occupied==true and p.Loading~=true and (mine or atHarbor)and type(s.Actions.visit)=='function';local action=if mine then 'FIND HOME'elseif not atHarbor and p.Occupied then 'DOCK TO VISIT'elseif p.Loading then 'LOADING'elseif not p.Occupied then 'AVAILABLE'else 'FIND PLOT'
  row(body,name,detail,action,available,function()s:visit(p.PlotId)end,if mine then 'primary' else 'paper')
 end
end
local function roomExpansion(s,body,id,withBack)
 body:SetAttribute('AquariumDetail',true)
 local p=s.Model.Private;local a=p and p.Aquarium;local r=s.Catalog.Rooms[id];local req=p and p.RoomRequirements and p.RoomRequirements[id]
 if not (p and a and r and req) then note(body,'Expansion loading','Wait for your aquarium data.');return end
 local name=pretty(id);local price=req.Cost or r.Cost
 header(body,name,'Aquarium level '..tostring(req.Level or r.Level)..' · '..tostring(#r.Tanks)..' new tank sockets')
 if req.Owned then note(body,'Already built');return end
 if req.Preview or r.Preview then note(body,'Future expansion');return end
 if type(req.Missing)~='table'then note(body,'Requirements loading');return end;if #req.Missing>0 then note(body,'Requirements',requirements(req.Missing));return end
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
 body:SetAttribute('AquariumDetail',true)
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
local function aquariumTabs(s,body,field,tabs)
 body:SetAttribute('AquariumDetail',true)
 local selected=s[field];local found=false;for _,tab in ipairs(tabs)do if selected==tab[1]then found=true end end;if not found then selected=tabs[1][1];s[field]=selected end
 local width=body:GetAttribute('ContentWidth')or 320;local cols=if width>=425 then #tabs else math.min(2,#tabs);local rows=math.ceil(#tabs/cols);local f=block(body,rows*49+4,field..'Tabs')
 for i,tab in ipairs(tabs)do local id,label,icon=tab[1],tab[2],tab[3];local col=(i-1)%cols;local y=3+math.floor((i-1)/cols)*49
  local b=T.button(f,'AquariumTab_'..id,label,if selected==id then 'primary'else 'hud',icon,redraw(s,function()s[field]=id end));b.Object.Position=UDim2.new(col/cols,4,0,y);b.Object.Size=UDim2.new(1/cols,-8,0,44);b:set(label,true,if selected==id then 'primary'else 'hud');b.Icon.Position=UDim2.fromOffset(7,8);b.Icon.Size=UDim2.fromOffset(28,28);b.Text.Position=UDim2.fromOffset(38,2);b.Text.Size=UDim2.new(1,-42,1,-4);b.Text.TextSize=if width/cols<120 then 12 else 15;b.Text.Font=Enum.Font.GothamBlack
 end
 return selected
end
local function tankDetails(s,body,a,p,atContractor)
 header(body,'Installed tanks','Actual room, water, size and exhibit availability.')
 local ids=ordered(a.Tanks or {});if #ids==0 then note(body,'No tanks available','Unlock your first room at the contractor.')end
 for _,id in ipairs(ids)do
  local t=a.Tanks[id];local plan=s.Catalog.Occupancy.Plan(id,t,p.Specimens,s.Catalog)
  local state=if not plan then 'Exhibit updating'elseif plan.FishCount==0 then 'Empty tank'else tostring(plan.FishCount)..' fish · '..tostring(plan.UsedUnits)..'/'..tostring(plan.Capacity)..' space'
  local detail=pretty(t.RoomId)..' · '..tostring(t.WaterType)..' · '..tostring(t.SizeClass)..' · '..state
  if atContractor then row(body,pretty(id),detail,nil,false,nil)
  else row(body,pretty(id),detail,if not plan then 'UPDATING'elseif plan.FishCount>0 then 'VIEW TANK'else 'CHOOSE FISH',not s.Model.Pending and s.Model.Context.OwnPlot==true and plan~=nil,function()
    local ownerState=s.Model.Private;local current=ownerState and ownerState.Aquarium and ownerState.Aquarium.Tanks[id];if not current or not s.Model.Context.OwnPlot or s.Model:mode()~='Aquarium'then return end
    local actual=s.Catalog.Occupancy.Plan(id,current,ownerState.Specimens,s.Catalog);if not actual then return end
    s.Model.SelectedSpecimen=if actual.EntryCount==1 then actual.Ids[1]else nil
    s.AnimalFilter=if actual.EntryCount>0 then 'Exhibited'else 'Stored';s.AnimalTankFilter=if actual.EntryCount>0 then id else nil;s.AnimalAcceptTank=nil;s.ShowFullAnimals=true;s:open('Animals',true)
   end,'paper')end
 end
end
local function installedOrOptional(s,body,a,p)
 local tankReq=a.TankRequirements;if type(tankReq)=='table'and next(tankReq)then
  if body.Size.Y.Offset>=300 then header(body,'Optional tank sockets','Install a tank only in its actual unlocked room.')end
  for _,id in ipairs(ordered(tankReq))do local d=tankReq[id];local detail=pretty(d.RoomId)..' · '..U.exactCoins(d.Cost)..' Coins · '..(if d.Owned then 'Installed'else 'Level '..tostring(d.Level))
   local enabled=if d.Owned then d.CanRemove==true and realOwner(s,'RemoveTank',{TankId=id})else d.CanBuy==true and wallet(s,d.Cost)and realOwner(s,'BuyTank',{TankId=id})
   row(body,pretty(id),detail,if d.Owned then(if d.CanRemove then 'REMOVE EMPTY'else 'OCCUPIED')else 'INSTALL',enabled,function()if d.Owned then s:owner('RemoveTank',{TankId=id})else s.ExpansionRoom=nil;s.ExpansionTank=id;s:open('Expansion',true)end end,if d.Owned then 'paper'else 'gold')
  end
 end
 tankDetails(s,body,a,p,true)
end
-- Granular owner-only contractor: one real selected native preview, bounded
-- next-priced choices from the confirmed server DTO. No whole-room purchase.
local function constructionPieceName(row)
 local category=type(row.Category)=='string'and row.Category or 'Construction piece'
 category=category:gsub('^Individual',''):gsub('^ApexActual',''):gsub('^Apex',''):gsub('([a-z])([A-Z])','%1 %2')
 if #category==0 then category='Construction piece'end
 local suffix=type(row.PieceId)=='string'and row.PieceId:match(':(%d+)$')
 return category..(suffix and (' '..suffix)or '')
end
local function constructionPieceCost(row)
 if row.Currency=='ApexConstructionCredit'then return tostring(row.Cost)..' boss credit'end
 return U.exactCoins(row.Cost)..' Coins'
end
local function constructionPreview(s,parent,template)
 local v=T.make('ViewportFrame',parent,{Name='ActualConstructionPiecePreview',BackgroundTransparency=1,Position=UDim2.fromOffset(6,6),Size=UDim2.new(1,-12,1,-12),Ambient=Color3.fromRGB(152,189,205),LightColor=Color3.fromRGB(255,245,215),LightDirection=Vector3.new(-.7,-1,-.6),ZIndex=5})
 local world=T.make('WorldModel',v,{Name='PiecePreviewWorld'});local clone=artClone(template,world)
 if not clone then v:Destroy();return false end
 local cf,size=clone:GetBoundingBox();clone:PivotTo(CFrame.new(-cf.Position)*clone:GetPivot())
 local radius=math.max(size.X,size.Y,size.Z,.5);local cam=T.make('Camera',v,{FieldOfView=36});v.CurrentCamera=cam;cam.CFrame=CFrame.lookAt(Vector3.new(radius*1.1,radius*.85,radius*1.3),Vector3.zero)
 return true
end
local function granularBuild(s,body,a,p)
 local v=a.ConstructionView;body:SetAttribute('GranularConstruction',true)
 if type(v)~='table'or type(v.Next)~='table'then note(body,'Construction unavailable','Your verified build catalogue is loading.');return end
 local phase=if not v.PrivateStarter then ('First tank · '..tostring(v.PrivateCoreCount)..' / 27 pieces')elseif not v.PublicStarter then ('Open to visitors · '..tostring(v.PublicCoreCount)..' / 74 pieces')else (tostring(v.PurchasedCount)..' / '..tostring(v.TotalPieces)..' pieces owned')
 header(body,'Build your aquarium',phase)
 if type(v.PendingSupportCount)=='number'and v.PendingSupportCount>0 then note(body,'Already bought',tostring(v.PendingSupportCount)..' components await their supporting pieces. No second charge.')end
 if v.NativeReady~=true then note(body,'Construction not ready','Verified building assets are unavailable. No purchase will be taken.');return end
 local selected=nil;for _,row in ipairs(v.Next)do if type(row)=='table'and row.PieceId==s.ConstructionPieceId then selected=row;break end end
 if not selected then selected=v.Next[1];s.ConstructionPieceId=selected and selected.PieceId or nil end
 if type(selected)~='table'then note(body,'No next piece yet','Finish the current exhibit or meet the next gallery requirement.');return end
 local titleText=constructionPieceName(selected)
 local preview=block(body,if body.Size.Y.Offset<300 then 112 else 156,'ConstructionPiecePreview')
 local template=type(s.Actions.getConstructionPieceTemplate)=='function'and s.Actions.getConstructionPieceTemplate(selected.PieceId,v.CatalogVersion)or nil
 local ready=template~=nil and (template:IsA('Model')or template:IsA('BasePart'))and constructionPreview(s,preview,template)
 if not ready then local l=T.label(preview,'Actual piece preview pending',15,{Color=P.HudMuted,Wrap=true,X=Enum.TextXAlignment.Center});l.Position=UDim2.fromOffset(8,8);l.Size=UDim2.new(1,-16,1,-16)end
 local function buy(water)
  local payload={PieceId=selected.PieceId,WaterType=water}
  if ready and realOwner(s,'BuyConstructionPiece',payload)then s:owner('BuyConstructionPiece',payload)end
 end
 if selected.WaterChoiceRequired==true then
  for _,w in ipairs({'Freshwater','Saltwater'})do local data={PieceId=selected.PieceId,WaterType=w};row(body,titleText,w..' · '..constructionPieceCost(selected),'BUY '..string.upper(w),ready and realOwner(s,'BuyConstructionPiece',data),function()buy(w)end,'gold')end
 else
  local data={PieceId=selected.PieceId};row(body,titleText,constructionPieceCost(selected),if ready then 'BUY ONE PIECE'else 'PREVIEW PENDING',ready and selected.CanBuy==true and realOwner(s,'BuyConstructionPiece',data),function()buy(nil)end,'gold')
 end
 if selected.Currency=='Coins' and type(selected.Cost)=='number' and type(p.Coins)=='number' and selected.Cost>p.Coins then
  local gap=selected.Cost-p.Coins
  row(body,tostring(gap)..(if gap==1 then ' coin to go' else ' coins to go'),'Catch another fish and choose whether to sell it.','FIND SUB',not s.Model.Pending,function()
   if not s.Model.Pending and s.Model.Private==p and s.Model.Panel=='Build' then
    s:open(nil,true)
    if s.Actions.guideStation then s.Actions.guideStation('Board') end
   end
  end)
 end
 if #v.Next>1 then
  header(body,'Next pieces','Choose one verified component.')
  for _,rowData in ipairs(v.Next)do
   if type(rowData)=='table'and rowData.PieceId~=selected.PieceId then
    local id=rowData.PieceId;local rid=type(rowData.RoomIds)=='table'and rowData.RoomIds[1]or ''
    row(body,constructionPieceName(rowData),pretty(rid)..' · '..constructionPieceCost(rowData),'PREVIEW',type(id)=='string',function()s.ConstructionPieceId=id;s:refreshModal()end,'paper')
   end
  end
 end
end
local function build(s,body)
 local p=s.Model.Private;local a=p and p.Aquarium;if not a then return end
 body:SetAttribute('AquariumDetail',true)
 if a.Construction~=nil then granularBuild(s,body,a,p);return end
 local tutorial=s.Model:tutorial();if tutorial and tutorial.Id=='Upgrade' and (tutorial.Target=='OwnAquariumContractor' or tutorial.Target=='OwnBuildTerminal') and s.Model:merchantValid('AquariumContractor') then
  local room=p.RoomRequirements and p.RoomRequirements.ReefWing;local tank=a.TankRequirements and a.TankRequirements.TankStarterC;local f
  if room and room.CanBuy then f=row(body,'Open Reef Wing',U.exactCoins(room.Cost)..' Coins','OPEN REEF WING',realOwner(s,'BuyRoom',{RoomId='ReefWing'}),owner(s,'BuyRoom',{RoomId='ReefWing'}),'gold')elseif tank and tank.CanBuy then f=row(body,'Buy a tank',U.exactCoins(tank.Cost)..' Coins','INSTALL TANK',realOwner(s,'BuyTank',{TankId='TankStarterC'}),owner(s,'BuyTank',{TankId='TankStarterC'}),'gold')end
  if f then local b=f:FindFirstChild('Action');if b then b.Name='TutorialUpgrade'end end
 end
 local selected=aquariumTabs(s,body,'AquariumBuildTab',{{'Rooms','Rooms','Build'},{'Tanks','Tanks','Fish'},{'Decor','Decor','Supplies'},{'Prestige','Prestige','Award'}})
 if selected=='Rooms'then
  local ids={'StarterHall','ReefWing','RiverGallery','BrineGallery','DeepDome','ApexHall'}
  if body.Size.Y.Offset>0 and body.Size.Y.Offset<300 then local priority={};for _,id in ipairs(ids)do if not(a.Rooms and a.Rooms[id])and p.RoomRequirements and p.RoomRequirements[id]and p.RoomRequirements[id].CanBuy then priority[#priority+1]=id end end;for _,id in ipairs(ids)do if not table.find(priority,id)then priority[#priority+1]=id end end;ids=priority else header(body,'Aquarium rooms','Expand your own plot with permanently unlocked rooms.')end
  for _,id in ipairs(ids)do local r=s.Catalog.Rooms[id];local built=a.Rooms and a.Rooms[id];if r then
   local req=p.RoomRequirements and p.RoomRequirements[id];local why=if built then 'Unlocked'elseif not req then 'Requirements loading'elseif req.Preview or r.Preview then 'Future room preview'elseif type(req.Missing)~='table'then 'Requirements loading'elseif #req.Missing>0 then requirements(req.Missing)elseif r.Boss then 'Requires the Miremaw milestone'else nil
   local cost=req and req.Cost or r.Cost;local detail=#r.Tanks..' tank sockets · '..(if not built and not r.Boss and type(cost)=='number'then U.exactCoins(cost)..' Coins'..(if why then ' · '..why else '')else why or 'Unlock through expeditions');row(body,pretty(id),detail,if built then 'BUILT'elseif why then 'LOCKED'else 'BUILD · '..U.coins(cost),not why and req and req.CanBuy==true and wallet(s,cost)and realOwner(s,'BuyRoom',{RoomId=id}),function()s.ExpansionRoom=id;s.ExpansionTank=nil;s:open('Expansion',true)end,'gold')
  end end
 elseif selected=='Tanks'then installedOrOptional(s,body,a,p)
 elseif selected=='Prestige'then accreditation(s,body,a,true)
 else
  if body.Size.Y.Offset>=300 then header(body,'Decoration sockets','Pick a real unlocked socket; place or rotate actual decor.')end
  local chosen=s.DecorSocket;if chosen and not (s.Catalog.DecorationSockets[chosen]and a.Rooms and a.Rooms[s.Catalog.DecorationSockets[chosen]])then s.DecorSocket=nil;chosen=nil end
  if chosen then
   local d=a.Decorations and a.Decorations[chosen];row(body,'Selected: '..pretty(chosen),if d then pretty(d.DecorId)..' · '..tostring(d.Rotation)..'°'else 'Empty socket','CHANGE SOCKET',true,redraw(s,function()s.DecorSocket=nil end),'paper')
   if d then row(body,'Rotate decoration','Current rotation '..tostring(d.Rotation)..'°','ROTATE 90°',realOwner(s,'RotateDecoration',{SocketId=chosen}),owner(s,'RotateDecoration',{SocketId=chosen,Rotation=(d.Rotation+90)%360}));row(body,'Remove decoration','This does not refund Coins.','REMOVE',realOwner(s,'RemoveDecoration',{SocketId=chosen}),owner(s,'RemoveDecoration',{SocketId=chosen}),'danger')
   else for _,did in ipairs(ordered(s.Catalog.Decorations))do local def=s.Catalog.Decorations[did];row(body,def.Name,(def.Theme or 'Harbor decor')..' · '..U.exactCoins(def.Price)..' Coins','PLACE · '..U.coins(def.Price),wallet(s,def.Price)and realOwner(s,'BuyDecoration',{SocketId=chosen}),owner(s,'BuyDecoration',{SocketId=chosen,DecorId=did,Rotation=0}),'gold')end end
  else for _,id in ipairs(ordered(s.Catalog.DecorationSockets))do local room=s.Catalog.DecorationSockets[id];if a.Rooms and a.Rooms[room]then local d=a.Decorations and a.Decorations[id];row(body,pretty(id),pretty(room)..' · '..(d and (pretty(d.DecorId)..' · '..tostring(d.Rotation)..'°')or 'Empty socket'),'CHOOSE SOCKET',true,redraw(s,function()s.DecorSocket=id end),'paper')end end end
 end
end
local function supplies(s,body)
 body:SetAttribute('AquariumDetail',true)
 local p=s.Model.Private;local a=p and p.Aquarium;if not a then return end
 header(body,'Supplies','Optional treats briefly boost attraction. Your fish never need paid upkeep.')
 local t=s.Catalog.Treat;row(body,'Visitor treat',tostring(a.Treats or 0)..' owned • '..t.Seconds..'s effect • '..U.coins(t.Price)..' Coins','BUY ONE',wallet(s,t.Price) and (a.Treats or 0)<t.MaxOwned and realOwner(s,'BuyTreat'),owner(s,'BuyTreat',{}))
 for _,e in ipairs(U.specimens(p))do if e.Location=='Exhibited' then local expiry=a.TreatUntil and a.TreatUntil[e.Id];local active=type(expiry)=='number' and expiry>s:now();row(body,speciesName(s,e.SpeciesId),if active then 'Attraction boost active' else 'Exhibited specimen',if active then 'ACTIVE' else 'GIVE TREAT',not active and (a.Treats or 0)>0 and realOwner(s,'UseTreat',{SpecimenId=e.Id}),owner(s,'UseTreat',{SpecimenId=e.Id}))end end
end
accreditation=function(s,body,a,atContractor)
 local q=a.AccreditationView;if type(q)~='table' or type(q.Tier)~='number' then return end
 if body.Size.Y.Offset>0 and body.Size.Y.Offset<300 then local summary=block(body,52,'AccreditationSummary');local label=T.label(summary,q.Name..' · '..tostring(q.Tier)..' / '..tostring(q.MaxTier)..' · '..U.exactCoins(q.Ticket)..' Coins / visitor',15,{Bold=true,Color=P.White,Wrap=true,X=Enum.TextXAlignment.Center});label.Font=Enum.Font.GothamBlack;label.Position=UDim2.fromOffset(7,3);label.Size=UDim2.new(1,-14,1,-6)else
 header(body,'Aquarium accreditation',q.Name..' · '..tostring(q.Tier)..' / '..tostring(q.MaxTier))
 note(body,U.exactCoins(q.Ticket)..' Coins / visitor','Earn higher admission through a developed aquarium.')end
 if not q.NextTier then return end
 local missing={};for _,d in ipairs(q.Missing or {})do table.insert(missing,pretty(d.Kind)..'  '..U.exactCoins(d.Current)..' / '..U.exactCoins(d.Required))end
 local info=U.exactCoins(q.Cost)..' Coins · '..U.exactCoins(q.NextTicket)..' per visitor'
 if atContractor then row(body,q.NextName,info,if q.CanBuy then 'UPGRADE' else 'LOCKED',q.CanBuy==true and wallet(s,q.Cost) and realOwner(s,'BuyAccreditation'),function()s:confirmPurchase('BuyAccreditation',{ExpectedTier=q.NextTier},q.Cost,q.NextName,'Build')end,'gold')else row(body,q.NextName,info,'FIND CONTRACTOR',type(s.Actions.guideStation)=='function',function()if s.Actions.guideStation('Merchant','AquariumContractor')==true then s:open(nil,true)end end,'paper')end
 if #missing>0 then local card=block(body,44+#missing*24,'AccreditationRequirements');title(card,'Next tier requirements',17);for i,line in ipairs(missing)do desc(card,line,34+(i-1)*24,22)end end
end
local function manage(s,body)
 local p=s.Model.Private;local a=p and p.Aquarium;if not a then return end
 local selected=aquariumTabs(s,body,'AquariumManageTab',{{'Overview','Overview','Manage'},{'Tanks','Tanks','Fish'},{'Prestige','Prestige','Award'}})
 if selected=='Tanks'then tankDetails(s,body,a,p,false);return elseif selected=='Prestige'then accreditation(s,body,a,false);return end
 local compact=body.Size.Y.Offset>0 and body.Size.Y.Offset<300
 if not compact then header(body,a.Name or 'My aquarium','Owner-only aquarium management.')end
 local show=Collection.showcase(p,s.Catalog)
 local feature=show.Feature
 local detail=if feature then feature.Name..' · '..feature.BestSize..' · '..tostring(feature.TankId)..' · '..feature.WaterType else 'Select an exhibited fish, then use Feature at its tank.'
 row(body,"Today’s showcase",detail,'CHOOSE',show.Count>0,function()
  s.AnimalFilter='Exhibited';s.AnimalTankFilter=nil;s.AnimalAcceptTank=nil;s.AnimalSearch=nil
  s.AnimalSpecies='All';s.AnimalRarity='All';s.AnimalWater='All';s.ShowFullAnimals=true;s.Model.SelectedSpecimen=nil
  s:open('Animals',true)
 end)
 if show.Theme then header(body,'Three different species',tostring(show.Species)..' / 3 on display') end
 local stats={{'Level','Award',tostring(a.Level or '—')},{'Visitors/min','Fish',tostring(a.VisitorsPerMin or '—')},{'Coins/min','Coin',U.coins(a.CoinsPerMin)}}
 local function liveStats()
 local f=block(body,83,'AquariumLiveStats');local width=body:GetAttribute('ContentWidth')or 320;local cellW=math.floor((width-18)/3)
 for i,d in ipairs(stats)do local x=9+(i-1)*cellW;local icon=T.icon(f,d[2],P.Gold);icon.Position=UDim2.fromOffset(x+math.floor(cellW/2)-14,4);icon.Size=UDim2.fromOffset(28,28);local value=T.label(f,d[3],21,{Name='Actual'..d[2]..'Value',Bold=true,Color=P.White,X=Enum.TextXAlignment.Center});value.Font=Enum.Font.GothamBlack;value.Position=UDim2.fromOffset(x,33);value.Size=UDim2.fromOffset(cellW,23);local label=T.label(f,d[1],13,{Bold=true,Color=P.HudMuted,X=Enum.TextXAlignment.Center});label.Position=UDim2.fromOffset(x,57);label.Size=UDim2.fromOffset(cellW,20)end
 end
 if not compact then liveStats()end
 local base=U.exactCoins(a.UnclaimedCoins)..' base Coins waiting';local preview=a.CollectPreviewCoins;local money=p.MoneyBenefit
 if type(preview)=='number'and money and money.Status=='Owned'then base..=' · Collect '..U.exactCoins(preview)..' Coins (2×)'elseif money and(money.Status=='Unverified'or money.Status=='Unavailable')then base..=' · Bonus check pending'end
 local near=s.Model.Context.NearRegister==true or (a.Construction~=nil and s.Model:merchantValid('AquariumContractor'));local can=near and(a.UnclaimedCoins or 0)>0 and(preview==nil or preview>0)and realOwner(s,'CollectIncome')
 row(body,'Collection register',base,if near then 'COLLECT'else 'FIND REGISTER',if near then can else type(s.Actions.guideStation)=='function',function()if near then s:owner('CollectIncome',{})elseif s.Model:mode()=='Aquarium'and s.Model.Context.OwnPlot and s.Actions.guideStation(if a.Construction~=nil then 'Merchant' else 'Register',if a.Construction~=nil then 'AquariumContractor'else nil)==true then s:open(nil,true)end end,'gold')
 if compact then liveStats()end
 note(body,tostring(a.VisitorsToday or '—')..' visitors today',tostring(a.XP or '—')..' aquarium XP · Income belongs to the shared displayed aquarium pool.')
 local f=block(body,142,'Rename');title(f,'Aquarium name');local field=T.make('TextBox',f,{Name='NameField',Text=a.Name or '',PlaceholderText='Choose a name',TextColor3=P.White,PlaceholderColor3=P.HudMuted,BackgroundColor3=P.HudBottom,Font=Enum.Font.BuilderSansMedium,TextSize=16,ClearTextOnFocus=false,Position=UDim2.fromOffset(14,38),Size=UDim2.new(1,-28,0,44),ZIndex=5,TextXAlignment=Enum.TextXAlignment.Left});T.round(field,12);T.edge(field,P.Edge)
 button(f,'Rename','SAVE NAME',realOwner(s,'RenameAquarium'),function()local n=field.Text:sub(1,40);if #n>0 then s:owner('RenameAquarium',{Name=n})end end,'primary',nil,90,nil,44)
end
local function viewport(s,p,frameId,mobile)
 local v=T.make('ViewportFrame',p,{Name='FramePreview_'..frameId,BackgroundTransparency=1,Position=UDim2.fromScale(0,0),Size=UDim2.fromScale(1,1),Ambient=Color3.fromRGB(145,196,205),LightColor=Color3.fromRGB(255,245,215),LightDirection=Vector3.new(-.7,-1,-.6),ZIndex=5});T.round(v,16);if mobile then v:SetAttribute('MobileFraming',true)end
 local template=type(s.Actions.getFrameTemplate)=='function' and s.Actions.getFrameTemplate(frameId) or nil
 if not template or not (template:IsA('Model') or template:IsA('BasePart')) then v:Destroy();local ico=T.icon(p,'Sub',P.Teal);ico.Position=UDim2.new(.5,-40,.5,-48);ico.Size=UDim2.fromOffset(80,70);local msg=T.label(p,'Preview loading',14,{Color=P.Muted,X=Enum.TextXAlignment.Center});msg.Position=UDim2.new(0,0,1,-32);msg.Size=UDim2.new(1,0,0,28);return end
 local world=T.make('WorldModel',v,{Name='PreviewWorld'});local clone=artClone(template,world);if not clone then v:Destroy();return end
 local mounted=nil;if s.Model.Private and type(s.Actions.attachHangarPreview)=='function' then mounted=s.Actions.attachHangarPreview(clone,frameId,s.Model.Private.Gear,nil)end
 local cf,size=clone:GetBoundingBox();clone:PivotTo(CFrame.new(-cf.Position)*clone:GetPivot());local cam=T.make('Camera',v,{FieldOfView=if mobile then 35 else 38});v.CurrentCamera=cam
 local radius=math.max(size.X,size.Y,size.Z,1);local a,elevation,distance=.65,.28,(if mobile then 1.36 else 1.57)
 local function angle()cam.CFrame=CFrame.lookAt(Vector3.new(math.sin(a)*math.cos(elevation)*radius*distance,math.sin(elevation)*radius*distance,math.cos(a)*math.cos(elevation)*radius*distance),Vector3.new())end
 angle();local orbit=T.button(p,'RotatePreview','','hud','RollRight',function()a=(a+math.pi/3)%(2*math.pi);angle();s:uiCue('UI.Select')end);orbit.Object.Position=UDim2.new(1,-54,0,8);orbit.Object.Size=UDim2.fromOffset(44,44);orbit.Object.ZIndex=8;orbit.Text.Visible=false;orbit.Icon.Position=UDim2.fromScale(.20,.20);orbit.Icon.Size=UDim2.fromScale(.60,.60);orbit.Icon.ZIndex=9;for _,d in ipairs(orbit.Icon:GetDescendants())do if d:IsA('GuiObject') then d.ZIndex+=5 end end
 local function zoom(delta)distance=math.clamp(distance+delta,1.10,3.2);angle()end
 if not mobile and s.Input~='Touch' then for _,d in ipairs({{'ZoomOut','−',.20,0,8},{'ZoomIn','+',-.20,1,-52}})do local btn=T.button(p,d[1],d[2],'hud',nil,function()local before=distance;zoom(d[3]);if distance~=before then s:uiCue('UI.Select')end end);btn.Object.Position=UDim2.new(d[4],d[5],1,-52);btn.Object.Size=UDim2.fromOffset(44,44);btn.Object.ZIndex=8;btn.Text.ZIndex=10;btn.Text.TextSize=22 end end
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
 header(body,'Fixed submarine equipment','Included with the frame · upgrades only')
 local card=Garage.BuildLoadout(body,T,g,frameId,{Mode='Summary'});if not card then note(body,'Fixed equipment loading');return end
 if not own then note(body,'Frame not owned','This equipment is included when you unlock the frame.');return end
 header(body,'Upgrade fitted equipment','Each slot earns its own mastery. Equipment cannot be changed.')
 for i,display in ipairs(card.View.Slots)do
  local item=display.ItemId and g.Inventory[display.ItemId]
  if display.State=='Equipped'and item then
   if display.Upgradeable and finite(item.NextUpgradeCost)and finite(item.NextProficiencyRequired)and finite(item.Proficiency)then
    local needed=item.NextProficiencyRequired;local payload={ItemId=display.ItemId}
    row(body,'Slot '..i..' · '..item.Name,tostring(item.Proficiency)..' / '..tostring(needed)..' mastery · '..U.coins(item.NextUpgradeCost)..' Coins','UPGRADE TO LEVEL '..tostring(item.Level+1),item.Proficiency>=needed and wallet(s,item.NextUpgradeCost)and realOwner(s,'UpgradeWeapon',payload),owner(s,'UpgradeWeapon',payload),'gold')
   elseif item.Level>=3 then note(body,'Slot '..i..' · '..item.Name,'Maximum equipment level')else note(body,'Slot '..i..' · '..item.Name,'Upgrade details unavailable')end
  end
 end
end
local function utilities(s,body,frameId,own,def,req)
 if not own then return end
 local installed=own.Modules or {};local paid=own.OwnedModules or installed;local used=0;for _ in pairs(installed)do used+=1 end
 local capacity=req and req.UtilitySlots or own.Rank+1;header(body,'Utility modules',used..' / '..capacity..' installed · Removed grades kept')
 local tuning=req and req.Tuning or (s.Catalog.GetUtilityModifiers and s.Catalog.GetUtilityModifiers(frameId,own))
 local function describe(id,grade)
  if not tuning or not s.Catalog.GetUtilityModifiers then return ''end
  local proposal=table.clone(own);proposal.Modules=table.clone(installed);proposal.Modules[id]=grade>0 and grade or nil;local nextTune=s.Catalog.GetUtilityModifiers(frameId,proposal);if not nextTune then return '' end
  local function delta(key,scale,unit)local v=(nextTune[key]-tuning[key])*(scale or 1);return string.format('%+.0f%s',v,unit or '')end
  local labels={DriveFin='Acceleration '..delta('AccelerationScale',100,'%'),ShieldCapacitor='Shield '..delta('ShieldBonus'),SonarLens='Sonar range '..delta('SonarRange',1,' studs'),PodRack='Pods '..delta('OrdinaryPodBonus')..(if type(def.PodRackMassGrams)=='number' then string.format(' · %+.1f kg',(grade-(installed[id] or 0))*def.PodRackMassGrams/1000) else '')..' · turning '..delta('TurnScale',100,'%'),PressureSeal='Pressure resistance '..delta('PressureResistance',100,'%'),HullReinforcement='Health '..delta('HullBonus')}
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
local function carousel(s,preview,frameId,mobile)
 local order=table.find(U.FrameOrder,frameId) or 1
 local plate=T.label(preview,frameId,24,{Bold=true,Color=P.HudText,Z=8});plate.Position=UDim2.fromOffset(12,7);plate.Size=UDim2.new(1,-74,0,34)
 for _,d in ipairs({{-1,'PreviousFrame','‹'},{1,'NextFrame','›'}})do
  local b=T.button(preview,d[2],'','hud',nil,function()s.Model:cycleFrame(d[1]);if mobile and s.ShowroomTab=='Requirements' then s.ShowroomTab='Overview'end;s:uiCue('UI.Select');s:refreshModal()end)
  b.Object.Position=if d[1]<0 then UDim2.new(0,8,.5,-28) else UDim2.new(1,-64,.5,-28);b.Object.Size=UDim2.fromOffset(56,56);b.Object.ZIndex=8;b.Text.Visible=false
  local chevron=T.make('Frame',b.Object,{Name='CenteredChevron',AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.fromOffset(25,30),BackgroundTransparency=1,BorderSizePixel=0,ZIndex=10})
  for i=1,2 do local arm=T.make('Frame',chevron,{Name='ChevronArm_'..i,AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,if i==1 then .31 else .69),Size=UDim2.fromOffset(19,5),Rotation=(if i==1 then 45 else -45)*d[1],BackgroundColor3=P.White,BorderSizePixel=0,ZIndex=11});T.round(arm,2);T.edge(arm,P.Outline,1.4,0)end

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
local garageTop=Color3.fromRGB(42,132,187)
local garageDeep=Color3.fromRGB(12,38,83)
local garageLine=P.HudEdge
local garageText=P.White
local function showroomFrame(parent,h,name)
 local f=T.make('Frame',parent,{Name=name or 'GarageSection',BackgroundTransparency=1,BorderSizePixel=0,Size=UDim2.new(1,-2,0,h),LayoutOrder=#parent:GetChildren(),ZIndex=4});return f
end
local function showroomHero(preview)
 local grad=preview:FindFirstChildOfClass('UIGradient');if grad then grad.Color=ColorSequence.new(garageTop,garageDeep)end
 local edge=preview:FindFirstChildOfClass('UIStroke');if edge then edge.Color=P.Outline;edge.Transparency=0;edge.Thickness=3 end
 preview.ClipsDescendants=true
 -- Original marine enamel light bands, subtle water-depth stage. Nothing
 -- obscures the actual model and carousel.
 for i=0,4 do
  local band=T.make('Frame',preview,{Name='DepthBeam'..i,AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.1+i*.21,.23),Size=UDim2.fromScale(.05,1.25),Rotation=31,BackgroundColor3=P.Cyan,BackgroundTransparency=.90,BorderSizePixel=0,ZIndex=3})
  T.round(band,4)
 end
 local stage=T.make('Frame',preview,{Name='ShowroomRim',AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.72),Size=UDim2.fromScale(.80,.13),BackgroundColor3=garageDeep,BackgroundTransparency=.35,BorderSizePixel=0,ZIndex=3});T.round(stage,100);T.edge(stage,P.Cyan,2,.10)
 local halo=T.make('Frame',stage,{Name='StageGlow',Position=UDim2.new(.04,0,.10,0),Size=UDim2.fromScale(.92,.8),BackgroundTransparency=1,BorderSizePixel=0,ZIndex=4});T.round(halo,100);T.edge(halo,P.White,1,.63)
 local stripe=T.make('Frame',preview,{Name='ShowroomAccent',Position=UDim2.fromOffset(16,44),Size=UDim2.fromOffset(74,3),BackgroundColor3=P.Gold,BorderSizePixel=0,ZIndex=7});T.round(stripe,2)
end
local abilityEffect={
 SteadyGrip='Steadier claw aiming during capture.',
 FlashSnap='Quicker next pincer closure.',
 WideSweep='Wider next scoop capture area.',
 AnchorLock='Resists water current and steadies the tether.'
}
local function abilityTooltip(s,card,spec,baseHeight)
 if not spec or type(spec.Ability)~='string' then return end
 local exact=s.Abilities and s.Abilities[spec.Ability];local effect=abilityEffect[spec.Ability] or 'See this frame’s signature ability.'
 local detail={}
 if type(exact)=='table' then
  if type(exact.Duration)=='number' then table.insert(detail,string.format('%gs active',exact.Duration))end
  if type(exact.Cooldown)=='number' then table.insert(detail,string.format('%gs cooldown',exact.Cooldown))end
  if exact.CaptureOnly==true then table.insert(detail,'Capture mode')elseif exact.CaptureOnly==false then table.insert(detail,'Flight / capture')end
  if exact.SingleUse==true then table.insert(detail,'One use')end
 end
 local more=table.concat(detail,' · ');local width=(card.Parent:GetAttribute('ContentWidth') or 198)-52;local extra=T.textExtra()
 local effectH=wrappedHeight(effect,16+extra,width,Enum.Font.GothamBold,45);local timingH=if more~='' then wrappedHeight(more,14+extra,width,Enum.Font.GothamBold,49) else 0;local height=6+effectH+timingH+10
 local tip=T.panel(card,'AbilityTooltip','dark');tip.Position=UDim2.fromOffset(6,baseHeight);tip.Size=UDim2.new(1,-12,0,height);tip.Visible=false;tip.BackgroundTransparency=0;tip.ZIndex=8
 local effectLabel=T.label(tip,effect,16,{Name='ActualAbilityEffect',Bold=true,Color=P.White,Wrap=true,Z=10});effectLabel.Position=UDim2.fromOffset(10,6);effectLabel.Size=UDim2.new(1,-20,0,effectH)
 local facts=T.label(tip,more,14,{Name='ActualAbilityTiming',Bold=true,Color=P.Gold,Wrap=true,Z=10});facts.Position=UDim2.fromOffset(10,6+effectH);facts.Size=UDim2.new(1,-20,0,timingH);facts.Visible=more~=''
 local pinned=false;local hovering=false;local focused=false;local dismiss;local info
 local function update()
  local shown=pinned or hovering or focused;tip.Visible=shown;card.Size=UDim2.new(1,-2,0,baseHeight+(if shown then height+5 else 0))
  if info then info:set(if pinned then '×' else 'i',true,if pinned then 'gold' else 'hud')end
  if shown then s.AbilityTooltipDismiss=dismiss elseif s.AbilityTooltipDismiss==dismiss then s.AbilityTooltipDismiss=nil end
 end
 dismiss=function()
  if not tip.Visible then return false end;pinned=false;hovering=false;focused=false;update();return true
 end
 info=T.button(card,'AbilityInfo','i','hud',nil,function()pinned=not pinned;hovering=false;focused=false;s:uiCue('UI.Select');update()end)
 info.Object.Position=UDim2.new(1,-49,0,if baseHeight<=75 then 10 else 12);info.Object.Size=UDim2.fromOffset(44,44);info.Text.TextSize=23;info.Text.Font=Enum.Font.GothamBlack
 if card.MouseEnter then card.MouseEnter:Connect(function()if s.Input=='Keyboard' then hovering=true;update()end end)end
 if card.MouseLeave then card.MouseLeave:Connect(function()hovering=false;update()end)end
 info.Object.SelectionGained:Connect(function()focused=true;update()end);info.Object.SelectionLost:Connect(function()focused=false;update()end)
 update()
end
local function showroomRole(s,body,frameId,def,own)
 local width=body:GetAttribute('ContentWidth') or 400;local narrow=width<245;local size=if narrow then 19 else 25;local roleH=wrappedHeight((def.Role or 'Role unavailable'),size+T.textExtra(),width-39,Enum.Font.GothamBlack,if narrow then 38 else 34);local stateY=6+roleH
 local f=block(body,math.max(79,stateY+22+9),'RoleHeading');local role=T.label(f,(def.Role or 'Role unavailable'),size,{Name='FrameRole',Bold=true,Color=garageText,Wrap=true});role.Font=Enum.Font.GothamBlack;role.Position=UDim2.fromOffset(12,5);role.Size=UDim2.new(1,-24,0,roleH)
 local state=T.label(f,if own then (if s.Model.Private.ActiveFrame==frameId then 'ACTIVE · ' else 'OWNED · ')..'RANK '..own.Rank..' / LV '..own.Level else 'LOCKED · TIER '..def.Tier,15,{Name='FrameOwnership',Bold=true,Color=if own then P.Mint else P.Gold});state.Position=UDim2.fromOffset(12,stateY);state.Size=UDim2.new(1,-24,0,22)
end
local function showroomStats(s,body,frameId,def,spec,own,req)
 showroomRole(s,body,frameId,def,own);if not spec then return end
 local tuning=req and req.Tuning;local caps={
  {'HULL',spec.Hull+(tuning and tuning.HullBonus or 0),180,P.Mint,'Hull'},
  {'SHIELD',spec.Shield+(tuning and tuning.ShieldBonus or 0),100,P.Cyan,'Shield'},
  {'SPEED',spec.ForwardSpeed,42,P.Gold,'Sonar'},
  {'DEPTH',spec.Depth,160,P.Cyan,'Down','m'},
 }
 local stats=block(body,206,'InstrumentStats')
 for i,d in ipairs(caps)do
  local y=8+(i-1)*49
  local seal=T.make('Frame',stats,{Name='StatSeal_'..d[1],Position=UDim2.fromOffset(9,y+3),Size=UDim2.fromOffset(36,36),BackgroundColor3=P.HudBottom,BorderSizePixel=0,ZIndex=5});T.round(seal,20);T.edge(seal,P.Outline,2.6,0)
  local rim=T.make('Frame',seal,{Name='StatSealRim',Position=UDim2.fromOffset(2,2),Size=UDim2.new(1,-4,1,-4),BackgroundTransparency=1,BorderSizePixel=0,ZIndex=6});T.round(rim,18);T.edge(rim,d[4],1.6,.10)
  local ico=T.icon(seal,d[5],d[4]);ico.Position=UDim2.fromOffset(3,3);ico.Size=UDim2.fromOffset(30,30)
  local name=T.label(stats,if d[1]=='HULL' then 'HEALTH' else d[1],16,{Bold=true,Color=P.White});name.Font=Enum.Font.GothamBlack;name.TextStrokeTransparency=.05;name.Position=UDim2.fromOffset(53,y+8);name.Size=UDim2.new(.56,-53,0,26)
  local value=T.label(stats,string.format('%g%s',d[2],d[6] or ''),23,{Bold=true,Color=garageText,X=Enum.TextXAlignment.Right});value.Font=Enum.Font.GothamBlack;value.TextStrokeTransparency=.05;value.Position=UDim2.new(.55,0,0,y+7);value.Size=UDim2.new(.45,-11,0,28)
  -- Bounded thick satin-enamel gauges with black outer line and bright
  -- semantic metal rim; fill remains the actual shared catalog ratio.
  local track=T.make('Frame',stats,{Name='StatTrack_'..d[1],Position=UDim2.fromOffset(53,y+34),Size=UDim2.new(1,-66,0,15),BackgroundColor3=P.HudBottom,BorderSizePixel=0,ZIndex=4});T.round(track,5);T.edge(track,P.Outline,2.7,0)
  local b=T.bar(track,'Stat_'..d[1],d[4],11);b.Object.Position=UDim2.fromOffset(2,2);b.Object.Size=UDim2.new(1,-4,0,11);local barRim=b.Object:FindFirstChildOfClass('UIStroke');if barRim then barRim.Color=d[4]:Lerp(P.White,.28);barRim.Thickness=1.5;barRim.Transparency=.12 end;b:set(d[2]/d[3],d[4])
  local shine=T.make('Frame',b.Fill,{Name='FillHighlight',Position=UDim2.new(.08,0,0,1),Size=UDim2.new(.84,0,0,2),BackgroundColor3=P.White,BackgroundTransparency=.36,BorderSizePixel=0,ZIndex=6});T.round(shine,2)
 end
 local width=body:GetAttribute('ContentWidth') or 400;local extra=T.textExtra();local capacity=capacityText(s,frameId,def,own,req)
 local cargoH=math.max(46,wrappedHeight(capacity,17+extra,width-72,Enum.Font.GothamBlack,0)+4);local cargo=block(body,cargoH,'CargoCapacity');local box=T.icon(cargo,'Cargo',P.Gold);box.Position=UDim2.fromOffset(10,math.floor((cargoH-27)/2));box.Size=UDim2.fromOffset(27,27)
 local c=T.label(cargo,capacity,17,{Bold=true,Color=P.HudText,Wrap=true});c.Font=Enum.Font.GothamBlack;c.TextStrokeTransparency=.07;c.Position=UDim2.fromOffset(45,2);c.Size=UDim2.new(1,-55,1,-4)
 local narrow=width<245;local actionSize=if narrow then 15 else 17;local lineSize=if narrow then 12 else 15
 local actionText=if spec.Ability and spec.Tool then pretty(spec.Ability)..' · '..pretty(spec.Tool) else pretty(spec.Ability or spec.Tool)
 local waters={};for _,id in ipairs(ordered(def.Waters))do table.insert(waters,id)end;local waterText=table.concat(waters,' / ')
 local actionH=wrappedHeight(actionText,actionSize+extra,width-123,Enum.Font.GothamBlack,32);local lineH=wrappedHeight(waterText,lineSize+extra,width-123,Enum.Font.GothamBold,25);local traitH=math.max(66,4+actionH+lineH+5)
 local trait=block(body,traitH,'SignatureAbility');local ic=T.icon(trait,'Ability',P.Gold);ic.Position=UDim2.fromOffset(10,math.floor((traitH-32)/2));ic.Size=UDim2.fromOffset(32,32)
 local action=T.label(trait,actionText,actionSize,{Name='SignatureName',Bold=true,Color=P.Gold,Wrap=true});action.Position=UDim2.fromOffset(50,4);action.Size=UDim2.new(1,-108,0,actionH);action.Font=Enum.Font.GothamBlack;action.TextStrokeTransparency=.08
 local line=T.label(trait,waterText,lineSize,{Name='WaterCertification',Bold=true,Color=P.HudText,Wrap=true});line.Position=UDim2.fromOffset(50,4+actionH);line.Size=UDim2.new(1,-108,0,lineH);abilityTooltip(s,trait,spec,traitH)
end
local function loadoutSummary(s,body,frameId,own,onlyGear)
 local p=s.Model.Private;local gearState=p.Gear
 if not Garage.BuildLoadout(body,T,gearState,frameId,{Mode='Summary'})then note(body,'Fixed equipment loading');return end
 if not own then note(body,'Included with the frame','Unlock it with the submarine dealer.');return end
 if not onlyGear then local count=0;for _ in pairs(own.Modules or {})do count+=1 end;note(body,tostring(count)..' installed modules','See Modules for exact fitted grades.')end
end
local function installedSummary(s,body,frameId,own,req)
 if not own then note(body,'Frame not owned','Unlock it with the frame dealer.');return end
 local count=0;for _ in pairs(own.Modules or {})do count+=1 end
 header(body,'Installed modules',tostring(count)..' / '..tostring(req and req.UtilitySlots or own.Rank+1)..' slots')
 if count==0 then note(body,'No installed modules','Visit the module specialist to install upgrades.');return end
 for _,id in ipairs(ordered(own.Modules))do local d=s.Catalog.Utility[id];local g=own.Modules[id];local f=block(body,65,'Installed_'..id);local ic=T.icon(f,'Supplies',P.Cyan);ic.Position=UDim2.fromOffset(8,12);ic.Size=UDim2.fromOffset(36,36);local nm=T.label(f,d and d.Name or pretty(id),16,{Bold=true,Wrap=true});nm.Position=UDim2.fromOffset(50,3);nm.Size=UDim2.new(1,-60,0,32);local gr=T.label(f,'GRADE '..g,13,{Color=P.Mint,Bold=true});gr.Position=UDim2.fromOffset(50,35);gr.Size=UDim2.new(1,-60,0,23)end
end
local function compactLoadout(s,body,frameId)
 local g=s.Model.Private.Gear;if not g then return end
 Garage.BuildLoadout(body,T,g,frameId,{Mode='Compact'})
end
local function selectedTab(s,kind)
 local fallback=if kind=='Utility' then 'Modules' elseif kind=='Gear' then 'Gear' else 'Overview'
 return s.ShowroomTab or fallback
end
local function showroomTabs(s,parent,kind,vertical,railRect,landscape)
 local ids={{'Overview','Overview','Sub'},{'Gear','Gear','Weapon1'},{'Modules','Modules','Supplies'},{'Ability','Ability','Ability'}}
 local rail=if vertical then T.make('Frame',parent,{Name='CategoryRail',BackgroundTransparency=1,BorderSizePixel=0,ZIndex=4}) else showroomFrame(parent,66,'CategoryRail')
 local current=selectedTab(s,kind);local shown=if landscape and current=='Requirements' then 'Overview' else current
 for i,d in ipairs(ids)do
  local btn=T.button(rail,d[1]..'Tab',d[2],if shown==d[1] then 'primary' else 'hud',d[3],function()
   if selectedTab(s,kind)~=d[1] then s.ShowroomTab=d[1];s:uiCue('UI.Select');s:refreshModal()end
  end)
  local rowH=if vertical and landscape then math.clamp(math.floor((railRect.H-16)/4),44,76) elseif vertical then 76 else 61
  if vertical then btn.Object.Position=UDim2.fromOffset(1,(i-1)*(if landscape then rowH+4 else 82)+2);btn.Object.Size=UDim2.new(1,-2,0,rowH)
  else btn.Object.Position=UDim2.new((i-1)/4,2,0,2);btn.Object.Size=UDim2.new(.25,-4,0,rowH)end
  -- Enlarged artwork and exact centered icon/label group. In very short
  -- landscape the rail contracts, but every tab stays reachable at 44px.
  local narrow=not vertical and (parent:GetAttribute('ContentWidth') or 0)<300
  local iconSize=if landscape then math.clamp(rowH-22,26,44) elseif vertical then 44 elseif narrow then 36 else 38
  local iconTop=if landscape then 2 elseif vertical then 5 elseif narrow then 4 else 3
  local labelTop=if landscape then iconTop+iconSize+1 elseif vertical then 50 else 42
  btn.Icon.AnchorPoint=Vector2.new(.5,0);btn.Icon.Position=UDim2.new(.5,0,0,iconTop);btn.Icon.Size=UDim2.fromOffset(iconSize,iconSize)
  btn.Text.Position=UDim2.new(0,2,0,labelTop);btn.Text.Size=UDim2.new(1,-4,1,-labelTop-2);btn.Text.Font=Enum.Font.GothamBlack;btn.Text.TextSize=if landscape then (if rowH<52 then 11 else 12) elseif vertical then 15 elseif narrow then 12 else 13
  if shown==d[1] then btn.Edge.Color=P.Gold;btn.Edge.Thickness=3.4 end
 end
 return rail
end
-- All real unlock prerequisites fit before the preserved 44px action.
local function unlockRequirementHeight(body,text,extra)
 return wrappedHeight(text,15+extra,(body:GetAttribute('ContentWidth') or 198)-45,Enum.Font.GothamBold,44+extra*2)
end
-- Same original 3D showroom and carousel, with category-specific actions.
-- Dealership never contains an engineer, utility or gear mutation shortcut.
local function dealerActions(s,body,kind,frameId,def,own,req,wide)
 local p=s.Model.Private;local tutorial=s.Model:tutorial();local guideEngineer=tutorial and tutorial.Id=='Upgrade' and tutorial.Target=='FrameEngineer' and frameId==p.ActiveFrame
 if kind=='Hangar' then
  if not own then
   local missing={};for _,d in ipairs(req and req.Missing or {})do
    local label=if d.Kind=='Species' and d.Id then speciesName(s,d.Id) elseif d.Kind=='FrameRankIIShieldCapacitor' then 'Rank II + Shield Capacitor' else pretty(d.Id or d.Kind)
    if d.Current~=nil and d.Required~=nil then label..=' '..tostring(d.Current)..'/'..tostring(d.Required)end;table.insert(missing,label)
   end
   local allowed=(if req then req.Unlocked else p.Tier>=def.Tier);local extra=T.textExtra()
   local requirementsText=if #missing>0 then table.concat(missing,' · ') elseif not allowed then 'Tier '..def.Tier..' required' elseif not wallet(s,def.Price) then 'Not enough Coins' else 'Requirements met'
   local needHeight=unlockRequirementHeight(body,requirementsText,extra);local actionY=70+needHeight+1
   local f=block(body,actionY+44+7,'UnlockFrame')
   title(f,'Unlock frame',20,5)
   local ico=T.icon(f,'Coin',P.Gold);ico.Position=UDim2.fromOffset(11,36);ico.Size=UDim2.fromOffset(32,32)
   local cost=T.label(f,U.exactCoins(def.Price)..' Coins',22,{Bold=true,Color=P.Gold});cost.Font=Enum.Font.GothamBlack;cost.TextStrokeTransparency=.06;cost.Position=UDim2.fromOffset(43,37);cost.Size=UDim2.new(1,-56,0,32)
   local need=T.label(f,requirementsText,15,{Name='UnlockRequirements',Bold=true,Color=if allowed then P.HudText else P.White,Wrap=true});need.TextStrokeTransparency=.15;need.Position=UDim2.fromOffset(13,70);need.Size=UDim2.new(1,-26,0,needHeight)
   button(f,'Action','UNLOCK FRAME',allowed and wallet(s,def.Price) and realOwner(s,'BuyFrame'),buyFrame(s,frameId,def),'gold',nil,actionY,nil,44)

  elseif frameId~=p.ActiveFrame then row(body,'Select frame','Docked, with empty pods only.','EQUIP FRAME',(p.PodCount or 0)+(p.LargePodCount or 0)==0 and realOwner(s,'SelectFrame'),owner(s,'SelectFrame',{FrameId=frameId}))else note(body,'Active frame','Ready at your dock')end
 elseif not own then note(body,'Frame not owned','Talk to the submarine dealer to unlock this frame first.')
 elseif kind=='FrameEngineer' then
  if own.Level<5 then local xp=s.Catalog.FrameLevelXP[own.Level];local cost=s.Catalog.FrameLevelCost[own.Level];local f=block(body,133,'LevelProgress');title(f,'Level '..own.Level..' / 5',18);desc(f,own.XP..' / '..xp..' XP • '..U.coins(cost)..' Coins',33,26);local xpbar=T.bar(f,'XP',P.Teal,9);xpbar.Object.Position=UDim2.fromOffset(14,63);xpbar.Object.Size=UDim2.new(1,-28,0,9);xpbar:set(own.XP/xp);button(f,if guideEngineer then 'TutorialUpgrade' else 'Level','LEVEL UP',own.XP>=xp and wallet(s,cost) and realOwner(s,'LevelFrame'),owner(s,'LevelFrame',{FrameId=frameId}),'gold',nil,81,nil,44)
  elseif own.Rank<3 then local cost=s.Catalog.RankCost[own.Rank+1];local f=row(body,'Rank promotion','Rank '..(own.Rank+1)..' • '..U.coins(cost)..' Coins','PROMOTE',p.Tier>=def.Tier and p.ResearchStars>=s.Catalog.TierStars[def.Tier] and wallet(s,cost) and realOwner(s,'PromoteFrame'),owner(s,'PromoteFrame',{FrameId=frameId}),'gold');if guideEngineer then local b=f:FindFirstChild('Action');if b then b.Name='TutorialUpgrade'end end else note(body,'Maximum frame rank')end
 elseif kind=='Utility' then tutorialUpgrade(s,body,frameId,own);if not wide then utilities(s,body,frameId,own,def,req)end
 elseif kind=='Gear' and not wide then gear(s,body,frameId,own)end
end
local function showSelectedDetails(s,body,kind,frameId,def,spec,own,req,compact,landscape)
 local tab=selectedTab(s,kind)
 if s.Model.Pending and not compact then row(body,'Saving change','The same request may be retried safely.','RETRY',true,function()s:retryOwner()end,'gold')end
 if tab=='Overview' then
  local actionFirst=compact or landscape and (not own or kind~='Hangar' or s.Model.Private.ActiveFrame~=frameId)
  if actionFirst then dealerActions(s,body,kind,frameId,def,own,req,true)end
  showroomStats(s,body,frameId,def,spec,own,req)
  if not actionFirst then dealerActions(s,body,kind,frameId,def,own,req,true)end
  if kind=='Hangar' then compactLoadout(s,body,frameId)end
  local m=s.Model.Private.Miremaw;if kind=='Hangar' and frameId=='KRAKEN-04' and m and not m.Completed then note(body,'Miremaw expedition',if m.Eligible then 'Ready' else requirements(m.Missing))end
 elseif tab=='Gear' then
  if kind=='Gear' then gear(s,body,frameId,own)
  else loadoutSummary(s,body,frameId,own,true);if own then note(body,'Gear specialist','The frame has fixed equipment. Visit the gear specialist for upgrades.')end end
 elseif tab=='Modules' then
  if kind=='Utility' and own then tutorialUpgrade(s,body,frameId,own);utilities(s,body,frameId,own,def,req)
  else installedSummary(s,body,frameId,own,req);if own then note(body,'Module specialist','Talk to the module specialist to install or upgrade.')end end
 elseif tab=='Ability' then
  local f=block(body,124,'ActualSignatureAbility');local icon=T.icon(f,'Ability',P.Gold);icon.Position=UDim2.fromOffset(12,12);icon.Size=UDim2.fromOffset(52,52)
  local ability=spec and pretty(spec.Ability) or 'Unavailable';local name=T.label(f,ability,20,{Bold=true,Color=P.Gold,Wrap=true});name.Position=UDim2.fromOffset(76,7);name.Size=UDim2.new(1,-136,0,44);abilityTooltip(s,f,spec,124)
  desc(f,(def.RoleDescription or 'Details unavailable'),65,49)
 end
 if not own and kind~='Hangar' and tab~='Overview' then note(body,'Frame not owned','Unlock it with the submarine dealer first.')end
end
local function hangar(s,body,l)
 if s.ShowroomTab=='Requirements' then s.ShowroomTab='Overview'end
 local p=s.Model.Private;if not p then note(body,'Fleet data unavailable');return end;local kind=s.Model.Panel
 local frameId=s.Model.SelectedFrame;if not (s.Catalog.Frames and s.Catalog.Frames[frameId]) then frameId=p.ActiveFrame or U.FrameOrder[1] end
 local def=s.Catalog.Frames[frameId];if not def then return end;local req=p.FrameRequirements and p.FrameRequirements[frameId];local spec=s.Frames and s.Frames[frameId];local own=p.OwnedFrames and p.OwnedFrames[frameId]
 local preview=T.panel(body,'Preview','dark');preview.Size=UDim2.new(1,-2,0,if l and l.Safe.H<380 then 166 else 238);preview.LayoutOrder=#body:GetChildren();preview.BackgroundTransparency=0;showroomHero(preview);viewport(s,preview,frameId);carousel(s,preview,frameId)
 showroomTabs(s,body,kind,false);body:SetAttribute('GarageDetail',true);showSelectedDetails(s,body,kind,frameId,def,spec,own,req,true)
end
-- Mobile-only label with an explicit pixel budget. Actual Roblox font
-- measurement is preferred; a conservative fallback preserves the headless
-- source fixture. The approved desktop card implementation remains untouched.
local function mobileLine(parent,name,text,r,size,color,minimum,align,black)
 local face=if black then Enum.Font.GothamBlack else Enum.Font.GothamBold
 local label=T.label(parent,text,size,{Name=name,Bold=true,Color=color or P.White,X=align or Enum.TextXAlignment.Left});label.Font=face;label.TextStrokeTransparency=.08;label.TextTruncate=Enum.TextTruncate.None;T.place(label,r)
 local units=0;for _,cp in utf8.codes(text)do units+=if cp==32 or cp==183 then .35 elseif cp==47 or cp==46 then .40 elseif cp>=48 and cp<=57 then .68 elseif cp==105 or cp==108 or cp==73 or cp==116 then .37 elseif cp==109 or cp==119 or cp==77 or cp==87 then .85 else .60 end
 local ok,bounds=pcall(function()return game:GetService('TextService'):GetTextSize(text,size,face,Vector2.new(10000,1000))end)
 if ok and typeof(bounds)=='Vector2' and bounds.X>0 then units=bounds.X/size end
 if units>0 then label.TextSize=math.clamp(math.floor(math.max(1,r.W-1)/units),minimum or 10,size)end
 return label
end
local function mobileHeroFacts(s,parent,l,frameId,def,spec,own)
 if not spec then return end
 local load=s.Model.Private.Gear and s.Model.Private.Gear.Loadouts and s.Model.Private.Gear.Loadouts[frameId]
 local energy=if own and load then tostring(load.EnergyUsed)..'/'..tostring(load.EnergyCapacity) else tostring(spec.Energy)
 local waters={};for _,id in ipairs(ordered(def.Waters))do table.insert(waters,id)end
 local text='Energy '..energy..' · '..table.concat(waters,' / ')
 local start=math.max(280,math.floor(l.Panel.W*.47));mobileLine(parent,'MobileEnergyWater',text,{X=start,Y=9,W=math.max(80,l.Panel.W-start-66),H=38},14,P.HudText,11,Enum.TextXAlignment.Right,true)
end
local function mobileOverview(s,parent,l,frameId,def,spec,own,req)
 local panel=T.panel(parent,'MobileCoreStats','solid');T.place(panel,l.Detail);local q=l.MobileCore
 mobileLine(panel,'FrameRole',(def.Role or 'Role unavailable'),q.Role,if q.Role.H>=24 then 21 else 17,P.White,13,nil,true)
 mobileLine(panel,'FrameOwnership',if own then (if s.Model.Private.ActiveFrame==frameId then 'ACTIVE · ' else 'OWNED · ')..'RANK '..own.Rank..' / LV '..own.Level else 'LOCKED · TIER '..def.Tier,q.State,if q.State.H>=18 then 14 else 12,if own then P.Mint else P.Gold,11,nil,true)
 if not spec then return panel end
 local tuning=req and req.Tuning;local caps={{'HEALTH',spec.Hull+(tuning and tuning.HullBonus or 0),180,P.Mint,'Hull'},{'SHIELD',spec.Shield+(tuning and tuning.ShieldBonus or 0),100,P.Cyan,'Shield'},{'SPEED',spec.ForwardSpeed,42,P.Gold,'Sonar'},{'DEPTH',spec.Depth,160,P.Cyan,'Down','m'}}
 for _,d in ipairs(caps)do
  local r=q.Stats[d[1]];local row=T.make('Frame',panel,{Name='MobileStat_'..d[1],BackgroundColor3=P.HudBottom,BackgroundTransparency=.12,BorderSizePixel=0,ZIndex=5});T.place(row,r);T.round(row,6);T.edge(row,P.Outline,1.55,.07)
  local diameter=math.clamp(r.H-3,21,32);local seal=T.make('Frame',row,{Name='StatSeal_'..d[1],Position=UDim2.fromOffset(4,math.floor((r.H-diameter)/2)),Size=UDim2.fromOffset(diameter,diameter),BackgroundColor3=P.Deep,BorderSizePixel=0,ZIndex=6});T.round(seal,30);T.edge(seal,d[4],1.7,0)
  local ico=T.icon(seal,d[5],d[4]);ico.Position=UDim2.fromOffset(1,1);ico.Size=UDim2.fromOffset(diameter-2,diameter-2)
  local left=diameter+9;local barH=if r.H>=35 then 10 else 7;local labelH=r.H-barH-3;local valueW=if r.H>=35 then 60 else 48
  mobileLine(row,'StatLabel',d[1],{X=left,Y=1,W=r.W-left-valueW-6,H=labelH},if r.H>=35 then 15 else 12,P.White,10,nil,true)
  mobileLine(row,'StatValue',string.format('%g%s',d[2],d[6] or ''),{X=r.W-valueW-5,Y=0,W=valueW,H=labelH+1},if r.H>=35 then 20 else 16,P.White,13,Enum.TextXAlignment.Right,true)
  local track=T.make('Frame',row,{Name='StatTrack_'..d[1],Position=UDim2.fromOffset(left,labelH+1),Size=UDim2.fromOffset(r.W-left-6,barH),BackgroundColor3=P.Outline,BorderSizePixel=0,ZIndex=5});T.round(track,4);T.edge(track,P.Outline,1.5,0)
  local gauge=T.bar(track,'Stat_'..d[1],d[4],math.max(4,barH-2));gauge.Object.Position=UDim2.fromOffset(1,1);gauge.Object.Size=UDim2.new(1,-2,1,-2);gauge:set(d[2]/d[3],d[4]);local rim=gauge.Object:FindFirstChildOfClass('UIStroke');if rim then rim.Color=d[4];rim.Thickness=1;rim.Transparency=.04 end
 end
 local function meta(r,icon,text,name,color)
  local d=r.H-3;local art=T.icon(panel,icon,color);art.Position=UDim2.fromOffset(r.X+2,r.Y+1);art.Size=UDim2.fromOffset(d,d)
  mobileLine(panel,name,text,{X=r.X+d+8,Y=r.Y,W=r.W-d-10,H=r.H},if r.H>=24 then 14 else 12,color,10,nil,true)
 end
 meta(q.Cargo,'Cargo',capacityText(s,frameId,def,own,req):gsub(' kg','kg'),'MobileCapacity',P.HudText)
 local ability=if spec.Ability and spec.Tool then pretty(spec.Ability)..' · '..pretty(spec.Tool) else pretty(spec.Ability or spec.Tool)
 meta(q.Ability,'Ability',ability,'MobileAbility',P.Gold)
 return panel
end
local function mobileShowroomAction(s,parent,l,kind,frameId,def,own,req,tab)
 local p=s.Model.Private;local text,enabled,fn,style,icon='ACTIVE FRAME',false,function()end,'hud',nil
 local function details(name)return function()s.ShowroomTab=name;s:uiCue('UI.Select');s:refreshModal()end end
 if s.Model.Pending then text,enabled,fn,style='RETRY SAME REQUEST',true,function()s:retryOwner()end,'gold'
 elseif tab=='Requirements' then text,enabled,fn,style='BACK TO OVERVIEW',true,details('Overview'),'hud'
 elseif kind=='Hangar' then
  if not own then
   local allowed=if req then req.Unlocked else p.Tier>=def.Tier;local eligible=allowed and wallet(s,def.Price) and realOwner(s,'BuyFrame')
   text=(if eligible then 'BUY · ' else 'DETAILS · ')..U.exactCoins(def.Price)..' Coins';enabled=true;fn=if eligible then buyFrame(s,frameId,def) else details('Requirements');style='gold';icon='Coin'
  elseif frameId~=p.ActiveFrame then text,enabled,fn,style='EQUIP FRAME',(p.PodCount or 0)+(p.LargePodCount or 0)==0 and realOwner(s,'SelectFrame'),owner(s,'SelectFrame',{FrameId=frameId}),'primary'end
 elseif kind=='FrameEngineer' then text,enabled,fn,style='UPGRADE DETAILS',true,details('Requirements'),'primary'
 elseif kind=='Utility' then text,enabled,fn,style='UTILITY MODULES',true,details('Modules'),'primary'
 elseif kind=='Gear' then text,enabled,fn,style='EQUIPMENT UPGRADES',true,details('Gear'),'primary'end
 local b=T.button(parent,'MobileShowroomAction',text,style,icon,fn);T.place(b.Object,l.ShowroomAction);b.Text.Font=Enum.Font.GothamBlack;b.Text.TextSize=if l.ShowroomAction.W<290 then 15 else 18
 if icon then
  -- Center the price as one pictogram+label group, rather than pinning the
  -- coin at the far left of a wide touch button.
  local width=l.ShowroomAction.W;local textW=math.ceil((utf8.len(text) or #text)*b.Text.TextSize*.57+8)
  local ok,bounds=pcall(function()return game:GetService('TextService'):GetTextSize(text,b.Text.TextSize,Enum.Font.GothamBlack,Vector2.new(10000,1000))end)
  if ok and typeof(bounds)=='Vector2' then textW=math.ceil(bounds.X+6)end
  textW=math.min(textW,width-54);local left=math.max(8,math.floor((width-38-textW)/2))
  b.Icon.Position=UDim2.fromOffset(left,6);b.Icon.Size=UDim2.fromOffset(32,32);b.Text.Position=UDim2.fromOffset(left+38,3);b.Text.Size=UDim2.fromOffset(textW,38);b.Text.TextXAlignment=Enum.TextXAlignment.Left
 end
 b:set(text,enabled,style);return b.Object
end
function V.renderHangarWide(s,parent,l,kind)
 local p=s.Model.Private;if not p then return nil end;kind=kind or s.Model.Panel
 local frameId=s.Model.SelectedFrame or p.ActiveFrame;local def=s.Catalog.Frames[frameId];if not def then return nil end
 local own=p.OwnedFrames and p.OwnedFrames[frameId];local req=p.FrameRequirements and p.FrameRequirements[frameId];local spec=s.Frames[frameId]
 if not l.CompactLandscape and s.ShowroomTab=='Requirements' then s.ShowroomTab='Overview'end
 local tab=selectedTab(s,kind);local mobile=l.CompactLandscape==true;local fixed=mobile and (tab=='Overview' or tab=='Requirements')
 local rail=showroomTabs(s,parent,kind,true,l.Rail,l.CompactLandscape);T.place(rail,l.Rail)
 local hero=l.Preview;if fixed then hero={X=hero.X,Y=hero.Y,W=hero.W,H=math.max(78,l.ShowroomAction.Y-hero.Y-6)}end
 local preview=T.panel(parent,'HeroViewport','dark');T.place(preview,hero);preview.BackgroundTransparency=0;showroomHero(preview);viewport(s,preview,frameId,mobile);carousel(s,preview,frameId,mobile)
 if mobile then mobileHeroFacts(s,parent,l,frameId,def,spec,own)end
 if mobile and tab=='Overview' then mobileOverview(s,parent,l,frameId,def,spec,own,req);mobileShowroomAction(s,parent,l,kind,frameId,def,own,req,tab)
 else
  local detail=T.scroller(parent,'FrameDetails',l.Detail);detail:SetAttribute('GarageDetail',true)
  if mobile and tab=='Requirements' then
   dealerActions(s,detail,kind,frameId,def,own,req,true);if kind=='Hangar' and frameId=='KRAKEN-04' and p.Miremaw and not p.Miremaw.Completed then note(detail,'Miremaw expedition',if p.Miremaw.Eligible then 'Ready' else requirements(p.Miremaw.Missing))end
   mobileShowroomAction(s,parent,l,kind,frameId,def,own,req,tab)
  else showSelectedDetails(s,detail,kind,frameId,def,spec,own,req,false,l.CompactLandscape)end
 end
 return preview
end
local function merchants(s,body)
 header(body,'Harbor merchants','Speak to the right person to open their shop.')
 for _,id in ipairs({'FrameDealer','FrameEngineer','UtilityDealer','GearDealer','AquariumContractor'})do
  local desc=({FrameDealer='Purchase or select submarines',FrameEngineer='Frame level and rank',UtilityDealer='Utility modules and upgrades',GearDealer='Upgrade fixed frame equipment',AquariumContractor='Your rooms, tanks, decor and accreditation'})[id]
  row(body,U.MerchantNames[id],desc,'FIND',type(s.Actions.guideStation)=='function',function()if s.Actions.guideStation('Merchant',id)~=false then s:open(nil,true)end end,'paper')
 end
end
local function status(s,body)
 local v=s.Model.Vehicle;header(body,'Submarine status','Actual flight and capture state. Refits require the appropriate harbor specialist.')
 if not v then note(body,'No active submarine');return end
 note(body,v.FrameId or 'Submarine',tostring(v.RegionId or 'Region unknown')..' • '..tostring(v.WaterType or 'Water unknown'))
 note(body,'Health '..tostring(math.floor(v.Hull or 0))..' / '..tostring(v.HullMax or '—')..'   •   Shield '..tostring(math.floor(v.Shield or 0))..' / '..tostring(v.ShieldMax or '—'),string.format('Depth %dm  •  %s',math.floor(v.DepthMeters or 0),if v.AutoStabilise then 'Auto-level enabled' else 'Free 360° attitude'))
 row(body,'Auto-stabilise','Optional leveling; free pitch and roll remain available.',if v.AutoStabilise then 'DISABLE' else 'ENABLE',type(s.Actions.invoke)=='function',function()s:invoke('AutoStabilise',not v.AutoStabilise)end,'paper')
 if type(v.SearchLightBright)=='boolean' then row(body,'Searchlight',if v.SearchLightBright then 'Bright · some creatures may flee' else 'Dimmed · approach shy creatures',if v.SearchLightBright then 'DIM LIGHT' else 'BRIGHTEN',type(s.Actions.invoke)=='function',function()s:invoke('SearchLight',not v.SearchLightBright)end,'paper')end
 row(body,'Re-level','Restore the vehicle to level attitude without rotating automatically during normal flight.','RE-LEVEL',type(s.Actions.invoke)=='function',function()s:invoke('ReLevel')end,'paper')
end
local function passArt(s,parent)
 local shell=T.make('Frame',parent,{Name='PassDoubleMoneyArt',Position=UDim2.fromOffset(12,10),Size=UDim2.fromOffset(60,60),BackgroundTransparency=1,BorderSizePixel=0,ZIndex=5})
 local holder=type(s.Actions.getPassIcon)=='function' and s.Actions.getPassIcon('PassDoubleMoney') or nil
 if typeof(holder)=='Instance' and holder:IsA('ImageLabel') and holder.Name=='PassDoubleMoney' and holder:GetAttribute('TT_VerifiedPassIcon')==true and type(holder.Image)=='string' and (tonumber(holder.Image:match('^rbxassetid://(%d+)$') or '') or 0)>0 then
  T.make('ImageLabel',shell,{Name='VerifiedPassImage',Image=holder.Image,ScaleType=Enum.ScaleType.Fit,BackgroundTransparency=1,BorderSizePixel=0,Size=UDim2.fromScale(1,1),ZIndex=6});return
 end
 -- Original code-native fallback. The authored PNG is source art pending
 -- a verified import; never invent a published asset id.
 local coin=T.icon(shell,'Coin',P.Gold);coin.Position=UDim2.fromOffset(2,2);coin.Size=UDim2.fromOffset(50,50)
 local badge=T.make('Frame',shell,{Name='DoubleMoneyBadge',Position=UDim2.fromOffset(27,36),Size=UDim2.fromOffset(32,22),BackgroundColor3=P.Deep,BorderSizePixel=0,ZIndex=7});T.round(badge,7);T.edge(badge,P.Gold,2,0)
 local text=T.label(badge,'×2',18,{Bold=true,Color=P.Gold,X=Enum.TextXAlignment.Center,Z=8});text.Font=Enum.Font.GothamBlack;text.Size=UDim2.fromScale(1,1)
end
local function passes(s,body)
 local offer=s.Model:passOffer()
 if not offer then note(body,'Passes unavailable','No paid offers are currently available.');return end
 local width=body:GetAttribute('ContentWidth') or 300;local extra=T.textExtra();local owned=offer.Status=='Owned' and offer.Multiplier==2
 local status=if owned then 'OWNED · 2× eligible Coins' elseif offer.Checking then 'Checking ownership…' elseif offer.TrialActive then 'Trial does not grant permanent Coins' elseif offer.Status=='NotOwned' then 'One-time pass' else 'Ownership unavailable'
 local effect='2× Coins from fish sales and aquarium collections, including saved base offline earnings. Existing wallet, other rewards, XP and Stars stay unchanged.'
 local statusH=wrappedHeight(status,15+extra,width-112,Enum.Font.GothamBold,24+extra);local effectY=math.max(70,42+statusH+3);local effectH=wrappedHeight(effect,15+extra,width-40,Enum.Font.GothamBold,38+extra);local priceY=effectY+effectH+6;local horiz=width>=300;local captionW=if horiz then math.min(168,math.floor(width*.36)) else width-26;local actionY=if horiz then priceY else priceY+34+extra
 local f=block(body,actionY+52,'DoubleMoneyPass');passArt(s,f)
 local titleLabel=T.label(f,'2× Money',24,{Name='PassName',Bold=true,Color=P.Gold});titleLabel.Font=Enum.Font.GothamBlack;titleLabel.TextStrokeTransparency=.06;titleLabel.Position=UDim2.fromOffset(83,6);titleLabel.Size=UDim2.new(1,-96,0,34)
 local badge=T.label(f,status,15,{Name='PassStatus',Bold=true,Color=if owned then P.Mint else P.HudText,Wrap=true});badge.Position=UDim2.fromOffset(83,42);badge.Size=UDim2.new(1,-96,0,statusH)
 local effects=T.label(f,effect,15,{Name='PassEffect',Bold=true,Color=P.HudText,Wrap=true});effects.Position=UDim2.fromOffset(13,effectY);effects.Size=UDim2.new(1,-26,0,effectH)
 local price=T.label(f,if owned then 'Already owned' elseif offer.PriceInRobux then U.exactCoins(offer.PriceInRobux)..' Robux' elseif offer.QuoteReceived then 'Unavailable' else 'Checking price…',19,{Name='PassPrice',Bold=true,Color=if owned then P.Mint else P.White,Wrap=true});price.Font=Enum.Font.GothamBlack;price.Position=UDim2.fromOffset(13,priceY);price.Size=UDim2.fromOffset(captionW,if horiz then 44 else 30+extra)
 local pending=s.PassPending=='DoubleMoney';local action,enabled,style,callback,name
 if owned then action,enabled,style,callback,name='OWNED',false,'hud',function()end,'BuyPass'
 elseif offer.CanPrompt and not pending then action,enabled,style,callback,name='BUY PASS',type(s.Actions.requestPass)=='function','gold',function()s:requestPass('DoubleMoney')end,'BuyPass'
 elseif pending or offer.Checking then action,enabled,style,callback,name='CHECKING…',false,'hud',function()end,'BuyPass'
 else action,enabled,style,callback,name='CHECK AVAILABILITY',type(s.Actions.refreshPassQuote)=='function','paper',function()s.Actions.refreshPassQuote('DoubleMoney')end,'RefreshPrice'end
 local b=button(f,name,action,enabled,callback,style,nil,actionY,nil,44)
 if horiz then b.Position=UDim2.fromOffset(23+captionW,actionY);b.Size=UDim2.new(1,-36-captionW,0,44)end
end
local function moneyChoice(s,body)
 local c=s.Model.MoneyChoice;if not c or not s.Model:moneyChoiceValid() then note(body,'Reward unavailable','Return to the correct station.');return end
 local f=block(body,148+T.textExtra()*3,'MoneyBenefitChoice');title(f,'Bonus check unavailable',20,5)
 desc(f,'Nothing was sold or collected. Retry verification, or continue at base if the bonus is still unavailable.',34,54+T.textExtra()*2)
 button(f,'RetryBonus','RETRY CHECK',true,function()s:resolveMoneyChoice(false)end,'primary',0,94+T.textExtra()*3,.5,44)
 button(f,'BaseIfUnavailable','BASE IF UNAVAILABLE',true,function()s:resolveMoneyChoice(true)end,'paper',.5,94+T.textExtra()*3,.5,44)
end
-- Selection is optional and entirely local; the only gameplay action is
-- the explicit deploy of an actually unlocked, reusable recipe.
local function bait(s,body)
 local view=s.Model:lureState(s:now());if not view then note(body,'Bait unavailable','Return to free exploration.');return end
 local width=body:GetAttribute('ContentWidth') or 320;local wide=width>=470;local extra=math.min(T.textExtra(),6)
 local selected=s.LureSelected;if not view.Unlocked[selected] then selected=view.Active and view.Active.SpeciesId or view.Recipes[1];s.LureSelected=selected end
 local left=if wide then math.floor(width*.52) else width-20;local cols=if left>=360 then 3 else 2;local rows=math.ceil(#view.Recipes/cols);local gap=6;local rowH=44;local gridH=rows*(rowH+gap)-gap
 local titleH=26;local selectorH=titleH+gridH+8;local detailH=154+extra*2;local total=if wide then math.max(selectorH,detailH)+4 else selectorH+detailH+10
 local f=block(body,total,'BaitChooser');local leftW=left-14;local cardW=math.floor((leftW-(cols-1)*gap)/cols)
 local heading=T.label(f,'RECIPES '..#view.Recipes..'/'..view.Total..' · FREE',15,{Name='BaitUnlockCount',Bold=true,Color=P.Gold});heading.Font=Enum.Font.GothamBlack;heading.TextStrokeTransparency=.06;heading.Position=UDim2.fromOffset(9,1);heading.Size=UDim2.fromOffset(leftW,23)
 for i,id in ipairs(view.Recipes)do
  local on=selected==id;local chosen=button(f,'BaitRecipe_'..id,speciesName(s,id),not s.LurePending,function()s:selectLure(id)end,if on then 'gold' else 'paper',nil,0,nil,44)
  chosen.Position=UDim2.fromOffset(9+(i-1)%cols*(cardW+gap),titleH+math.floor((i-1)/cols)*(rowH+gap));chosen.Size=UDim2.fromOffset(cardW,rowH);local text=chosen:FindFirstChild('ButtonText');if text then text.TextSize=if cardW<116 then 13 else 15 end
 end
 local detailX=if wide then left+1 else 7;local detailY=if wide then 2 else selectorH+3;local detailW=if wide then width-left-18 else width-22
 local detail=T.make('Frame',f,{Name='BaitDetail',BackgroundTransparency=1,BorderSizePixel=0,Position=UDim2.fromOffset(detailX,detailY),Size=UDim2.fromOffset(detailW,detailH),ZIndex=5})
 local match=s.Model:lureWaterMatches(selected);local water=species(s,selected) and species(s,selected).Water;local status=if s.LurePending then 'DEPLOYING…' elseif view.Active then 'ACTIVE · '..math.ceil(view.Active.Remaining)..'s' elseif not view.CanDeploy then 'READY IN '..math.ceil(view.Remaining)..'s' elseif not match then 'WRONG WATER' else 'READY · REUSABLE'
 local name=T.label(detail,speciesName(s,selected),20,{Name='BaitSelectedName',Bold=true,Color=P.White,Wrap=true});name.Font=Enum.Font.GothamBlack;name.TextStrokeTransparency=.06;name.Position=UDim2.fromOffset(5,0);name.Size=UDim2.new(1,-10,0,26+extra)
 local state=T.label(detail,status,14,{Name='BaitStatus',Bold=true,Color=if view.CanDeploy and match and not s.LurePending then P.Mint else P.Gold,Wrap=true});state.Position=UDim2.fromOffset(5,27+extra);state.Size=UDim2.new(1,-10,0,24)
 local text=if s.LureError then s.LureError elseif view.Active then speciesName(s,view.Active.SpeciesId)..' bait is deployed.' elseif not match then (water or 'Matching')..' recipe. Travel to matching water.' else 'Draws nearby matching fish. No guaranteed catch.'
 local descText=T.label(detail,text,13,{Name='BaitEffect',Bold=true,Wrap=true,Color=P.HudText});descText.Position=UDim2.fromOffset(5,52+extra);descText.Size=UDim2.new(1,-10,0,35+extra)
 local label=if s.LurePending then 'DEPLOYING…' elseif view.Active then 'ACTIVE' elseif not view.CanDeploy then 'COOLING DOWN' elseif not match then 'WRONG WATER' else 'DEPLOY BAIT'
 local deploy=button(detail,'DeployLure',label,s.Model:canDeployLure(selected,s:now()) and not s.LurePending and type(s.Actions.capture)=='function',function()s:deployLure(selected)end,'primary',nil,detailH-48,nil,44)
 deploy.Position=UDim2.fromOffset(2,detailH-48);deploy.Size=UDim2.new(1,-4,0,44)
 if not wide then note(body,'Reusable · No cost','Bank new fish species to earn more recipes.')else
  local tip=T.label(f,'Reusable • No cost. Bank new fish species to unlock recipes.',12,{Name='BaitUnlockHint',Bold=true,Wrap=true,Color=P.HudMuted});tip.Position=UDim2.fromOffset(9,selectorH-4);tip.Size=UDim2.fromOffset(leftW,math.max(18,total-selectorH))
  if selectorH+18>total then tip.Visible=false end
 end
end
local function settings(s,body)
 header(body,'Controls & comfort','Free six-axis flight. Capture aim and vehicle motion are separate contexts.')
 local binds=s.Model.Private and s.Model.Private.ControlBindings or s.Catalog.BindingDefaults or {};local function key(action)return binds[action] or '—'end
 note(body,'Keyboard · Pilot',string.format('%s/%s/%s/%s move · %s/%s depth · %s/%s roll · RMB steer · %s level',key('Forward'),key('Reverse'),key('StrafeLeft'),key('StrafeRight'),key('Rise'),key('Dive'),key('RollLeft'),key('RollRight'),key('ReLevel')))
 note(body,'Keyboard · Capture',string.format('%s capture · %s cancel · %s/%s left/right equipped gadget · %s scan · Alt+wheel reach',key('CaptureToggle'),key('CaptureCancel'),key('GadgetLeft'),key('GadgetRight'),key('Sonar')))
 note(body,'Keyboard · Interaction',string.format('%s interact/ability · %s map · %s menu · %s light',key('Ability'),key('Map'),key('Menu'),key('SearchLight')))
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
   local canKeyboard=game:GetService('UserInputService').KeyboardEnabled==true;header(body,'Advanced keyboard controls',if canKeyboard then 'Select Change, then press a key. An occupied key swaps actions.' else 'Connect a keyboard to change keys. Other controls still work.')
   for _,action in ipairs({'Forward','Reverse','StrafeLeft','StrafeRight','Rise','Dive','RollLeft','RollRight','ReLevel','SearchLight','CaptureToggle','CaptureCancel','GadgetLeft','GadgetRight','Sonar','Ability','Map','Menu'})do
    row(body,pretty(action),key(action),'CHANGE',canKeyboard and realOwner(s,'RemapControl'),function()if s.Actions.captureBinding(action)==true then s:refreshModal()end end,'paper')
   end
   row(body,'Restore original keys','Reverts the saved keyboard map.','RESET KEYS',realOwner(s,'ResetControls'),owner(s,'ResetControls',{}),'paper')
  end
  note(body,'Text & transparency','Roblox accessibility preferences are also respected.')
 else note(body,'Preferences loading','Wait for your private player settings.')end
end
function V.conversation(body,d,choose)
 note(body,d.Line)
 for i,key in ipairs({'shop','help','leave'}) do
  local panel=block(body,58,'Option_'..key)
  button(panel,'Choice_'..key,d.Role.Options[i],true,function() choose(key) end,if i==1 then 'gold' else 'primary',nil,5,nil,48)
 end
end
function V.render(s,body,kind,l)
 if JournalViews.render(s,body,kind)then return end
 local f=({Index=Collection.index,Plots=plots,Animals=Collection.animals,Build=build,Inventory=Collection.inventory,Expansion=expansion,Purchase=purchase,Supplies=supplies,Manage=manage,Hangar=hangar,FrameEngineer=hangar,Utility=hangar,Gear=hangar,Merchants=merchants,Status=status,Settings=settings,Visit=Collection.visit,Passes=passes,MoneyChoice=moneyChoice,Bait=bait})[kind]
 if f then f(s,body,l)else header(body,kind,'This feature is not available in the current session.')end
end
return V
